extends SceneTree
# Only replace Android's vibration service/engine dispatch, never game policy.
# A JNI jboolean in Godot 4.8 may reach script as int 0/1 rather than bool.
const Haptics:=preload("res://scripts/feedback_haptics.gd")
class Java extends RefCounted:
    var pending
    func get_exception():return pending
class Vibrator extends RefCounted:
    var answer
    var exposes:=true
    var reads:=0
    func has_java_method(key:String)->bool:return exposes and key=="hasAmplitudeControl"
    func hasAmplitudeControl():
        reads+=1
        return answer
class Boundary extends Haptics:
    var touch:=1
    var sent:Array=[]
    func _android_platform()->bool:return true
    func _read_touch_setting()->int:return touch
    func _dispatch_game_pulse(ms:int,amp:float)->void:sent.append([ms,amp])
var checks:=0
var failed:Array=[]
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:failed.append(what);print("FAIL ",what)
func _initialize()->void:_test.call_deferred()
func _test()->void:
    var b:=Boundary.new();var v:=Vibrator.new();var java:=Java.new()
    b._vibrator=v;b._java=java
    for sdk in [24,25,26,30,35,36]:
        b._sdk=sdk;v.exposes=true;java.pending=null
        for row in [[true,true],[1,true],[false,false],[0,false],[2,false],[-1,false],[1.0,false],["1",false],[null,false]]:
            v.answer=row[0];var prev:int=v.reads
            b._amplitude_control=b._probe_amplitude_control()
            var enabled:bool=sdk>=26 and bool(row[1])
            var desc:="%s/sdk:%s/value:%s/type:%s"%["JNI",sdk,str(row[0]),type_string(typeof(row[0]))]
            check(b._amplitude_control==enabled,"flag "+desc)
            check(v.reads==prev+(1 if sdk>=26 else 0),"API guard "+desc)
            b.sent.clear();b.play_game("hard",23,0.35)
            check(b.sent==[[23,0.35 if enabled else -1.0]],"native motor request "+desc)
    b._sdk=35;v.answer=true;java.pending=RefCounted.new()
    check(not b._probe_amplitude_control(),"JNI exception discards positive capability")
    java.pending=null;v.exposes=false;var origin:int=v.reads
    check(not b._probe_amplitude_control() and v.reads==origin,"absent Android method does not call it")
    b._java=null
    check(not b._probe_amplitude_control(),"missing JNI wrapper falls back")
    b._java=java;b._vibrator=null
    check(not b._probe_amplitude_control(),"missing service falls back")
    # Keep permission/settings, waveform and one-shot routing testable independently.
    b._vibrator=v;v.exposes=true;v.answer=1
    b._amplitude_control=b._probe_amplitude_control();b.sent.clear();b.touch=0
    check(not b.play_game("hard",23,0.35) and b.sent.is_empty(),"system setting OFF still wins")
    b.touch=1;b.play_game("tnt",60,0.60);b.play_game("hard",23,0.35)
    check(b.sent==[[60,0.60],[23,0.35]],"separate approved effects, no duplicate fallback")
    print("Stage7 Android haptic JNI capability %d/%d"%[checks-failed.size(),checks])
    quit(1 if not failed.is_empty() else 0)
