extends SceneTree
# Exercise actual gameplay backend routing while recording only the hardware
# boundary. This cannot establish the feel or motion of a physical motor.
const Haptics:=preload("res://scripts/feedback_haptics.gd")
const Director:=preload("res://scripts/feedback_director.gd")
class RecordingAndroid extends Haptics:
    var android:=true
    var touch_setting:=1
    var amplitude_supported:=true
    var dispatched:Array[Dictionary]=[]
    func _android_platform()->bool:return android
    func _read_touch_setting()->int:return touch_setting
    func _device_supports_amplitude()->bool:return amplitude_supported
    func _dispatch_game_pulse(ms:int,amp:float)->void:dispatched.append({"ms":ms,"amp":amp})
class RecordingVibrator extends RefCounted:
    var cancels:=0
    func cancel()->void:cancels+=1
var checks:=0
var failures:Array[String]=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func last_matches(b:RecordingAndroid,n:int,ms:int,amp:float)->bool:
    return b.dispatched.size()==n and b.dispatched.back().ms==ms and is_equal_approx(b.dispatched.back().amp,amp)
func run()->void:
    var b:=RecordingAndroid.new()
    # This reproduces the legacy incomplete Java attribute initialization
    # (null vibrator/permission probe on desktop, no Android Builder objects).
    # The supported Android engine dispatch must not depend on these probes.
    check(b.play_game("soft",14,.25) and last_matches(b,1,14,.25),"Android impact reaches engine without custom Java Builder state")
    check(b.play_game("drop",14,.24) and last_matches(b,2,14,.24),"drop reaches same exact engine route")
    check(b.play_game("hard",23,.35) and last_matches(b,3,23,.35),"dense collision retains allowed distinct amplitude")
    b.touch_setting=0
    check(not b.play_game("tnt",60,.6) and b.dispatched.size()==3,"explicit system touch OFF suppresses gameplay")
    b.touch_setting=-1
    check(b.play_game("tnt",60,.6) and last_matches(b,4,60,.6),"unavailable system probe does not silence native route")
    b.amplitude_supported=false
    check(b.play_game("snap",36,.45) and last_matches(b,5,36,-1.0),"unsupported/unknown amplitude uses system default, one native pulse only")
    b.amplitude_supported=true
    check(b.play_game("floor",999,2.0) and last_matches(b,6,65,1.0),"backend duration and amplitude clamp remain bounded")
    check(not b.play_game("soft",0,.25) and not b.play_game("soft",-4,.25) and not b.play_game("soft",14,0.0) and not b.play_game("soft",14,NAN) and b.dispatched.size()==6,"empty or invalid pulse never activates motor")
    b.android=false
    check(not b.play_game("soft",14,.25) and b.dispatched.size()==6,"desktop path never vibrates")
    b.android=true;b.touch_setting=1
    var vibrator:=RecordingVibrator.new();b._vibrator=vibrator;b._permission=true
    var generation:int=b._generation;b.cancel()
    check(vibrator.cancels==1 and b._generation==generation+1,"cancel invalidates pending UI callbacks and cancels native vibration")
    # Route actual director events through the revised backend, not a mock
    # director. Existing exact timing table and audio preference stay separate.
    b.dispatched.clear()
    var d:=Director.new();d.backend=b;root.add_child(d)
    for kind in ["drop","soft","hard","tnt","snap","floor"]:
        d.queue_game(kind);d.advance(1.1)
    var expected:=[{"ms":14,"amp":.24},{"ms":14,"amp":.25},{"ms":23,"amp":.35},{"ms":60,"amp":.60},{"ms":36,"amp":.45},{"ms":32,"amp":.42}]
    check(b.dispatched==expected,"actual director preserves all six durations/amplitudes with one native dispatch each")
    b.dispatched.clear();d.advance(1.1)
    d.queue_game("soft");d.queue_game("hard");d.queue_game("tnt");d.queue_game("tnt");d.advance(1.0/60)
    check(last_matches(b,1,60,.6),"actual same-tick/TNT coalescing remains one bounded pulse")
    d.queue_game("soft");d.advance(.02)
    check(b.dispatched.size()==1,"ordinary cooldown still suppresses dense impacts")
    d.advance(1.1);d.set_preferences(false,true);d.queue_game("soft");d.advance(1.0/60)
    check(last_matches(b,2,14,.25),"audio mute does not disable gameplay tactile route")
    d.set_preferences(true,false);d.queue_game("hard");d.advance(1.1)
    check(b.dispatched.size()==2,"in-app vibration OFF blocks pulses")
    d.set_preferences(true,true);d.queue_game("tnt");d.set_active(false);d.advance(1.1);d.set_active(true);d.advance(1.1)
    check(b.dispatched.size()==2,"background cancellation never replays pending pulse")
    d.queue_game("hard");d.cancel_gameplay();d.advance(1.1)
    check(b.dispatched.size()==2,"restart/paused gameplay cancellation does not replay")
    d.queue_game("hard");d.advance(1.1)
    check(last_matches(b,3,23,.35),"fresh actual impact after resume still reaches engine")
    var before:=b.dispatched.size();b.touch_setting=0;d.queue_game("tnt");d.advance(1.1)
    check(b.dispatched.size()==before,"system setting respected even while app vibration enabled")
    d.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage5 gameplay native haptics: %d / %d checks passed"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)
