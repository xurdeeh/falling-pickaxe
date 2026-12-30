extends SceneTree
# Controlled high-depth chambers. Artificial reposition/cleared launch volume
# are NOT earned depth or loot, and do not contribute to any timing result.
const O=preload("res://tests/stage53_independent_observe_contacts.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const L=preload("res://scripts/run_layout.gd")
var checks:=0
var bad:Array[String]=[]
var results:Array[Dictionary]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad.append(label);print("FAIL ",label)
func _initialize()->void:_run.call_deferred()
func ticks(count:int)->void:
    for i in count:await physics_frame
func native_contains(g,body:StaticBody2D,delta:Vector2=Vector2.ZERO)->bool:
    var q=PhysicsPointQueryParameters2D.new();q.position=body.position+delta;q.collision_mask=1
    for hit in g.get_world_2d().direct_space_state.intersect_point(q,16):
        if hit.collider==body:return true
    return false
func ledger(g)->bool:
    var earned:Dictionary={}
    var specials:=0
    for idx:int in g.journal.chunks:
        var arr:PackedInt32Array=g.layout.chunk(idx)
        var entries:PackedInt32Array=g.journal.chunks[idx]
        for j in entries.size():
            if entries[j]!=-1:continue
            if arr[j] in [L.TNT,L.ANVIL,L.WORKBENCH]:specials+=1
            else:
                var id:String=g.TERRAIN_ART[arr[j]]
                earned[id]=int(earned.get(id,0))+1
    return earned==g.progression.get_run_loot() and specials==g.special_removed
func chamber(offset:int,world:String,tool:String)->void:
    var g=O.new();g.start_in_menu=false;g.progress_path="";g.feedback_path="";g.check_b=true
    root.add_child(g);await physics_frame
    var p=g.progression
    p._state=F.historical_all(p)
    p._state.seed_salt=("deep-stage7/"+world).sha256_text().substr(0,32)
    p._state.selected_tool=tool;p._state.selected_world=world
    g.reset_run();await physics_frame;g.reset_observer();g.drop()
    g.set_physics_process(false);g.set_process(false);g.pick.freeze=true
    var tag:=world+"@"+str(offset)
    for idx in g.loaded_chunks.keys():g._unload_chunk(idx)
    g.row_offset=offset
    var ground:int=offset+277
    var local_start:=Vector2(211.0,269*g.CELL+5.0)
    g.pick.position=local_start;g.pick.rotation=0;g.camera_y=local_start.y-568
    g.deepest_y=g.absolute_pick_y();g.render_camera_abs=g.absolute_pick_y()-568
    g._sync_window()
    # Make a diagnostic launch volume only; nothing is credited or journaled.
    for y in range(ground-12,ground):
        for x in g.COLS:
            var c:=Vector2i(x,y);g._remove_tile_body(c);g.tiles.erase(c)
    await ticks(3);g.pending.clear();g.contact_entry_motion.clear()
    check(g.loaded_chunks.has(L.chunk_index(ground)) and g.loaded_chunks.has(L.chunk_index(ground-1)),"physical seam both sides "+tag)
    var selected:StaticBody2D=g.colliders[Vector2i(3,ground)]
    var fixed_abs:float=g.absolute_pick_y()
    var fixed_camera:float=g.absolute_camera_y()
    var stamp:int=g.pick.get_instance_id()
    g.pick.freeze=false;g.pick.sleeping=false
    g.pick.linear_velocity=Vector2(11,170);g.pick.angular_velocity=0.8
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,Transform2D(0,local_start))
    check(g._maybe_rebase(),"clear handoff at depth "+tag)
    check(g.row_offset==offset+256 and g.rebases==1 and g.pick.get_instance_id()==stamp and absf(g.absolute_pick_y()-fixed_abs)<0.02 and absf(g.absolute_camera_y()-fixed_camera)<0.02 and g.pick.linear_velocity.distance_to(Vector2(11,170))<0.02 and absf(g.pick.angular_velocity-.8)<0.02,"origin transfer keeps scalar depth, camera and both velocities "+tag)
    await ticks(2)
    check(absf(g.absolute_pick_y()-fixed_abs)<30 and native_contains(g,selected) and not native_contains(g,selected,Vector2(0,256*g.CELL)),"two real server steps; same solid at new local position only "+tag)
    g.set_physics_process(true)
    var partial_c:=Vector2i(-1,-1);var erased_c:=Vector2i(-1,-1)
    var max_advance:=0.0;var prior_abs:float=g.absolute_pick_y();var n:=0
    for i in range(6000):
        await physics_frame;n+=1
        var here:float=g.absolute_pick_y();max_advance=maxf(max_advance,absf(here-prior_abs));prior_abs=here
        for c:Vector2i in g.block_damage.damaged:
            if g.journal.value(c)>0 and g.block_crack_stage(c)>=0 and g.block_crack_texture(c)!=null:partial_c=c;break
        for c:Vector2i in g.accepted_cells:
            if g.journal.destroyed(c):erased_c=c;break
        if n>100 and g.observations>=12 and g.destroyed_count>=3 and partial_c.x>=0 and g.tiles.has(partial_c) and erased_c.x>=0:break
        if g.mode!=g.FALLING:break
    check(g.mode==g.FALLING and g.observations>=12 and g.partial>0 and g.observed_impulses>0 and g.open_air_checks>0 and g.wrong_rebounds.is_empty() and g.wrong_moves.is_empty() and g.wrong_contacts.is_empty(),"real impulses thinned by accepted contacts only "+tag)
    check(max_advance<31 and absf(g.absolute_pick_y()-fixed_abs)<3000 and g.depth_m()>ground-16 and g.peak_chunks<=8 and g.ended_at_floor==false,"no deep teleport or false bottom "+tag)
    check(g.progression.get_run_loot().size()>0 and g.destroyed_count>=3 and ledger(g),"natural contact counts match regenerated original materials "+tag)
    var rehydrated:=false
    if partial_c.x>=0 and erased_c.x>=0 and g.tiles.has(partial_c):
        var old_id:int=g.colliders[partial_c].get_instance_id()
        var saved:Dictionary=g.journal.damage(partial_c)
        var old_stage:int=g.block_crack_stage(partial_c)
        var saved_ledger:Dictionary=g.progression.get_run_loot()
        var old_hp:int=g._health_units()
        var old_pos:Vector2=g.pick.position;var old_camera:float=g.camera_y
        g.set_physics_process(false);g.pick.freeze=true
        g.pick.position=old_pos+Vector2(0,64*g.CELL*8);g.camera_y=old_camera+64*g.CELL*8
        await ticks(3);g.pending.clear();g.contact_entry_motion.clear();g._sync_window()
        check(not g.colliders.has(partial_c) and not g.tiles.has(partial_c) and g.journal.damage(partial_c)==saved and g.journal.destroyed(erased_c),"deep cull preserves packed damage/destruction without stale body "+tag)
        g.pick.position=old_pos;g.camera_y=old_camera
        await ticks(3);g.pending.clear();g.contact_entry_motion.clear();g._sync_window();await ticks(2)
        rehydrated=g.tiles.has(partial_c) and g.colliders[partial_c].get_instance_id()!=old_id and native_contains(g,g.colliders[partial_c]) and g.journal.damage(partial_c)==saved and g.block_damage.damaged[partial_c]==saved and g.block_crack_stage(partial_c)==old_stage and not g.colliders.has(erased_c) and not g.tiles.has(erased_c) and g._health_units()==old_hp and g.progression.get_run_loot()==saved_ledger
    check(rehydrated,"deep round trip keeps exact current HP, costs, on-screen crack, destruction and tally "+tag)
    results.append({"world":world,"tool":tool,"base_row":offset,"generated_contact_row":ground,"physics_frames_after_rebase":n+2,"real_contacts":g.observations,"partial_contacts":g.partial,"actual_rebounds":g.observed_impulses,"missing_normals":g.missing_normals,"peak_chunks":g.peak_chunks,"max_displacement_per_frame_px":max_advance,"credit":g.progression.get_run_loot(),"cull_roundtrip":rehydrated,"rebases":g.rebases})
    g.sfx.stop_all();g.feedback.set_active(false);p.abort_run();g.queue_free();await process_frame;await physics_frame
func _run()->void:
    await chamber(4096,"ordinary","wood")
    await chamber(1048576,"fire","gold")
    await chamber(999999424,"void","wood")
    print("DEEP_PHYSICS_CHAMBERS ",JSON.stringify(results))
    print("STAGE7_DEEP_CHAMBERS ",checks-bad.size(),"/",checks," failures=",bad.size())
    OS.delay_msec(160);await process_frame;await physics_frame
    quit(0 if bad.is_empty() else 1)
