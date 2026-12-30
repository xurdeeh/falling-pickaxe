extends SceneTree
# Headless render callbacks are not presented frames. Run normally at 60 and
# again with --fixed-fps N -- --pose-rate=N, N=90,120,144 to measure substeps.
var failed:Array[String]=[]
var checks:=0
var rate:=60
class EndOfRender extends Node:
    signal sampled
    func _process(_delta:float)->void:sampled.emit()
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed.append(label);print("FAIL ",label)
func hud(g)->Vector2:
    if g.front.has_method("presented_pick_screen_position"):return g.front.presented_pick_screen_position()
    return g.pick.position-Vector2(0,g.visual_camera_y())
func run()->void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--pose-rate="):rate=int(arg.get_slice("=",1))
    var old_cap:=Engine.max_fps
    Engine.max_fps=rate
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    g.progression._state.seed_salt="0123456789abcdef0123456789abcdef"
    g.reset_run();await physics_frame
    var probe:=EndOfRender.new();probe.process_priority=10000;root.add_child(probe)
    check(g.pick_face.transform==Transform2D.IDENTITY,"READY face has exact approved physical pose")
    check(Engine.physics_ticks_per_second==60 and not ProjectSettings.get_setting("physics/common/physics_interpolation"),"global simulation/interpolation policy unchanged")
    g.drop()
    var raw_prev:Transform2D=g.pick.global_transform
    var shown_prev:Transform2D=g.pick_face.global_transform
    var max_gap:=0.0;var max_pose_step:=0.0;var repeats:=0;var raw_repeats:=0;var mismatched_hud:=0;var raw_matches:=0
    var hasher:=HashingContext.new();hasher.start(HashingContext.HASH_SHA256)
    var common:=HashingContext.new();common.start(HashingContext.HASH_SHA256)
    var last_tick:=-1
    for i in 720:
        await probe.sampled
        var raw:Transform2D=g.pick.global_transform
        var shown:Transform2D=g.pick_face.global_transform
        if g.mining_tick!=last_tick:
            var state:=var_to_bytes([g.mining_tick,raw,g.pick.linear_velocity,g.pick.angular_velocity,g.durability,g.wear_remainder,g.depth_m(),g.contact_count,g.destroyed_count,g.row_offset,JSON.stringify(g.progression.get_run_loot())])
            hasher.update(state)
            if g.mining_tick>=1 and g.mining_tick<=256:common.update(state)
            last_tick=g.mining_tick
        if i>=6:
            if shown.is_equal_approx(shown_prev):repeats+=1
            if raw.is_equal_approx(raw_prev):raw_repeats+=1
            if raw==shown:raw_matches+=1
            if not hud(g).is_equal_approx(g.to_local(shown.origin)-Vector2(0,g.visual_camera_y())):mismatched_hud+=1
            max_gap=maxf(max_gap,shown.origin.distance_to(raw.origin))
            max_pose_step=maxf(max_pose_step,shown.origin.distance_to(shown_prev.origin))
        raw_prev=raw;shown_prev=shown
    var physical_digest:=hasher.finish().hex_encode()
    var common_digest:=common.finish().hex_encode()
    check(g.mode==g.FALLING and g.contact_count>0 and g.mining_tick>250,"genuine contacts in active seeded run")
    check(mismatched_hud==0,"HUD tracks rendered pick each sample")
    if rate>60:
        check(raw_repeats>150,"actual raw physical pose repeats on high render cadence")
        check(repeats<3,"steady motion has an intermediate sprite pose on high-rate render callbacks")
        check(max_gap>0.01 and max_gap<32.0,"visual never leads/extrapolates: bounded one physical step")
    else:
        check(raw_matches==714 and max_gap==0.0,"60 Hz visual transform byte-exact with raw pose on every sample")
    print("S6_POSE_METRICS ",JSON.stringify({"render_callbacks":714,"scheduled_rate":rate,"physical_steps":g.mining_tick,"raw_repeats":raw_repeats,"visual_repeats":repeats,"raw_matches":raw_matches,"max_visual_gap_px":max_gap,"max_screenworld_step_px":max_pose_step,"hud_mismatch":mismatched_hud,"physical_trace_sha256":physical_digest,"first_256_physics_and_loot_sha256":common_digest,"contacts":g.contact_count,"depth":g.depth_m()}))
    check(g.pause_run(),"manual pause enters")
    var held:Transform2D=g.pick_face.global_transform;var phys:Transform2D=g.pick.global_transform
    var held_hud:=hud(g);var held_tick:int=g.mining_tick
    for i in 12:await process_frame
    check(g.pick_face.global_transform==held and g.pick.global_transform==phys and hud(g)==held_hud and g.mining_tick==held_tick,"pause holds last drawn sprite, HUD and physics exactly")
    check(g.open_settings(),"pause settings opens")
    for i in 4:await process_frame
    check(g.pick_face.global_transform==held and hud(g)==held_hud and g.mining_tick==held_tick,"settings never advances frozen visual")
    g.close_settings()
    check(g.request_end_run() and g.cancel_end_run() and hud(g)==held_hud and g.pick_face.global_transform==held,"cancel keeps exact last presented pose")
    check(g.resume_run(),"manual resume works")
    for i in 8:await probe.sampled
    check(g.mining_tick>held_tick and g.pick_face.global_position.distance_to(g.pick.global_position)<32,"resume never blends stale samples")
    g.mobile._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    var lost_pose:Transform2D=g.pick_face.global_transform;var lost_tick:int=g.mining_tick
    for i in 5:await process_frame
    g.mobile._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(g.manual_paused and not g.mobile.resume_required and paused and g.mining_tick==lost_tick and g.pick_face.global_transform==lost_pose,"focus interruption holds both visual and physics pending tap")
    # Use the actual lifecycle resume handler's valid tap. No direct physics restart.
    var press:=InputEventScreenTouch.new();press.index=0;press.position=g.front.pause_action_rect("continue",g.mobile.safe_area).get_center();press.pressed=true
    var release:=InputEventScreenTouch.new();release.index=0;release.position=press.position;release.pressed=false
    g.mobile.handle_event(press,1000);g.mobile.handle_event(release,1100)
    check(not g.manual_paused and not g.mobile.resume_required and not paused,"real Continue resumes after background")
    for i in 8:await probe.sampled
    check(g.mining_tick>lost_tick and g.pick_face.global_position.distance_to(g.pick.global_position)<32,"foreground recovery discards stale interpolation history")
    Engine.max_fps=60
    await probe.sampled
    check(g.pick_face.transform==Transform2D.IDENTITY,"runtime drop to 60 restores identity child transform")
    Engine.max_fps=rate
    for i in 8:await probe.sampled
    check(g.pause_run() and g.request_end_run() and g.confirm_end_run(),"manual end commits actual run")
    await probe.sampled
    check(g.mode==g.ENDED and g.pick.freeze and g.pick_face.transform==Transform2D.IDENTITY,"results no longer retain a stale sprite offset")
    var confirmed:int=g.progression.snapshot().completed_runs.ordinary
    g.reset_run();await probe.sampled
    check(g.mode==g.READY and g.pick_face.transform==Transform2D.IDENTITY and g.depth_m()==0 and g.progression.snapshot().completed_runs.ordinary==confirmed,"reset has no cross-attempt history or extra settlement")
    var has_pose_method:bool=g.pick_face.has_method("present_pose")
    check(has_pose_method and g.front.has_method("presented_pick_screen_position"),"pure presentation entry point and real HUD anchor exist")
    if has_pose_method:
        var a:=Transform2D(deg_to_rad(179),Vector2(12,390))
        var b:=Transform2D(deg_to_rad(-179),Vector2(18,402))
        g.pick_face.present_pose(a,0,10,0.0)
        g.pick_face.present_pose(b,0,11,.5)
        var mid:Transform2D=b*g.pick_face.transform
        var auth:Transform2D=g.pick.transform
        var server_pose:Transform2D=PhysicsServer2D.body_get_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM)
        var shape_xfs:Array=[]
        for id in g.pick.get_shape_owners():shape_xfs.append(g.pick.shape_owner_get_transform(id))
        check(mid.origin.distance_to(Vector2(15,396))<.001 and absf(absf(mid.get_rotation())-PI)<.001,"interpolation is midpoint and shortest arc across +/-pi")
        g.pick_face.present_pose(b,0,11,1.0)
        check((b*g.pick_face.transform).is_equal_approx(b),"no extrapolation past newest confirmed state")
        g.pick_face.present_pose(Transform2D(0.0,Vector2(16,12)),256,12,.1)
        check(g.pick_face.transform==Transform2D.IDENTITY,"no cross-origin interpolation on rebased sample")
        g.pick_face.present_pose(Transform2D(0.0,Vector2(22,18)),256,17,.15)
        check(g.pick_face.transform==Transform2D.IDENTITY,"do not blend across missing ticks after a stall")
        var after_shapes:Array=[]
        for id in g.pick.get_shape_owners():after_shapes.append(g.pick.shape_owner_get_transform(id))
        check(g.pick.transform==auth and PhysicsServer2D.body_get_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM)==server_pose and after_shapes==shape_xfs,"render offsets never write to authoritative body or any collision shape owner")
    # Real Game rebase in a controlled, empty chamber. No synthetic earned loot.
    g.reset_run();await physics_frame;g.drop()
    var target_y:float=(g.REBASE_ROWS+20)*g.CELL+5.0
    g.pick.position=Vector2(240,target_y);g.pick.force_update_transform()
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,g.pick.global_transform)
    g.camera_y=target_y-568.0;g.render_camera_abs=target_y-500.0;g.render_camera_v=0;g.render_camera_a=0
    g.camera.position.y=g.visual_camera_y();g.camera.force_update_scroll()
    g._sync_window();g.pending.clear();g._process(0.0)
    var before_y:float=g.absolute_pick_y();var before_hud:=hud(g);var old_row:int=g.row_offset
    check(g._maybe_rebase(),"actual rebase runs in contact-free controlled chamber")
    g._process(0.0)
    check(g.row_offset!=old_row and g.absolute_pick_y()==before_y and (g.pick_face.global_position-g.pick.global_position).length()<32 and hud(g).distance_to(before_hud)<1.0,"actual rebase retains absolute geometry and visual/HUD continuity")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();probe.queue_free();Engine.max_fps=old_cap
    # Fixed-FPS frames may finish before the audio thread releases stopped voices.
    await process_frame
    OS.delay_msec(150)
    await process_frame
    print("Stage6 render pose: ",checks-failed.size(),"/",checks," failures=",failed)
    quit(0 if failed.is_empty() else 1)
