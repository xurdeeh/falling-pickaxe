extends SceneTree

# Read-only diagnostic of naturally accepted physics, isolated in-memory profile.
class SeededGame:
    extends "res://scripts/game.gd"
    var pair_seed:String
    var off_contact_changes:=0
    var teleports:=0
    var observed_contacts:=0
    var valid_normals:=0
    var vertical_normals:=0
    var near_center:=0
    var max_resolver_delta:=0.0
    var snapshot_calls:=0
    var snapshot_violations:=0
    var bound_violations:=0
    var max_partial_delta:=0.0
    var last_snapshot:Dictionary={}
    var selected_snapshots:Array=[]
    func _live_rebound_contact(c:Vector2i)->Dictionary:
        snapshot_calls+=1
        var result:Dictionary=super._live_rebound_contact(c)
        last_snapshot=result.duplicate(true)
        var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
        var direct_v:Vector2=ds.linear_velocity if ds!=null else pick.linear_velocity
        var direct_w:float=ds.angular_velocity if ds!=null else pick.angular_velocity
        var direct_position:Vector2=ds.transform.origin if ds!=null else pick.global_position
        var normal:Vector2=result.get("normal",Vector2.ZERO)
        var point:Vector2=result.get("point",Vector2.ZERO)
        selected_snapshots.append([mining_tick,c.x,c.y,normal.x,normal.y,point.x,point.y,direct_v.x,direct_v.y,direct_w,direct_position.x,direct_position.y,pick.linear_velocity.x,pick.linear_velocity.y,pick.angular_velocity])
        return result
    func _create_progression()->RefCounted:
        var p=Progression.new("")
        p._state.seed_salt=pair_seed.sha256_text().substr(0,32)
        return p
    func _resolve_contacts()->void:
        if mode!=FALLING:super._resolve_contacts();return
        var before_n:=contact_count
        var before_rebounds:=partial_rebounds
        var before_destroy:=destroyed_count
        var before_edge:=edge_next_tick
        var before_snapshot_calls:=snapshot_calls
        var before_v:=pick.linear_velocity
        var before_pos:=pick.position
        var before_w:=pick.angular_velocity
        var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
        var normals:Dictionary={}
        var direct_v:Vector2=ds.linear_velocity if ds!=null else before_v
        var direct_w:float=ds.angular_velocity if ds!=null else before_w
        if ds!=null:
            for i in ds.get_contact_count():
                var body=ds.get_contact_collider_object(i)
                if not is_instance_valid(body) or not body.has_meta(&"cell"):continue
                var c:Vector2i=body.get_meta(&"cell")
                if not tiles.has(c) or colliders.get(c)!=body:continue
                var n:Vector2=ds.get_contact_local_normal(i)
                var p:Vector2=ds.get_contact_local_position(i)
                if not n.is_finite() or not p.is_finite() or n.length_squared()<.9:continue
                var score:float=-before_v.dot(n.normalized())
                if not normals.has(c) or score>normals[c][2]:normals[c]=[n.normalized(),p,score]
        super._resolve_contacts()
        if snapshot_calls-before_snapshot_calls!=(1 if contact_count>before_n else 0):snapshot_violations+=1
        if mode==FALLING:
            var post=PhysicsServer2D.body_get_direct_state(pick.get_rid())
            var v:Vector2=post.linear_velocity if post!=null else pick.linear_velocity
            var w:float=post.angular_velocity if post!=null else pick.angular_velocity
            max_resolver_delta=maxf(max_resolver_delta,v.distance_to(direct_v))
            if contact_count==before_n and (v.distance_to(direct_v)>.05 or absf(w-direct_w)>.05):off_contact_changes+=1
            if pick.position.distance_to(before_pos)>.01:teleports+=1
            if partial_rebounds>before_rebounds:
                var delta:=v-direct_v
                max_partial_delta=maxf(max_partial_delta,delta.length())
                var cap:=maxf(193.0,absf(direct_v.x))
                if last_snapshot.is_empty() or delta.length()>145.5 or absf(v.x)>cap+.5 or delta.dot(last_snapshot.normal)<-.5:bound_violations+=1
            elif destroyed_count>before_destroy and not _energy_warped:
                if edge_next_tick!=before_edge:
                    if last_snapshot.is_empty() or last_snapshot.normal.y>=-.70 or tiles.has(last_hit_cell) or absf(v.x)>235.5:bound_violations+=1
                elif absf(v.x)>193.5:bound_violations+=1
        if contact_count>before_n:
            observed_contacts+=1
            if normals.has(last_hit_cell):
                valid_normals+=1
                var n:Vector2=normals[last_hit_cell][0]
                var r:Vector2=normals[last_hit_cell][1]-before_pos
                if absf(n.y)>.9:vertical_normals+=1
                if absf(r.dot(Vector2(-n.y,n.x)))<2.0:near_center+=1

