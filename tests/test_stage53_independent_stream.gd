extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Independent integration harness. Natural run fixtures and explicitly
# controlled stress chambers are separate; controlled reposition never counts
# as a natural run. The generator itself is tested by a separate suite.
const Observed=preload("res://tests/stage53_independent_observe_contacts.gd")
const Layout=preload("res://scripts/run_layout.gd")
const SALT="0123456789abcdef0123456789abcdef"
var checks:int=0
var failures:Array[String]=[]
var g:Node
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:failures.append(what);print("FAIL ",what)
func _initialize()->void:run.call_deferred()
func fixture(tool:String,world:String,serial:int)->void:
    var p=g.progression;p._state=Fixtures.historical_all(p)
    p._state.seed_salt=SALT;p._state.attempt_serial=serial
    p._state.selected_tool=tool;p._state.selected_world=world;p._state.resources.tnt=37
    g.reset_run();g.reset_observer()
func signature()->String:
    var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
    for k in range(-1,4):h.update(g.layout.chunk(k).to_byte_array())
    return h.finish().hex_encode()
func exact_scene()->bool:
    if g.tiles.size()!=g.colliders.size() or g.colliders.size()>g.loaded_chunks.size()*128 or g.collider_root.get_child_count()!=g.colliders.size()+2:return false
    for c:Vector2i in g.tiles:
        if not g.colliders.has(c) or not g.loaded_chunks.has(Layout.chunk_index(c.y)) or g.journal.destroyed(c):return false
        var b:StaticBody2D=g.colliders[c]
        if not is_instance_valid(b) or b.get_meta(&"cell")!=c or b.position.distance_to(g.cell_to_local(c)+Vector2(30,30))>.01:return false
        var saved:Dictionary=g.journal.damage(c)
        if saved!=g.block_damage.damaged.get(c,{}):return false
    for index in g.journal.chunks:
        var arr=g.journal.chunks[index]
        if not arr is PackedInt32Array or arr.size()!=128:return false
    return true
func shifted_query_proof(old_offset:int)->bool:
    var inspected:int=0;var queries_ok:bool=true
    for c:Vector2i in g.tiles:
        if g.tiles[c]==g.ANVIL:continue
        var body:StaticBody2D=g.colliders[c]
        var query:=PhysicsPointQueryParameters2D.new();query.position=body.position;query.collision_mask=1
        var at_new:bool=false
        for hit in g.get_world_2d().direct_space_state.intersect_point(query):
            if hit.collider==body:at_new=true
        query.position=body.position+Vector2(0,(g.row_offset-old_offset)*g.CELL)
        var at_old:bool=false
        for hit in g.get_world_2d().direct_space_state.intersect_point(query):
            if hit.collider==body:at_old=true
        inspected+=1;queries_ok=queries_ok and at_new and not at_old
        if inspected>=12:break
    return inspected>=12 and queries_ok
