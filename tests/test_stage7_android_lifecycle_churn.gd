extends SceneTree
# Real display session AND engine policy joined together. Only Java services / OS callbacks emulated.
const Native:=preload("res://scripts/android_display_session.gd")
const Policy:=preload("res://scripts/display_frame_rate.gd")
# Minimal public Android surface/handler model; no dependency on any historic test.
class J extends RefCounted:
    func has_java_method(k:StringName)->bool:return has_method(k)
class Java extends J:
    func get_exception():return null
    func create_proxy(obj,_interfaces):return obj
class Mode extends J:
    var hz:float
    func _init(value:float)->void:hz=value
    func getPhysicalWidth()->int:return 1080
    func getPhysicalHeight()->int:return 2400
    func getRefreshRate()->float:return hz
class Display extends J:
    var id:=17
    var hz:=60.0
    var modes:Array=[Mode.new(59.94),Mode.new(89.91),Mode.new(119.88),Mode.new(143.97)]
    func getDisplayId()->int:return id
    func getRefreshRate()->float:return hz
    func getMode():return modes[0]
    func getSupportedModes():return modes
class Power extends J:
    var saver:=false
    func isPowerSaveMode():return int(saver)
class Manager extends J:
    var listener;var adds:=0;var removes:=0;var event_filter:=-1
    func registerDisplayListener(x,h,explicit=null)->void:
        listener=x if explicit==null else explicit
        event_filter=-1 if explicit==null else int(h)
        adds+=1
    func unregisterDisplayListener(x)->void:
        if x==listener:listener=null;removes+=1
class Surface extends J:
    var votes:Array=[]
    func isValid():return 1
    func setFrameRate(hz:float,compat:int)->void:votes.append([hz,compat])
class Holder extends J:
    var surface:=Surface.new();var listener;var adds:=0;var removes:=0
    func getSurface():return surface
    func addCallback(x)->void:listener=x;adds+=1
    func removeCallback(x)->void:
        if x==listener:listener=null;removes+=1
class Host extends J:
    var display:=Display.new();var power:=Power.new();var manager:=Manager.new();var holder:=Holder.new()
    func getMainExecutor():return self
    func getSystemService(kind:String):return power if kind=="power" else manager if kind=="display" else null
    func getDisplay():return display
    func getDefaultDisplay():return display
    func getWindowManager():return self
    func getGodot():return self
    func getRenderView():return self
    func getView():return self
    func getHolder():return holder
class Bridge extends RefCounted:
    var host:=Host.new();var java:=Java.new();var current
    var sdk:=35;var old:Array[WeakRef]=[]
    var starts:=0;var stops:=0;var rechecks:=0
    func start(update:Callable)->void:
        starts+=1;current=Native.new();current.open(host,host,java,sdk,update)
    func stop()->void:
        if current==null:return
        var prev=current;current=null;old.append(weakref(prev));prev.close();stops+=1
    func recheck()->void:
        if current!=null:rechecks+=1;current.recheck()
var checks:=0;var failures:Array=[]
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:failures.append(msg);print("FAIL ",msg)
func _initialize()->void:_test.call_deferred()
func _test()->void:
    var original:=Engine.max_fps;var physics:=Engine.physics_ticks_per_second
    for api in [24,25,29,30,31,34,35,36]:
        var b:=Bridge.new();b.sdk=api
        var p:=Policy.new();p.backend=b
        b.host.display.hz=90.0
        root.add_child(p);await process_frame
        check(Engine.max_fps==90,"API %d initial selected rate"%api)
        check(b.host.holder.adds==(1 if api>=30 else 0),"API %d Surface vote gate"%api)
        check(b.host.manager.event_filter==(15 if api>=36 else -1),"API %d public API36 registration gate"%api)
        for i in 12:
            var id:int=b.host.display.id
            var rate:float=[59.94,89.91,119.88,143.97][i%4]
            b.host.display.hz=rate;b.current.onDisplayChanged(id);await process_frame
            check(Engine.max_fps==roundi(rate),"selected rate after callback")
            b.current.onDisplayChanged(id+1);await process_frame
            check(Engine.max_fps==roundi(rate),"foreign screen did not select cadence")
            b.host.power.saver=true;b.current.onDisplayChanged(id);await process_frame
            check(Engine.max_fps==mini(roundi(rate),60),"saver lowers app cap after event")
            if api>=30:check(b.host.holder.surface.votes.back()==[0.0,0],"surface vote released in saver")
            b.host.power.saver=false;b.host.display.hz=120.0
            # Deliberately queue a now-stale 120 sample, then race focus, pause and switching.
            b.current.onDisplayChanged(id)
            var held=b.current
            p.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
            p.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
            if i%2==0:
                p.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
                p.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
            else:
                p.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
                p.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
            held.onDisplayChanged(id);held.surfaceChanged(b.host.holder,0,500,700)
            check(b.current==null and Engine.max_fps==60,"no duplicated/late foreground in mixed lifecycle")
            held=null
            b.host.display.id=id+2;b.host.display.hz=75.0
            if i%2==0:p.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
            else:p.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
            await process_frame
            check(Engine.max_fps==75 and b.starts==i+2 and b.stops==i+1,"stale deferred cap cannot override new display")
            check(b.host.manager.adds-b.host.manager.removes==1 and b.host.holder.adds-b.host.holder.removes==(1 if api>=30 else 0),"one live subscription")
            if api>=30:
                var before=b.host.holder.surface.votes.size()
                b.current.surfaceDestroyed(b.host.holder)
                b.host.holder.surface=Surface.new();b.current.surfaceCreated(b.host.holder)
                b.current.surfaceChanged(b.host.holder,0,1080,2400)
                check(before>0 and b.host.holder.surface.votes.size()==1,"recreated surface votes just once")
        # A detached View does not receive further votes and the last deferred message cannot touch freed policy.
        b.host.display.hz=144.0;b.current.onDisplayChanged(b.host.display.id);p.free()
        await process_frame;await process_frame
        check(b.current==null and b.host.manager.adds==b.host.manager.removes and b.host.holder.adds==b.host.holder.removes,"every Java subscription removed")
        var live:=0
        for ghost in b.old:if ghost.get_ref()!=null:live+=1
        check(live==0 and b.old.size()==13,"no live refcounted native sessions after real teardown")
        check(Engine.max_fps==original and Engine.physics_ticks_per_second==physics,"exit restores engine and preserves 60 Hz simulation")
    print("Stage7 Android policy + session churn: %d/%d across 8 API branches, 96 background/resume cycles"%[checks-failures.size(),checks])
    quit(1 if not failures.is_empty() else 0)
