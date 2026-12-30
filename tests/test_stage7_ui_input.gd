extends SceneTree
## Stage 7: shipping scenes/controls, synthetic pointers and an isolated memory profile.
## Drive a real first attempt and explicit manual finish, not a forged returning profile.
## Geometry results are logical/Godot event assertions, not a claimed device/GPU capture.
const Layout=preload("res://scripts/mobile_layout.gd")
const Face=preload("res://assets/DejaVuSans-Bold.ttf")
var checks:=0
var failures:Array[String]=[]
func ok(value:bool,label:String)->void:
    checks+=1
    if not value:
        failures.append(label);print("FAIL: ",label)
func touch(p:Vector2,pressed:bool,id:int=0,cancelled:bool=false)->void:
    var e:=InputEventScreenTouch.new();e.position=p;e.index=id;e.pressed=pressed;e.canceled=cancelled;root.push_input(e,true)
func tap(p:Vector2,id:int=0)->void:
    touch(p,true,id);touch(p,false,id)
func mouse(p:Vector2,pressed:bool,cancelled:bool=false)->void:
    var e:=InputEventMouseButton.new();e.position=p;e.global_position=p;e.button_index=MOUSE_BUTTON_LEFT;e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0;e.pressed=pressed;e.canceled=cancelled;root.push_input(e,true)
func click(p:Vector2,cancelled:bool=false)->void:
    mouse(p,true);mouse(p,false,cancelled)
