extends Node
## Android-only, automatic rendering cadence. No UI, preference or change to
## the fixed physics clock. A Surface vote is not the selected screen rate.
const AndroidBridge:=preload("res://scripts/android_display_bridge.gd")
const FALLBACK:=60
const POWER_PROBE_SECONDS:=3.0
var backend
var _verify_timer:Timer
var _power_probe_timer:Timer
var _ready_for_display:=false
var _foreground:=false
var _paused:=false
var _unfocused:=false
var _epoch:=0
var _previous_engine_cap:=FALLBACK

static func render_cap(rate:float)->int:
    # Sanity-check a real nominal refresh rate, not a sensor or actual FPS.
    if not is_finite(rate) or rate<20.0 or rate>1000.0:return FALLBACK
    return roundi(rate)

func _ready()->void:
    process_mode=PROCESS_MODE_ALWAYS
    if backend==null:
        if OS.get_name()!="Android":return
        backend=AndroidBridge.new()
    # Native display switches can take a few seconds. One delayed readback
    # per foreground handles a late SurfaceView/OS callback independently of
    # the coarse power-policy probe below.
    _verify_timer=Timer.new()
    _verify_timer.name="VerifyDisplayOnce"
    _verify_timer.one_shot=true
    _verify_timer.ignore_time_scale=true
    _verify_timer.wait_time=4.0
    add_child(_verify_timer)
    _verify_timer.timeout.connect(func():
        if _ready_for_display and _foreground:backend.recheck()
    )
    # A power policy change need not change the physical display mode.
    # Read only PowerManager at a bounded foreground wall-time interval.
    # The native session samples the display/votes only when policy changes.
    _power_probe_timer=Timer.new()
    _power_probe_timer.name="ProbePowerPolicy"
    _power_probe_timer.one_shot=false
    _power_probe_timer.ignore_time_scale=true
    _power_probe_timer.wait_time=POWER_PROBE_SECONDS
    add_child(_power_probe_timer)
    _power_probe_timer.timeout.connect(func():
        if _ready_for_display and _foreground:backend.probe_power_policy()
    )
    _previous_engine_cap=Engine.max_fps
    _ready_for_display=true
    _sync()

func _sync()->void:
    if not _ready_for_display:return
    var next:=not _paused and not _unfocused
    if next==_foreground:return
    _epoch+=1
    _foreground=next
    Engine.max_fps=FALLBACK
    if _foreground:
        backend.start(_receive_rate.bind(_epoch))
        _verify_timer.start()
        _power_probe_timer.start()
    else:
        _verify_timer.stop()
        _power_probe_timer.stop()
        backend.stop()

func _receive_rate(rate:float,epoch:int)->void:
    if _ready_for_display and _foreground and epoch==_epoch and is_inside_tree():
        Engine.max_fps=render_cap(rate)

func _notification(what:int)->void:
    match what:
        NOTIFICATION_APPLICATION_FOCUS_OUT:_unfocused=true
        NOTIFICATION_APPLICATION_FOCUS_IN:_unfocused=false
        NOTIFICATION_APPLICATION_PAUSED:_paused=true
        NOTIFICATION_APPLICATION_RESUMED:_paused=false
        _:return
    _sync()

func _exit_tree()->void:
    if not _ready_for_display:return
    _ready_for_display=false
    _epoch+=1
    _verify_timer.stop()
    _power_probe_timer.stop()
    if _foreground:backend.stop()
    _foreground=false
    Engine.max_fps=_previous_engine_cap
