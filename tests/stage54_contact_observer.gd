extends "res://scripts/game.gd"
var prev_motion:=Vector2.ZERO
var captured:Dictionary={}
var last_candidate:=-10000
var expected:Array[Dictionary]=[]
var actual:Array[Dictionary]=[]
var violations:Array[String]=[]
var frames:Array=[]
var accepted:Array=[]
var observing_primary:=false
var collateral_depth:=0
var primary_tick:=0
var primary_dispatches:Array=[]
var unexpected_rate_drops:=0
var deliberate_secondary_drops:=0
class TracedSound extends "res://scripts/sound_director.gd":
    func _dispatch(group:String,phase:String,key:String,rank:int,strength:int=-1,physical:bool=false)->bool:
        var g=get_parent()
        var primary:bool=g.observing_primary and g.collateral_depth==0 and phase!="special"
        var previous:=rate_dropped
        var ok:=super._dispatch(group,phase,key,rank,strength,physical)
        if primary:
            g.primary_dispatches.append([ok,Engine.get_physics_frames()-g.primary_tick,group,phase])
        if rate_dropped>previous:
            if primary or physical or phase=="special":g.unexpected_rate_drops+=rate_dropped-previous
            else:g.deliberate_secondary_drops+=rate_dropped-previous
        return ok
func _ability_damage(cell:Vector2i,amount:int)->bool:
    collateral_depth+=1
    var result:=super._ability_damage(cell,amount)
    collateral_depth-=1
    return result
func _on_contact(other:Node)->void:
    if mode==FALLING and other.has_meta(&"cell"):
        var c:Vector2i=other.get_meta(&"cell")
        if tiles.has(c) and colliders.get(c)==other and not pending.has(c):captured[c]=[prev_motion,pick.linear_velocity]
    super._on_contact(other)
func _physics_process(dt:float)->void:
    if is_instance_valid(pick):prev_motion=pick.linear_velocity
    super._physics_process(dt)
    if mode==FALLING or mode==ENDED:
        frames.append([mining_tick,pick.position.x,absolute_pick_y(),pick.rotation,pick.linear_velocity.x,pick.linear_velocity.y,pick.angular_velocity,durability,wear_remainder,contact_count,destroyed_count,partial_rebounds,depth_m(),progression.get_run_loot(),rng.state,fx_rng.state,render_camera_abs,render_camera_v,render_camera_a])
func _apply_block_strike(cell:Vector2i,power:int,budget:float,strength:int=-1)->bool:
    if not tiles.has(cell):return super._apply_block_strike(cell,power,budget,strength)
    var k:int=tiles[cell];var old:=block_hp_remaining(cell);var plays:int=sfx.play_count
    observing_primary=true;primary_tick=Engine.get_physics_frames();primary_dispatches.clear()
    var broke:bool=super._apply_block_strike(cell,power,budget,strength)
    observing_primary=false
    if broke or block_hp_remaining(cell)<old:
        accepted.append([mining_tick,cell.x,cell.y,k,old,block_hp_remaining(cell),broke,sfx.play_count-plays,sfx.last_kind,sfx.last_phase,sfx.voices[sfx.last_slot].stream.resource_path if sfx.last_slot>=0 else "",primary_dispatches.duplicate(true)])
    return broke
func _resolve_contacts()->void:
    var tick:=mining_tick+1;var remaining:=next_strike_tick-tick
    var before_contact:int=int(sfx.get("contact_play_count")) if sfx.has_method("request_contact") else 0
    var match_cell:=Vector2i(-1,-1);var best_in:float=-INF;var best_dv:float=-INF;var group:=""
    if mode==FALLING and remaining>=3 and sfx.enabled and not get_tree().paused and sfx.last_impact>=0 and sfx.clock-sfx.last_impact>=.066/maxf(1.,Engine.time_scale) and sfx.clock-sfx.last_contact+.000001>=8./60. and tick-last_candidate>=8:
        var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
        for c:Vector2i in pending:
            if not captured.has(c) or not tiles.has(c) or not colliders.has(c) or int(tiles[c])==TNT or is_run_buff(int(tiles[c])):continue
            var n:=Vector2.ZERO
            if ds!=null:
                for i in ds.get_contact_count():
                    if ds.get_contact_collider_object(i)==colliders[c]:n=ds.get_contact_local_normal(i)
            if not n.is_finite() or n.length_squared()<.9:continue
            var pre:Vector2=captured[c][0];var post:Vector2=captured[c][1]
            var incoming:float=-pre.dot(n);var dv:float=(post-pre).length()
            if incoming<80.0 or dv<50.0:continue
            if incoming>best_in or (incoming==best_in and (dv>best_dv or (dv==best_dv and (c.y<match_cell.y or (c.y==match_cell.y and c.x<match_cell.x))))):
                match_cell=c;best_in=incoming;best_dv=dv;group=_impact_kind(int(tiles[c]))
        if not group.is_empty() and sfx.active_voices()<4:
            last_candidate=tick
            expected.append({"tick":tick,"cell":[match_cell.x,match_cell.y],"group":group,"incoming":best_in,"delta":best_dv})
    captured.clear()
    var before:=[durability,wear_remainder,contact_count,destroyed_count,scores,chips.size(),feedback.pending_kind,progression.get_run_loot(),pick.linear_velocity,pick.angular_velocity,rng.state,fx_rng.state,sfx.play_count,sfx.requests.duplicate(true)]
    super._resolve_contacts()
    var after_contact:int=int(sfx.get("contact_play_count")) if sfx.has_method("request_contact") else 0
    if remaining>0:
        var after:=[durability,wear_remainder,contact_count,destroyed_count,scores,chips.size(),feedback.pending_kind,progression.get_run_loot(),pick.linear_velocity,pick.angular_velocity,rng.state,fx_rng.state,sfx.play_count,sfx.requests.duplicate(true)]
        if before!=after:violations.append("cooldown contact changed gameplay at %d"%tick)
    if after_contact>before_contact:
        actual.append({"tick":tick,"group":sfx.get("last_contact_group"),"expected_group":group,"remaining":remaining})
        if after_contact!=before_contact+1 or group.is_empty() or remaining<3:violations.append("unexpected contact at %d"%tick)