func natural_run(tool:String,world:String,serial:int)->Dictionary:
    fixture(tool,world,serial)
    await physics_frame
    var tag:="%s/%s/%d"%[tool,world,serial]
    var before_seed:String=g.layout_seed
    var before_sig:String=signature()
    var before_body:int=g.pick.get_instance_id()
    check(g.mode==g.READY and g.depth_m()==0 and g.absolute_pick_y()==80.0 and Layout.SURFACE_ROW==5,"READY above surface, depth0 "+tag)
    g.reset_run();await physics_frame
    check(g.layout_seed==before_seed and signature()==before_sig and g.depth_m()==0,"READY reset stable reserved next layout "+tag)
    before_body=g.pick.get_instance_id()
    g.reset_observer();g.drop()
    check(g.mode==g.FALLING and g.layout_seed==before_seed and g.pick.get_instance_id()==before_body,"actual drop uses same preview/body "+tag)
    var ticks:int=0;var start_chunk:int=Layout.chunk_index(floori(g.absolute_pick_y()/g.CELL))
    var farthest_chunk:int=start_chunk;var evicted:int=0;var max_loaded:int=0;var max_tiles:int=0;var max_depth:int=0
    var before_loaded:Dictionary=g.loaded_chunks.duplicate()
    var entered_chunks:Dictionary={}
    var exact:bool=true;var bounded:bool=true;var monotonic:bool=true;var pause_once:bool=false;var continued:bool=false;var pause_at:int=-1
    var speed_low:int=0;var stuck:int=0;var max_stuck:int=0;var max_up:float=0;var max_down:float=0;var max_excursion:float=0
    var last_depth:int=0
    for i in range(24000):
        if g.mode==g.ENDED:break
        await physics_frame;ticks=i+1
        var abs_y:float=g.absolute_pick_y()
        farthest_chunk=maxi(farthest_chunk,Layout.chunk_index(floori(abs_y/g.CELL)))
        max_depth=maxi(max_depth,g.depth_m());max_loaded=maxi(max_loaded,g.loaded_chunks.size());max_tiles=maxi(max_tiles,g.tiles.size())
        var expected_depth:int=maxi(0,floori((g.deepest_y-Layout.SURFACE_ROW*g.CELL)/g.CELL))
        monotonic=monotonic and g.depth_m()==expected_depth and g.depth_m()>=last_depth and g.depth_m()>=maxi(0,floori((abs_y-Layout.SURFACE_ROW*g.CELL)/g.CELL)-1)
        last_depth=g.depth_m()
        if g.loaded_chunks!=before_loaded:
            for n in before_loaded:
                if not g.loaded_chunks.has(n):evicted+=1
            before_loaded=g.loaded_chunks.duplicate()
            exact=exact and exact_scene()
        if ticks%60==0:exact=exact and exact_scene()
        for index in g.loaded_chunks:entered_chunks[index]=true
        # Core normal keep bound 8 + separately protected pending/current
        # contact rings. Validate active body count and no accumulating node
        # leak, not an arbitrary depth cap.
        var protected_chunks:Dictionary={}
        for c:Vector2i in g.pending:
            for row in [c.y-1,c.y,c.y+1]:protected_chunks[Layout.chunk_index(row)]=true
        for b in g.pick.get_colliding_bodies():
            if is_instance_valid(b) and b.has_meta(&"cell"):
                var c:Vector2i=b.get_meta(&"cell")
                if g.colliders.get(c)==b:
                    for row in [c.y-1,c.y,c.y+1]:protected_chunks[Layout.chunk_index(row)]=true
        bounded=bounded and g.loaded_chunks.size()<=8+protected_chunks.size() and g.colliders.size()<=128*g.loaded_chunks.size()
        if g.mode!=g.FALLING:break
        var v:Vector2=g.pick.linear_velocity
        var spin:float=absf(g.pick.angular_velocity)
        if v.length()<25:speed_low+=1
        if v.length()<20 and spin<.5:stuck+=1;max_stuck=maxi(max_stuck,stuck)
        else:stuck=0
        max_up=maxf(max_up,-v.y);max_down=maxf(max_down,v.y);max_excursion=maxf(max_excursion,g.deepest_y-abs_y)
        if not pause_once and g.partial>=3 and not g.block_damage.damaged.is_empty():
            var saved:Dictionary={"seed":g.layout_seed,"offset":g.row_offset,"abs":abs_y,"camera":g.absolute_camera_y(),"depth":g.depth_m(),"chunks":g.loaded_chunks.duplicate(),"journal":g.journal.chunks.duplicate(true),"hp":g.durability,"wear":g.wear_remainder,"ticks":g.mining_tick,"hits":g.contact_count,"rebounds":g.partial_rebounds,"tool":g.effective_tool}
            check(g.pause_run(),"real pause after partial strike "+tag)
            for j in range(12):await process_frame
            check(g.layout_seed==saved.seed and g.row_offset==saved.offset and g.absolute_pick_y()==saved.abs and g.absolute_camera_y()==saved.camera and g.depth_m()==saved.depth and g.loaded_chunks==saved.chunks and g.journal.chunks==saved.journal and g.durability==saved.hp and g.wear_remainder==saved.wear and g.mining_tick==saved.ticks and g.contact_count==saved.hits and g.partial_rebounds==saved.rebounds and g.effective_tool==saved.tool,"pause freezes stream/camera/body/damage/rebound "+tag)
            pause_at=g.contact_count
            check(g.resume_run(),"real Continue "+tag);pause_once=true
        elif pause_once and g.contact_count>pause_at:continued=true
    var loot:Dictionary=g.progression.latest_loot if g.mode==g.ENDED else g.progression.get_run_loot()
    var total:int=loot.values().reduce(func(a,b):return a+b,0)
    check(g.mode==g.ENDED and not g.ended_at_floor and g.durability==0 and not g.progression.pending_save(),"natural run ends on HP not arbitrary bottom "+tag)
    check(total+g.special_removed==g.destroyed_count and not loot.has("tnt") and not loot.has("anvil") and not loot.has("workbench"),"natural ledger exact "+tag)
    check(g.bench_count<=3 and g.anvil_count<=3 and g.special_removed==g.bench_count+g.anvil_count+g.tnt_count and g.progression.snapshot().resources.tnt==37,"finite buffs/legacy TNT "+tag)
    check(exact and bounded and exact_scene(),"actual loaded/collider/packed journal bounded and aligned "+tag)
    check(monotonic,"absolute depth true ground datum monotonic "+tag)
    check(g.wrong_contacts.is_empty() and g.wrong_moves.is_empty() and g.wrong_rebounds.is_empty() and g.observations>0 and g.partial>0 and g.observed_impulses>0 and g.open_air_checks>0,"actual B only real accepted partial contacts, no fake motion "+tag+" "+str(g.wrong_rebounds.slice(0,3)))
    check(g.observed_impulses==g.partial_rebounds and g.max_delta_v<=125.5,"actual measured B impulse exact count/bound "+tag)
    check(pause_once and continued,"natural contacts after Continue "+tag)
    check(g.progression.snapshot().last_run_id==13,"natural run committed once "+tag)
    var result:Dictionary={"tag":tag,"ticks":ticks,"seconds":ticks/60.0,"depth":max_depth,"chunks_crossed":farthest_chunk-start_chunk,"max_loaded":max_loaded,"unique_loaded":entered_chunks.size(),"evicted_chunks":evicted,"max_tiles":max_tiles,"rebases":g.rebases,"normal_loot":total,"special":g.special_removed,"hits":g.observations,"partial":g.partial,"actual_rebounds":g.observed_impulses,"missing_normals":g.missing_normals,"max_impulse":g.max_delta_v,"slow25_percent":100.0*speed_low/maxi(1,ticks),"max_stuck_s":max_stuck/60.0,"max_up":max_up,"max_down":max_down,"max_excursion":max_excursion}
    print("NATURAL_STRESS ",JSON.stringify(result))
    g.reset_run();await physics_frame
    check(g.mode==g.READY and g.depth_m()==0 and g.layout_seed!=before_seed and signature()!=before_sig and g.journal.chunks.is_empty() and g.row_offset==0 and g.bench_count==0 and g.anvil_count==0 and g.tnt_count==0 and g.pick.get_instance_id()!=before_body,"next actual committed attempt fresh mine and clear per-run state "+tag)
    return result
