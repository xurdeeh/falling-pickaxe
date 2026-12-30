extends "res://scripts/game.gd"
# Independent TEST-ONLY subclass. No production code/logic duplicated; observe
# real PhysicsServer contacts immediately around the actual resolver, then call
# super exactly once. Never create or simulate a fabricated collision here.
var observations:int=0
var partial:int=0
var eligible_normals:int=0
var missing_normals:int=0
var observed_impulses:int=0
var max_delta_v:float=0.0
var wrong_contacts:Array[String]=[]
var wrong_moves:Array[String]=[]
var wrong_rebounds:Array[String]=[]
var check_b:bool=false
var open_air_checks:int=0
var accepted_cells:Array[Vector2i]=[]
var last_accept:int=-1
var captured_snapshot:Dictionary={}
var snapshot_calls:int=0

func _live_rebound_contact(c:Vector2i)->Dictionary:
    snapshot_calls+=1
    captured_snapshot=super._live_rebound_contact(c)
    return captured_snapshot

# Independently reconstruct the chosen B impulse from a measured pre-contact
# direct state. It is not a request to modify the real physics state.
func _observed_contact_priority(v:Vector2,n:Vector2,r:Vector2)->Array[float]:
    return [-v.dot(n),absf(r.cross(n)),n.x,n.y,r.x,r.y]
func _higher_priority(a:Array[float],b:Array[float])->bool:
    if b.is_empty():return true
    for i in a.size():
        if a[i]!=b[i]:return a[i]>b[i]
    return false
func _expected_b_impulse(c:Vector2i,n:Vector2,r:Vector2,v:Vector2,w:float,speed:float)->Vector2:
    var wanted:=clampf(speed*.18+65.0,65.0,105.0)
    var normal_delta:=clampf(wanted-v.dot(n),0.0,125.0)
    if normal_delta<=0:return Vector2.ZERO
    var tangent:=Vector2(-n.y,n.x)
    var lever:=r.dot(tangent)
    var factor:=clampf((absf(n.y)-.45)/.55,0.0,1.0)
    var magnitude:=clampf(51.0+absf(lever)*2.1+speed*.025,0.0,104.0)
    var digest:=("%s|%d|%d|%d"%[layout_seed,c.x,c.y,contact_count]).sha256_text()
    var phase:=float(digest.substr(0,4).hex_to_int())/65535.0
    magnitude=minf(104.0,magnitude*lerpf(.88,1.12,phase))
    var direction:float=-signf(lever)
    if absf(lever)<4.0:direction=signf(w) if absf(w)>.25 else (-1.0 if phase<.5 else 1.0)
    var lateral:=tangent*(direction*magnitude*factor)
    lateral=lateral.limit_length(sqrt(maxf(0.0,145.0*145.0-normal_delta*normal_delta)))
    var expected:=n*normal_delta+lateral
    var cap:=maxf(193.0,absf(v.x))
    expected.x=clampf(v.x+expected.x,-cap,cap)-v.x
    return expected

func reset_observer()->void:
    observations=0;partial=0;eligible_normals=0;missing_normals=0;observed_impulses=0;max_delta_v=0;open_air_checks=0
    wrong_contacts.clear();wrong_moves.clear();wrong_rebounds.clear();accepted_cells.clear();last_accept=-1;snapshot_calls=0;captured_snapshot.clear()

