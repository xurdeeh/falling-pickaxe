extends SceneTree
# Synthetic gestures and OS notifications drive the actual game and real 2D
# physics in Godot headless; no Android-device instrumentation is claimed.
var count := 0
var failures: Array[String] = []

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool,label:String) -> void:
    count += 1
    if not ok:
        failures.append(label)
        push_error(label)

func touch(i:int,down:bool,p:Vector2=Vector2(240,480),cancel:bool=false,emulated:bool=false) -> InputEventScreenTouch:
    var e := InputEventScreenTouch.new()
    e.index=i
    e.pressed=down
    e.position=p
    e.canceled=cancel
    e.device=InputEvent.DEVICE_ID_EMULATION if emulated else 0
    return e

func drag(i:int,p:Vector2) -> InputEventScreenDrag:
    var e := InputEventScreenDrag.new()
    e.index=i
    e.position=p
    return e

func mouse(down:bool,emulated:bool=false,p:Vector2=Vector2(240,480)) -> InputEventMouseButton:
    var e := InputEventMouseButton.new()
    e.button_index=MOUSE_BUTTON_LEFT
    e.pressed=down
    e.position=p
    e.device=InputEvent.DEVICE_ID_EMULATION if emulated else 0
    return e

func send(c:Node,e:InputEvent,t:int)->void:
    c.handle_event(e,t)

func tap(c:Node,t:int,i:int=0,p:Vector2=Vector2(240,480)) -> void:
    send(c,touch(i,true,p),t)
    send(c,touch(i,false,p),t+80)

func snapshot(scene:Node) -> Dictionary:
    return {"mode":scene.mode,"hp":scene.durability,"score":scene.scores,"camera":scene.camera_y,"deep":scene.deepest_y,"pos":scene.pick.position,"angle":scene.pick.rotation,"v":scene.pick.linear_velocity,"w":scene.pick.angular_velocity,"hits":scene.contact_count,"destroyed":scene.destroyed_count,"tiles":scene.tiles.hash(),"chips":scene.chips.duplicate(true),"pending":scene.pending.duplicate(),"end_time":scene.end_time,"demo_delay":scene.demo_delay}

