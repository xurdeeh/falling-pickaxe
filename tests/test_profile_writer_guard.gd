extends SceneTree
# Test-only named profiles. No live player files. Expected single-writer
# behavior is tested through genuine model transactions, including receipts.
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const L=preload("res://scripts/profile_write_lock.gd")
class Inject extends "res://scripts/progression.gd":
    var replacement:Dictionary={}
    func _stage_file(path:String,data:Dictionary)->bool:
        var ok:=super._stage_file(path,data)
        if ok and path==_path+".tmp" and not replacement.is_empty():
            var f:=FileAccess.open(_path,FileAccess.WRITE)
            f.store_string(JSON.stringify(replacement));f.close();replacement={}
        return ok
class Cut extends "res://scripts/progression.gd":
    var interrupt:=false
    func _stage_file(path:String,data:Dictionary)->bool:
        if interrupt and path==_path+".tmp":return false
        return super._stage_file(path,data)
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func put(path:String,v:Dictionary)->void:
    var f:=FileAccess.open(path,FileAccess.WRITE);assert(f);f.store_string(JSON.stringify(v));f.close()
func bytes(path:String)->PackedByteArray:
    return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
func image(path:String)->Array:
    return [bytes(path),bytes(path+".bak"),bytes(path+".settlement")]
func earn(p,n:int,depth:int)->bool:
    var r:Dictionary=p.begin_run()
    if r.is_empty():return false
    for i in n:assert(p.record_block("stone",r.token))
    return p.finish_run(depth,false,r.token)
