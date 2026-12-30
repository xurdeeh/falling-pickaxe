extends SceneTree
const P=preload("res://scripts/progression.gd")
class Haptics extends RefCounted:
    var game:Array[String]=[]
    var ui:Array[String]=[]
    var cancellations:=0
    func play_game(k:String,_ms:int,_amp:float)->bool:game.append(k);return true
    func play_ui(k:String)->bool:ui.append(k);return true
    func cancel()->void:cancellations+=1
class FailCommit extends "res://scripts/progression.gd":
    var fail_primary:=false
    func _rename(from:String,to:String)->bool:
        if fail_primary and to==_path:return false
        return super._rename(from,to)
class KeepReceipt extends "res://scripts/progression.gd":
    func _clear_settlement_file()->void:pass
var checks:=0
var failures:Array[String]=[]
func ck(ok:bool,label:String)->bool:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
    return ok
func _initialize()->void:_main.call_deferred()
func finish()->void:
    paused=false
    print("Stage55 lifecycle: %d/%d"%[checks-failures.size(),checks]);quit(0 if failures.is_empty() else 1)
func actual_loot(g)->bool:
    for i in 3600:
        if g.mode!=g.FALLING:return false
        if not g.progression.get_run_loot().is_empty():return true
        await physics_frame
    return false
func frozen(g)->Dictionary:
    return {"pos":g.pick.position,"angle":g.pick.rotation,"velocity":g.pick.linear_velocity,"angular":g.pick.angular_velocity,"hp":g.durability,"wear":g.wear_remainder,"depth":g.depth_m(),"seconds":g.active_run_seconds,"ticks":g.mining_tick,"pending":g.pending.duplicate(),"loot":g.progression.get_run_loot(),"profile":g.progression.snapshot(),"clock":g.feedback.clock,"token":g.run_token}
func same_credit(before:Dictionary,after:Dictionary,loot:Dictionary)->bool:
    for k in before.resources:
        if int(after.resources[k])!=int(before.resources[k])+int(loot.get(k,0)):return false
    return true
func _new_scene(path:String):
    var g=load("res://game.tscn").instantiate();g.progress_path=path;g.feedback_path="";g.feedback_backend=Haptics.new();root.add_child(g);await process_frame;return g
