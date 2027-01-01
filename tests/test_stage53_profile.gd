extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const P=preload("res://scripts/progression.gd")
var checks:=0
var passed:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if ok:passed+=1
    else:push_error(label)
func _initialize()->void:
    call_deferred("run")
func run()->void:
    var p=P.new("")
    check(p.snapshot().version==18,"strict version18")
    check(p.has_method("preview_run"),"stable attempt preview")
    if p.has_method("preview_run"):
        var a:Dictionary=p.preview_run(); var b:Dictionary=p.preview_run()
        check(a==b and a.seed.length()==64,"no preview reroll")
        var r:Dictionary=p.begin_run()
        check(r.seed==a.seed and p.snapshot().attempt_serial==1,"begin reserves exact preview")
        check(p.abort_run() and p.snapshot().attempt_serial==1 and p.snapshot().last_run_id==0,"abort consumes reservation not rewards")
        var c:Dictionary=p.preview_run()
        check(a.fingerprint!=c.fingerprint,"fresh randomized run")
    # Future schema detection must not depend on gameplay numeric LIMIT.
    var path:="user://future-profile.json"
    var raw:Dictionary=p.snapshot();raw.version=11000000000
    var f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(raw));f.close()
    var source_bytes:=FileAccess.get_file_as_bytes(path)
    var blocked=P.new(path)
    check(blocked.profile_blocked() and blocked.begin_run().is_empty() and FileAccess.get_file_as_bytes(path)==source_bytes,"recognized large future schema preserved")
    var valid:Dictionary=p.snapshot()
    f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(valid));f.close()
    f=FileAccess.open(path+".bak",FileAccess.WRITE);f.store_string(JSON.stringify(raw));f.close()
    var primary_bytes:=FileAccess.get_file_as_bytes(path)
    var backup_bytes:=FileAccess.get_file_as_bytes(path+".bak")
    blocked=P.new(path)
    check(blocked.profile_blocked() and blocked.snapshot()==valid and blocked.begin_run().is_empty() and not blocked.equip("wood"),"future backup blocks writes despite valid readable primary")
    check(FileAccess.get_file_as_bytes(path)==primary_bytes and FileAccess.get_file_as_bytes(path+".bak")==backup_bytes,"both original profile bytes retained")
    # New deep completion cannot be missing its milestone, but exact old
    # 44m/false is legal and does not unlock a world by itself.
    var state:Dictionary=Fixtures.legacy_shape(p.snapshot(),2);state.best_depth.ordinary=45;state.completed_runs.ordinary=1;state.last_run_id=1;state.attempt_serial=1
    check(p._normalize(state).is_empty(),"v2 deep completed attempt requires sticky milestone")
    state.best_depth.ordinary=44
    check(not p._normalize(state).is_empty() and not p._normalize(state).world_completed.ordinary,"old exact 44m/false remains valid and locked")
    print("Stage53 profile focused: %d/%d"%[passed,checks]);quit(0 if passed==checks else 1)
