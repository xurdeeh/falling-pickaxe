extends "res://tests/test_edge_ricochet_natural.gd"
# A controlled approach, not a forged collision or direct Warp invocation.
# Clear only ordinary precursor cells through the real ledger, then let the
# native body fall onto a certified generated Void portal. No game code is
# replaced except read-only instrumentation of its native contact snapshot.
class WarpAudit extends Audit:
    var live_portal:Dictionary={}
    func _live_rebound_contact(c:Vector2i)->Dictionary:
        var proof:Dictionary=super._live_rebound_contact(c)
        if int(tiles.get(c,-1))==EnergyBuffs.WARP and not proof.is_empty():
            live_portal={"cell":[c.x,c.y],"tick":mining_tick,"normal":str(proof.normal),"origin":str(proof.origin),"contact":proof.contact}
        return proof
var events:Array=[]
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    var seed:=args[0] if not args.is_empty() else "settled-edge-late2"
    var grown:=args.has("growth")
    var g:=WarpAudit.new();g.pair=seed;g.enabled_edge=true;g.observe_commit=true;g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    if not setup("void","void",seed,g):printerr("fixture ownership failed");quit(2);return
    g.drop();g.pick.freeze=true;g.set_physics_process(false)
    if grown:
        var growth_cell:=Vector2i(-1,-1)
        for pair in 100:
            var ov:Dictionary=g.layout.energy_overlay(pair)
            for c:Vector2i in ov:
                if int(ov[c])==g.EnergyBuffs.GROWTH:growth_cell=c;break
            if growth_cell.x>=0:break
        if growth_cell.x<0:printerr("no generated Growth");quit(2);return
        g._load_chunk(g.RunLayout.chunk_index(growth_cell.y))
        if not g._apply_block_strike(growth_cell,g._strike_power(false),5) or g._energy_size<=1.0:
            printerr("real Growth fixture did not enlarge capsules");quit(2);return
    var portal:=Vector2i(-1,-1)
    var entry:=Vector2.ZERO
    var prep_cells:Array[Vector2i]=[]
    for pair in 12:
        for c:Vector2i in g.layout.energy_overlay(pair):
            if int(g.layout.energy_overlay(pair)[c])!=g.EnergyBuffs.WARP or c.x<1 or c.x>6 or c.y<8:continue
            for y in range(c.y-3,c.y+2):g._load_chunk(g.RunLayout.chunk_index(y))
            var clear:Array[Vector2i]=[]
            var valid:=true
            for y in range(c.y-2,c.y):
                for x in range(c.x-1,c.x+2):
                    var q:=Vector2i(x,y)
                    if g.tiles.has(q):
                        if int(g.tiles[q])==g.TNT or g.is_run_buff(int(g.tiles[q])) or int(g.tiles[q])==g.RunLayout.RUNE:valid=false
                        else:clear.append(q)
            if not valid:continue
            var pos:=Vector2((c.x+.25)*g.CELL,c.y*g.CELL-45.0)
            g.pick.rotation=0;g.pick.angular_velocity=0
            g._commit_energy_pose(pos,Vector2.ZERO)
            if g._prepare_energy_warp(c)==Vector2.INF:continue
            portal=c;entry=pos;prep_cells=clear;break
        if portal.x>=0:break
    if portal.x<0:printerr("no generated certified approach");quit(2);return
    for c in prep_cells:
        if g.break_cluster(c,false,false,false)!=1:printerr("preparation not ordinary");quit(2);return
    await physics_frame;await physics_frame
    if not g._energy_pose_clear(entry,g._energy_size):printerr("fixture start not clear");quit(2);return
    g.warp_landed.connect(func(from:Vector2,to:Vector2,hosts:Array[Vector2i],credit:int):
        events.append({"from":from,"to":to,"hosts":hosts.duplicate(),"credit":credit,"tick":g.mining_tick,"pose":g.observe_pose(),"ccd":g.pick.continuous_cd,"grown":g._energy_size>1.0,"mask":g.pick.collision_mask}))
    g.pick.freeze=false
    g._commit_energy_pose(entry,Vector2(0,120))
    g.speed_limit=2;g.speed_index=2;g.sync_run_speed()
    g.set_physics_process(true)
    var before_physical:=g.destroyed_count
    var before_special:=g.special_removed
    var before_charge:=g.ability.charge
    var before_contacts:=g.contact_count
    var normal_after:=-1
    var max_step:=0.0
    var last_post:=Vector2.INF
    var outside:=0;var state_drift:=0.0;var last_warp_tick:=-1
    var frames:=0;var range_x:=Vector2(INF,-INF);var range_y:=Vector2(INF,-INF)
    while g.mode==g.FALLING and frames<900:
        await physics_frame;frames+=1
        var scene:=g.pick.position
        var ds=PhysicsServer2D.body_get_direct_state(g.pick.get_rid())
        var server:Vector2=ds.transform.origin if ds!=null else Vector2.INF
        var absolute:=scene.y+g.row_offset*g.CELL
        var server_y:=server.y+g.row_offset*g.CELL
        if not scene.is_finite() or not server.is_finite() or scene.x<0.0 or scene.x>480.0 or server.x<0.0 or server.x>480.0 or absolute<0.0 or server_y<0.0:outside+=1
        state_drift=maxf(state_drift,scene.distance_to(server))
        range_x.x=minf(range_x.x,scene.x);range_x.y=maxf(range_x.y,scene.x)
        range_y.x=minf(range_y.x,absolute);range_y.y=maxf(range_y.y,absolute)
        if last_warp_tick<0 and not events.is_empty():
            last_warp_tick=frames
            var ev:Dictionary=events.front()
            var delta:Vector2=ev.to-ev.from
            last_post=ev.to
            if ev.ccd!=RigidBody2D.CCD_MODE_CAST_RAY or ev.grown!=grown or ev.mask!=1:
                printerr("wrong real landing CCD/Growth/mask");g.failures+=1
            if (g.live_portal.is_empty() or g.live_portal.cell!=[portal.x,portal.y] or g.live_portal.tick!=ev.tick or
                ev.credit<=ev.hosts.size() or absf(delta.x)>120.01 or delta.y<119.99 or delta.y>240.01 or
                g.destroyed_count!=before_physical+1 or g.special_removed!=before_special+1 or g.ability.charge!=before_charge):
                printerr("invalid actual Warp contact/receipt");g.failures+=1
            for host:Vector2i in ev.hosts:
                if g.journal.value(host)!=-2 or g.tiles.has(host):g.failures+=1
        if last_warp_tick>=0:
            var current:=Vector2(scene.x,absolute)
            if frames-last_warp_tick<=3:max_step=maxf(max_step,current.distance_to(last_post))
            last_post=current
            if normal_after<0 and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE:normal_after=frames-last_warp_tick
            if frames-last_warp_tick>=240:break
    if g.mode==g.FALLING:g._finish(false,"manual")
    var led:=g.ledger_ok()
    var ok:=normal_after>=0 and normal_after<=3 and max_step<60.0 and g.contact_count>before_contacts+1 and events.size()==1 and last_warp_tick>=0 and frames-last_warp_tick>=240 and outside==0 and state_drift<1.0 and g.failures==0 and g.off_contact==0 and led
    print("VOID WARP FIXTURE ",JSON.stringify({"ok":ok,"seed":seed,"portal":[portal.x,portal.y],"actual_manifold":g.live_portal,"events":events,"grown":grown,"shape_restored_after":normal_after,"max_first_solver_step":max_step,"post_contacts":g.contact_count-before_contacts-1,"physical_precursors":prep_cells.size(),"frames":frames,"outside":outside,"scene_server_drift":state_drift,"range_x":str(range_x),"range_y":str(range_y),"failures":g.failures,"off_contact":g.off_contact,"ledger":led,"pose_commits":g.pose_commits,"saved":g.result_summary().get("saved",false)}))
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame
    quit(0 if ok else 1)