func tap_at(pos:Vector2,index:int=0)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new();e.position=pos;e.index=index;e.pressed=down;root.push_input(e,true)
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(480,1040)
    var g=await _new_scene("")
    if not ck(g.has_method("menu_play") and g.has_method("open_main_menu") and g.has_method("request_end_run") and g.has_method("cancel_end_run") and g.has_method("confirm_end_run") and g.has_method("retry_run_save") and g.has_method("result_summary"),"UI-independent gameplay lifecycle public actions exist"):
        g.queue_free();await process_frame;finish();return
    ck(g.menu_open and g.mode==g.READY and not g.progression.active() and not g.tutorial_visible,"normal startup in main menu, no attempt or premature tutorial")
    var initial=g.progression.snapshot();g.drop()
    ck(g.menu_open and g.progression.snapshot()==initial,"direct drop blocked by main menu")
    ck(g.open_settings() and g.settings_open() and g.menu_open and g.mobile.handle_back_request(false) and not g.settings_open() and g.menu_open,"settings close returns to main menu")
    ck(g.open_workshop() and g.menu_open,"workshop can open from menu")
    g.close_workshop();ck(g.menu_open and g.mode==g.READY,"workshop Back returns to menu")
    ck(g.menu_play() and not g.menu_open and g.mode==g.READY and g.tutorial_visible,"Play enters mine with first profile hint")
    ck(g.open_main_menu() and g.menu_play() and g.tutorial_visible,"hint remains until real attempt begins")
    g.progression._state.seed_salt="stage55-actual-manual".sha256_text().substr(0,32)
    g.reset_run();g.drop()
    ck(not g.tutorial_visible and g.progression.snapshot().attempt_serial==1,"first actual reserved attempt consumes first advice")
    if not ck(await actual_loot(g),"actual natural early mining earns nonempty loot"):g.queue_free();await process_frame;finish();return
    ck(g.durability>0 and g.mobile.handle_back_request(false) and g.manual_paused and paused,"Android Back opens pause during real run, not quit")
    var paused_state:=frozen(g)
    ck(g.request_end_run() and g.end_confirm_open and paused,"finish opens confirmation only; no settlement")
    for i in 20:await process_frame
    ck(frozen(g)==paused_state,"confirmation preserves physics, reward tally, run identity and active clock")
    ck(g.mobile.handle_back_request(false) and not g.end_confirm_open and g.manual_paused and paused and frozen(g)==paused_state,"Back cancels confirmation only, no unpause/loss")
    ck(g.open_settings() and g.settings_open() and g.manual_paused,"pause settings accessible")
    for i in 20:await process_frame
    ck(g.mobile.handle_back_request(false) and not g.settings_open() and g.manual_paused and paused and frozen(g)==paused_state,"settings Back preserves same run and active clock")
    ck(g.resume_run() and not paused and g.mode==g.FALLING,"resuming same run")
    for i in 12:await physics_frame
    ck(g.run_token==paused_state.token and g.active_run_seconds>paused_state.seconds,"clock resumes only with actual falling physics")
    ck(g.pause_run() and g.request_end_run(),"second manual stop request")
    var before:Dictionary=g.progression.snapshot();var real_loot:Dictionary=g.progression.get_run_loot();var depth:int=g.depth_m();var duration:float=g.active_run_seconds;var token:int=g.run_token
    ck(g.confirm_end_run() and g.mode==g.ENDED and not paused and not g.manual_paused and not g.end_confirm_open and g.pick.freeze,"confirmed stop ends live physics and unpauses only UI result")
    var after:Dictionary=g.progression.snapshot();var r:Dictionary=g.result_summary()
    ck(after.last_run_id==before.last_run_id+1 and after.completed_runs.ordinary==before.completed_runs.ordinary+1 and same_credit(before,after,real_loot) and int(after.best_depth.ordinary)>=depth,"manual result banks only actual obtained blocks and record once")
    ck(r.saved and r.finish_reason=="manual" and r.earned==real_loot and int(r.depth)>=depth and r.previous_best_depth==before.best_depth.ordinary and r.new_record==(int(r.depth)>int(r.previous_best_depth)) and absf(float(r.duration)-duration)<.002,"visible result exact reason, earned loot, prior/new record and active duration")
    ck(not g.confirm_end_run() and not g.progression.finish_run(99,false,token) and g.progression.snapshot()==after,"duplicate/stale confirmation cannot double settle")
    ck(r.next_goal.kind=="upgrade" and r.next_goal.tool=="wood" and r.next_goal.text=="Прокачайте деревянную кирку" and str(r.next_goal.detail).contains("0/6"),"next action from actual unmaxed predecessor uses approved wording")
    var grammar=P.new("")
    var expected_names:Dictionary={"wood":"деревянную","stone":"каменную","copper":"медную","iron":"железную","gold":"золотую","diamond":"алмазную","netherite":"незеритовую","fire":"огненно-обсидиановую","void":"пустотную"}
    if ck(grammar.has_method("_tool_accusative"),"all nine goal names have explicit grammar mapping"):
        for id in expected_names:ck(grammar.call("_tool_accusative",id)==expected_names[id],"correct Russian accusative: "+id)
    # In-memory wording fixtures only; actual craft/upgrade legality is
    # covered by historical model regressions and full natural-route tests.
    grammar._state.tools.wood.durability_rank=6;grammar._state.tools.wood.efficiency_rank=6
    ck(grammar.next_goal().kind=="upgrade" and grammar.goal_progress().kind=="mastery","two old ranks still require mastery")
    grammar._state.tools.wood.mastery_rank=6
    grammar._goal_progress={}
    ck(grammar.next_goal().kind=="craft" and grammar.next_goal().text=="Создайте каменную кирку","eligible predecessor exposes approved craft goal wording")
    for id in ["stone","copper","iron","gold","diamond"]:
        grammar._state.tools[id].owned=true;grammar._state.tools[id].durability_rank=6;grammar._state.tools[id].efficiency_rank=6;grammar._state.tools[id].mastery_rank=6
    ck(grammar.next_goal().kind=="world" and grammar.next_goal().text=="Откройте Огненный мир","actual gated world goal uses natural grammar")
    grammar._state.worlds.fire=true
    for id in ["netherite","fire"]:
        grammar._state.tools[id].owned=true;grammar._state.tools[id].durability_rank=6;grammar._state.tools[id].efficiency_rank=6;grammar._state.tools[id].mastery_rank=6
    ck(grammar.next_goal().kind=="world" and grammar.next_goal().text=="Откройте Пустоту","actual Void goal uses accurate accusative")
    grammar=null
    var old_seed:String=g.layout_seed
    ck(g.open_main_menu() and g.menu_open and g.menu_play() and not g.tutorial_visible,"main menu after results, first advice not repeated")
    g.drop();ck(g.mode==g.FALLING and g.layout_seed!=old_seed and g.progression.snapshot().attempt_serial==2,"new independent actual attempt")
    for i in 36000:
        if g.mode==g.ENDED:break
        await physics_frame
    var natural:Dictionary=g.result_summary();ck(g.mode==g.ENDED and g.durability==0 and natural.finish_reason=="natural" and natural.saved and natural.duration>0 and natural.previous_best_depth==after.best_depth.ordinary and natural.new_record==(int(natural.depth)>int(natural.previous_best_depth)),"ordinary live depletion still settles and shows actual record/time")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    # Actual falling physics gathers >one visible eight-slot page. Simulate
    # a failing save path only after the actual tally exists; real tap routing
    # must allow read-only pager, never a second write or leaving results.
    var held=await _new_scene("");held.menu_play();held.progression._state.seed_salt="stage55-pending-pager".sha256_text().substr(0,32);held.reset_run();held.drop()
    for i in 18000:
        if held.mode!=held.FALLING or held.progression.get_run_loot().size()>8:break
        await physics_frame
    ck(held.mode==held.FALLING and held.progression.get_run_loot().size()>8,"actual natural held loot spans more than eight unique types")
    var held_before:Dictionary=held.progression.snapshot();var held_loot:Dictionary=held.progression.get_run_loot()
    held.progression._path="user://stage55-absent-pager-dir-%s/progress.json"%Crypto.new().generate_random_bytes(6).hex_encode()
    ck(held.pause_run() and held.request_end_run() and held.confirm_end_run() and held.mode==held.ENDED and held.progression.pending_save() and not held.result_summary().saved,"actual terminal result remains held after deliberately unavailable save path")
    var safe:Rect2=held.mobile.safe_area
    ck(held.front.loot_page_count()>1 and held.front.loot_page==0,"real held result draws actual paginated multi-type tally")
    var point:Vector2=held.front.loot_page_button(1,safe).get_center()
    ck(held.tap_target(point)=="loot_next","pending pager target remains read-only interactive")
    tap_at(point,77);await process_frame
    ck(held.front.loot_page==1 and held.progression.pending_save() and held.progression.snapshot()==held_before and held.progression.get_run_loot()==held_loot,"actual native touch advances held loot page without any settlement/profile change")
    ck(not held.open_main_menu() and not held.open_workshop(),"all other result navigation remains blocked while pending")
    held.press_action();ck(held.mode==held.ENDED and held.progression.pending_save() and held.progression.snapshot()==held_before,"generic restart remains blocked")
    held.progression._path=""
    ck(held.retry_run_save() and held.result_summary().saved and same_credit(held_before,held.progression.snapshot(),held_loot),"explicit Retry settles held tally exactly once after path fixed")
    held.sfx.stop_all();held.feedback.set_active(false);held.queue_free();await process_frame
    # Separate persistence fixture, never affects real player files. Write the
    # pending receipt successfully but simulate primary rename failure.
    var path:="user://stage55-pending-%s.json"%Crypto.new().generate_random_bytes(6).hex_encode()
    var p=FailCommit.new(path);var run:Dictionary=p.begin_run();p.record_block("stone",run.token);p.record_block("coal_ore",run.token)
    var snap:Dictionary=p.snapshot();p.fail_primary=true
    ck(not p.call("finish_run",23,false,run.token,"manual",12.25) and p.pending_save() and p.snapshot()==snap and FileAccess.file_exists(path+".settlement"),"failed primary write has recoverable durable terminal receipt, no credit")
    var recovered_scene=await _new_scene(path);var recovered=recovered_scene.progression;var done:Dictionary=recovered.snapshot()
    ck(done.last_run_id==1 and done.resources.stone==1 and done.resources.coal_ore==1 and done.best_depth.ordinary==23 and not recovered.pending_save(),"fresh model recovers pending measured deposit exactly once")
    var recovered_result:Dictionary=recovered_scene.result_summary()
    ck(recovered_scene.mode==recovered_scene.ENDED and not recovered_scene.menu_open and recovered_scene.pick.freeze and recovered_result.saved and recovered_result.finish_reason=="manual" and recovered_result.depth==23 and recovered_result.earned=={"stone":1,"coal_ore":1} and recovered_result.duration==12.25,"successful startup receipt recovery presents the real saved result once")
    recovered_scene.sfx.stop_all();recovered_scene.feedback.set_active(false);recovered_scene.queue_free();await process_frame
    var second=P.new(path);ck(second.snapshot()==done,"second reload does not credit again")
    # Crash window after successful primary commit, before receipt cleanup.
    var q=KeepReceipt.new(path);run=q.begin_run();q.record_block("stone",run.token)
    ck(q.call("finish_run",13,false,run.token,"manual",3.25) and FileAccess.file_exists(path+".settlement"),"fixture leaves receipt after commit")
    var committed:Dictionary=q.snapshot();var after_crash=P.new(path)
    ck(after_crash.snapshot()==committed and committed.resources.stone==2 and committed.last_run_id==2 and not FileAccess.file_exists(path+".settlement"),"stale committed durable receipt recognized, cleared, no second credit")
    var old=await _new_scene(path)
    ck(old.menu_open and old.menu_play() and not old.tutorial_visible and old.progression.snapshot()==committed,"strict existing v3 profile loads to menu, no repeat advice and no migration drift")
    old.sfx.stop_all();old.feedback.set_active(false);old.queue_free();await process_frame
    # Invalid sidecar is not a second primary or a grant. Fail closed while
    # preserving both files exactly, never silently delete suspect results.
    var conflict_path:="user://stage55-conflict-%s.json"%Crypto.new().generate_random_bytes(6).hex_encode()
    var conflict=FailCommit.new(conflict_path);run=conflict.begin_run();conflict.record_block("stone",run.token);conflict.fail_primary=true
    ck(not conflict.call("finish_run",7,false,run.token,"manual",1.0) and FileAccess.file_exists(conflict_path+".settlement"),"isolated foreign-receipt negative fixture created")
    var raw=JSON.parse_string(FileAccess.get_file_as_string(conflict_path+".settlement"))
    raw.before.seed_salt="wrong-profile".sha256_text().substr(0,32)
    var f=FileAccess.open(conflict_path+".settlement",FileAccess.WRITE);f.store_string(JSON.stringify(raw));f.close()
    var primary_bytes:=FileAccess.get_file_as_bytes(conflict_path);var journal_bytes:=FileAccess.get_file_as_bytes(conflict_path+".settlement")
    var blocked=P.new(conflict_path)
    ck(blocked.profile_blocked() and blocked.begin_run().is_empty() and blocked.snapshot().resources.stone==0 and FileAccess.get_file_as_bytes(conflict_path)==primary_bytes and FileAccess.get_file_as_bytes(conflict_path+".settlement")==journal_bytes,"foreign-profile receipt preserved and blocked; never credited or deleted")
    p=null;recovered=null;second=null;q=null;after_crash=null;conflict=null;blocked=null;await process_frame;OS.delay_msec(100);await process_frame;finish()
