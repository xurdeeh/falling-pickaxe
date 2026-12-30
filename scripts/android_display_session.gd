extends RefCounted
## Non-forcing frame-rate vote on Godot's actual game SurfaceView. All
## Android callbacks below are registered on the UI looper. No frame polling,
## hidden settings, forced display mode, extra permissions or new dependencies.
var _activity
var _java
var _power
var _manager
var _holder
var _display_listener
var _surface_listener
var _sdk:=0
var _display_id:=-1
var _report:=Callable()
var _last_report:=-1.0
var _last_selected:=-1.0
var _last_power_saver:=-2 # unsampled; -1 is an unknown native value
var _hint_key:=Vector3i(-1,-1,-1)
var _cached_max:=0.0
var _last_modes_log:=""
var _last_vote:=-1.0
var _active:=false

func _has(obj,key:StringName)->bool:
    return obj!=null and obj.has_java_method(key)

func _read0(obj,key:StringName):
    if not _has(obj,key):return null
    var value=obj.call(key)
    if _java.get_exception()!=null:return null
    return value

func _read1(obj,key:StringName,arg):
    if not _has(obj,key):return null
    var value=obj.call(key,arg)
    if _java.get_exception()!=null:return null
    return value

func open(activity,context,java,sdk:int,report:Callable)->void:
    _activity=activity;_java=java;_sdk=sdk;_report=report;_active=true
    _power=_read1(context,"getSystemService","power")
    _manager=_read1(context,"getSystemService","display")
    if _has(_manager,"registerDisplayListener"):
        _display_listener=_java.create_proxy(self,PackedStringArray(["android.hardware.display.DisplayManager$DisplayListener"]))
        if _display_listener!=null and _java.get_exception()==null:
            var registered:=false
            if _sdk>=36:
                var executor=_read0(context,"getMainExecutor")
                if executor!=null:
                    # API 36 public flags ADDED | REMOVED | CHANGED | REFRESH_RATE.
                    _manager.registerDisplayListener(executor,15,_display_listener)
                    registered=_java.get_exception()==null
            if not registered:
                _manager.registerDisplayListener(_display_listener,null)
                if _java.get_exception()!=null:_display_listener=null
    _bind_surface()
    _sample()

func _bind_surface()->void:
    if _sdk<30 or _holder!=null:return
    var gd=_read0(_activity,"getGodot")
    var render_view=_read0(gd,"getRenderView")
    var view=_read0(render_view,"getView")
    _holder=_read0(view,"getHolder")
    if _has(_holder,"addCallback"):
        _surface_listener=_java.create_proxy(self,PackedStringArray(["android.view.SurfaceHolder$Callback"]))
        if _surface_listener!=null and _java.get_exception()==null:
            _holder.addCallback(_surface_listener)
            if _java.get_exception()!=null:_surface_listener=null

func recheck()->void:
    if not _active:return
    _bind_surface()
    _sample()

func probe_power_policy()->void:
    if not _active:return
    var power_saver:=_java_flag(_read0(_power,"isPowerSaveMode"))
    if power_saver==_last_power_saver:return
    # The OS may keep the same physical mode and not emit DisplayListener
    # on saver OFF. Recover the non-forcing vote on this policy transition.
    _bind_surface()
    _sample(power_saver)

func _display():
    if _sdk>=30:
        var d=_read0(_activity,"getDisplay")
        if d!=null:return d
    return _read0(_read0(_activity,"getWindowManager"),"getDefaultDisplay")

# Godot 4.8 Android's JNI reflected methods can return Java boolean as
# Variant INT. Accept *only* the actual 0/1 encodings or a Godot bool.
static func _java_flag(value)->int:
    match typeof(value):
        TYPE_BOOL:return 1 if value else 0
        TYPE_INT:
            if value==0 or value==1:return int(value)
    return -1

static func _valid_hz(value)->bool:
    return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(value)) and float(value)>=20.0 and float(value)<=1000.0

func _log_modes(total:int,matched:int,peak:float)->void:
    if not OS.is_debug_build():return
    var msg:="modes=%d matched=%d peak=%.3f"%[total,matched,peak]
    if matched==0:msg+=" fallback=current"
    if msg!=_last_modes_log:
        _last_modes_log=msg
        print("FP_DISPLAY ",msg)