func remove_cell(c:Vector2i)->void:
    g._remove_tile_body(c);g.tiles.erase(c);g.block_damage.erase(c)
func clear_rows(first:int,last:int)->void:
    for y in range(first,last+1):
        for x in g.COLS:remove_cell(Vector2i(x,y))
func place(c:Vector2i,k:int)->void:
    remove_cell(c);g.tiles[c]=k
    var b:StaticBody2D=g._make_tile_body(c,k)
    b.set_meta(&"cell",c);g.colliders[c]=b
func wait_physics(n:int)->void:
    for i in range(n):await physics_frame
func journal_rehydrate_and_rebase()->void:
    # Generate journal via real natural digging. Only then enter controlled
    # streaming stress (manual fixture movement, not a counted real run).
    fixture("wood","ordinary",20)
    # Exercise the new odd efficiency rank through a real purchase, then
    # create a packed half-unit wear entry only via actual collisions.
    var price:Dictionary=g.progression.get_upgrade_cost("wood","efficiency")
    for mat in price:g.progression._state.resources[mat]=price[mat]
    check(g.progression.upgrade("wood","efficiency"),"buy one actual 0.5 efficiency rank for controlled rebase")
    g.reset_run();g.reset_observer();await physics_frame;g.drop()
    var destroyed_cell:=Vector2i(-1,-1);var partial_cell:=Vector2i(-1,-1)
    for i in range(3000):
        await physics_frame
        for c in g.accepted_cells:
            if g.journal.destroyed(c):destroyed_cell=c;break
        for c in g.block_damage.damaged:
            var entry:Dictionary=g.journal.damage(c)
            if not entry.is_empty() and fposmod(float(entry.budget),1.0)==0.0:partial_cell=c;break
        if destroyed_cell.x>=0 and partial_cell.x>=0:break
        if g.mode!=g.FALLING:break
    check(destroyed_cell.x>=0 and partial_cell.x>=0,"controlled stress sourced destroyed and partial from actual contacts")
    if destroyed_cell.x<0 or partial_cell.x<0:return
    var old_kind:int=g.tiles[partial_cell]
    var old_damage:Dictionary=g.journal.damage(partial_cell)
    check(fposmod(float(old_damage.budget),1.0)==0.0 and g.run_resistance>0 and old_damage==g.block_damage.damaged[partial_cell],"percentage savings leave raw block journal intact before unload")
    var old_entry:int=g.journal.value(partial_cell)
    var old_chunk:int=Layout.chunk_index(partial_cell.y)
    var dead_chunk:int=Layout.chunk_index(destroyed_cell.y)
    var old_body:StaticBody2D=g.colliders[partial_cell]
    var old_body_id:int=old_body.get_instance_id()
    g.set_physics_process(false);g.pick.freeze=true
    var old_position:Vector2=g.pick.position;var old_camera:float=g.camera_y
    # Explicitly controlled pending-contact guard stress; no resolver ever
    # consumes this synthetic pending entry. A real accepted old cell is
    # referenced only to verify culling/rebase guards.
    g.pending.clear();g.pending.append(partial_cell)
    var high_row:int=g.REBASE_ROWS+20
    g.pick.position=Vector2(240,high_row*g.CELL+5);g.camera_y=g.pick.position.y-568
    g._sync_window()
    check(g.loaded_chunks.has(old_chunk) and g.colliders.get(partial_cell)==old_body and not g._maybe_rebase(),"pending old valid identity protected across controlled window jump and rebase")
    g.pending.clear();await wait_physics(3);g._sync_window()
    check(not g.loaded_chunks.has(old_chunk) and not g.tiles.has(partial_cell) and not g.colliders.has(partial_cell) and not g.block_damage.damaged.has(partial_cell) and g.journal.value(partial_cell)==old_entry,"old partial physical chunk culled; packed wear/crack survives")
    check(g.journal.destroyed(destroyed_cell),"old destroyed entry survives cull")
    # Real contact at high local coordinates, no automatic rebase yet.
    var contact_cell:=Vector2i(3,high_row)
    clear_rows(high_row-4,high_row+3);place(contact_cell,g.STONE)
    g.pick.position=g.cell_to_local(contact_cell)+Vector2(30,-100);g.pick.rotation=0
    await wait_physics(3);g.pending.clear()
    g.pick.freeze=false;g.pick.sleeping=false;g.pick.linear_velocity=Vector2(0,180);g.pick.angular_velocity=0
    # Controlled chamber placement only. Set authoritative physics state,
    # because manually moving a frozen body then unfreezing it can restore
    # its old cached rigid-body state on the next step.
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,Transform2D(0,g.cell_to_local(contact_cell)+Vector2(30,-100)))
    var touched:=false
    for i in range(120):
        await physics_frame
        if g.pick.get_colliding_bodies().has(g.colliders[contact_cell]):
            touched=true;break
    check(touched,"controlled high-row actual PhysicsServer collision")
    if touched:
        check(not g._maybe_rebase(),"actual high-row pending/touch blocks origin change")
        g.pending.clear()
        check(not g._maybe_rebase(),"actual body touch alone blocks origin change")
    # Safe contact-free rebase: this synthetic chamber empties only local
    # diagnostic cells, no damage/loot claimed for fixture edits.
    g.pick.freeze=true;clear_rows(high_row-4,high_row+3);g.pick.position=Vector2(240,high_row*g.CELL+5)
    await wait_physics(3);g.pending.clear()
    check(g.pick.get_colliding_bodies().is_empty(),"controlled rebase contact-free")
    g.pick.freeze=false;g.pick.linear_velocity=Vector2(23,300);g.pick.angular_velocity=-1.7
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,Transform2D(g.pick.rotation,g.pick.position))
    var before_abs:float=g.absolute_pick_y();var before_cam:float=g.absolute_camera_y()
    var before_v:Vector2=g.pick.linear_velocity;var before_w:float=g.pick.angular_velocity
    var before_row:int=g.row_offset;var before_id:int=g.pick.get_instance_id();var before_journal:Dictionary=g.journal.chunks.duplicate(true)
    check(g._maybe_rebase(),"contact-free aligned origin rebase executes")
    check(g.row_offset!=before_row and g.row_offset%Layout.CHUNK_ROWS==0 and absf(g.absolute_pick_y()-before_abs)<.01 and absf(g.absolute_camera_y()-before_cam)<.01 and g.pick.linear_velocity.distance_to(before_v)<.01 and absf(g.pick.angular_velocity-before_w)<.01 and g.pick.get_instance_id()==before_id and g.journal.chunks==before_journal,"rebase absolute body/camera/velocity/ID/journal invariant")
    check(exact_scene(),"every active actual collider remains at absolute-coordinate local position after rebase")
    # Critical regression: do not just test immediate scene-node properties.
    # Actual physics server state on the next step must preserve the offset.
    var rebase_local:Vector2=g.pick.position;var rebase_abs:float=g.absolute_pick_y()
    await physics_frame
    print("REBASE_NEXT before ",rebase_local," after ",g.pick.position," abs ",rebase_abs," -> ",g.absolute_pick_y()," velocity ",g.pick.linear_velocity)
    check(absf(g.absolute_pick_y()-rebase_abs)<30 and g.pick.position.distance_to(rebase_local)<30,"production rebase survives next actual PhysicsServer tick")
    check(shifted_query_proof(before_row),"actual next-tick static collider queries at shifted coordinates, no stale old colliders")
    # Repeat in both directions. Controlled positions represent stress
    # only, not actual earned depth. Preserve the authoritative state across
    # at least two subsequent real PhysicsServer steps after each shift.
    for target_row in [10000,1]:
        g.pick.freeze=true
        g.pick.position=Vector2(240,(target_row-g.row_offset)*g.CELL+5)
        g.camera_y=maxf(0,target_row*g.CELL-568)-g.row_offset*g.CELL
        g.pending.clear();g._sync_window()
        if target_row>5:clear_rows(target_row-4,target_row+3)
        await wait_physics(3);g.pending.clear();g.pick.freeze=false
        PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,Transform2D(g.pick.rotation,g.pick.position))
        g.pick.linear_velocity=Vector2(-12,140);g.pick.angular_velocity=.9
        var prev_abs:float=g.absolute_pick_y();var prev_cam:float=g.absolute_camera_y()
        var prev_offset:int=g.row_offset;var prev_journal:Dictionary=g.journal.chunks.duplicate(true)
        var v_before:Vector2=g.pick.linear_velocity;var w_before:float=g.pick.angular_velocity
        check(g._maybe_rebase(),"repeated contact-free forward/backward origin shift "+str(target_row))
        var local_before_step:Vector2=g.pick.position;var abs_before_step:float=g.absolute_pick_y()
        check(g.row_offset!=prev_offset and g.row_offset%Layout.CHUNK_ROWS==0 and absf(abs_before_step-prev_abs)<.01 and absf(g.absolute_camera_y()-prev_cam)<.01 and g.pick.linear_velocity.distance_to(v_before)<.01 and absf(g.pick.angular_velocity-w_before)<.01 and g.journal.chunks==prev_journal,"repeat immediate origin invariant "+str(target_row))
        await wait_physics(2)
        print("REBASE_REPEAT row ",target_row," offset ",prev_offset," -> ",g.row_offset," local ",local_before_step," -> ",g.pick.position," absolute ",abs_before_step," -> ",g.absolute_pick_y())
        check(absf(g.absolute_pick_y()-abs_before_step)<30 and g.pick.position.distance_to(local_before_step)<30 and exact_scene(),"repeat actual physics two ticks bounded and static identities aligned "+str(target_row))
        check(g.loaded_chunks.size()<=8 and g.colliders.size()<=128*g.loaded_chunks.size() and shifted_query_proof(prev_offset),"repeat actual static queries and bounded active scene at absolute row "+str(target_row))
    check(g.rebases>=3,"three independent successful real-server origin shifts")
    # Restore original region via absolute coordinates after rebase.
    g.pick.freeze=true;g.pick.position=old_position-Vector2(0,g.row_offset*g.CELL);g.camera_y=old_camera-g.row_offset*g.CELL
    await wait_physics(3);g.pending.clear();g._sync_window()
    check(g.loaded_chunks.has(old_chunk) and g.loaded_chunks.has(dead_chunk),"return actual previous chunks after rebase")
    check(g.tiles.get(partial_cell)==old_kind and g.block_damage.damaged.get(partial_cell,{})==old_damage and g.journal.damage(partial_cell)==old_damage and g.journal.value(partial_cell)==old_entry and g.colliders.has(partial_cell) and g.colliders[partial_cell].get_instance_id()!=old_body_id,"rehydrated actual partial HP/budget/milliwear same; only fresh collider")
    check(not g.tiles.has(destroyed_cell) and not g.colliders.has(destroyed_cell) and g.journal.destroyed(destroyed_cell),"destroyed cell never resurrected through cull and rebase")
    g.set_physics_process(true);g.reset_run();await physics_frame
