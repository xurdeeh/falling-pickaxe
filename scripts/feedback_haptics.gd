extends RefCounted
## Native haptics only on Android. No external plugin, no device setting
## writes, no bypass flags. The game router bounds duration and frequency.
var _runtime
var _java
var _activity
var _vibrator
var _constants
var _settings_system
var _resolver
var _amplitude_control:=false
var _sdk:=0
var _permission:=false
var _generation:=0

func _init()->void:
    if OS.get_name()!="Android" or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):return
    _runtime=Engine.get_singleton("AndroidRuntime")
    _java=Engine.get_singleton("JavaClassWrapper")
    if _runtime==null or _java==null:return
    _activity=_runtime.getActivity()
    var context=_runtime.getApplicationContext()
    if _activity==null or context==null:return
    var version=_java.wrap("android.os.Build$VERSION")
    if version==null:return
    _sdk=int(version.SDK_INT)
    _constants=_java.wrap("android.view.HapticFeedbackConstants")
    # These probes are optional: the engine itself obtains its Android
    # vibrator service and validates VIBRATE. A failed Java reflection probe
    # must not suppress the built-in gameplay API. Keep the service only
    # for optional amplitude capability and immediate cancellation.
    var permission_value=context.checkSelfPermission("android.permission.VIBRATE")
    _permission=typeof(permission_value)==TYPE_INT and permission_value==0 and _java.get_exception()==null
    _vibrator=context.getSystemService("vibrator")
    if _java.get_exception()!=null:_vibrator=null
    _amplitude_control=_probe_amplitude_control()
    _settings_system=_java.wrap("android.provider.Settings$System")
    _resolver=context.getContentResolver()
    if _java.get_exception()!=null:_resolver=null

# JNI jboolean is int 0/1 on some Godot Android bridges. Never treat
# arbitrary truthy values or a failed optional probe as a device capability.
func _probe_amplitude_control()->bool:
    if _sdk<26 or _java==null or _vibrator==null or not _vibrator.has_java_method("hasAmplitudeControl"):return false
    var value=_vibrator.hasAmplitudeControl()
    if _java.get_exception()!=null:return false
    return (typeof(value)==TYPE_BOOL and value) or (typeof(value)==TYPE_INT and value==1)

func play_ui(kind:String)->bool:
    if _activity==null or _runtime==null or _constants==null:return false
    # Native View feedback uses the system touch settings, SDK fallback and
    # actuator-specific effect. No FLAG_IGNORE_GLOBAL_SETTING or permissions.
    var confirmation:=kind in ["craft","upgrade","equip","world"]
    var effect_id:int=int(_constants.CONFIRM) if confirmation and _sdk>=30 else int(_constants.VIRTUAL_KEY)
    var generation:=_generation
    var task:=func():
        if generation!=_generation or _activity==null:return
        var window=_activity.getWindow()
        if window==null:return
        var view=window.getDecorView()
        if view!=null:view.performHapticFeedback(effect_id)
    _activity.runOnUiThread(_runtime.createRunnableFromGodotCallable(task))
    # True means dispatched; OS settings/hardware may still suppress it.
    return true

# Hardware boundary kept narrow so routing and policy can be tested without
# pretending the Linux runner has an Android motor.
func _android_platform()->bool:return OS.get_name()=="Android"

func _read_touch_setting()->int:
    if _java==null or _settings_system==null or _resolver==null:return -1
    # Read-only compatibility check for explicit touch feedback OFF. Missing
    # or inaccessible OEM settings remain unknown, not an automatic mute.
    # The native Android service retains authority over vibration policy.
    var value=_settings_system.getInt(_resolver,"haptic_feedback_enabled",-1)
    if _java.get_exception()!=null or typeof(value)!=TYPE_INT:return -1
    return int(value)

func _device_supports_amplitude()->bool:return _amplitude_control

func _dispatch_game_pulse(duration_ms:int,amplitude:float)->void:
    Input.vibrate_handheld(duration_ms,amplitude)

func play_game(_kind:String,duration_ms:int,amplitude:float)->bool:
    if not _android_platform() or duration_ms<=0 or not is_finite(amplitude) or amplitude<=0.0:return false
    if _read_touch_setting()==0:return false
    # Godot 4.8's native bridge calls Android's Vibrator directly. No
    # reflected nested Builder, no overloaded attribute call, no bypass
    # flags, no second fallback that could double a pulse. Devices without
    # confirmed amplitude control get their own default strength.
    var strength:=clampf(amplitude,0.0,1.0) if _device_supports_amplitude() else -1.0
    _dispatch_game_pulse(clampi(duration_ms,1,65),strength)
    # The API is void: true means submitted, not actuator confirmed.
    return true

func cancel()->void:
    # Invalidate any UI task that was submitted before suspend/reset/off.
    _generation+=1
    if _vibrator!=null and _permission:_vibrator.cancel()
