extends SceneTree
# Inject the unavailable Android View/Display boundary, not the policy:
# the real session must register/detach/listen, pick compatible mode(s),
# report the selected rate and submit only a non-forcing Surface vote.
var checks:=0
var failures:Array[String]=[]
var reports:Array[float]=[]
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:failures.append(msg);print("FAIL ",msg)
func _initialize()->void:_test.call_deferred()
func _report(rate:float)->void:reports.append(rate)
class J extends RefCounted:
    func has_java_method(key:String)->bool:return has_method(key)
class Java extends J:
    func get_exception():return null
    func create_proxy(obj,_interfaces):return obj
class Mode extends J:
    var w:int;var h:int;var hz:float
    func _init(x:int,y:int,r:float)->void:w=x;h=y;hz=r
    func getPhysicalWidth()->int:return w
    func getPhysicalHeight()->int:return h
    func getRefreshRate()->float:return hz
class Display extends J:
    var hz:=60.0;var id:=17;var mode_reads:=0
    var modes:Array=[Mode.new(1080,2400,59.94),Mode.new(1080,2400,89.91),Mode.new(1080,2400,119.88),Mode.new(1080,2400,143.97),Mode.new(720,1600,240.0),Mode.new(1080,2400,NAN)]
    func getRefreshRate()->float:return hz
    func getDisplayId()->int:return id
    func getMode():return modes[0]
    func getSupportedModes():mode_reads+=1;return modes
class Power extends J:
    var saver=false;var return_native:=false
    func isPowerSaveMode():return int(saver) if return_native else saver
class Manager extends J:
    var listener;var adds:=0;var removes:=0;var event_filter:=-1
    func registerDisplayListener(x,h,explicit=null)->void:
        listener=x if explicit==null else explicit
        event_filter=-1 if explicit==null else int(h)
        adds+=1
    func unregisterDisplayListener(x)->void:if x==listener:listener=null;removes+=1
class Surface extends J:
    var valid=true;var return_native:=false
    var votes:Array=[]
    func isValid():return int(valid) if return_native else valid
    func setFrameRate(hz:float,compat:int)->void:votes.append([hz,compat])
class Holder extends J:
    var surface:=Surface.new();var listener;var adds:=0;var removes:=0
    func getSurface():return surface
    func addCallback(x)->void:listener=x;adds+=1
    func removeCallback(x)->void:if listener==x:listener=null;removes+=1
class Host extends J:
    var can_render:=true;var display:=Display.new();var power:=Power.new();var manager:=Manager.new();var holder:=Holder.new()
    func getApplicationContext():return self
    func getMainExecutor():return self
    func getSystemService(kind:String):return power if kind=="power" else manager if kind=="display" else null
    func getDisplay():return display
    func getDefaultDisplay():return display
    func getWindowManager():return self
    func getGodot():return self
    func getRenderView():return self if can_render else null
    func getView():return self
    func getHolder():return holder