func _resolve_contacts()->void:
    if mode!=FALLING:super._resolve_contacts();return
    var contacts:Dictionary={}
    for c:Vector2i in pending:
        if tiles.has(c) and colliders.has(c) and is_instance_valid(colliders[c]):
            contacts[c]=true
    for b in pick.get_colliding_bodies():
        if is_instance_valid(b) and b.has_meta(&"cell"):
            var c:Vector2i=b.get_meta(&"cell")
            if tiles.has(c) and colliders.get(c)==b:
                contacts[c]=true
    var normals:Dictionary={}
    var before_speed:Vector2=pick.linear_velocity
    var pre_impact_speed:float=previous_speed
    var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
    var direct_v:Vector2=before_speed
    var direct_w:float=pick.angular_velocity
    var direct_origin:Vector2=pick.global_position
    if ds!=null:
        direct_v=ds.linear_velocity
        direct_w=ds.angular_velocity
        direct_origin=ds.transform.origin
        for i in ds.get_contact_count():
            var ob:Node=ds.get_contact_collider_object(i)
            if not is_instance_valid(ob) or not ob.has_meta(&"cell"):continue
            var c:Vector2i=ob.get_meta(&"cell")
            if not contacts.has(c) or colliders.get(c)!=ob:continue
            var n:Vector2=ds.get_contact_local_normal(i)
            var cp:Vector2=ds.get_contact_local_position(i)
            if n.length_squared()<.9 or not n.is_finite() or not cp.is_finite():continue
            n=n.normalized()
            var key:=_observed_contact_priority(direct_v,n,cp-direct_origin)
            if not normals.has(c) or _higher_priority(key,normals[c].key):
                normals[c]={"normal":n,"point":cp,"key":key}
    var before_count:int=contact_count
    var before_destroyed:int=destroyed_count
    var before_tick:int=mining_tick
    var before_cooldown:int=next_strike_tick
    var before_hp:int=durability*1000-wear_remainder
    var before_pos:Vector2=pick.position
    var before_rot:float=pick.rotation
    var before_body:int=pick.get_instance_id()
    var captured_before:=snapshot_calls
    super._resolve_contacts()
    if check_b and snapshot_calls-captured_before!=(1 if contact_count>before_count else 0):
        wrong_rebounds.append("physical snapshot was not captured exactly once per accepted strike at %d"%mining_tick)
    if contact_count==before_count:
        if contacts.is_empty():
            open_air_checks+=1
            if destroyed_count!=before_destroyed or durability*1000-wear_remainder!=before_hp:
                wrong_contacts.append("damage/HP in resolver with no actual contact at tick "+str(before_tick))
            var after_air=PhysicsServer2D.body_get_direct_state(pick.get_rid())
            var air_v:Vector2=after_air.linear_velocity if after_air!=null else pick.linear_velocity
            var air_w:float=after_air.angular_velocity if after_air!=null else pick.angular_velocity
            if air_v.distance_to(direct_v)>.01 or absf(air_w-direct_w)>.01:
                wrong_rebounds.append("script impulse in open air at tick "+str(before_tick))
        return
    observations+=1
    if contact_count!=before_count+1 or not contacts.has(last_hit_cell) or last_hit_tick!=mining_tick or mining_tick<before_cooldown or (last_accept>=0 and mining_tick-last_accept<STRIKE_TICKS):
        wrong_contacts.append("invalid real accepted hit tick=%d cell=%s contact_candidates=%s"%( [mining_tick,str(last_hit_cell),str(contacts.keys())]))
    last_accept=mining_tick
    accepted_cells.append(last_hit_cell)
    if mode==FALLING and (not is_instance_valid(pick) or pick.get_instance_id()!=before_body or pick.position.distance_to(before_pos)>.0001 or absf(pick.rotation-before_rot)>.0001):
        wrong_moves.append("resolver changed body/teleported/rotated transform at tick "+str(mining_tick))
    if mode!=FALLING or destroyed_count>before_destroyed:return
    partial+=1
    if not normals.has(last_hit_cell):
        missing_normals+=1
        if check_b and pick.linear_velocity.distance_to(before_speed)>.01:
            wrong_rebounds.append("extra Script velocity change without valid matching direct contact normal")
        return
    eligible_normals+=1
    var n:Vector2=normals[last_hit_cell].normal
    var cp:Vector2=normals[last_hit_cell].point
    var expected:Vector2=_expected_b_impulse(last_hit_cell,n,cp-direct_origin,direct_v,direct_w,pre_impact_speed)
    var post_ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
    var actual:Vector2=post_ds.linear_velocity-direct_v if post_ds!=null else pick.linear_velocity-before_speed
    max_delta_v=maxf(max_delta_v,actual.length())
    if actual.length()>.05:observed_impulses+=1
    if check_b:
        if captured_snapshot.is_empty() or captured_snapshot.cell!=last_hit_cell or captured_snapshot.normal.distance_to(n)>.01 or captured_snapshot.point.distance_to(cp)>.01 or captured_snapshot.velocity.distance_to(direct_v)>.01 or absf(captured_snapshot.spin-direct_w)>.01:
            wrong_rebounds.append("B selected snapshot differs from independent real-contact geometry at tick %d"%mining_tick)
        var cap:=maxf(193.0,absf(direct_v.x))
        if actual.length()>145.5 or (actual-expected).length()>.5 or absf((direct_v+actual).x)>cap+.5 or actual.dot(n)<-.5:
            wrong_rebounds.append("real-contact B impulse exceeds approved formula/bounds tick%d expected%s actual%s"%([mining_tick,str(expected),str(actual)]))
    if not tiles.has(last_hit_cell) or durability*1000-wear_remainder>before_hp:
        wrong_contacts.append("partial strike removed cell or increased HP")
