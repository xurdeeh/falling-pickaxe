extends SceneTree
# Real FileAccess failures and actual gesture routes in disposable user profiles.
const SAFE:=[Rect2(0,0,480,1040),Rect2(20,88,436,788),Rect2(5,130,470,800),Rect2(24,60,432,920)]
var checks:=0
var failed:=0
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:
        failed+=1
        print("FAIL ",label)
func _initialize()->void:_main.call_deferred()
func tap(g,point:Vector2)->void:
    for down in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.index=0;event.position=point;event.pressed=down
        g.mobile.handle_event(event,Time.get_ticks_msec())
    await process_frame
func new_scene(path:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=path;g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func clean(g)->void:
    g.sfx.stop_all();g.queue_free();await process_frame
    OS.delay_msec(100);await process_frame
# Optional native render proof only (never requested by headless CI).
func capture(g,tag:String)->void:
    if "--capture" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":return
    var folder:="user://save-error-captures"
    assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))==OK)
    g.front.queue_redraw()
    await process_frame
    await RenderingServer.frame_post_draw
    var img:=root.get_texture().get_image()
    ck(img!=null and not img.is_empty() and img.save_png(folder+"/"+tag+".png")==OK,"native capture "+tag)
func cause_temp_failure(path:String)->void:
    assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path+".tmp"))==OK)
func remove_temp_failure(path:String)->void:
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".tmp"))==OK)
func actual_loot(g)->bool:
    for i in 3000:
        if not g.progression.get_run_loot().is_empty():return true
        if g.mode!=g.FALLING:return false
        await physics_frame
    return false
func start_error(f)->String:
    return f.ready_start_error() if f.has_method("ready_start_error") else ""
func save_lines(f)->Array:
    return f.result_save_notice_lines() if f.has_method("result_save_notice_lines") else []
