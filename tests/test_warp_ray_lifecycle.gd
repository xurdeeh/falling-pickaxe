extends "res://tests/test_warp_native_ccd_regression.gd"
# True native control with a real persisted checkpoint exactly at a valid
# portal arrival, then immediate warm pause and process-cold recovery.
var checks:=0
var bad:=0
var event:Dictionary={}
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:bad+=1;printerr("FAIL: ",label)
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    var phase:=args[0] if not args.is_empty() else "write"
    var id:=args[1] if args.size()>1 else "1"
    var file:="user://warp-ray-life-"+id+".json"
    var seed:="settled-edge-late2"
    if phase=="write":
        if FileAccess.file_exists(file):quit(2);return
        var p=P.new(file);var d:Dictionary=p.snapshot()
        d.seed_salt=seed.sha256_text().substr(0,32)
        ck(p._commit(d),"isolated seeded profile")
    var g:=Audit.new();g.pair=seed;g.enabled_edge=false;g.start_in_menu=false
    g.progress_path=file;g.feedback_path="";root.add_child(g);await physics_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    if phase=="write":
        ck(setup("void","void",seed,g),"real fixture setup")
        g.drop()
        g.warp_landed.connect(func(entry:Vector2,exit:Vector2,hosts:Array[Vector2i],credit:int):
            if not event.is_empty():return
            event={"entry":entry,"exit":exit,"credit":credit,"hosts":hosts.size(),"tick":g.mining_tick,"mode":g.pick.continuous_cd}
            g.save_checkpoint()
            g.pause_run())
        for i in 20000:
            if not event.is_empty() or g.mode!=g.FALLING:break
            await physics_frame
            if g.ability_status().usable:g.activate_ability()
        ck(not event.is_empty() and g.manual_paused,"actual portal interrupted immediately")
        if event.is_empty():g.queue_free();await process_frame;quit(1);return
        ck(event.mode==RigidBody2D.CCD_MODE_CAST_RAY and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_RAY,"first solver guard remains armed when paused before step")
        var cp:=P.Checkpoint.read(P.new(file))
        ck(not cp.is_empty() and cp.receipt.version==4 and not cp.has("_warp_ray_frame") and not cp.has("ccd"),"existing durable receipt unchanged, no ephemeral CCD field")
        if cp.is_empty():g.queue_free();await process_frame;quit(1);return
        ck(Vector2(cp.pose[0],cp.pose[1]).is_equal_approx(g.pick.position),"genuine sidecar captured exact exit")
        var saved_hash:=FileAccess.get_sha256(file+".checkpoint")
        var pos:=g.pick.position
        for i in 15:await process_frame
        ck(g.pick.position==pos and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_RAY,"no physics or restoration through paused wall time")
        ck(g.resume_run(),"manual resume pending first physical step")
        var shape_after:=-1
        var invalid:=0
        for i in 240:
            await physics_frame
            if shape_after<0 and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE:shape_after=i
            if not g.pick.position.is_finite() or g.pick.position.x<0 or g.pick.position.x>480 or g.absolute_pick_y()<0:invalid+=1
        ck(shape_after>=0 and shape_after<=3 and g._warp_ray_frame<0,"normal shape CCD restored after active solver step")
        ck(invalid==0 and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE,"warm resumed body stays inside and returns normal contact mode")
        ck(FileAccess.get_sha256(file+".checkpoint")==saved_hash,"exact arrival sidecar retained for separate cold open")
        print("WARP LIFECYCLE warm ",event," shape after ",shape_after," invalid ",invalid)
    else:
        ck(g.mode==g.FALLING and g.manual_paused and g.layout_version==3,"cold real active reservation paused")
        var cp:=P.Checkpoint.read(P.new(file))
        # The checkpoint source is already opened by Game. Read the actual
        # on-disk pose independently for exact comparison.
        var raw:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
        ck(Vector2(raw.pose[0],raw.pose[1]).is_equal_approx(g.pick.position) and not g.warp_vfx.active(),"cold exit pose exact, old visuals never replay")
        ck(not raw.has("ccd") and not raw.has("_warp_ray_frame"),"no persisted temporary collider mode")
        ck(g.resume_run(),"manual cold resume")
        var outside:=0
        var shape_after:=-1
        var contacts_before:=g.contact_count
        for i in 240:
            await physics_frame
            if shape_after<0 and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE:shape_after=i
            if not g.pick.position.is_finite() or g.pick.position.x<0 or g.pick.position.x>480 or g.absolute_pick_y()<0:outside+=1
        ck(outside==0 and shape_after>=0 and shape_after<=3,"cold body normal mode and valid native trajectory")
        ck(g.contact_count>contacts_before,"real mining contacts continue after first landing step")
        var reward:Dictionary=g.progression.get_run_warp_bonus()
        ck(not reward.is_empty(),"old physical award unchanged")
        g._finish(false,"manual")
        ck(g.result_summary().saved and g._warp_ray_frame<0 and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE,"settle and scene end leave no temporary mode")
        print("WARP LIFECYCLE cold shape after ",shape_after," outside ",outside)
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();paused=false
    await process_frame;await process_frame
    print("WARP RAY LIFECYCLE ",checks-bad,"/",checks)
    quit(1 if bad else 0)
