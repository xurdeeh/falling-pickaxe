extends "res://tests/test_stage5_workshop_input.gd"
# Separate-process exact parity at game speeds x1/x1.5/x2. Reusing the same
# native physics world after long natural runs changes contact manifold order
# even at the same speed; it is not evidence that the physics step changed.
# All three fresh workers use the same deterministic initial READY geometry,
# actual speed-tap input, 2401 native physics ticks and no user save/preferences.
const N:=2401
const TAG:="SPEED_PARITY_REPORT "
class TestGame extends "res://scripts/game.gd":
    func _create_progression()->RefCounted:
        var p:=Progression.new("")
        p._migration_salt="0123456789abcdef0123456789abcdef"
        p._state=p._defaults()
        return p
func worker(level:int)->void:
    if level<0 or level>2:quit(2);return
    var g:=TestGame.new();g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    Fixtures.through(g.progression,"diamond")
    g.reset_run();g.drop()
    var button:Vector2=g.front.speed_visual_rect(g.mobile.safe_area).get_center()
    for i in level:tap(button)
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    var rate:=roundi(60*g.RUN_SPEEDS[level])
    var expected_scale:float=g.RUN_SPEEDS[level]
    var valid:bool=g.mode==g.FALLING and g.speed_index==level and Engine.physics_ticks_per_second==rate and is_equal_approx(Engine.time_scale,expected_scale)
    var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256)
    var rows:=0
    for t in range(1,N+1):
        await physics_frame
        var ds=PhysicsServer2D.body_get_direct_state(g.pick.get_rid())
        if ds==null or g.mode!=g.FALLING:
            valid=false
            break
        var cc=[]
        for i in ds.get_contact_count():
            var body=ds.get_contact_collider_object(i)
            cc.append([str(body.get_meta(&"cell")) if is_instance_valid(body) and body.has_meta(&"cell") else "wall/dead",ds.get_contact_local_shape(i),ds.get_contact_collider_shape(i),ds.get_contact_local_normal(i),ds.get_contact_local_position(i)])
        var items=[t,g.mining_tick,g.pick.position,g.pick.rotation,g.pick.linear_velocity,g.pick.angular_velocity,g.durability,g.wear_remainder,g.contact_count,g.destroyed_count,g.rng.state,g.row_offset]
        # Same exact physics-state, contact manifold and direct-state columns
        # at every tick; explicitly exclude only the selected wall-clock rate.
        var row=[t,var_to_bytes(items).hex_encode(),str(items),str(cc),str(g.loaded_chunks.keys()),str(g.pending),g.pick.get_physics_process_delta_time(),g.last_hit_tick,str(g.last_hit_cell),str(ds.transform),str(ds.linear_velocity),ds.angular_velocity,ds.step,g.layout_seed,g.previous_speed,g.progression.get_run_loot()]
        hash.update(var_to_bytes(row))
        rows+=1
        valid=valid and Engine.physics_ticks_per_second==rate and is_equal_approx(Engine.time_scale,expected_scale) and absf(ds.step-1.0/60.0)<0.000001
    var expected_wall:float=float(N-1)/60.0/expected_scale
    valid=valid and rows==N and g.destroyed_count>0 and absf(g.active_run_seconds-expected_wall)<0.03
    print(TAG,JSON.stringify({"level":level,"rows":rows,"digest":hash.finish().hex_encode(),"ticks":g.mining_tick,"contacts":g.contact_count,"depth":g.depth_m(),"blocks":g.destroyed_count,"wall":g.active_run_seconds,"time_scale":Engine.time_scale,"rate":Engine.physics_ticks_per_second,"valid":valid}))
    g.sfx.stop_all();g.feedback.set_active(false);g.free();await process_frame
    quit(0 if valid else 1)
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()==2 and args[0]=="worker":
        await worker(int(args[1]));return
    # The parent remains a test, not a game. No shared physics-world warmup;
    # each worker is a fresh Godot process. --fixed-fps accelerates the test
    # without changing the engine-verified 1/60 simulated physics step.
    var reports:Array[Dictionary]=[]
    for level in 3:
        var output:Array=[]
        var command:=PackedStringArray(["--headless","--path",ProjectSettings.globalize_path("res://"),"--fixed-fps","60","--script","res://tests/test_run_speed_parity.gd","--","worker",str(level)])
        var code:=OS.execute(OS.get_executable_path(),command,output,true)
        var report:Dictionary={}
        var raw:="\n".join(PackedStringArray(output))
        for line in raw.split("\n"):
            if line.begins_with(TAG):
                var parsed=JSON.parse_string(line.substr(TAG.length()))
                if parsed is Dictionary:report=parsed
        if code!=0 or report.is_empty():printerr(raw)
        check(code==0 and not report.is_empty() and report.get("valid",false),"fresh worker "+str(level)+" completed")
        check(report.get("rows",0)==N and report.get("level",-1)==level,"all 2401 physical rows at speed "+str(level))
        check(report.get("rate",0)==[60,90,120][level] and is_equal_approx(float(report.get("time_scale",0)),[1.0,1.5,2.0][level]),"verified speed/rate "+str(level))
        reports.append(report)
        print(TAG,JSON.stringify(report))
    for level in [1,2]:
        check(not reports[0].is_empty() and reports[0].get("digest","")!="" and reports[0].get("digest") == reports[level].get("digest",""),"exact full 2401-row physics/contact/direct-state digest x"+str(level))
    print("Fresh speed parity ",tests-failures,"/",tests)
    quit(0 if failures==0 else 1)