extends SceneTree
# Diagnostic process roles for the separate shell race/crash harness.
# Only operates on an explicitly named test profile in user://.
const P=preload("res://scripts/progression.gd")
const L=preload("res://scripts/profile_write_lock.gd")
class CrashCut extends "res://scripts/progression.gd":
    var cut_point:=""
    var marker:=""
    func hold()->void:
        var f:=FileAccess.open(marker,FileAccess.WRITE);assert(f);f.store_string(str(OS.get_process_id()));f.flush();f.close()
        # The harness kills exactly this process. No production hook.
        OS.delay_msec(30000)
    func _stage_file(path:String,data:Dictionary)->bool:
        if cut_point=="before_primary" and path==_path+".tmp":hold()
        return super._stage_file(path,data)
    func _clear_settlement_file()->void:
        if cut_point=="after_primary":hold()
        super._clear_settlement_file()
func _initialize()->void:_run.call_deferred()
func mark(path:String)->void:
    var f:=FileAccess.open(path,FileAccess.WRITE);assert(f);f.store_string(str(OS.get_process_id()));f.close()
func earn(p,n:int,depth:int)->bool:
    var r:Dictionary=p.begin_run()
    if r.is_empty():return false
    for i in n:assert(p.record_block("stone",r.token))
    return p.finish_run(depth,false,r.token)
func _run()->void:
    var role:=OS.get_environment("WRITER_ROLE")
    var label:=OS.get_environment("WRITER_LABEL")
    var root_:String=OS.get_environment("WRITER_MARKERS")
    var path:="user://writer-process-"+label+".json"
    var tag:=OS.get_environment("WRITER_TAG")
    if role=="init":
        var p=P.new(path);assert(earn(p,5,8));print("INIT ",JSON.stringify(p.snapshot().tool_records))
        quit();return
    if role=="race":
        var p=P.new(path)
        var initial:=p.snapshot()
        mark(root_.path_join(tag+".ready"))
        var until:=Time.get_ticks_msec()+10000
        while not FileAccess.file_exists(root_.path_join("go")) and Time.get_ticks_msec()<until:OS.delay_msec(10)
        var r:Dictionary={}
        until=Time.get_ticks_msec()+10000
        while Time.get_ticks_msec()<until and not p.profile_blocked():
            r=p.begin_run()
            if not r.is_empty():break
            OS.delay_msec(10)
        var ok:=false
        if not r.is_empty():
            for i in range(3):assert(p.record_block("stone",r.token))
            while Time.get_ticks_msec()<until and not p.profile_blocked():
                ok=p.finish_run(20,false,r.token)
                if ok:break
                OS.delay_msec(10)
        print("RACE ",JSON.stringify({"tag":tag,"loaded_run":initial.last_run_id,"accepted":ok,"blocked":p.profile_blocked(),"error":p.last_error,"attempt":r.get("attempt",-1)}))
        quit();return
    if role=="holder":
        var lease=L.new();assert(lease.acquire(path))
        mark(root_.path_join("holder.ready"))
        OS.delay_msec(30000)
        lease.release();quit();return
    if role=="contend":
        var lease=L.new()
        mark(root_.path_join(tag+".ready"))
        var until:=Time.get_ticks_msec()+10000
        while not FileAccess.file_exists(root_.path_join("go")) and Time.get_ticks_msec()<until:OS.delay_msec(10)
        var ok:=lease.acquire(path)
        if ok:OS.delay_msec(300)
        print("CONTEND ",JSON.stringify({"tag":tag,"acquired":ok,"owns":lease.owns(),"failure":lease.failure}))
        if ok:lease.release()
        quit();return
    if role=="crash_before" or role=="crash_after":
        var p=CrashCut.new(path)
        var r:=p.begin_run();assert(not r.is_empty())
        for i in range(4):assert(p.record_block("stone",r.token))
        p.marker=root_.path_join("cut.ready")
        p.cut_point="before_primary" if role=="crash_before" else "after_primary"
        p.finish_run(77,false,r.token)
        quit(3);return
    if role=="verify":
        var p=P.new(path)
        var s:=p.snapshot()
        print("VERIFY ",JSON.stringify({"blocked":p.profile_blocked(),"bank":s.resources.stone,"record":s.tool_records.wood,"runs":s.last_run_id,"attempt":s.attempt_serial,"receipt":FileAccess.file_exists(path+".settlement"),"lock":DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)+L.SUFFIX)}))
        quit(1 if p.profile_blocked() else 0);return
    quit(2)
