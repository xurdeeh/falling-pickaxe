extends RefCounted
## Short-lived, per-profile writer lease.
## Android uses a kernel-backed Java FileChannel lock (the empty lock file
## is persistent and must NEVER be unlinked; process death releases it).
## Desktop uses the existing atomic populated-directory lease. A live
## populated directory is never replaced, and ambiguous owners are retained.
const SUFFIX:=".write-lock"
const OWNER_PREFIX:="owner-"
var _lock_path:=""
var _owner_name:=""
var _candidate:=""
var failure:=""
# Java FileChannel's underlying OS lock can be process-wide. Never open a
# second channel for the same inode from another model in this JVM: closing
# that second descriptor could release a process-held record lock on Unix.
static var _android_registry_mutex:=Mutex.new()
static var _android_owner_paths:Dictionary={}
var _android_claimed:=false
var _android_file:Variant
var _android_channel:Variant
var _android_lease:Variant

func _absolute(profile_path:String)->String:
    return ProjectSettings.globalize_path(profile_path).simplify_path()+SUFFIX

func owns()->bool:
    if OS.get_name()=="Android":return _android_owns()
    return not _owner_name.is_empty() and FileAccess.file_exists(_lock_path.path_join(_owner_name))

func acquire(profile_path:String)->bool:
    failure=""
    if profile_path.is_empty():return false
    if OS.get_name()=="Android":return _acquire_android(profile_path)
    var canonical:=_absolute(profile_path)
    if owns():
        # A failed unlink may leave our live marker. This same owner can
        # retry safely; it must never reuse another profile's lease.
        if _lock_path==canonical:return true
        release()
        if owns():failure="io";return false
    _lock_path=canonical
    var pid:=OS.get_process_id()
    var token:=Crypto.new().generate_random_bytes(16).hex_encode()
    var marker:=OWNER_PREFIX+str(pid)+"-"+token
    _candidate=_lock_path+".claim-"+str(pid)+"-"+token
    if DirAccess.make_dir_absolute(_candidate)!=OK:
        failure="io";return false
    var path:=_candidate.path_join(marker)
    var f:=FileAccess.open(path,FileAccess.WRITE)
    if f==null:
        _clean_candidate(marker);failure="io";return false
    f.store_string(JSON.stringify(_identity(pid)));f.flush()
    var ok:=f.get_error()==OK
    f.close()
    if not ok:
        _clean_candidate(marker);failure="io";return false
    # Another contender may acquire the lock between a retirement and our
    # next rename. Only retry the same atomic rename, never remove a live
    # marker or replace a populated directory.
    for attempt in range(3):
        if DirAccess.rename_absolute(_candidate,_lock_path)==OK:
            _candidate=""
            _owner_name=marker
            if owns():return true
            failure="ambiguous";return false
        if not _retire_proven_dead():break
    _clean_candidate(marker)
    failure="busy" if DirAccess.dir_exists_absolute(_lock_path) or FileAccess.file_exists(_lock_path) else "io"
    return false

func _clean_candidate(marker:String)->void:
    if _candidate.is_empty():return
    if FileAccess.file_exists(_candidate.path_join(marker)):
        DirAccess.remove_absolute(_candidate.path_join(marker))
    DirAccess.remove_absolute(_candidate)
    _candidate=""

func release()->void:
    if OS.get_name()=="Android":
        if not _close_android():failure="io"
        return
    if not _owner_name.is_empty() and FileAccess.file_exists(_lock_path.path_join(_owner_name)):
        # Remove exactly our marker, then the now-empty directory. If a
        # contender has already installed a new populated lock, rmdir fails.
        if DirAccess.remove_absolute(_lock_path.path_join(_owner_name))!=OK:
            # Keep this exact nonce so the same model can retry rather than
            # deadlocking against its own live PID on a transient unlink error.
            failure="io";return
        DirAccess.remove_absolute(_lock_path)
    _owner_name="";_lock_path=""

# The Android kernel owns the lock, not a persisted PID/timeout. Godot's
# Android FileAccess does not expose /proc, so use the public Java file API.
# The path remains present after close: removing a locked inode is unsafe.
func _android_java()->Object:
    if not Engine.has_singleton("JavaClassWrapper"):return null
    return Engine.get_singleton("JavaClassWrapper")

func _claim_android_path(path:String)->bool:
    if _android_claimed:return false
    _android_registry_mutex.lock()
    var free:=not _android_owner_paths.has(path)
    if free:_android_owner_paths[path]=get_instance_id()
    _android_registry_mutex.unlock()
    if free:
        _lock_path=path
        _android_claimed=true
    return free

