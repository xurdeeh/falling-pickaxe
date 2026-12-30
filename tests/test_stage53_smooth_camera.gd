extends SceneTree
const Layout=preload("res://scripts/mobile_layout.gd")
const Face=preload("res://assets/DejaVuSans-Bold.ttf")
var g:Node
var total:int=0
var passed:int=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,msg:String)->void:
    total+=1
    if ok:passed+=1
    else:push_error(msg)
func camera_state()->Array:return [g.render_camera_abs,g.render_camera_v,g.render_camera_a,g.visual_camera_y(),g.camera.position.y,g.absolute_pick_y(),g.pick.transform,g.pick.linear_velocity,g.pick.angular_velocity,g.mining_tick,g.depth_m(),g.durability,g.wear_remainder]
func run()->void:
    var user_dir:String=OS.get_user_data_dir().replace(String.chr(92),"/");var expected:String=OS.get_environment("APPDATA").replace(String.chr(92),"/")
    if not user_dir.to_lower().begins_with((expected+"/").to_lower()):push_error("Not isolated profile");quit(2);return
    g=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
    g.progression._state.seed_salt="0123456789abcdef0123456789abcdef";g.reset_run();await physics_frame
    check(g.mode==g.READY and g.absolute_pick_y()==80.0 and g.depth_m()==0,"READY physical spawn/depth unchanged")
    check(is_equal_approx(g.camera.position.y,-315.0),"READY camera raised without moving rigid body")
    check(is_equal_approx(g.pick.position.y-g.camera.position.y,395.0),"READY pick at approved 38 percent screen")
    check(g.has_method("visual_camera_y"),"separate presentation camera exists")
    if not g.has_method("visual_camera_y"):
        print("STAGE53_SMOOTH_CAMERA ",passed,"/",total);g.sfx.stop_all();g.queue_free();await process_frame;quit(1);return
    check(g.camera_y==0.0 and g.absolute_camera_y()==0.0 and g.visual_camera_y()==-315.0,"stream camera unchanged, visual separate")
    var pos:Vector2=g.pick.position-Vector2(0,g.visual_camera_y());var vb:Rect2=g.pick_face.visible_rect();var sprite:=Rect2(pos+vb.position,vb.size)
    for safe:Rect2 in [Layout.LOGICAL,Layout.safe_logical(Rect2(0,0,1080,2400),Rect2(0,128,1080,2200)),Rect2(32,96,416,864)]:
        for label in ["400/400","1200/1200","2088/2088"]:
            var fs:int=g.front._fitting_size(Face,label,26,maxf(1,safe.size.x-48));var wid:float=Face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
            var at:Vector2=g.front.health_display_origin(pos,wid,fs,safe);var ink:Rect2=g.front._health_ink_bounds(at,wid,fs)
            check(not ink.grow(4).intersects(sprite) and safe.encloses(ink) and not ink.grow(4).intersects(g.front.settings_visual_rect(safe)),"actual READY HP unoccluded with new presentation camera "+str(safe)+" "+label)
    g.drop();for i in range(180):await physics_frame
    check(g.mode==g.FALLING and g.mining_tick>0,"actual natural gameplay")
    check(g.pause_run(),"actual manual pause")
    var saved:=camera_state()
    for i in range(30):await process_frame
    check(saved==camera_state(),"paused render angle, camera transform/velocity and physical state exact")
    check(g.resume_run(),"actual Continue")
    for i in range(30):await physics_frame
    check(g.mining_tick>int(saved[9]),"actual physics resumes")
    print("actual camera/HUD float rounding difference=",absf(g.camera.position.y-g.visual_camera_y()))
    check(absf(g.camera.position.y-g.visual_camera_y())<0.001,"camera and HUD share visual transform within native Vector2 precision")
    # Controlled synthetic distant chamber placement for rebase proof only.
    g.reset_run();await physics_frame;g.pick.freeze=true
    var target_row:int=g.REBASE_ROWS+20
    g.pick.position=Vector2(240,target_row*g.CELL+5);g.pick.force_update_transform()
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,g.pick.global_transform)
    g.camera_y=g.pick.position.y-568.0;g._sync_window()
    for y in range(target_row-4,target_row+4):
        for x in g.COLS:
            var c:=Vector2i(x,y)
            if g.tiles.has(c):g._remove_tile_body(c);g.tiles.erase(c);g.block_damage.erase(c)
    for i in range(4):await physics_frame
    g.pending.clear();check(g.pick.get_colliding_bodies().is_empty(),"controlled rebase contact-free")
    g.render_camera_abs=g.absolute_pick_y()-500.0;g.render_camera_v=160.0;g.render_camera_a=30.0;g.camera.position.y=g.visual_camera_y();g.camera.force_update_scroll()
    var before_abs:float=g.absolute_pick_y();var before_visual:float=g.render_camera_abs;var before_screen:float=g.pick.position.y-g.visual_camera_y();var old_row:int=g.row_offset
    check(g._maybe_rebase(),"controlled actual origin rebase executes")
    check(g.row_offset!=old_row and g.absolute_pick_y()==before_abs and g.render_camera_abs==before_visual and g.render_camera_v==160.0 and g.render_camera_a==30.0 and is_equal_approx(g.pick.position.y-g.visual_camera_y(),before_screen) and is_equal_approx(g.camera.position.y,g.visual_camera_y()),"visual absolute camera, velocity and actual on-screen pick invariant under rebase")
    await physics_frame
    check(absf(g.absolute_pick_y()-before_abs)<1.0 and is_equal_approx(g.pick.position.y-g.visual_camera_y(),before_screen),"next PhysicsServer tick preserves the rebase presentation")
    # Synthetic speed stress: no actual earned depth or collisions are claimed.
    # Run exact real camera integrator synchronously at four render rates.
    g.reset_run();await physics_frame;g.pick.freeze=true;g.mode=g.FALLING
    for fps:int in [30,60,120,144]:
        for kind:String in ["freefall","long_reverse","fast_rebound"]:
            g.render_camera_abs=-315.0;g.render_camera_v=0.0;g.render_camera_a=0.0;g.deepest_y=80.0;g.pick.position=Vector2(240,80)
            var py:float=80.0;var vy:float=15.0;var lo:float=10000.0;var hi:float=-10000.0
            for i in range(fps*12):
                var dt:=1.0/fps;var t:=float(i)/fps
                if kind=="fast_rebound" and t>3 and t<3.6:vy=-650.0
                elif kind=="long_reverse" and t>4 and t<5.7:vy=-500.0
                else:vy=minf(vy+800*dt,1050.0)
                py+=vy*dt;g.pick.position.y=py;g.pick.linear_velocity=Vector2(0,vy);g.deepest_y=maxf(g.deepest_y,py);g._process(dt)
                var screen:float=g.pick.position.y-g.visual_camera_y();lo=minf(lo,screen);hi=maxf(hi,screen)
            print("SYNTHETIC_CAMERA_EDGE fps=",fps," kind=",kind," y=",lo,"..",hi)
            check(lo>=150.0 and hi<=850.0,"synthetic fast descent/rebound keeps actual camera view safe "+str(fps)+" "+kind)
    g.mode=g.READY;g.reset_run();check(g.render_camera_abs==-315.0 and g.render_camera_v==0.0 and g.render_camera_a==0.0 and g.absolute_pick_y()==80.0,"reset clears presentation state")
    print("STAGE53_SMOOTH_CAMERA ",passed,"/",total)
    # Fixed-FPS headless frames outrun the real audio playback worker.
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(150);await process_frame;quit(0 if passed==total else 1)
