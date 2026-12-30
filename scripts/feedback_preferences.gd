extends RefCounted
## Separate local preferences; never reads/writes progression. An empty path
## is an explicitly isolated, in-memory test profile.
const VERSION:=2
const LEVELS:={"music":100,"ambience":100,"effects":100}
const MAX_BYTES:=1024
const DEFAULTS:Dictionary={"sound":true,"vibration":true}
var _path:String
var _state:Dictionary=DEFAULTS.merged(LEVELS)

func _init(path:String="user://feedback.json")->void:
    _path=path
    if not path.is_empty():
        var saved:Dictionary=_read(path)
        if not saved.is_empty():_state=saved

func snapshot()->Dictionary:return {"sound":_state.sound,"vibration":_state.vibration}

func levels()->Dictionary:
    return {"music":_state.music,"ambience":_state.ambience,"effects":_state.effects}

func gain_db(kind:String)->float:
    var level:int=_state[kind]
    return linear_to_db(level/100.0) if level>0 else -100.0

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
        result.protected=integral and v!=1 and v!=VERSION
    return result

func _read(path:String)->Dictionary:
    var raw:Variant=_read_source(path).raw
    if not raw is Dictionary or not raw.has_all(["version","sound","vibration"]):return {}
    if typeof(raw.version) not in [TYPE_INT,TYPE_FLOAT] or (raw.version!=1 and raw.version!=VERSION):return {}
    if typeof(raw.sound)!=TYPE_BOOL or typeof(raw.vibration)!=TYPE_BOOL:return {}
    var state:Dictionary={"sound":raw.sound,"vibration":raw.vibration}
    if raw.version==1:return state.merged(LEVELS) if raw.size()==3 else {}
    if raw.size()!=6:return {}
    for key in LEVELS:
        var value:Variant=raw.get(key)
        if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or value<0 or value>100 or value!=floor(value):return {}
        state[key]=int(value)
    return state

func set_enabled(kind:String,enabled:bool)->bool:
    if not DEFAULTS.has(kind):return false
    return _save_preference(kind,enabled)

func set_level(kind:String,level:int)->bool:
    if not LEVELS.has(kind) or level<0 or level>100:return false
    return _save_preference(kind,level)

func _save_preference(kind:String,value:Variant)->bool:
    if _path.is_empty():
        _state[kind]=value
        return true
    var lease=preload("res://scripts/profile_write_lock.gd").new()
    if not lease.acquire(_path):return false
    var ok:=_write_change(kind,value)
    lease.release()
    return ok

func _write_change(kind:String,value:Variant)->bool:
    var current:=_read(_path)
    var next:Dictionary=_state.duplicate() if current.is_empty() else current
    next[kind]=value
    if not _path.is_empty():
        if _read_source(_path).protected:return false
        var temp:=_path+".tmp"
        var f:=FileAccess.open(temp,FileAccess.WRITE)
        if f==null:return false
        f.store_string(JSON.stringify(next.merged({"version":VERSION})))
        f.flush()
        var ok:=f.get_error()==OK
        f.close()
        if not ok or _read(temp)!=next:return false
        # Replace on same filesystem; only update the live value on success.
        if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(_path))!=OK:return false
    _state=next
    return true
