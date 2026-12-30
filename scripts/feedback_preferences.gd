extends RefCounted
## Separate local preferences; never reads/writes progression. An empty path
## is an explicitly isolated, in-memory test profile.
const VERSION:=1
const MAX_BYTES:=1024
const DEFAULTS:Dictionary={"sound":true,"vibration":true}
var _path:String
var _state:Dictionary=DEFAULTS.duplicate()

func _init(path:String="user://feedback.json")->void:
    _path=path
    if not path.is_empty():
        var saved:Dictionary=_read(path)
        if not saved.is_empty():_state=saved

func snapshot()->Dictionary:return _state.duplicate()

# Unsupported or unreadable preferences still use this build's local defaults,
# but cannot be replaced by an older build when the player taps a toggle.
func _read_source(path:String)->Dictionary:
    var result:={"raw":null,"protected":false}
    if not FileAccess.file_exists(path):return result
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>MAX_BYTES:result.protected=true;return result
    var payload:=f.get_as_text()
    if f.get_error() not in [OK,ERR_FILE_EOF]:result.protected=true;return result
    var json:=JSON.new()
    if json.parse(payload)!=OK:return result
    var raw:Variant=json.data
    result.raw=raw
    if raw is Dictionary:
        var v:Variant=raw.get("version")
        var integral:bool=typeof(v)==TYPE_INT or (typeof(v)==TYPE_FLOAT and is_finite(v) and v==floor(v))
        result.protected=integral and v!=VERSION
    return result

func _read(path:String)->Dictionary:
    var raw:Variant=_read_source(path).raw
    if not raw is Dictionary or raw.size()!=3 or not raw.has_all(["version","sound","vibration"]):return {}
    if typeof(raw.version) not in [TYPE_INT,TYPE_FLOAT] or raw.version!=VERSION:return {}
    if typeof(raw.sound)!=TYPE_BOOL or typeof(raw.vibration)!=TYPE_BOOL:return {}
    return {"sound":raw.sound,"vibration":raw.vibration}

func set_enabled(kind:String,enabled:bool)->bool:
    if not DEFAULTS.has(kind):return false
    if _path.is_empty():
        _state[kind]=enabled
        return true
    var lease=preload("res://scripts/profile_write_lock.gd").new()
    if not lease.acquire(_path):return false
    var ok:=_write_change(kind,enabled)
    lease.release()
    return ok

func _write_change(kind:String,enabled:bool)->bool:
    var current:=_read(_path)
    var next:Dictionary=snapshot() if current.is_empty() else current
    next[kind]=enabled
    if not _path.is_empty():
        if _read_source(_path).protected:return false
        var temp:=_path+".tmp"
        var f:=FileAccess.open(temp,FileAccess.WRITE)
        if f==null:return false
        f.store_string(JSON.stringify({"version":VERSION,"sound":next.sound,"vibration":next.vibration}))
        f.flush()
        var ok:=f.get_error()==OK
        f.close()
        if not ok or _read(temp)!=next:return false
        # Replace on same filesystem; only update the live value on success.
        if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(_path))!=OK:return false
    _state=next
    return true