func _drop_android_claim()->void:
    if _android_claimed:
        _android_registry_mutex.lock()
        if _android_owner_paths.get(_lock_path,-1)==get_instance_id():
            _android_owner_paths.erase(_lock_path)
        _android_registry_mutex.unlock()
    _android_claimed=false
    _lock_path=""

# The JNI wrapper may expose Java booleans as bool or an exact int 0/1.
# Reject other/unknown variants; do not infer valid ownership from truthiness.
func _android_flag(value:Variant,expected:bool)->bool:
    return (typeof(value)==TYPE_BOOL and value==expected) or (typeof(value)==TYPE_INT and value==int(expected))

func _android_owns()->bool:
    if not _android_claimed or _android_lease==null:return false
    var java:=_android_java()
    if java==null:return false
    var valid:Variant=_android_lease.isValid()
    return java.get_exception()==null and _android_flag(valid,true)

func _acquire_android(profile_path:String)->bool:
    var canonical:=_absolute(profile_path)
    if _android_claimed:
        if _lock_path==canonical and _android_owns():return true
        if not _close_android():
            failure="io";return false
    # A private unreleased development build used a directory at this
    # path. Never remove an unknown directory or replace a possible live
    # older owner. 0.5.25 user profiles did not contain such lock markers.
    if DirAccess.dir_exists_absolute(canonical):
        failure="busy";return false
    if not _claim_android_path(canonical):
        failure="busy";return false
    var java:=_android_java()
    if java==null:
        _drop_android_claim();failure="io";return false
    var raf:Variant=java.wrap("java.io.RandomAccessFile")
    var exception:Variant=java.get_exception()
    if raf==null or exception!=null:
        _drop_android_claim();failure="io";return false
    _android_file=raf.RandomAccessFile(canonical,"rw")
    exception=java.get_exception()
    if _android_file==null or exception!=null:
        _close_android();failure="io";return false
    _android_channel=_android_file.getChannel()
    exception=java.get_exception()
    if _android_channel==null or exception!=null:
        _close_android();failure="io";return false
    _android_lease=_android_channel.tryLock(0,1,false)
    exception=java.get_exception()
    if _android_lease==null or exception!=null:
        # Null is ordinary contention. An unrecognized exception cannot
        # establish ownership; close our handles and fail closed.
        var reason:="busy" if exception==null else "io"
        _close_android();failure=reason;return false
    if not _android_owns():
        _close_android();failure="io";return false
    return true

func _close_android()->bool:
    if not _android_claimed:return true
    if _android_file==null and _android_channel==null and _android_lease==null:
        _drop_android_claim();return true
    var java:=_android_java()
    if java==null:return false
    if _android_lease!=null and _android_owns():
        _android_lease.release()
        # Even if release throws, a successfully closed channel releases
        # its locks. Do not drop the same-JVM claim until closure is proved.
        java.get_exception()
    if _android_channel!=null:
        _android_channel.close()
        java.get_exception()
        var channel_open:Variant=_android_channel.isOpen()
        if java.get_exception()!=null or not _android_flag(channel_open,false):return false
    if _android_file!=null:
        _android_file.close()
        if java.get_exception()!=null and _android_channel==null:return false
        # Closing the RandomAccessFile's associated channel closes its
        # underlying file descriptor; a redundant file.close is harmless.
    if _android_lease!=null:
        var still_valid:Variant=_android_lease.isValid()
        if java.get_exception()!=null or not _android_flag(still_valid,false):return false
    _android_lease=null;_android_channel=null;_android_file=null
    _drop_android_claim()
    return true

func _retire_proven_dead()->bool:
    if not DirAccess.dir_exists_absolute(_lock_path):
        return not FileAccess.file_exists(_lock_path)
    var files:=DirAccess.get_files_at(_lock_path)
    var dirs:=DirAccess.get_directories_at(_lock_path)
    if not dirs.is_empty():return false
    if files.is_empty():
        # Empty is a release/crash after unlinking a marker; atomic rmdir
        # cannot remove a concurrently installed nonempty lock.
        DirAccess.remove_absolute(_lock_path)
        return true
    if files.size()!=1:return false
    var marker:=String(files[0])
    var parts:=marker.split("-",false)
    if parts.size()!=3 or parts[0]!="owner" or not parts[1].is_valid_int() or not _hex_token(parts[2]):return false
    var pid:=int(parts[1])
    if pid<=0 or pid>2147483647:return false
    if pid==OS.get_process_id() and OS.get_name()=="Windows":return false
    var path:=_lock_path.path_join(marker)
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>2048:return false
    var raw:Variant=JSON.parse_string(f.get_as_text())
    f.close()
    if not raw is Dictionary or not raw.has("pid") or not raw.has("platform"):return false
    if typeof(raw.pid) not in [TYPE_INT,TYPE_FLOAT] or raw.pid!=pid:return false
    if not _proven_dead(raw,pid):return false
    # Multiple reapers may see the same dead marker. Only unlink the exact
    # nonce we inspected; a new writer uses a different, nonempty directory.
    if DirAccess.remove_absolute(path)==OK:DirAccess.remove_absolute(_lock_path)
    return true