func _max_hint(display,selected:float)->float:
    var current=_read0(display,"getMode")
    var width=_read0(current,"getPhysicalWidth")
    var height=_read0(current,"getPhysicalHeight")
    if typeof(width)!=TYPE_INT or typeof(height)!=TYPE_INT or width<1 or height<1:
        _log_modes(-1,0,0.0);return selected
    var key:=Vector3i(_display_id,int(width),int(height))
    if _hint_key==key and _cached_max>0.0:return maxf(_cached_max,selected)
    var modes=_read0(display,"getSupportedModes")
    if not modes is Array:
        _log_modes(-1,0,0.0);return selected
    var highest:=0.0;var matched:=0
    for mode in modes:
        if _read0(mode,"getPhysicalWidth")!=width or _read0(mode,"getPhysicalHeight")!=height:continue
        var rate=_read0(mode,"getRefreshRate")
        if _valid_hz(rate):
            matched+=1;highest=maxf(highest,float(rate))
    _log_modes(modes.size(),matched,highest)
    _hint_key=key;_cached_max=highest
    return maxf(highest,selected)

func _publish(rate:float)->void:
    if is_equal_approx(rate,_last_report):return
    _last_report=rate
    if _report.is_valid():_report.call_deferred(rate)

func _sample(power_saver:int=-2)->void:
    if not _active:return
    var d=_display()
    var id=_read0(d,"getDisplayId")
    _display_id=int(id) if typeof(id)==TYPE_INT else -1
    var rate=_read0(d,"getRefreshRate")
    if power_saver==-2:power_saver=_java_flag(_read0(_power,"isPowerSaveMode"))
    var selected:=float(rate) if _valid_hz(rate) else 60.0
    var cap_rate:=minf(selected,60.0) if power_saver==1 else selected
    if OS.is_debug_build() and (power_saver!=_last_power_saver or roundi(selected)!=roundi(_last_selected) or roundi(cap_rate)!=roundi(_last_report)):
        print("FP_DISPLAY selected=",selected," cap=",roundi(cap_rate)," saver=",power_saver==1)
    _last_selected=selected
    _last_power_saver=power_saver
    _publish(cap_rate)
    if _sdk<30 or _holder==null:return
    # Android 15+ may keep games at 60 until an app supplies a vote.
    # This is not a request to change resolution or an override of system
    # policy. If the OS stays at 60, the engine also stays at 60.
    var hint:=_max_hint(d,selected) if power_saver==0 and _valid_hz(rate) else 0.0
    _vote(hint,selected)

func _vote(hz:float,selected:float)->void:
    if is_equal_approx(hz,_last_vote) or _holder==null:return
    var surface=_read0(_holder,"getSurface")
    if _java_flag(_read0(surface,"isValid"))!=1 or not _has(surface,"setFrameRate"):return
    # Two-argument API 30, FRAME_RATE_COMPATIBILITY_DEFAULT. No ALWAYS or
    # preferredDisplayModeId: OS/user/game/battery policy remains authoritative.
    surface.setFrameRate(float(hz),0)
    if _java.get_exception()!=null:return
    _last_vote=hz
    if OS.is_debug_build():print("FP_DISPLAY request=",hz," submitted=true selected=",selected)

func _is_host_display(id:int)->bool:
    return id==_display_id or _display_id<0 or _read0(_display(),"getDisplayId")==id

func onDisplayAdded(id:int)->void:
    if _active and _is_host_display(id):
        _hint_key=Vector3i(-1,-1,-1)
        _sample()

func onDisplayRemoved(id:int)->void:
    if _active and id==_display_id:
        _hint_key=Vector3i(-1,-1,-1)
        _sample()

func onDisplayChanged(id:int)->void:
    if _active and _is_host_display(id):_sample()

func surfaceCreated(_created_holder)->void:
    if not _active:return
    _last_vote=-1.0
    _sample()

func surfaceChanged(_changed_holder,_format:int,_width:int,_height:int)->void:
    if _active:_sample()

func surfaceDestroyed(_destroyed_holder)->void:
    if _active:_last_vote=-1.0

func close()->void:
    if not _active:return
    _active=false
    if _last_vote>0.0:_vote(0.0,_last_report)
    if _surface_listener!=null:_read1(_holder,"removeCallback",_surface_listener)
    if _display_listener!=null:_read1(_manager,"unregisterDisplayListener",_display_listener)
    _display_listener=null;_surface_listener=null;_holder=null;_manager=null
    _power=null;_activity=null;_java=null;_report=Callable()