func _initialize()->void:run.call_deferred()
func entropy(hist:Array[int])->float:
    var total:int=0
    for n in hist:total+=n
    var value:=0.0
    for n in hist:
        if n>0:
            var p:=float(n)/maxi(1,total)
            value-=p*log(p)
    return value/log(8.0)
func quantile(values:Array[float],p:float)->float:
    return values[clampi(roundi(p*float(values.size()-1)),0,values.size()-1)]
func run()->void:
    var args:=OS.get_cmdline_user_args()
    var seed:=args[0] if not args.is_empty() else "rebound-audit-A"
    var fps:=args[1] if args.size()>1 else "60"
    var limit:=int(args[2]) if args.size()>2 else 36000
    var g:=SeededGame.new();g.pair_seed=seed;g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    # Pure key-order tie test: equivalent incoming impacts at opposite lever
    # points select the same physical candidate in either enumeration order.
    var key_a:Array[float]=g._rebound_contact_key(Vector2(0,100),Vector2.UP,Vector2(-20,25))
    var key_b:Array[float]=g._rebound_contact_key(Vector2(0,100),Vector2.UP,Vector2(20,25))
    var best_forward:Array[float]=[];var best_reverse:Array[float]=[]
    for key in [key_a,key_b]:
        if g._prefer_rebound_key(key,best_forward):best_forward=key
    for key in [key_b,key_a]:
        if g._prefer_rebound_key(key,best_reverse):best_reverse=key
    if best_forward!=best_reverse or best_forward.is_empty():printerr("FAIL: key tie depends on native enumeration order");quit(2);return
    g.drop()
    if g.mode!=g.FALLING:printerr("failed to start natural run");quit(2);return
    var fingerprint:String=g.layout.fingerprint()
    var hist:Array[int]=[0,0,0,0,0,0,0,0]
    var first_hist:Array[int]=[0,0,0,0,0,0,0,0]
    var xs:Array[float]=[];var first_x:Array[float]=[];var frames:Array=[];var full_trace:Array=[]
    var last_x:float=g.pick.position.x;var last_y:float=g.absolute_pick_y()
    var path_x:=0.0;var path_15:=0.0;var max_step:=0.0;var max_vx:=0.0;var max_vy:=0.0;var max_spin:=0.0
    var min_x:=1000.0;var max_x:=-1000.0;var reversals:=0;var last_sign:=0;var crossings:=0;var last_lane:=-1
    var since_contact:=0;var max_gap:=0
    var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
    var ticks:=0
    while g.mode==g.FALLING and ticks<limit:
        await physics_frame;ticks+=1
        var x:float=g.pick.position.x;var y:float=g.absolute_pick_y();var vx:float=g.pick.linear_velocity.x;var vy:float=g.pick.linear_velocity.y
        var lane:=clampi(floori(x/60.0),0,7)
        path_x+=absf(x-last_x);max_step=maxf(max_step,Vector2(x-last_x,y-last_y).length())
        max_vx=maxf(max_vx,absf(vx));max_vy=maxf(max_vy,absf(vy));max_spin=maxf(max_spin,absf(g.pick.angular_velocity))
        min_x=minf(min_x,x);max_x=maxf(max_x,x)
        if g.contact_count>0:
            xs.append(x);hist[lane]+=1
            if last_lane>=0 and lane!=last_lane:crossings+=1
            last_lane=lane
            if absf(vx)>20.0:
                var sign_v:=1 if vx>0 else -1
                if last_sign!=0 and sign_v!=last_sign:reversals+=1
                last_sign=sign_v
        if ticks<=900:
            path_15+=absf(x-last_x);first_x.append(x);first_hist[lane]+=1
            if ticks%3==0:frames.append([ticks,x,y,g.pick.rotation,g.depth_m(),g.durability,g.contact_count,g.destroyed_count])
        var state:Array=[ticks,g.mining_tick,x,y,g.pick.rotation,vx,vy,g.pick.angular_velocity,g.durability,g.wear_remainder,g.contact_count,g.destroyed_count,str(g.rng.state),g.row_offset,g.last_hit_cell.x,g.last_hit_cell.y,g.last_hit_tick]
        full_trace.append(state)
        digest.update(var_to_bytes(state))
        if g.last_hit_tick==g.mining_tick:since_contact=0
        else:since_contact+=1;max_gap=maxi(max_gap,since_contact)
        last_x=x;last_y=y
    if xs.is_empty():xs.append(g.pick.position.x)
    if first_x.is_empty():first_x.append(g.pick.position.x)
    xs.sort();first_x.sort()
    var summary:Dictionary=g.result_summary();var earned:Dictionary=summary.get("earned",{})
    var loot:int=0
    for v in earned.values():loot+=int(v)
    var metrics:Dictionary={"seed":seed,"fps":fps,"fingerprint":fingerprint,"natural":g.mode==g.ENDED,"saved":summary.get("saved",false),"ticks":ticks,"depth":g.depth_m(),"loot":loot,"loot_types":earned.size(),"contacts":g.contact_count,"destroyed":g.destroyed_count,"anvil":g.anvil_count,"bench":g.bench_count,"tnt":g.tnt_count,"range_px":snappedf(max_x-min_x,.01),"p90_width_px":snappedf(quantile(xs,.95)-quantile(xs,.05),.01),"early_range_px":snappedf(first_x.back()-first_x.front(),.01),"horizontal_path_px":snappedf(path_x,.01),"early_path_px":snappedf(path_15,.01),"lane_entropy":snappedf(entropy(hist),.001),"early_entropy":snappedf(entropy(first_hist),.001),"lane_counts":hist,"reversals":reversals,"crossings":crossings,"max_vx":snappedf(max_vx,.01),"max_vy":snappedf(max_vy,.01),"max_step":snappedf(max_step,.01),"max_spin":snappedf(max_spin,.01),"min_x":snappedf(min_x,.01),"max_x":snappedf(max_x,.01),"max_contact_gap_ticks":max_gap,"normal_valid":g.valid_normals,"normal_vertical":g.vertical_normals,"normal_centered":g.near_center,"missing_partial_normals":g.partial_missing_normals,"free_air_impulses":g.off_contact_changes,"teleports":g.teleports,"max_resolver_delta":g.max_resolver_delta,"ccd":g.pick.continuous_cd,"snapshot_calls":g.snapshot_calls,"snapshot_violations":g.snapshot_violations,"bound_violations":g.bound_violations,"max_partial_delta":g.max_partial_delta,"trace_digest":digest.finish().hex_encode()}
    print("PHYSICS_RESULT ",JSON.stringify(metrics))
    var f:=FileAccess.open("user://rebound-"+seed+"-"+fps+".json",FileAccess.WRITE)
    if f!=null:f.store_string(JSON.stringify({"metrics":metrics,"frames":frames,"full_trace":full_trace,"contacts":g.selected_snapshots}));f.close()
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame;OS.delay_msec(100)
    if metrics.snapshot_violations:printerr("FAIL: physical contact must be captured exactly once per accepted strike; observed ",metrics.snapshot_violations," duplicate/non-contact captures")
    quit(0 if (metrics.natural and metrics.saved or limit<36000 and ticks==limit) and metrics.snapshot_violations==0 and metrics.bound_violations==0 and metrics.ccd==2 and metrics.free_air_impulses==0 and metrics.teleports==0 and max_step<60.0 else 1)