func exercise_geometry(g,blocked:bool)->void:
    var f=g.front
    for safe in SAFE:
        g.mobile.safe_area=safe
        var r:Dictionary=f.results_layout(safe)
        var retry:Rect2=f.result_action_rect("retry",safe)
        ck(safe.encloses(r.panel),"pending panel inside safe "+str(safe))
        ck(retry.has_area()!=blocked,"retry availability matches failure type "+str(safe))
        if retry.has_area():
            ck(safe.encloses(retry) and g.tap_target(retry.get_center())=="result_retry","actual Retry touch remains exact")
        for kind in ["menu","restart","workshop","base","claim"]:
            ck(not f.result_action_rect(kind,safe).has_area(),"all pending non-save actions blocked "+kind)
        var note:Rect2=r.get("save_notice",Rect2())
        ck(note.has_area() and safe.encloses(note) and r.panel.encloses(note),"message ink region within pending panel")
        ck(note.has_area() and not note.intersects(retry),"message and retry disjoint")
        ck(note.has_area() and g.tap_target(note.get_center())=="blocked","message is read-only")
        for direction in [-1,1]:
            ck(note.has_area() and not note.intersects(f.loot_page_button(direction,safe)),"message and pager disjoint")
    g.mobile.safe_area=SAFE[0]
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(480,1040)
    var path:="user://error-start.json"
    cause_temp_failure(path)
    var g=await new_scene(path)
    var before:Dictionary=g.progression.snapshot()
    ck(g.menu_play(),"enter fresh real READY")
    await tap(g,Vector2(240,480))
    ck(g.mode==g.READY and not g.progression.active() and g.progression.snapshot()==before,"failed real reservation cannot consume attempt/bank")
    var reason:String=g.progression.last_error
    ck(not reason.is_empty() and start_error(g.front)==reason,"READY exposes exact FileAccess failure")
    ck(g.front.ready_hint_caption().contains("повторить"),"READY identifies same gesture as retry")
    await capture(g,"01-ready-write-failure")
    for safe in SAFE:
        g.mobile.safe_area=safe
        var note:Rect2=g.front._ready_hint_rect(safe)
        ck(note.has_area() and safe.encloses(note),"READY message in safe")
        ck(not note.intersects(g.front.workshop_rect(safe)) and not note.intersects(g.front.settings_rect(safe)) and not note.intersects(g.front.ready_menu_rect(safe)),"READY message never overlaps actual controls")
        ck(g.tap_target(note.get_center())=="play","READY retry message taps same start route")
    g.mobile.safe_area=SAFE[0]
    await tap(g,Vector2(240,480))
    ck(g.progression.snapshot()==before and start_error(g.front)==reason,"repeated failure stable and visible")
    ck(g.open_main_menu() and g.menu_play(),"leave and return to READY")
    ck(start_error(g.front).is_empty() and g.front.ready_hint_caption()=="Коснись экрана","leaving clears transient error, no stale message")
    await tap(g,Vector2(240,480))
    ck(start_error(g.front)==reason,"next real failure displayed")
    remove_temp_failure(path)
    await tap(g,Vector2(240,480))
    ck(g.mode==g.FALLING and g.progression.active() and g.progression.snapshot().attempt_serial==1,"actual retry reserves exactly one attempt")
    ck(start_error(g.front).is_empty(),"success clears transient error")
    ck(await actual_loot(g),"natural contact creates real loot")
    var held:Dictionary=g.progression.get_run_loot()
    var reserved:Dictionary=g.progression.snapshot()
    cause_temp_failure(path)
    ck(g.pause_run() and g.request_end_run() and g.confirm_end_run(),"manual termination on failed primary commit")
    ck(g.mode==g.ENDED and g.progression.pending_save() and not g.progression.profile_blocked(),"retryable storage failure keeps pending state")
    ck(g.progression.snapshot()==reserved and g.progression.get_run_loot()==held,"pending tally unchanged")
    ck(FileAccess.file_exists(path+".settlement"),"durable receipt written before failed primary")
    var lines:=save_lines(g.front)
    ck(not lines.is_empty() and lines[0]==g.progression.last_error,"actual pending error reason visible")
    await capture(g,"02-pending-retry")
    exercise_geometry(g,false)
    var retry:Rect2=g.front.result_action_rect("retry",SAFE[0])
    await tap(g,retry.get_center())
    ck(g.progression.pending_save() and g.progression.get_run_loot()==held,"repeated failed retry preserves original tally")
    ck(g.mobile.handle_back_request(false) and g.mode==g.ENDED and not g.menu_open,"Back preserves retryable pending result")
    remove_temp_failure(path)
    retry=g.front.result_action_rect("retry",SAFE[0])
    await tap(g,retry.get_center())
    ck(g.mode==g.ENDED and not g.progression.pending_save() and g.result_summary().saved and save_lines(g.front).is_empty(),"successful genuine Retry clears error and settles")
    var bank:Dictionary=g.progression.snapshot()
    var exact:=int(bank.last_run_id)==int(reserved.last_run_id)+1
    for id in held:exact=exact and int(bank.resources[id])==int(reserved.resources[id])+int(held[id])
    ck(exact and not g.retry_run_save(),"bank credits original loot exactly once, no duplicate retry")
    await clean(g)

    path="user://error-blocked.json"
    g=await new_scene(path)
    ck(g.menu_play(),"enter second isolated READY")
    await tap(g,Vector2(240,480))
    ck(await actual_loot(g),"second natural contact creates real loot")
    held=g.progression.get_run_loot();reserved=g.progression.snapshot()
    var f:=FileAccess.open(path,FileAccess.WRITE)
    assert(f!=null)
    var future:=reserved.duplicate(true);future.version=19
    f.store_string(JSON.stringify(future));f.close()
    var bytes:=FileAccess.get_file_as_bytes(path)
    ck(g.pause_run() and g.request_end_run() and g.confirm_end_run(),"terminal attempt while future version exists")
    ck(g.mode==g.ENDED and g.progression.pending_save() and g.progression.profile_blocked(),"sticky incompatible pending result")
    lines=save_lines(g.front)
    ck(not lines.is_empty() and lines[0]==g.progression.get_profile_notice(),"sticky blocked exact incompatible reason")
    var words:=" ".join(lines)
    ck(words.contains("версию игры") and words.contains("добыча") and words.contains("потеря"),"safe next step and explicit unsaved current loot warning")
    await capture(g,"03-blocked-newer")
    g.mobile.safe_area=SAFE[1]
    await capture(g,"04-blocked-short-safe")
    g.mobile.safe_area=SAFE[0]
    exercise_geometry(g,true)
    ck(not g.retry_run_save() and not g.open_main_menu() and not g.open_workshop(),"blocked result cannot retry or destructively leave")
    ck(g.mobile.handle_back_request(false) and g.mode==g.ENDED and not g.menu_open,"Back preserves sticky pending result")
    ck(g.progression.get_run_loot()==held and g.progression.snapshot()==reserved and FileAccess.get_file_as_bytes(path)==bytes and not FileAccess.file_exists(path+".settlement"),"future primary and in-memory tally preserved, no receipt")
    await clean(g)
    print("Save-error feedback %d/%d"%[checks-failed,checks])
    quit(0 if failed==0 else 1)