func _run()->void:
    var path:="user://writer-guard-%d.json"%Time.get_ticks_usec()
    var a=P.new(path);assert(earn(a,5,8))
    var stale=P.new(path);assert(earn(a,20,100))
    var newest:=a.snapshot();var disk:=image(path)
    ck(stale.begin_run().is_empty() and stale.profile_blocked(),"stale same-v14 reservation refused")
    ck(image(path)==disk and P.new(path).snapshot()==newest,"newer bank, record and reservation history preserved")
    var active_path:="user://writer-active-%d.json"%Time.get_ticks_usec()
    var live=P.new(active_path);assert(earn(live,5,10))
    var run:=live.begin_run();assert(live.record_block("stone",run.token))
    var concurrent=P.new(active_path);assert(earn(concurrent,30,120))
    newest=concurrent.snapshot();disk=image(active_path)
    ck(not live.finish_run(25,false,run.token) and live.profile_blocked() and live.pending_save(),"stale active finish refused and original pending frozen")
    ck(image(active_path)==disk and P.new(active_path).snapshot()==newest,"no stale receipt or primary/backup rewrite")
    var exchange_path:="user://writer-exchange-%d.json"%Time.get_ticks_usec()
    var p=P.new("")
    var profile:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/bottomless-v11-crafted.json")))
    for id in D.resources():profile.resources[id]=100000
    put(exchange_path,profile)
    var owner=P.new(exchange_path);assert(owner.base_upgrade("storage") and owner.base_upgrade("storage"))
    var old=P.new(exchange_path);assert(owner.base_upgrade("storage"))
    newest=owner.snapshot();disk=image(exchange_path)
    ck(not old.base_exchange("stone","gravel",10) and old.profile_blocked(),"stale exchange refuses old rank quote")
    ck(image(exchange_path)==disk and P.new(exchange_path).snapshot()==newest,"paid storage rank and exact bank retained")
    ck(not old.base_upgrade("forge") and image(exchange_path)==disk,"sticky conflict blocks follow-up paid action")
    ck(old.get_profile_notice()==P.SAVE_CONFLICT and old.last_error==P.SAVE_CONFLICT,"exact sticky notice for UI")
    var busy_path:="user://writer-busy-%d.json"%Time.get_ticks_usec()
    var writer=P.new(busy_path);assert(earn(writer,3,14))
    var guard=L.new();assert(guard.acquire(busy_path))
    disk=image(busy_path);newest=writer.snapshot()
    ck(writer.begin_run().is_empty() and not writer.profile_blocked() and writer.last_error==P.SAVE_BUSY and image(busy_path)==disk,"live lease busy is retryable, no writes")
    var deferred=P.new(busy_path)
    ck(not deferred.profile_blocked() and deferred.snapshot()==newest,"initial busy reader gets stable read-only state")
    guard.release()
    ck(earn(writer,2,17) and not writer.profile_blocked(),"retry after release succeeds")
    disk=image(busy_path)
    ck(deferred.begin_run().is_empty() and deferred.profile_blocked() and image(busy_path)==disk,"deferred reader cannot write after revision changed")
    var same=P.new(busy_path)
    assert(guard.acquire(busy_path))
    var late_reader=P.new(busy_path)
    guard.release()
    ck(earn(late_reader,1,18) and not late_reader.profile_blocked(),"initial busy but unchanged stable revision can retry")
    # External replacement not using our lease: exact same-schema profile
    # bytes changed while old reader is live, not a future-version error.
    var restore_path:="user://writer-restore-%d.json"%Time.get_ticks_usec()
    var restore=P.new(restore_path);assert(earn(restore,4,10))
    var replaced:=restore.snapshot();replaced.resources.stone=99
    put(restore_path,replaced);disk=image(restore_path)
    ck(restore.begin_run().is_empty() and restore.profile_blocked() and image(restore_path)==disk,"same-schema external restore refuses before reservation")
    # Catch a noncooperating change even after staging tmp, before backup/
    # primary rename. No foreign current data is ever adopted as our anchor.
    var inject_path:="user://writer-inject-%d.json"%Time.get_ticks_usec()
    var inject=Inject.new(inject_path);assert(earn(inject,5,11))
    var external:=inject.snapshot();external.resources.stone=77
    inject.replacement=external.duplicate(true)
    var backup_before:=bytes(inject_path+".bak")
    ck(inject.begin_run().is_empty() and inject.profile_blocked(),"revision changed between staging and rename is blocked")
    ck(P.new(inject_path).snapshot()==external and bytes(inject_path+".bak")==backup_before,"external primary and previous backup preserved")
    # Unknown/foreign nonempty lock must not be deleted under any timeout.
    var foreign_path:="user://writer-foreign-%d.json"%Time.get_ticks_usec()
    var foreign=P.new(foreign_path)
    var lock_path:=ProjectSettings.globalize_path(foreign_path)+L.SUFFIX
    assert(DirAccess.make_dir_absolute(lock_path)==OK)
    var marker:=lock_path.path_join("unknown")
    var marker_file:=FileAccess.open(marker,FileAccess.WRITE);marker_file.store_string("foreign");marker_file.close()
    ck(foreign.begin_run().is_empty() and not foreign.profile_blocked() and FileAccess.file_exists(marker),"unknown lock preserved fail-closed and retryable")
    DirAccess.remove_absolute(marker);DirAccess.remove_absolute(lock_path)
    ck(earn(foreign,1,7),"retry after explicit foreign lock removal from test fixture")
    # A busy startup with an already durable receipt must not hide a
    # recovery inside an arbitrary later READY/craft mutation. Require a
    # cold unlocked reopen, then recover exactly the existing receipt.
    var receipt_path:="user://writer-deferred-receipt-%d.json"%Time.get_ticks_usec()
    var cut=Cut.new(receipt_path);assert(earn(cut,4,9))
    var pending:=cut.begin_run();assert(cut.record_block("stone",pending.token))
    cut.interrupt=true;assert(not cut.finish_run(31,false,pending.token))
    disk=image(receipt_path)
    assert(guard.acquire(receipt_path))
    var busy_receipt=P.new(receipt_path)
    ck(busy_receipt.profile_blocked() and busy_receipt.get_profile_notice()=="Сохранение ожидает восстановления. Перезапустите игру. Прогресс не изменён" and not busy_receipt.active() and not busy_receipt.pending_save(),"busy startup with receipt is explicit restart-only")
    guard.release()
    ck(busy_receipt.begin_run().is_empty() and not busy_receipt.pending_save() and image(receipt_path)==disk,"no hidden receipt recovery during later ordinary mutation")
    var cold=P.new(receipt_path)
    ck(not cold.profile_blocked() and cold.snapshot().resources.stone==5 and cold.snapshot().tool_records.wood==31 and cold.result_summary().get("saved",false) and not FileAccess.file_exists(receipt_path+".settlement"),"cold reopen after release recovers exact receipt once")
    var fallback_path:="user://writer-deferred-backup-%d.json"%Time.get_ticks_usec()
    var fb=P.new(fallback_path);assert(earn(fb,4,9));assert(not fb.begin_run().is_empty() and fb.abort_run())
    var badfile:=FileAccess.open(fallback_path,FileAccess.WRITE);badfile.store_string("{");badfile.close()
    disk=image(fallback_path);assert(guard.acquire(fallback_path))
    var busy_backup=P.new(fallback_path)
    ck(busy_backup.profile_blocked() and not busy_backup.active() and busy_backup.get_profile_notice()=="Сохранение ожидает восстановления. Перезапустите игру. Прогресс не изменён","busy fallback requires explicit cold reopen")
    guard.release()
    ck(busy_backup.begin_run().is_empty() and image(fallback_path)==disk,"no hidden backup recovery on stale UI")
    cold=P.new(fallback_path)
    ck(not cold.profile_blocked() and cold.snapshot().resources.stone==4 and cold.snapshot().tool_records.wood==9 and image(fallback_path)==disk,"cold fallback preserves exact source and recovered bank")
    print("Profile writer guard ",checks-bad,"/",checks)
    quit(1 if bad else 0)