func tnt_boundary_chamber()->void:
    # Explicit diagnostic chamber, real collision at a chunk boundary. This
    # is not a claim that the generator authored this exact arrangement.
    fixture("wood","ordinary",21);await physics_frame;g.drop();g.set_physics_process(false);g.pick.freeze=true
    var row:int=Layout.chunk_start(1)-1
    var tnt_cell:=Vector2i(3,row);var stone_cell:=Vector2i(3,row+1);var anvil_cell:=Vector2i(2,row+1);var bench_cell:=Vector2i(4,row+1)
    g.pick.position=g.cell_to_local(tnt_cell)+Vector2(30,-100);g.camera_y=g.pick.position.y-568;g._sync_window()
    check(Layout.chunk_index(tnt_cell.y)!=Layout.chunk_index(stone_cell.y) and g.loaded_chunks.has(Layout.chunk_index(tnt_cell.y)) and g.loaded_chunks.has(Layout.chunk_index(stone_cell.y)),"both actual neighboring chunks loaded")
    clear_rows(row-4,row+4)
    place(tnt_cell,g.TNT);place(stone_cell,g.STONE);place(anvil_cell,g.ANVIL);place(bench_cell,g.WORKBENCH)
    g.pick.rotation=0;g.pending.clear();g.pick.freeze=false;g.pick.linear_velocity=Vector2(0,180);g.pick.angular_velocity=0;g.set_physics_process(true)
    for i in range(120):
        await physics_frame
        if g.tnt_count>0 or g.mode!=g.FALLING:break
    var loot:Dictionary=g.progression.get_run_loot()
    check(g.tnt_count==1 and g.last_hit_cell==tnt_cell and g.special_removed==1 and g.destroyed_count==2 and loot=={"stone":1} and g.journal.destroyed(tnt_cell) and g.journal.destroyed(stone_cell),"actual cross-chunk TNT primary collision credits adjacent normal stone only")
    check(g.tiles.get(anvil_cell)==g.ANVIL and g.tiles.get(bench_cell)==g.WORKBENCH and g.anvil_count==0 and g.bench_count==0 and g.progression.snapshot().resources.tnt==37,"actual TNT leaves adjacent two buffs and legacy TNT intact")
    check(g.wrong_contacts.is_empty() and g.observations>0,"TNT triggered by actual contact not fake damage")
    g.reset_run();await physics_frame
func run()->void:
    g=Observed.new();g.start_in_menu=false;g.name="Mine";g.progress_path="";g.feedback_path="";g.check_b=true
    root.add_child(g);await physics_frame
    var rows:Array=[]
    rows.append(await natural_run("wood","ordinary",12))
    rows.append(await natural_run("fire","fire",13))
    rows.append(await natural_run("void","void",14))
    check(rows.any(func(r):return r.chunks_crossed>=2),"at least one unassisted real natural run crosses >=2 chunk boundaries")
    await journal_rehydrate_and_rebase()
    await tnt_boundary_chamber()
    print("STREAM_PROOF ",checks-failures.size(),"/",checks," failures=",failures)
    g.sfx.stop_all();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit(0 if failures.is_empty() else 1)