func _initialize()->void:_main.call_deferred()
func finish_run(g)->void:
    if g.mode!=g.FALLING:return
    if not g.manual_paused:g.pause_run()
    if not g.end_confirm_open:g.request_end_run()
    g.confirm_end_run()
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=Vector2i(480,1040);await process_frame;await process_frame
    var g:Node=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    var f=g.front;var safe:Rect2=Layout.LOGICAL
    var pristine:Dictionary=g.progression.snapshot();var menu_play:Vector2=f.menu_action_rect("play",safe).get_center()
    # Canceled physical mouse and touchscreen events are not clicks, including
    # a native main-menu click, preference toggle and a terminal confirmation.
    touch(menu_play,true);touch(menu_play,false,0,true);ok(g.menu_open,"canceled touchscreen menu release is inert")
    click(menu_play,true);ok(g.menu_open and pristine==g.progression.snapshot(),"canceled hardware mouse menu release is inert")
    if not g.menu_open:g.open_main_menu()
    var setting:Vector2=f.menu_action_rect("settings",safe).get_center();tap(setting);await process_frame
    ok(g.settings_open(),"menu opens settings on deliberate tap")
    var sound:Vector2=g.settings.get_control("sound").get_global_rect().get_center();var old:Dictionary=g.feedback_preferences.snapshot()
    click(sound,true);ok(g.feedback_preferences.snapshot()==old,"canceled physical mouse never toggles a preference")
    var before_fresh:Dictionary=g.feedback_preferences.snapshot();click(sound);ok(g.feedback_preferences.snapshot().sound!=before_fresh.sound,"first fresh click after cancellation toggles exactly one preference")
    g.mobile.handle_back_request(false);await process_frame
    # Real window resize may leave a 480x1040 logical safe area unchanged. An
    # interrupted touch must not fire once a new Android surface transform is active.
    touch(menu_play,true);root.size=Vector2i(420,910);await process_frame;await process_frame
    ok(g.mobile.safe_area==safe,"same-aspect physical resize keeps logical safe area")
    touch(menu_play,false);ok(g.menu_open,"held menu action across physical resize must not start play")
    if not g.menu_open:g.open_main_menu()
    tap(setting);await process_frame;old=g.feedback_preferences.snapshot();sound=g.settings.get_control("sound").get_global_rect().get_center()
    touch(sound,true);root.size=Vector2i(480,1040);await process_frame;await process_frame;touch(sound,false)
    ok(g.feedback_preferences.snapshot()==old,"held settings toggle across physical resize must be discarded")
    var old2:Dictionary=g.feedback_preferences.snapshot();tap(sound);ok(g.feedback_preferences.snapshot().sound!=old2.sound,"fresh settings tap after resize works")
    g.mobile.handle_back_request(false);await process_frame
    tap(menu_play);ok(g.mode==g.READY and g.tutorial_visible,"new player sees tutorial before an actual attempt")
    tap(f.tutorial_action_rect("ack",safe).get_center());ok(g.mode==g.FALLING and g.progression.active(),"tutorial tap starts actual first run")
    await physics_frame;g.pause_run();g.request_end_run()
    var finish:Vector2=f.confirm_action_rect("finish",safe).get_center();var token:int=g.run_token
    click(finish,true);ok(g.mode==g.FALLING and g.manual_paused and g.end_confirm_open and g.progression.active_token()==token,"canceled mouse Finish must not settle or end a live run")
    if g.mode==g.FALLING:
        click(finish)
    ok(g.mode==g.ENDED and g.result_summary().saved,"fresh Finish settles exactly once")
    tap(f.result_action_rect("restart",safe).get_center());ok(g.mode==g.READY and not g.tutorial_visible and not g.menu_open,"returning player READY has the regular tap hint and workshop")
    # The hint is painted at the exact font/rectangle used by _ready_hint.
    # Its physical center and conservative ink must not be a different action.
    # Include the 5.5 supported short safe rectangle and small Android 3-button nav.
    var cases:Array[Rect2]=[safe,Rect2(18,65,444,915),Rect2(5,130,470,800),Layout.safe_logical(Rect2(0,0,320,480),Rect2(0,20,320,412)),Layout.safe_logical(Rect2(0,0,360,600),Rect2(0,24,360,528)),Rect2(20,88,436,788)]
    for i in cases.size():
        var a:Rect2=cases[i];g.mobile.safe_area=a
        var region:Rect2=Layout.fit_panel(Rect2(87,915,306,57),a)
        var fit:=minf(region.size.x/306.0,region.size.y/57.0)
        var point:=region.get_center()+Vector2(0,-3.5)*fit
        var font_size:=maxi(1,floori(20*fit));var ink:=Face.get_string_size(f.ready_hint_caption(),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)+Vector2(4,4)
        var ink_bounds:=Rect2(point-ink*.5,ink)
        var visual:Rect2=f.workshop_visual_rect(a);var hit:Rect2=f.workshop_rect(a)
        var action:String=g.tap_target(point)
        print("READY case=",i," safe=",a," workshop=",hit," hint=",point," target=",action)
        ok(a.encloses(visual) and a.encloses(hit) and a.encloses(region),"safe READY control and prompt fully enclosed: "+str(i))
        ok(hit.size==Vector2(188,72),"READY workshop retains approved full-size hit: "+str(i))
        ok(hit.has_point(visual.get_center()) and g.tap_target(visual.get_center())=="workshop","visible workshop tap still routes to workshop: "+str(i))
        ok(not visual.intersects(ink_bounds),"READY workshop visual separate from actual hint text: "+str(i))
        ok(action=="play","READY central tap on visible hint routes to drop, not workshop: "+str(i))
        if i==0:ok(hit==Rect2(146,830,188,72) and visual==Rect2(150,843,180,53),"default approved READY exact frame and hit are unchanged")
        if i==2:
            var before:Dictionary=g.progression.snapshot();tap(point);await process_frame
            ok(g.mode==g.FALLING and not g.workshop_open() and g.progression.snapshot().attempt_serial==before.attempt_serial+1,"actual native viewport short-inset hint starts run instead of opening a modal")
            if g.workshop_open():g.close_workshop()
            if g.mode==g.FALLING:
                finish_run(g);g.press_action()
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(70);await process_frame
    print("Stage7 UI/input: %d/%d"%[checks-failures.size(),checks]);quit(0 if failures.is_empty() else 1)
