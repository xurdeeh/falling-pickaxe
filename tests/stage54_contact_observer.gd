extends "res://scripts/game.gd"
var prev_motion:=Vector2.ZERO
var captured:Dictionary={}
var last_candidate:=-10000
var expected:Array[Dictionary]=[]
var actual:Array[Dictionary]=[]
var violations:Array[String]=[]
var frames:Array=[]
var accepted:Array=[]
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
    var broke:bool=super._apply_block_strike(cell,power,budget,strength)
    if broke or block_hp_remaining(cell)<old:
        accepted.append([mining_tick,cell.x,cell.y,k,old,block_hp_remaining(cell),broke,sfx.play_count-plays,sfx.last_kind,sfx.last_phase,sfx.voices[sfx.last_slot].stream.resource_path if sfx.last_slot>=0 else ""])
    return broke
func _resolve_contacts()->void:
    var tick:=mining_tick+1;var remaining:=next_strike_tick-tick
    var before_contact:int=int(sfx.get("contact_play_count")) if sfx.has_method("request_contact") else 0
    var match_cell:=Vector2i(-1,-1);var best_in:float=-INF;var best_dv:float=-INF;var group:=""
    if mode==FALLING and remaining>=3 and sfx.enabled and not get_tree().paused and sfx.last_impact>=0 and sfx.clock-sfx.last_impact>=.066 and tick-last_candidate>=8:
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
        if not group.is_empty():last_candidate=tick
        if group in ["stone","hard"] and sfx.active_voices()<4:expected.append({"tick":tick,"cell":[match_cell.x,match_cell.y],"group":group,"incoming":best_in,"delta":best_dv})
    captured.clear()
    var before:=[durability,wear_remainder,contact_count,destroyed_count,scores,chips.size(),feedback.pending_kind,progression.get_run_loot(),pick.linear_velocity,pick.angular_velocity,rng.state,fx_rng.state,sfx.play_count,sfx.requests.duplicate(true)]
    super._resolve_contacts()
    var after_contact:int=int(sfx.get("contact_play_count")) if sfx.has_method("request_contact") else 0
    if remaining>0:
        var after:=[durability,wear_remainder,contact_count,destroyed_count,scores,chips.size(),feedback.pending_kind,progression.get_run_loot(),pick.linear_velocity,pick.angular_velocity,rng.state,fx_rng.state,sfx.play_count,sfx.requests.duplicate(true)]
        if before!=after:violations.append("cooldown contact changed gameplay at %d"%tick)
    if after_contact>before_contact:
        actual.append({"tick":tick,"group":sfx.get("last_contact_group"),"expected_group":group,"remaining":remaining})
        if after_contact!=before_contact+1 or group not in ["stone","hard"] or remaining<3:violations.append("unexpected contact at %d"%tick)
