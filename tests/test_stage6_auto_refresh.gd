extends SceneTree
# Android boundary only is injected; the actual policy owns Engine.max_fps.
# Rendering caps are distinct from both Godot physics and presented frame rates.
const POLICY:="res://scripts/display_frame_rate.gd"
var failures:Array[String]=[]
var checks:=0
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:failures.append(msg);print("FAIL ",msg)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    check(ResourceLoader.exists(POLICY),"automatic display policy exists on the actual game")
    if not failures.is_empty():_finish();return
    var Policy=load(POLICY)
    var game=load("res://game.tscn").instantiate()
    game.progress_path="";game.feedback_path=""
    root.add_child(game);await process_frame
    check(game.has_node("DisplayFrameRate"),"ordinary game entry installs one policy, no UI control")
    check(game.settings.get_control("fps")==null and game.settings.get_control("frame_rate")==null,"no FPS selector in existing settings")
    game.sfx.stop_all();game.feedback.set_active(false);game.free()
    var original:=Engine.max_fps
    var physics:=Engine.physics_ticks_per_second
    for sample in [[59.94,60],[60.0,60],[75.0,75],[89.91,90],[119.88,120],[143.97,144],[165.0,165],[30.0,30],[0.0,60],[-1.0,60],[NAN,60],[INF,60],[99999.0,60]]:
        check(Policy.render_cap(sample[0])==sample[1],"validated native display rate "+str(sample))
    var backend:=Boundary.new()
    var policy=Policy.new();policy.backend=backend
    root.add_child(policy)
    check(backend.callbacks.size()==1,"one listener on foreground start")
    var verify_timer:Timer=policy.get_node_or_null("VerifyDisplayOnce")
    check(verify_timer!=null and verify_timer.one_shot and not verify_timer.is_stopped(),"a single bounded delayed full-display readback per foreground")
    if verify_timer!=null:
        verify_timer.stop();verify_timer.timeout.emit()
        check(backend.rechecks==1 and verify_timer.is_stopped(),"late verification invokes only one native readback")
    for rate in [59.94,89.91,119.88,143.97,60.0]:
        backend.callbacks.back().call(rate)
        check(Engine.max_fps==roundi(rate) and Engine.physics_ticks_per_second==physics,"real engine cap follows OS callback at "+str(rate))
    policy.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(backend.stops==1 and Engine.max_fps==60,"focus loss clears high cap and native listener")
    var stale:Callable=backend.callbacks[0]
    stale.call(144.0)
    check(Engine.max_fps==60,"stale notification cannot raise suspended render cap")
    policy.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    policy.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(backend.stops==1 and backend.callbacks.size()==1,"pause/resume while unfocused does not re-arm")
    policy.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    policy.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(backend.callbacks.size()==2,"duplicate focus-in only arms once")
    backend.callbacks[1].call(90.0);stale.call(144.0)
    check(Engine.max_fps==90,"previous foreground generation cannot overwrite new foreground rate")
    backend.callbacks[1].call(-1.0)
    check(Engine.max_fps==60,"missing OS read falls back to safe 60")
    policy.free()
    check(backend.stops==2 and Engine.max_fps==original and Engine.physics_ticks_per_second==physics,"teardown detaches and restores existing cap without changing fixed physics")
    check(ProjectSettings.get_setting("application/run/max_fps")==60 and physics==60,"unchanged 60 default and simulation")
    _finish()
func _finish()->void:
    print("Stage6 display policy: %s/%s"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)
class Boundary extends RefCounted:
    var callbacks:Array[Callable]=[]
    var stops:=0;var rechecks:=0
    func start(update:Callable)->void:callbacks.append(update)
    func stop()->void:stops+=1
    func recheck()->void:rechecks+=1
    func probe_power_policy()->void:pass
