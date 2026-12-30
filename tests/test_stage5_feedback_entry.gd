extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")

class RecordingHaptics extends RefCounted:
    var ui_events:Array[String]=[]
    var game_events:Array[String]=[]
    var cancels:=0
    func play_ui(kind:String)->bool:ui_events.append(kind);return true
    func play_game(kind:String,_ms:int,_amp:float)->bool:game_events.append(kind);return true
    func cancel()->void:cancels+=1

var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func contact(pos:Vector2,index:int,pressed:bool,canceled:bool=false)->void:
    var e:=InputEventScreenTouch.new();e.position=pos;e.index=index;e.pressed=pressed;e.canceled=canceled
    root.push_input(e,true)
func tap(pos:Vector2,index:int=0)->void:
    contact(pos,index,true);contact(pos,index,false)
func center(ui:Control,key:String)->Vector2:
    var c:Control=ui.get_control(key)
    return c.get_global_transform_with_canvas()*(c.size*0.5)
func next_feedback(game)->void:game.feedback.advance(0.10)
func finish()->void:
    print("Stage5 feedback entrypoint: %d / %d checks passed"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)

func run()->void:
    var s=load("res://game.tscn").instantiate();s.start_in_menu=false
    s.progress_path=""
    check(s.has_method("open_settings"),"actual game entrypoint exposes Settings")
    if not failures.is_empty():s.free();finish();return
    var h:=RecordingHaptics.new();s.feedback_backend=h
    s.feedback_path="user://feedback-entry-fixture.json"
    DirAccess.remove_absolute(ProjectSettings.globalize_path(s.feedback_path))
    root.add_child(s);await process_frame
    var before:Dictionary=s.progression.snapshot()
    var at:Vector2=s.front.settings_rect(s.mobile.safe_area).get_center()
    check(not s.settings_open() and s.mode==s.READY,"initial Ready modal closed")
    tap(at);await process_frame
    check(s.settings_open() and s.mode==s.READY and s.pick.freeze,"actual Ready gear opens settings without drop")
    check(h.ui_events==["settings"] and s.feedback.ui_play_count==1,"one approved feedback on real modal opening")
    tap(Vector2(30,40));await process_frame
    check(s.mode==s.READY and s.settings_open() and h.ui_events.size()==1,"outside tap consumed, no feedback/drop")
    next_feedback(s);tap(center(s.settings,"sound"));await process_frame
    check(not s.sfx.enabled and not s.feedback.sound_enabled and s.feedback.vibration_enabled,"actual sound switch mutes both audio groups independently")
    check(s.settings.get_control("sound").text=="Выкл" and h.ui_events.size()==2,"successful persisted toggle visible and haptic only")
    next_feedback(s);tap(center(s.settings,"vibration"));await process_frame
    check(not s.feedback.vibration_enabled and s.settings.get_control("vibration").text=="Выкл" and h.ui_events.size()==2,"vibration off independent, no pulse on disabling last channel")
    var Prefs=load("res://scripts/feedback_preferences.gd")
    check(Prefs.new(s.feedback_path).snapshot()=={"sound":false,"vibration":false} and s.progression.snapshot()==before,"persisted switches separate from unchanged progression")
    next_feedback(s);tap(center(s.settings,"sound"));await process_frame
    check(s.sfx.enabled and s.feedback.sound_enabled and not s.feedback.vibration_enabled,"actual sound switch reenables both voices only")
    next_feedback(s);tap(center(s.settings,"vibration"));await process_frame
    check(s.feedback.vibration_enabled and Prefs.new(s.feedback_path).snapshot()=={"sound":true,"vibration":true},"actual vibration switch restores remembered state")
    # Native Back closes a dialog mid-hold, never starts a run with another
    # finger. Close on system notification, then release all contacts.
    next_feedback(s);var held:Vector2=center(s.settings,"close")
    contact(held,0,true)
    s.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    check(not s.settings_open() and s.mode==s.READY,"system Back closes Settings, no mode mutation")
    tap(Vector2(240,600),1);await process_frame
    check(s.mode==s.READY,"second finger after Back quarantined while original contact held")
    contact(held,0,false);await process_frame
    check(s.mode==s.READY,"old release never drops")
    next_feedback(s)
    Fixtures.max_existing(s.progression,"wood")
    var stone_price:Dictionary=s.progression.get_tool_defs().stone.recipe
    var run:Dictionary=s.progression.begin_run()
    check(Fixtures.record_cost(s.progression,run.token,stone_price),"earned entire current stone craft recipe")
    check(s.progression.finish_run(23,false,run.token),"fixture earns actual crafting resources")
    tap(s.front.workshop_rect(s.mobile.safe_area).get_center());await process_frame
    check(s.workshop_open() and s.mode==s.READY and h.ui_events.back()=="open","fresh real tap opens Workshop once")
    var ui=s.workshop;check(not is_instance_valid(ui.get_control("back")),"visible old back button removed")
    next_feedback(s);var n:=h.ui_events.size();tap(center(ui,"tool_stone"));await process_frame
    check(h.ui_events.size()==n+1 and h.ui_events.back()=="tap" and ui.highlighted_tool=="stone","one accepted tool-preview feedback")
    next_feedback(s);n=h.ui_events.size();var craft_pos:Vector2=center(ui,"craft_action")
    contact(craft_pos,0,true);ui.set_safe_area(Rect2(10,36,460,966));tap(center(ui,"craft_action"),1);contact(craft_pos,0,false);await process_frame
    check(h.ui_events.size()==n and not s.progression.snapshot().tools.stone.owned,"held resize/multitouch cancel has no sound/vibration/craft")
    next_feedback(s);n=h.ui_events.size();tap(center(ui,"craft_action"));await process_frame
    check(s.progression.snapshot().tools.stone.owned and s.progression.snapshot().resources.stone==0 and h.ui_events.size()==n+1 and h.ui_events.back()=="craft","actual committed craft emits exactly one success, not extra generic tap")
    next_feedback(s);n=h.ui_events.size();s._workshop_action("craft",{"tool_id":"diamond"})
    check(h.ui_events.size()==n and not s.progression.snapshot().tools.diamond.owned,"failed stale craft emits no success feedback")
    next_feedback(s);n=h.ui_events.size();tap(center(ui,"craft_action"));await process_frame
    check(s.progression.snapshot().selected_tool=="stone" and h.ui_events.size()==n+1 and h.ui_events.back()=="equip","actual equip emits once after commit")
    next_feedback(s);n=h.ui_events.size();tap(center(ui,"tab_worlds"));await process_frame
    check(h.ui_events.size()==n+1 and h.ui_events.back()=="tab","accepted actual tab emits once")
    next_feedback(s);n=h.ui_events.size();tap(center(ui,"world_fire"));await process_frame
    check(h.ui_events.size()==n and s.progression.snapshot().selected_world=="ordinary","disabled world yields no feedback/state write")
    next_feedback(s);held=center(ui,"play");contact(held,0,true)
    s.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    check(not s.workshop_open() and s.mode==s.READY,"native Back closes workshop as old top button, no drop")
    tap(Vector2(240,600),1);await process_frame;contact(held,0,false);await process_frame
    check(s.mode==s.READY,"held workshop contact quarantines following finger and release")
    next_feedback(s);tap(s.front.workshop_rect(s.mobile.safe_area).get_center());await process_frame
    next_feedback(s);n=h.ui_events.size();tap(center(ui,"play"));await process_frame
    check(not s.workshop_open() and s.mode==s.READY and h.ui_events.size()==n+1 and h.ui_events.back()=="mine","Mine gives single click after reset, no extra close or drop")
    # Real accepted drop and physical complete run, not synthetic reward.
    next_feedback(s);tap(Vector2(240,600));await physics_frame;await physics_frame
    check(s.mode==s.FALLING and "drop" in h.game_events,"game starts with one tactile drop request")
    for i in range(12000):
        if s.mode==s.ENDED:break
        await physics_frame
    check(s.mode==s.ENDED and not s.progression.latest_loot.is_empty() and h.game_events.size()>1,"real game impacts provide bounded tactile feedback")
    var end_state:Dictionary=s.progression.snapshot();var end_loot:Dictionary=s.progression.latest_loot.duplicate(true)
    next_feedback(s);tap(s.front.workshop_rect(s.mobile.safe_area).get_center());await process_frame
    next_feedback(s);s.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    check(s.mode==s.ENDED and not s.workshop_open() and s.progression.snapshot()==end_state and s.progression.latest_loot==end_loot,"system Back preserves actual completed run results")
    s.reset_run();s.drop();s.feedback.advance(0.2)
    var tnt_cell:=Vector2i(-1,-1)
    for cell in s.tiles:
        if s.tiles[cell]==s.TNT:tnt_cell=cell;break
    check(tnt_cell.x>=0,"real map contains TNT")
    if tnt_cell.x>=0:
        n=h.game_events.size();var removed:int=s.break_cluster(tnt_cell);var repeated:int=s.break_cluster(tnt_cell);s.feedback.advance(0.3)
        check(removed>1 and repeated==0 and h.game_events.size()==n+1 and h.game_events.back()=="tnt","unique actual TNT cluster emits one pulse, erased tile emits none")
    s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    finish.call_deferred()
