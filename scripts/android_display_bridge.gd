extends RefCounted
## Uses the AndroidRuntime already included in the exact export template.
## UI-thread-only native session, main-thread-only Engine/scene changes.
const Session:=preload("res://scripts/android_display_session.gd")
var _runtime
var _java
var _activity
var _context
var _sdk:=0
var _session

func _init()->void:
    if OS.get_name()!="Android" or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):return
    _runtime=Engine.get_singleton("AndroidRuntime")
    _java=Engine.get_singleton("JavaClassWrapper")
    if _runtime==null or _java==null:return
    var version=_java.wrap("android.os.Build$VERSION")
    if version==null or _java.get_exception()!=null:return
    _sdk=int(version.SDK_INT)
    _activity=_runtime.getActivity()
    _context=_runtime.getApplicationContext()

func start(report:Callable)->void:
    if _activity==null or _context==null or _sdk<24 or _session!=null:return
    # Strong local captures keep this session alive through queued UI work.
    var session:=Session.new()
    _session=session
    var activity=_activity
    var context=_context
    var java=_java
    var sdk:=_sdk
    var task:=func():session.open(activity,context,java,sdk,report)
    _activity.runOnUiThread(_runtime.createRunnableFromGodotCallable(task))

func recheck()->void:
    if _session==null:return
    var session=_session
    var task:=func():session.recheck()
    _activity.runOnUiThread(_runtime.createRunnableFromGodotCallable(task))

func probe_power_policy()->void:
    if _session==null:return
    # Capture this exact foreground session; a queued task cannot read or
    # modify a later generation. The closed session also ignores the probe.
    var session=_session
    var task:=func():session.probe_power_policy()
    _activity.runOnUiThread(_runtime.createRunnableFromGodotCallable(task))

func stop()->void:
    if _session==null:return
    var session=_session
    _session=null
    var task:=func():session.close()
    _activity.runOnUiThread(_runtime.createRunnableFromGodotCallable(task))
