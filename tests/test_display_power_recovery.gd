extends SceneTree
## Same foreground, no Android DisplayListener event. The actual engine policy
## owns cadence and the actual session owns votes; only Java/native objects are
## substituted. The vote itself is NOT proof an OS grants a high refresh rate.
const Session:=preload("res://scripts/android_display_session.gd")
const Policy:=preload("res://scripts/display_frame_rate.gd")
const Fixtures:=preload("res://tests/test_stage6_android_display.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:failures.append(msg);print("FAIL ",msg)
func _initialize()->void:_test.call_deferred()
class DisplayProbe extends Fixtures.Display:
    var refresh_reads:=0
    func getRefreshRate()->float:
        refresh_reads+=1;return hz
class Bridge extends RefCounted:
    var host:=Fixtures.Host.new()
    var java:=Fixtures.Java.new()
    var current
    var sessions:Array=[]
    var callbacks:Array[Callable]=[]
    var rechecks:=0
    var probes:=0
    var stops:=0
    func _init()->void:host.display=DisplayProbe.new()
    func start(update:Callable)->void:
        current=Session.new();sessions.append(current);callbacks.append(update)
        current.open(host,host,java,35,update)
    func recheck()->void:
        rechecks+=1
        if current!=null:current.recheck()
    func probe_power_policy()->void:
        probes+=1
        # Guard only the not-yet-present method so the RED run fails on
        # behavior, not on a missing-method/parse error.
        if current!=null and current.has_method("probe_power_policy"):current.probe_power_policy()
    func stop()->void:
        stops+=1
        if current!=null:current.close();current=null
func _test()->void:
    var original:=Engine.max_fps
    var physics:=Engine.physics_ticks_per_second
    var bridge:=Bridge.new();bridge.host.display.hz=143.97
    var policy:=Policy.new();policy.backend=bridge;root.add_child(policy);await process_frame
    check(Engine.max_fps==144 and bridge.host.holder.surface.votes==[[143.97,0]],"initial actual high OS cap and non-forcing vote")
    var once:Timer=policy.get_node("VerifyDisplayOnce")
    once.stop();once.timeout.emit();await process_frame
    check(bridge.rechecks==1 and once.is_stopped(),"initial one-shot readback completed before switching policies")
    bridge.host.power.saver=true;bridge.host.display.hz=48.0;bridge.current.onDisplayChanged(17);await process_frame
    check(Engine.max_fps==48 and bridge.host.holder.surface.votes.back()==[0.0,0],"OS saver active clears vote, respects selected 48")
    var before_votes:int=bridge.host.holder.surface.votes.size()
    bridge.host.power.saver=false # Deliberately NO DisplayListener event, same selected 48.
    var old_scale:=Engine.time_scale
    Engine.time_scale=0.1
    await create_timer(3.6,true,false,true).timeout
    Engine.time_scale=old_scale
    check(bridge.host.holder.surface.votes.size()==before_votes+1 and bridge.host.holder.surface.votes.back()==[143.97,0],"saver OFF without display event after initial readback restores high non-forcing vote within bounded wall time")
    check(Engine.max_fps==48,"request not misreported as OS grant")
    bridge.host.display.hz=143.97;bridge.current.onDisplayChanged(17);await process_frame
    check(Engine.max_fps==144 and Engine.physics_ticks_per_second==physics,"actual OS grant recovers 144 without focus or physics change")
    var timer:=policy.get_node_or_null("ProbePowerPolicy") as Timer
    check(timer!=null and not timer.one_shot and timer.ignore_time_scale and timer.wait_time>=2.0 and timer.wait_time<=5.0 and not timer.is_stopped(),"one coarse real-time foreground power probe; no per-frame loop")
    if timer==null:
        policy.free();_finish();return
    # Unchanged probe reads power only; it must not reread display or vote.
    var reads:int=bridge.host.display.refresh_reads
    var votes:int=bridge.host.holder.surface.votes.size()
    for i in 12:timer.timeout.emit()
    check(bridge.host.display.refresh_reads==reads and bridge.host.holder.surface.votes.size()==votes,"unchanged power state does not sample display or resubmit vote")
    for i in 3:
        bridge.host.power.saver=true;timer.timeout.emit();await process_frame
        check(Engine.max_fps==60 and bridge.host.holder.surface.votes.back()==[0.0,0],"no-callback saver ON clamps high cap cycle "+str(i))
        bridge.host.power.saver=false;timer.timeout.emit();await process_frame
        check(Engine.max_fps==144 and bridge.host.holder.surface.votes.back()==[143.97,0],"no-callback saver OFF restores vote cycle "+str(i))
    # Unknown policy retains old conservative no-vote behavior without locking
    # a subsequently valid power reading out of recovery.
    bridge.host.power.return_native=true;bridge.host.power.saver=2;timer.timeout.emit();await process_frame
    check(Engine.max_fps==144 and bridge.host.holder.surface.votes.back()==[0.0,0],"unknown native power state clears vote but reports real selected cadence")
    bridge.host.power.saver=false;timer.timeout.emit();await process_frame
    check(bridge.host.holder.surface.votes.back()==[143.97,0],"valid reading after unknown recovers normal vote")
    var old_session=bridge.current;var stale:Callable=bridge.callbacks[0]
    policy.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(timer.is_stopped() and once.is_stopped() and bridge.stops==1 and Engine.max_fps==60,"focus loss stops both timers and closes native session")
    var probes:int=bridge.probes;timer.timeout.emit();old_session.probe_power_policy();stale.call(144.0)
    check(bridge.probes==probes and Engine.max_fps==60,"queued timeout/closed session/stale epoch cannot update background")
    policy.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    policy.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(timer.is_stopped() and bridge.sessions.size()==1,"resume while unfocused does not re-arm")
    policy.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN);await process_frame
    policy.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN);await process_frame
    check(not timer.is_stopped() and bridge.sessions.size()==2 and timer.get_parent()==policy,"new foreground starts exactly one probe")
    bridge.host.display.hz=90.0;bridge.current.onDisplayChanged(17);await process_frame;stale.call(144.0)
    check(Engine.max_fps==90,"old foreground epoch cannot overwrite current cadence")
    policy.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    check(timer.is_stopped() and bridge.stops==2,"pause alone stops power checks")
    policy.notification(Node.NOTIFICATION_APPLICATION_RESUMED);await process_frame
    check(not timer.is_stopped() and bridge.sessions.size()==3,"resume while focused starts next single probe")
    policy.free()
    check(bridge.stops==3 and Engine.max_fps==original and Engine.physics_ticks_per_second==physics,"teardown stops native session, restores old cap, keeps fixed physics")
    _finish()
func _finish()->void:
    print("Foreground power policy recovery: %s/%s"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)