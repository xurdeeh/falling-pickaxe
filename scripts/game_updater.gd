extends Node
## One long-lived node owned by the game. Only MAIN MENU calls set_menu_visible(true).
## This script neither draws controls nor changes saves. Network and package verification
## run on a serial Android worker. Non-Android builds and missing templates fail closed.
signal changed

const EMPTY := {"state":"idle","version":"","notes":"","size_bytes":0,"received_bytes":0,"reason":""}
var _view: Dictionary = EMPTY.duplicate()
var _menu := false
var _foreground := true
var _clock := 0.0
var _java: Variant
var _bridge: Variant
var _activity: Variant
var _tried_bind := false

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)

func _bind() -> bool:
    if _bridge != null: return true
    if _tried_bind: return false
    _tried_bind = true
    if OS.get_name() != "Android" or not Engine.has_singleton("JavaClassWrapper") or not Engine.has_singleton("AndroidRuntime"):
        return false
    _java = Engine.get_singleton("JavaClassWrapper")
    var runtime: Variant = Engine.get_singleton("AndroidRuntime")
    _activity = runtime.getActivity()
    if _activity == null: return false
    _bridge = _java.wrap("game.update.GameUpdater")
    if _java.get_exception() != null:
        _bridge = null
    return _bridge != null

func set_menu_visible(visible_now: bool) -> void:
    if _menu == visible_now: return
    _menu = visible_now
    _visibility()

func _visibility() -> void:
    var safe := _menu and _foreground
    if _bridge == null and (not safe or not _bind()): return
    _bridge.menu(_activity, safe)
    if _java.get_exception() != null: return
    if not safe:
        set_process(false)
        return
    _refresh()

func snapshot() -> Dictionary:
    return _view.duplicate()

func _refresh() -> void:
    if _bridge == null: return
    var raw: Variant = _bridge.view()
    if _java.get_exception() != null or not raw is String: return
    var next: Variant = JSON.parse_string(raw)
    if not next is Dictionary or not next.has_all(EMPTY.keys()): return
    next["size_bytes"] = int(next["size_bytes"])
    next["received_bytes"] = int(next["received_bytes"])
    if next != _view:
        _view = next
        changed.emit()
    set_process(_menu and _foreground and _view.state in ["checking","downloading","verifying","permission","installing"])

func _process(delta: float) -> void:
    _clock += delta
    if _clock >= 0.12:
        _clock = 0.0
        _refresh()

func request_download() -> bool:
    if not _safe() or _view.state not in ["available","error"]: return false
    _bridge.download()
    _refresh()
    return true

func cancel_download() -> void:
    if not _safe() or _view.state not in ["downloading","verifying"]: return
    _bridge.cancel()
    _refresh()

func request_install() -> bool:
    if not _safe() or _view.state not in ["ready","permission"]: return false
    _bridge.install()
    _refresh()
    return true

func dismiss() -> void:
    if not _safe() or _view.state not in ["available","ready","permission","error"]: return
    _bridge.dismiss()
    _refresh()

func _safe() -> bool:
    return _menu and _foreground and _bridge != null

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_PAUSED:
        _foreground = false
        _visibility()
    elif what == NOTIFICATION_APPLICATION_RESUMED:
        _foreground = true
        if _bridge != null: _bridge.returned()
        _visibility()

func _exit_tree() -> void:
    if _bridge != null: _bridge.menu(_activity, false)
    set_process(false)