func _hex_token(token:String)->bool:
    if token.length()!=32:return false
    for ch in token:
        if ch not in "0123456789abcdef":return false
    return true

func _line(path:String)->String:
    var f:=FileAccess.open(path,FileAccess.READ)
    return f.get_line().strip_edges() if f!=null else ""

func _proc_uid()->String:
    var f:=FileAccess.open("/proc/self/status",FileAccess.READ)
    if f==null:return ""
    for i in range(128):
        var line:=f.get_line()
        if line.begins_with("Uid:"):
            var uids:=line.substr(4).strip_edges().replace("\t"," ").split(" ",false)
            return uids[0] if not uids.is_empty() and uids[0].is_valid_int() else ""
        if f.eof_reached():break
    return ""

func _proc_namespace()->String:
    var d:=DirAccess.open("/proc/self/ns")
    return d.read_link("pid") if d!=null else ""

func _proc_stat(pid:int)->Dictionary:
    var folder:="/proc/%d"%pid
    var f:=FileAccess.open(folder.path_join("stat"),FileAccess.READ)
    var err:=FileAccess.get_open_error()
    if f==null:
        # ENOENT plus absent proc directory. Permission/open errors are
        # ambiguous and must never be treated as proof of owner death.
        return {"kind":"absent"} if err==ERR_FILE_NOT_FOUND and not DirAccess.dir_exists_absolute(folder) else {"kind":"unknown"}
    var line:=f.get_line()
    var end:=line.rfind(")")
    if end<0:return {"kind":"unknown"}
    var tail:=line.substr(end+2).split(" ",false)
    if tail.size()<20 or not tail[19].is_valid_int():return {"kind":"unknown"}
    return {"kind":"present","start":tail[19],"state":tail[0]}

func _identity(pid:int)->Dictionary:
    var platform:=OS.get_name()
    var out:Dictionary={"pid":pid,"platform":platform}
    if platform=="Linux":
        var stat:=_proc_stat(pid)
        out.uid=_proc_uid()
        out["namespace"]=_proc_namespace()
        out.boot=_line("/proc/sys/kernel/random/boot_id")
        out.start=String(stat.get("start",""))
    return out

func _windows_pid_absent(pid:int)->bool:
    # OS.is_process_running works on Windows (Unix's implementation is
    # child-only). False may also mean permission denied. Corroborate with
    # the system process list, and fail closed on missing/invalid output.
    if OS.is_process_running(pid):return false
    var sysroot:=OS.get_environment("SystemRoot")
    if sysroot.is_empty():return false
    var exe:=sysroot.path_join("System32/tasklist.exe")
    if not FileAccess.file_exists(exe):return false
    var output:Array=[]
    if OS.execute(exe,["/FO","CSV","/NH"],output,true)!=0 or output.is_empty():return false
    var self_seen:=false
    for line in String(output[0]).split("\n",false):
        var row:=line.strip_edges()
        if row.is_empty():continue
        if not row.begins_with("\""):return false
        var fields:=row.split("\",\"",false)
        if fields.size()<2 or not fields[1].is_valid_int():return false
        var found:=int(fields[1])
        if found==pid:return false
        if found==OS.get_process_id():self_seen=true
    return self_seen

func _proven_dead(owner:Dictionary,pid:int)->bool:
    var platform:=OS.get_name()
    if owner.get("platform")!=platform:return false
    if platform=="Windows":return _windows_pid_absent(pid)
    if platform!="Linux":return false
    var us:=_identity(OS.get_process_id())
    var uid:Variant=owner.get("uid")
    var ns:Variant=owner.get("namespace")
    var start:Variant=owner.get("start")
    var boot:Variant=owner.get("boot")
    if typeof(uid)!=TYPE_STRING or uid.is_empty() or uid!=us.uid or typeof(start)!=TYPE_STRING or not start.is_valid_int() or us.start.is_empty():return false
    if typeof(boot)==TYPE_STRING and not boot.is_empty() and not us.boot.is_empty() and boot!=us.boot:return true
    # Same desktop user + same PID namespace. An ambiguous identity is
    # never sufficient proof of process death.
    if typeof(ns)!=TYPE_STRING or ns.is_empty() or ns!=us.get("namespace"):return false
    var stat:=_proc_stat(pid)
    if stat.kind=="absent":return true
    if stat.kind!="present":return false
    # A different kernel start tick proves PID reuse, not a live owner.
    return stat.start!=start or stat.state=="Z"
