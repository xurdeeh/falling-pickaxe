extends SceneTree
# Real FeedbackDirector and audio player; record only the native haptic boundary.
# Test uses an isolated scene, no persisted user preference/progression.
const Director:=preload("res://scripts/feedback_director.gd")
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
func finish()->void:
    print("Stage5 manual pause feedback: %d / %d checks passed"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)
func run()->void:
    var h:=RecordingHaptics.new();var d:=Director.new();d.backend=h;root.add_child(d)
    check(d.has_method("set_manual_paused") and d.has_method("advance_paused_ui"),"manual pause supports explicit separate UI clock contract")
    if not failures.is_empty():d.queue_free();await process_frame;finish();return
    check(d.ui("tap") and d.player.playing and h.ui_events==["tap"],"normal UI feedback accepted")
    d.queue_game("soft");d.advance(.1)
    check(h.game_events==["soft"] and d._pulses.size()==1,"normal gameplay route uses one actual budgeted pulse")
    var freeze_clock:float=d.clock;var prune_before=d._pulses.duplicate(true);var before_game_time:float=d._last_game_time;var cancels:=h.cancels
    d.queue_game("tnt");d.set_manual_paused(true)
    check(d.pending_kind.is_empty() and not d.player.playing and h.cancels==cancels+1,"enter pause cancels pending game, tactile and stale audio")
    d.set_manual_paused(true)
    check(h.cancels==cancels+1,"duplicate manual state does not cancel again")
    d.queue_game("hard");d.advance(.5)
    check(d.clock==freeze_clock and h.game_events==["soft"] and d.pending_kind.is_empty(),"manual state rejects game before tree pause race")
    paused=true
    check(d.ui("open") and d.player.playing and d.player.can_process() and not d.player.stream_paused and h.ui_events==["tap","open"],"actual pause menu UI audio/haptic can play with physics tree paused")
    var plays:int=d.ui_play_count
    check(not d.ui("open") and d.ui_play_count==plays and h.ui_events.size()==2,"rapid pause duplicate remains throttled")
    d.advance(3.0)
    check(d.clock==freeze_clock and not d.ui("settings"),"incorrect physics advance while paused cannot move either clock")
    d.advance_paused_ui(.081)
    check(d.ui("settings") and h.ui_events.back()=="settings" and d.player.playing,"Settings accepted using separate paused UI time")
    d.advance_paused_ui(.4)
    check(not d.player.playing,"approved one-shot UI audio expires while game remains paused")
    check(d.ui("close") and h.ui_events.back()=="close", "settings close feedback while staying paused")
    d.advance_paused_ui(1.5)
    d.queue_game("tnt");d.queue_game("snap");d.advance_paused_ui(2.0)
    check(d.clock==freeze_clock and d._pulses==prune_before and d._last_game_time==before_game_time and h.game_events==["soft"] and d.pending_kind.is_empty(),"manual pause duration does not age game budget or replay impacts")
    d.set_preferences(false,true);d.advance_paused_ui(.081);plays=d.ui_play_count;var uis:=h.ui_events.size()
    check(d.ui("settings") and h.ui_events.size()==uis+1 and d.ui_play_count==plays and not d.player.playing,"paused UI respects independent sound OFF")
    d.set_preferences(true,false);d.advance_paused_ui(.081);uis=h.ui_events.size()
    check(d.ui("tap") and h.ui_events.size()==uis and d.ui_play_count==plays+1 and d.player.playing,"paused UI respects independent vibration OFF")
    d.set_preferences(false,false);d.advance_paused_ui(.081)
    check(not d.ui("tap") and not d.player.playing,"paused UI both OFF silent")
    d.set_preferences(true,true);d.advance_paused_ui(.081);check(d.ui("settings"),"paused feedback returns on accepted fresh event")
    d.set_active(false);uis=h.ui_events.size();plays=d.ui_play_count;cancels=h.cancels
    d.advance_paused_ui(2.0);d.queue_game("tnt")
    check(not d.ui("close") and not d.player.playing and h.ui_events.size()==uis and d.ui_play_count==plays and d.pending_kind.is_empty(),"OS background stops/blocks both paused UI and gameplay")
    d.set_active(true)
    check(not d.ui("close"),"background time cannot silently bypass paused UI cooldown")
    d.advance_paused_ui(.081)
    check(d.ui("close") and h.cancels==cancels and h.ui_events.size()==uis+1 and d.clock==freeze_clock and h.game_events==["soft"],"fresh accepted foreground click works; still manual, no stale motor")
    d.advance_paused_ui(.2)
    d.set_manual_paused(false)
    check(not d.ui("resume"),"unflagged externally paused tree cannot play UI feedback")
    var uis_before:=h.ui_events.size()
    paused=false
    check(d.ui("resume") and h.ui_events.size()==uis_before+1 and h.ui_events.back()=="resume","actual resume UI can play once after unpausing")
    check(not d.ui("resume"),"duplicate resume cue throttled")
    d.queue_game("soft");d.advance(.02)
    check(h.game_events==["soft"] and d._pulses==prune_before,"resume retains previous game cooldown and budget")
    d.advance(.15);d.queue_game("hard");d.advance(.001)
    check(h.game_events==["soft","hard"] and d.clock>freeze_clock,"fresh accepted impact after real resume")
    var ui_time:float=d._ui_clock;d.advance_paused_ui(20.0)
    check(d._ui_clock==ui_time,"paused UI clock helper is a no-op outside manual pause")
    paused=true;d.queue_game("tnt");d.advance(.2)
    check(h.game_events==["soft","hard"] and not d.ui("tap"),"unrelated external/OS pause does not permit manual UI or game")
    paused=false;d.set_manual_paused(true);d.set_manual_paused(false);d.cancel_gameplay();d.advance(.1)
    check(h.game_events==["soft","hard"] and d.pending_kind.is_empty(),"close/reset after manual pause never replays game pulse")
    d.queue_free();await process_frame;OS.delay_msec(100);await process_frame;finish.call_deferred()