func run() -> void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    var c: Node=scene.get_node_or_null("MobileController")
    if c==null:
        scene._unhandled_input(touch(0,true))
        check(scene.mode==scene.READY,"no drop on press before a valid release")
        check(false,"always-processing mobile controller exists")
        scene.queue_free()
        await process_frame
        quit(1)
        return
    check(c.process_mode==Node.PROCESS_MODE_ALWAYS,"controller receives input while tree is paused")
    check(scene.mode==scene.READY,"starts READY")
    send(c,touch(0,false),10)
    check(scene.mode==scene.READY,"orphan release ignored")
    send(c,touch(0,true),100)
    check(scene.mode==scene.READY,"no drop on press before a valid release")
    send(c,touch(0,false,Vector2(245,485)),180)
    check(scene.mode==scene.FALLING,"short one-finger tap activates on release")
    scene.reset_run()
    # Test the actual viewport-dispatch entry point, not just recognizer methods.
    root.push_input(touch(0,true),true)
    check(scene.mode==scene.READY,"Godot viewport press waits for release")
    root.push_input(touch(0,false),true)
    check(scene.mode==scene.FALLING,"Godot viewport release reaches mobile controller")
    scene.reset_run()

    send(c,touch(0,true),200)
    send(c,drag(0,Vector2(280,480)),215)
    send(c,drag(0,Vector2(240,480)),230)
    send(c,touch(0,false),260)
    check(scene.mode==scene.READY,"drag return to origin still invalid")
    send(c,touch(0,true),300)
    send(c,touch(0,false,Vector2(285,480)),350)
    check(scene.mode==scene.READY,"large release displacement invalid without drag event")
    send(c,touch(0,true),400)
    send(c,touch(0,false,Vector2(240,480),true),440)
    check(scene.mode==scene.READY,"canceled touch ignored")
    send(c,touch(0,true),500)
    send(c,touch(1,true),520)
    send(c,touch(1,false),540)
    send(c,touch(0,false),560)
    check(scene.mode==scene.READY,"multitouch poisons entire contact cohort")
    send(c,touch(0,true),565)
    send(c,touch(1,true),570)
    send(c,touch(0,false),575)
    send(c,touch(1,false),580)
    check(scene.mode==scene.READY,"multitouch no action in reverse release order")
    send(c,touch(0,true),600)
    send(c,touch(0,true),610)
    send(c,touch(0,false),630)
    check(scene.mode==scene.READY,"duplicate down ignored, requires new gesture")
    send(c,touch(0,true),700)
    send(c,touch(0,false),1400)
    check(scene.mode==scene.READY,"long press does not count as tap")
    send(c,touch(0,true,Vector2(-1,500)),1500)
    send(c,touch(0,false,Vector2(5,500)),1560)
    check(scene.mode==scene.READY,"outside logical field rejected")
    c.safe_area=Rect2(15,50,450,920)
    tap(c,1565,0,Vector2(240,15))
    check(scene.mode==scene.READY,"inside field but in simulated cutout rejected")
    send(c,touch(0,true,Vector2(240,52)),1655)
    send(c,touch(0,false,Vector2(240,47)),1695)
    check(scene.mode==scene.READY,"release outside safe region rejects even small movement")
    c.safe_area=Rect2(0,0,480,1040)
    send(c,touch(0,true,Vector2(240,480),false,true),1600)
    send(c,touch(0,false,Vector2(240,480),false,true),1640)
    send(c,mouse(true,true),1700)
    send(c,mouse(false,true),1740)
    check(scene.mode==scene.READY,"emulated touch and mouse ignored")
    # A pointer already held when the falling run ends cannot restart it.
    scene.drop()
    send(c,touch(0,true),1750)
    scene._finish(false)
    send(c,touch(0,false),1790)
    check(scene.mode==scene.ENDED,"falling contact ending after final score cannot restart")
    scene._finish(false)
    var restart_pos:Vector2=scene.front.result_action_rect("restart",c.safe_area).get_center()
    send(c,touch(0,true,restart_pos),1800)
    send(c,mouse(true,true),1810)
    send(c,touch(0,false,restart_pos),1880)
    send(c,mouse(false,true),1890)
    check(scene.mode==scene.READY and scene.durability==400,"touch plus emulated mouse restarts exactly once, no immediate drop")
    tap(c,1900)
    check(scene.mode==scene.FALLING,"next independent tap drops")
    scene.reset_run()
    # Refresh the safe area while finger 0 is physically held. Finger 1
    # cannot pretend to be a new independent single-finger tap.
    c.safe_area=Rect2(15,50,450,920)
    send(c,touch(0,true),1950)
    c.refresh_safe_area()
    send(c,touch(1,true),1960)
    send(c,touch(1,false),1970)
    check(scene.mode==scene.READY,"safe-area refresh quarantines held pointer, second finger cannot drop")
    send(c,touch(0,false),1980)
    check(scene.mode==scene.READY,"quarantined held release ignored")
    tap(c,1990)
    check(scene.mode==scene.FALLING,"first fresh tap after all invalidated contacts release works")
    scene.reset_run()
    send(c,mouse(true),2100)
    check(scene.mode==scene.READY,"physical mouse waits for release")
    send(c,mouse(false),2150)
    check(scene.mode==scene.FALLING,"physical mouse desktop click still works")
    var key:=InputEventKey.new()
    key.pressed=true
    key.keycode=KEY_R
    var active_state:Dictionary=scene.progression.snapshot();var active_token:int=scene.run_token;var active_loot:Dictionary=scene.progression.get_run_loot()
    send(c,key,2200)
    check(scene.mode==scene.FALLING and scene.run_token==active_token and scene.progression.snapshot()==active_state and scene.progression.get_run_loot()==active_loot,"keyboard R cannot silently discard active earned run")
    # The old desktop preview reset still exists outside active runs.
    scene._finish(false);var finished_profile:Dictionary=scene.progression.snapshot();send(c,key,2201)
    check(scene.mode==scene.READY and scene.progression.snapshot()==finished_profile,"keyboard R on settled result resets preview only, no ledger mutation")
    key.echo=true
    scene.drop()
    send(c,key,2210)
    check(scene.mode==scene.FALLING,"keyboard repeat is not reset")
    await ticks(120)
    var before:=snapshot(scene)
    c.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(paused and scene.manual_paused and c.resume_required,"losing focus immediately enters normal pause with OS guard")
    c.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    c.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(paused,"focus restoration alone does not bypass app background")
    tap(c,2400)
    await frames(15)
    check(snapshot(scene)==before,"physics, velocity, camera, contact queue, HP, score and FX frozen during background")
    c.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(paused and scene.manual_paused and not c.resume_required,"falling run remains in ordinary pause on app foreground")
    send(c,touch(0,false),2600)
    check(paused,"stale release cannot resume")
    var green:Vector2=scene.front.pause_action_rect("continue",c.safe_area).get_center()
    send(c,touch(0,true,green),2700)
    send(c,drag(0,green+Vector2(40,0)),2720)
    send(c,touch(0,false,green),2750)
    check(paused,"drag cannot resume")
    tap(c,2800,0,Vector2(240,950))
    check(paused and snapshot(scene)==before,"outside pause controls never resumes")
    root.push_input(touch(0,true,green),true)
    check(paused,"actual viewport resume on press alone stays paused")
    root.push_input(touch(0,false,green),true)
    check(not paused and not scene.manual_paused and not c.resume_required and snapshot(scene)==before,"fresh Continue resumes only, no mutation/reset")
    await ticks(20)
    check(scene.pick.position!=before.pos or scene.destroyed_count>before.destroyed,"actual physics advances after resuming")

    scene.reset_run()
    send(c,touch(0,true),3000)
    c.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    c.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    c.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(paused,"OS foreground does not bypass lost focus")
    c.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(not paused and not c.resume_required and scene.mode==scene.READY,"READY restored but not auto-released")
    send(c,touch(0,false),3100)
    check(scene.mode==scene.READY,"prior READY touch release canceled over pause")
    tap(c,3200)
    check(scene.mode==scene.FALLING,"new READY tap valid after focus recovery")
    scene._finish(false)
    var finished:=snapshot(scene)
    c.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    await frames(15)
    check(snapshot(scene)==finished and paused,"ENDED counters and state frozen in background")
    c.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(not paused and not c.resume_required and scene.mode==scene.ENDED,"ENDED restores without restarting")
    send(c,touch(0,false),3300)
    check(scene.mode==scene.ENDED,"ENDED stale release ignored")
    tap(c,3400,0,scene.front.result_action_rect("restart",c.safe_area).get_center())
    check(scene.mode==scene.READY and scene.durability==400,"explicit result Restart tap after finished app restore resets once")

    var layout=load("res://scripts/mobile_layout.gd")
    for v:Vector2 in [Vector2(320,568),Vector2(360,800),Vector2(720,1560),Vector2(1440,3200)]:
        var w:=Rect2(Vector2.ZERO,v)
        var r:Rect2=layout.content_rect(w)
        check(absf(r.size.x/r.size.y-480.0/1040.0)<0.00001 and w.encloses(r) and r.get_center().distance_to(w.get_center())<0.001,"uniform centered 8-column aspect "+str(v))
        var safe:Rect2=layout.safe_logical(w,w)
        check(safe.position.length()<0.01 and safe.size.distance_to(Vector2(480,1040))<0.02,"full logical viewport without insets "+str(v))
    var notch_window:=Rect2(0,0,720,1560)
    var notch_area:=Rect2(28,96,664,1384)
    var safe:Rect2=layout.safe_logical(notch_window,notch_area)
    check(safe.position.distance_to(Vector2(28,96)/1.5)<0.02 and safe.size.distance_to(Vector2(664,1384)/1.5)<0.02,"notch/navigation area transforms to logical units")
    for preferred:Rect2 in [Rect2(87,915,306,57),Rect2(52,427,376,168)]:
        var card:Rect2=layout.fit_panel(preferred,safe)
        check(safe.encloses(card) and card.size.x<=preferred.size.x and card.size.y<=preferred.size.y,"safe area keeps panel inside without enlarging")
    var health_top:Vector2=layout.health_origin(Vector2(0,0),110,safe)
    var health_bottom:Vector2=layout.health_origin(Vector2(480,1040),110,safe)
    check(safe.has_point(health_top-Vector2(0,23)) and safe.has_point(health_bottom+Vector2(140,0)),"HUD clamped inside cutout and lower safe edges")
    var shifted:=Rect2(0,24,360,780)
    check(layout.safe_logical(shifted,shifted)==Rect2(0,0,480,1040),"window offset avoids double-inset")
    check(layout.safe_logical(Rect2(),Rect2())==Rect2(0,0,480,1040),"unavailable safe-area fallback stable")
    check(ProjectSettings.get_setting("display/window/stretch/aspect")=="keep" and ProjectSettings.get_setting("display/window/size/viewport_width")==480 and ProjectSettings.get_setting("display/window/size/viewport_height")==1040,"exact logical render ratio preserved")
    check(ProjectSettings.get_setting("application/run/max_fps")==60 and ProjectSettings.get_setting("physics/common/physics_ticks_per_second")==60,"60 FPS and physical step remain unchanged")
    var cfg:=ConfigFile.new()
    check(cfg.load("res://export_presets.cfg")==OK and cfg.get_value("preset.0.options","version/code")==45 and cfg.get_value("preset.0.options","version/name")=="0.5.37" and cfg.get_value("preset.0.options","package/unique_name")=="com.hurdeeh.fallingpickaxe.prototype","Android compatible upgrade code 45")
    check(cfg.get_value("preset.0.options","permissions/internet") and not cfg.get_value("preset.0.options","permissions/access_network_state") and cfg.get_value("preset.0.options","permissions/custom_permissions")==PackedStringArray(["android.permission.REQUEST_INSTALL_PACKAGES"]),"network permission confined to release updater, no network state")
    check(not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") and not ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse"),"both engine emulation directions explicitly disabled")
    var samples:Array=[]
    for spec:Array in [
        [320,568,0,0],[360,800,0,0],[720,1560,0,0],[1440,3200,0,0],
        [360,800,40,72],[720,1560,96,144]
    ]:
        var w:=Rect2(0,0,spec[0],spec[1])
        var physical:=Rect2(0,spec[2],spec[0],spec[1]-spec[2]-spec[3])
        var content:Rect2=layout.content_rect(w)
        var allowed:Rect2=layout.safe_logical(w,physical)
        var ready:Rect2=layout.fit_panel(Rect2(87,915,306,57),allowed)
        var end:Rect2=layout.fit_panel(Rect2(52,427,376,168),allowed)
        samples.append({"size":[spec[0],spec[1]],"physical_safe":rect_list(physical),"content":rect_list(content),"logical_safe":rect_list(allowed),"ready":rect_list(ready),"ended":rect_list(end)})
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage3-layout-test.json",samples):check(false,"write layout report")
    paused=false
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100) # headless-only audio thread drain
    await process_frame
    if failures.is_empty():print("PASS ",count," stage 3 checks")
    else:print("FAIL ",failures)
    quit(0 if failures.is_empty() else 1)

func ticks(n:int)->void:
    for _i in range(n):await physics_frame

func frames(n:int)->void:
    for _i in range(n):await process_frame

func rect_list(r:Rect2)->Array:
    return [r.position.x,r.position.y,r.size.x,r.size.y]
