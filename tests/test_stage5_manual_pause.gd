extends SceneTree
class RecordingHaptics extends RefCounted:
    var ui:Array[String]=[]
    var game:Array[String]=[]
    var cancellations:=0
    func play_ui(k:String)->bool:ui.append(k);return true
    func play_game(k:String,_ms:int,_amp:float)->bool:game.append(k);return true
    func cancel()->void:cancellations+=1
var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:failed+=1;push_error(msg)
func _initialize()->void:_main.call_deferred()
func contact(pos:Vector2,index:int,pressed:bool)->void:
    var e:=InputEventScreenTouch.new();e.position=pos;e.index=index;e.pressed=pressed;root.push_input(e,true)
func tap(pos:Vector2,index:int=0)->void:
    contact(pos,index,true);contact(pos,index,false)
func snap(g:Node)->Dictionary:
    return {"position":g.pick.position,"velocity":g.pick.linear_velocity,"rotation":g.pick.rotation,"angular":g.pick.angular_velocity,"hp":g.durability,"deepest":g.deepest_y,"camera":g.camera_y,"destroyed":g.destroyed_count,"contact_count":g.contact_count,"pending":g.pending.duplicate(),"chips":g.chips.duplicate(true),"profile":g.progression.snapshot(),"tally":g.progression.get_run_loot(),"token":g.run_token,"rng":g.rng.state,"fx_rng":g.fx_rng.state,"clock":g.feedback.clock,"duration":g.active_run_seconds,"wear":g.wear_remainder,"damage":g.block_damage.damaged.duplicate(true)}
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(480,1040)
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path="";var h:=RecordingHaptics.new();g.feedback_backend=h;root.add_child(g);await process_frame
    var f=g.front;var safe:=Rect2(0,0,480,1040)
    check(g.has_method("pause_run") and g.has_method("resume_run") and f.has_method("pause_panel"),"approved native manual pause functionality")
    if g.has_method("pause_run"):
        check(g.tap_target(Vector2(432,48))=="settings" and not g.pause_run(),"READY gear unchanged; no pause outside falling")
        g.drop();for i in range(8):await physics_frame
        check(g.mode==g.FALLING and g.tap_target(Vector2(432,48))=="pause","actual live FALLING entry")
        check(f.pause_rect(safe)==Rect2(396,12,72,72) and f.pause_visual_rect(safe)==Rect2(403,20,58,56),"exact A pause entry visual/hit")
        tap(f.pause_rect(safe).get_center());await process_frame
        check(g.manual_paused and paused and g.mode==g.FALLING and g.sfx.active_voices()==0,"true paused physics and stopped gameplay sounds")
        var before:=snap(g)
        var pause_hits:Array=[f.pause_action_rect("continue",safe),f.pause_action_rect("settings",safe),f.pause_action_rect("finish",safe)]
        for i in range(pause_hits.size()):
            var hit:Rect2=pause_hits[i]
            check(f.pause_panel(safe).encloses(hit) and hit.size.x>=72 and hit.size.y>=72,"new approved three-action overlay distinct full hit "+str(i))
            for j in range(i):check(not hit.intersects(pause_hits[j]),"pause hit controls nonoverlapping")
        for i in range(12):await physics_frame
        check(snap(g)==before,"actual physics, timers, camera, RNG, particles, game feedback clock and progression frozen")
        tap(Vector2(240,650));await process_frame
        check(g.manual_paused and paused and snap(g)==before,"scrim taps do not resume, reset or change state")
        g.feedback.advance_paused_ui(.2);tap(f.pause_action_rect("settings",safe).get_center());await process_frame
        check(g.settings_open() and g.manual_paused and paused and snap(g)==before,"actual inherited B settings opened without resume")
        var prefs:Dictionary=g.feedback_preferences.snapshot()
        g.feedback.advance_paused_ui(.2);tap(g.settings.get_control("sound").get_global_rect().get_center());await process_frame
        check(g.feedback_preferences.snapshot().sound!=prefs.sound and g.feedback_preferences.snapshot().vibration==prefs.vibration,"actual independent preference in paused settings")
        g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);await process_frame
        check(not g.settings_open() and g.manual_paused and paused and snap(g)==before,"system Back closes Settings to pause, not game")
        g.feedback.advance_paused_ui(.2);tap(f.pause_action_rect("settings",safe).get_center());await process_frame
        check(g.settings_open() and g.manual_paused and paused,"pause settings reopens")
        g.feedback.advance_paused_ui(.2);tap(g.settings.get_control("close").get_global_rect().get_center());await process_frame
        check(not g.settings_open() and g.manual_paused and paused and snap(g)==before,"Done also returns to same paused run")
        g.feedback.advance_paused_ui(.2);tap(f.pause_action_rect("settings",safe).get_center());await process_frame
        var held_setting:Vector2=g.settings.get_control("sound").get_global_rect().get_center()
        contact(held_setting,0,true);g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
        tap(f.pause_action_rect("continue",safe).get_center(),1);contact(held_setting,0,false);await process_frame
        check(not g.settings_open() and g.manual_paused and paused and snap(g)==before,"Back with a held settings touch quarantines following Continue")
        g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);await process_frame
        g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN);await process_frame
        check(g.manual_paused and paused and not g.mobile.resume_required and snap(g)==before,"background/foreground keeps manual pause frozen")
        var p:Vector2=f.pause_action_rect("continue",safe).get_center();contact(p,0,true);tap(p,1);contact(p,0,false);await process_frame
        check(g.manual_paused and paused and snap(g)==before,"multitouch cannot accidentally resume")
        contact(p,0,true);g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);tap(p,1);contact(p,0,false);await process_frame
        check(g.manual_paused and paused and snap(g)==before,"Back consumes event, keeps pause, held cohort cannot resume")
        g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);await process_frame
        check(g.manual_paused and paused and snap(g)==before,"Back on open pause alone stays paused")
        g.feedback.advance_paused_ui(.2);tap(p);await process_frame
        check(not g.manual_paused and not paused and g.mode==g.FALLING and g.run_token==before.token and g.progression.snapshot()==before.profile,"only fresh green Continue resumes same run")
        await physics_frame;await physics_frame
        check(g.pick.position!=before.position,"actual physics resumes")
        check(g.pause_run(),"can pause same live run again")
        g.feedback.advance_paused_ui(.2);tap(f.pause_action_rect("continue",safe).get_center());await process_frame
        check(not g.manual_paused and not paused and g.mode==g.FALLING,"fresh Continue resumes same run")
        root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(480,1040);root.size=Vector2i(320,694);await process_frame
        safe=Rect2(24,60,432,920);g.mobile.safe_area=safe
        for rect in [f.pause_rect(safe),f.pause_action_rect("continue",safe),f.pause_action_rect("settings",safe),f.pause_action_rect("finish",safe)]:
            var px:Vector2=rect.size*Vector2(root.size)/f.get_viewport_rect().size
            check(px.x>=47.99 and px.y>=47.99 and safe.encloses(rect),"320dp inset actual safe native pause control")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("R055 manual pause: %d/%d"%[total-failed,total]);quit(1 if failed>0 else 0)