func _test()->void:
    var path:="res://scripts/android_display_session.gd"
    check(ResourceLoader.exists(path),"real Android display session implemented")
    if not failures.is_empty():_finish();return
    var Session=load(path)
    var host:=Host.new();var java:=Java.new();var s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(reports==[60.0],"selected 60 is the cap; high hint is not presented FPS or a granted mode")
    check(host.holder.surface.votes==[[143.97,0]],"prefer highest Hz at current resolution, reject wrong resolution and NaN, DEFAULT compatibility")
    check(host.manager.adds==1 and host.holder.adds==1,"subscribe once to real display and real surface")
    check(s.get("_last_modes_log")=="modes=6 matched=4 peak=143.970","diagnostic distinguishes native mode enumeration from selected-rate fallback")
    s.onDisplayChanged(99);await process_frame
    check(reports.size()==1,"ignore unrelated display")
    s.onDisplayChanged(17);await process_frame
    check(host.holder.surface.votes.size()==1 and reports.size()==1,"declined request does not retry or report 144")
    host.display.hz=119.88;s.onDisplayChanged(17);await process_frame
    check(reports.back()==119.88 and host.holder.surface.votes.size()==1,"actual OS change separately delivered without resubmitting")
    host.power.saver=true;s.onDisplayChanged(17);await process_frame
    check(host.holder.surface.votes.back()==[0.0,0] and reports.back()==60.0,"power saving releases high hint and does not render above 60")
    host.power.saver=false;host.display.hz=90.0;s.onDisplayChanged(17);await process_frame
    check(is_equal_approx(host.holder.surface.votes.back()[0],143.97) and reports.back()==90.0,"leaving saver on display event rechecks screen without forcing it")
    s.surfaceDestroyed(host.holder);var old_n:=host.holder.surface.votes.size()
    host.holder.surface=Surface.new();s.surfaceCreated(host.holder);s.surfaceChanged(host.holder,0,1080,2400);await process_frame
    check(old_n>0 and host.holder.surface.votes==[[143.97,0]],"new surface receives one fresh vote; resize does not spam")
    s.close();var after:=reports.size()
    check(host.holder.surface.votes.back()==[0.0,0] and host.holder.removes==1 and host.manager.removes==1,"close clears surface vote and unregisters both callbacks")
    s.onDisplayChanged(17);s.surfaceCreated(host.holder);await process_frame
    check(reports.size()==after and host.holder.surface.votes.back()==[0.0,0],"closed native session ignores late callbacks")
    # Independent API 24 entry: selected read and display events work,
    # no API 30 methods, surface callbacks or high-rate hint.
    reports.clear();host=Host.new();host.display.hz=89.91;s=Session.new()
    s.open(host,host,java,24,_report);await process_frame
    check(reports==[89.91] and host.manager.adds==1 and host.holder.adds==0 and host.holder.surface.votes.is_empty(),"min-SDK actual screen read, no unavailable API")
    s.close()
    reports.clear();host=Host.new();host.holder.surface.valid=false;s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(reports==[60.0] and host.holder.surface.votes.is_empty(),"surface pending still reports selected cadence")
    host.holder.surface.valid=true;s.surfaceCreated(host.holder)
    check(host.holder.surface.votes==[[143.97,0]],"previously pending surface receives vote on creation")
    s.close()
    # Future API and OEM boundary coverage, including external-display move.
    reports.clear();host=Host.new();s=Session.new()
    s.open(host,host,java,36,_report);await process_frame
    check(host.manager.event_filter==15,"API36 subscribes explicitly to public refresh/added/removed/changed events")
    host.display.hz=90.0;host.display.id=42;s.onDisplayChanged(42);await process_frame
    check(reports.back()==90.0,"activity moved to a different display updates without requiring a background cycle")
    var rcount:=host.display.mode_reads
    for i in 12:s.onDisplayChanged(42)
    check(host.display.mode_reads==rcount,"repeated refresh callbacks do not enumerate all modes on every event")
    host.display.hz=NAN;s.onDisplayChanged(42);await process_frame
    check(reports.back()==60.0 and host.holder.surface.votes.back()==[0.0,0],"invalid OS reading uses 60 and clears high vote")
    s.close()
    reports.clear();host=Host.new();host.power=null;s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(host.holder.surface.votes==[[0.0,0]] and reports==[60.0],"unknown power policy does not submit high-rate hint")
    s.close()
    reports.clear();host=Host.new();host.can_render=false;s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(reports==[60.0] and host.holder.adds==0,"early foreground without game SurfaceView is safe")
    check(s.has_method("recheck"),"one bounded readback can bind a late-created view")
    if s.has_method("recheck"):
        host.can_render=true;s.recheck()
        check(host.holder.adds==1 and host.manager.adds==1 and host.holder.surface.votes==[[143.97,0]],"late surface attached once without replacing display subscription")
        host.display.hz=119.88;s.recheck();await process_frame
        check(reports.back()==119.88 and host.holder.surface.votes.size()==1,"late platform mode picked up even if display event omitted, no repeated vote")
    s.close()
    reports.clear();host=Host.new();host.power.return_native=true;host.holder.surface.return_native=true;s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(reports==[60.0] and host.holder.surface.votes==[[143.97,0]],"real JNI integer 0 power/1 isValid accepted explicitly")
    host.power.saver=true;s.onDisplayChanged(17);await process_frame
    check(host.holder.surface.votes.size()==2 and host.holder.surface.votes.back()==[0.0,0],"real JNI integer 1 power releases high vote")
    s.close()
    reports.clear();host=Host.new();host.power.saver=2;host.holder.surface.valid=2;s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(reports==[60.0] and host.holder.surface.votes.is_empty(),"unrecognized integer flags never treated as true/false")
    s.close()
    host=Host.new();host.display.modes=[Mode.new(1080,2400,NAN)];s=Session.new()
    s.open(host,host,java,35,_report);await process_frame
    check(s.get("_last_modes_log")=="modes=1 matched=0 peak=0.000 fallback=current" and host.holder.surface.votes==[[60.0,0]],"no matching valid native mode is disclosed as current-rate fallback")
    s.close()
    _finish()
func _finish()->void:
    print("Stage6 Android boundary policy: %s/%s"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)
