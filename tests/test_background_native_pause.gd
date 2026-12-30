extends SceneTree
# OS lifecycle integration on an isolated disk profile: the first real transition
# saves once, the rest preserve the same run and never imply Continue.
class ProbeGame extends "res://scripts/game.gd":
    var saves:=0
    func save_checkpoint()->void:
        saves+=1
        super.save_checkpoint()
class Haptics extends RefCounted:
    var ui:Array[String]=[]
    func play_ui(k:String)->bool:ui.append(k);return true
    func play_game(_k:String,_ms:int,_amp:float)->bool:return true
    func cancel()->void:pass
var passes:=0
var failures:=0
var now_ms:=1000
var profile:="user://native-pause-%d.json"%Time.get_ticks_usec()
func ck(ok:bool,msg:String)->void:
    passes+=1
    if not ok:failures+=1;printerr("FAIL: ",msg)
func _initialize()->void:_run.call_deferred()
func note(g,id:int)->void:g.mobile.notification(id)
func contact(g,pos:Vector2,down:bool,id:int=0)->void:
    now_ms+=80
    var e:=InputEventScreenTouch.new()
    e.index=id;e.position=pos;e.pressed=down
    g.mobile.handle_event(e,now_ms)
func tap(g,pos:Vector2,id:int=0)->void:
    contact(g,pos,true,id);contact(g,pos,false,id)
func snapshot(g)->Array:
    return [g.mode,g.run_token,g.pick.position,g.pick.rotation,g.pick.linear_velocity,g.pick.angular_velocity,
        g._health_units(),g.wear_percent_remainder,g.mining_tick,g.deepest_y,g.active_run_seconds,
        g.camera_y,g.render_camera_abs,g.pending.duplicate(),g.journal.chunks.duplicate(true),g.destroyed_count,
        g.ability.snapshot(),g.progression.get_run_loot(),g.progression.snapshot(),g.rng.state,g.fx_rng.state,
        g.chips.duplicate(true),g.feedback.clock]
func create()->ProbeGame:
    var g:=ProbeGame.new()
    g.progress_path=profile;g.feedback_path="";g.start_in_menu=false;g.feedback_backend=Haptics.new()
    root.add_child(g);await process_frame
    return g
func _run()->void:
    var g:=await create()
    g.drop()
    for i in 200:await physics_frame
    var before:=snapshot(g)
    var initial_saves:=g.saves
    var ui_before:int=g.feedback_backend.ui.size()
    var safe:Rect2=g.mobile.safe_area
    var green:Vector2=g.front.pause_action_rect("continue",safe).get_center()
    var elsewhere:=Vector2(12,940)
    var power:Vector2=g.front.ability_visual_rect(safe).get_center()
    contact(g,power,true)
    note(g,Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    ck(g.manual_paused and paused and not g.feedback.active,"background creates ordinary manual pause immediately")
    ck(g.saves==initial_saves+1 and FileAccess.file_exists(profile+".checkpoint"),"first interruption checkpoint")
    var stored:=FileAccess.get_file_as_bytes(profile+".checkpoint")
    note(g,Node.NOTIFICATION_APPLICATION_PAUSED)
    note(g,Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    note(g,Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    tap(g,green);contact(g,power,false)
    for i in 6:await process_frame
    ck(g.saves==initial_saves+1 and FileAccess.get_file_as_bytes(profile+".checkpoint")==stored,"duplicate OS notifications do not rewrite")
    ck(paused and g.mobile.inactive() and snapshot(g)==before and not g.feedback.active,"partial foreground cannot unfreeze state")
    note(g,Node.NOTIFICATION_APPLICATION_RESUMED)
    ck(g.manual_paused and paused and not g.mobile.resume_required and g.feedback.active and g.feedback.manual_paused,"full foreground shows normal pause and accepts only UI feedback")
    ck(g.tap_target(green)=="pause_continue" and g.tap_target(elsewhere)=="blocked" and g.front.ability_target(power)=="","only actual pause controls visible/hit tested")
    ck(g.feedback_backend.ui.size()==ui_before,"OS transitions themselves make no UI pulse")
    contact(g,green,false);tap(g,elsewhere);tap(g,power)
    ck(g.manual_paused and paused and snapshot(g)==before and not g.activate_ability(),"stale release/scrim/ability taps cannot resume or spend")
    contact(g,green,true)
    note(g,Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    contact(g,green,false)
    ck(g.manual_paused and paused,"duplicate active notification invalidates held Continue")
    # Settings/back is the same existing pause menu, not a second overlay.
    tap(g,g.front.pause_action_rect("settings",safe).get_center())
    ck(g.settings_open() and g.manual_paused and paused,"settings reachable in foreground pause")
    note(g,Node.NOTIFICATION_APPLICATION_PAUSED)
    note(g,Node.NOTIFICATION_APPLICATION_RESUMED)
    ck(g.settings_open() and g.manual_paused and paused,"background during settings keeps layer")
    ck(g.mobile.handle_back_request(false) and not g.settings_open() and paused,"Back returns to existing pause")
    ck(g.mobile.handle_back_request(false) and paused,"Back does not resume a paused run")
    tap(g,green)
    ck(not paused and not g.manual_paused and not g.mobile.resume_required and snapshot(g)==before,"fresh Continue resumes same untouched run")
    for i in 12:await physics_frame
    ck(g.mining_tick>before[8],"actual physics resumes")
    ck(g.pause_run() and g.request_end_run(),"manual confirmation entry")
    note(g,Node.NOTIFICATION_APPLICATION_PAUSED)
    note(g,Node.NOTIFICATION_APPLICATION_RESUMED)
    ck(g.manual_paused and g.end_confirm_open and paused,"background preserves existing end confirmation")
    ck(g.cancel_end_run() and g.manual_paused and paused,"confirmation cancel still pauses")
    g.save_checkpoint()
    var seed:String=g.layout_seed
    var loot:Dictionary=g.progression.get_run_loot()
    g.free();paused=false
    g=await create()
    ck(g.mode==g.FALLING and g.manual_paused and g.restored_pause and paused and g.layout_seed==seed and g.progression.get_run_loot()==loot,"cold checkpoint restoration opens same ordinary pause")
    ck(g.tap_target(g.front.pause_action_rect("continue",g.mobile.safe_area).get_center())=="pause_continue" and paused,"restored pause is explicit")
    if g.manual_paused:
        ck(g.request_end_run() and g.confirm_end_run() and g.result_summary().get("saved",false),"existing Finish action banks once")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(300);await process_frame
    print("Native background pause ",passes-failures,"/",passes)
    quit(1 if failures else 0)
