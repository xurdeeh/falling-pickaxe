extends SceneTree
# Isolated named profiles; legitimate transactions, synthetic test-only funding.
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
class Cut extends "res://scripts/progression.gd":
    var cut_point:=""
    func _stage_file(path:String,data:Dictionary)->bool:
        if cut_point=="before_primary" and path==_path+".tmp":return false
        return super._stage_file(path,data)
    func _clear_settlement_file()->void:
        if cut_point!="after_primary":super._clear_settlement_file()
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func put(path:String,v:Dictionary)->void:
    var f:=FileAccess.open(path,FileAccess.WRITE);assert(f);f.store_string(JSON.stringify(v));f.close()
func read(path:String)->Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(path))
func old14(d:Dictionary)->Dictionary:
    var v:=d.duplicate(true);v.version=14;F.strip_mastery(v);v.collection.challenges.erase("records");v.erase("unread_achievements");return v
func notes(p)->Dictionary:return p.call("collection_notifications")
func mark(p,ids:Array)->bool:return p.call("mark_achievements_seen",ids)
func earn(p,depth:int)->bool:
    var r:Dictionary=p.begin_run()
    return not r.is_empty() and p.record_block("stone",r.token) and p.finish_run(depth,false,r.token)
func _run()->void:
    var fresh=P.new("")
    ck(P.VERSION==17,"strict new schema")
    ck(fresh.has_method("collection_notifications") and fresh.has_method("mark_achievements_seen"),"public notification read/mark APIs")
    if bad:
        print("Collection notifications RED ",checks-bad,"/",checks);quit(1);return
    ck(notes(fresh)=={"achievements":[],"trials":[]},"fresh no false dots")
    ck(fresh.snapshot().unread_achievements.is_empty(),"fresh persisted set empty")
    var r:Dictionary=fresh.begin_run();fresh.record_block("stone",r.token)
    ck(notes(fresh).achievements.is_empty() and not mark(fresh,["start"]),"active run no marks/read mutation")
    ck(fresh.abort_run() and notes(fresh).achievements.is_empty(),"aborted run no mark")
    var path:="user://notify-%d.json"%Time.get_ticks_usec()
    var a=Cut.new(path)
    ck(earn(a,60),"real first settlement")
    ck(notes(a).achievements==["start","surface"] and notes(a).trials==["depth"],"earned badges and available trial")
    ck(P.new(path).snapshot()==a.snapshot() and notes(P.new(path))==notes(a),"cold reopen exact unread")
    var q:=notes(a);q.achievements.clear();q.trials.clear()
    ck(notes(a).achievements==["start","surface"] and notes(a).trials==["depth"],"query projection cannot mutate model")
    var before:Dictionary=a.snapshot()
    for invalid in [["start","fake"],["start","collector50"],["start",1]]:
        ck(not mark(a,invalid) and a.snapshot()==before,"invalid mark atomic no partial read "+str(invalid))
    var before_bytes:=FileAccess.get_file_as_bytes(path)
    a.cut_point="before_primary"
    ck(not mark(a,["start"]) and a.snapshot()==before and FileAccess.get_file_as_bytes(path)==before_bytes,"failed read commit preserves dots")
    a.cut_point=""
    ck(mark(a,["start","start"]) and notes(a).achievements==["surface"] and notes(a).trials==["depth"],"clear exact viewed badge only")
    var stable:=a.snapshot();var raw:=FileAccess.get_file_as_bytes(path)
    ck(mark(a,["start"]) and a.snapshot()==stable and FileAccess.get_file_as_bytes(path)==raw,"already-read earned badge no write")
    ck(P.new(path).snapshot()==stable,"read persistence")
    a.cut_point="before_primary"
    ck(not a.claim_challenge("depth") and notes(a).trials==["depth"],"failed claim never clears trial")
    a.cut_point=""
    ck(a.claim_challenge("depth") and notes(a).trials.is_empty() and notes(a).achievements==["surface"],"actual claim clears trial only")
    ck(not a.claim_challenge("depth"),"no duplicate reward")
    var stale=P.new(path);ck(mark(a,["surface"]),"newer writer clears last unread")
    ck(not mark(stale,["surface"]) and stale.profile_blocked() and notes(P.new(path)).achievements.is_empty(),"stale mark cannot roll back newer read")
    ck(earn(a,61) and notes(a).achievements.is_empty(),"earned/read badge never reappears")
    # Old schema loaded without retroactively marking already earned badges.
    var legacy_path:="user://notify-v14-%d.json"%Time.get_ticks_usec()
    var legacy:=old14(a.snapshot());put(legacy_path,legacy)
    var legacy_bytes:=FileAccess.get_file_as_bytes(legacy_path)
    var migrated=P.new(legacy_path);var expected:=legacy.duplicate(true);expected.version=17;F.expect_migrated_mastery(expected);expected.collection.challenges.records=a.snapshot().collection.challenges.records.duplicate();expected.collection.challenges.records.legacy_blocks=expected.collection.challenges.blocks;expected.unread_achievements={}
    ck(migrated.snapshot()==expected and notes(migrated).achievements.is_empty() and FileAccess.get_file_as_bytes(legacy_path)==legacy_bytes,"v14 migration preserves bank/ranks/records/raw bytes, no retroactive marks")
    for invalid in [null,true,[],{"fake":true},{"collector50":true},{"start":false},{"start":1}]:
        var malformed:=expected.duplicate(true);malformed.unread_achievements=invalid
        ck(migrated._normalize(malformed).is_empty(),"strict malformed unread set "+str(invalid))
    var invalid:=legacy.duplicate(true);invalid.unread_achievements={}
    ck(migrated._normalize(invalid).is_empty(),"legacy cannot smuggle new field")
    invalid=expected.duplicate(true);invalid.erase("unread_achievements")
    ck(migrated._normalize(invalid).is_empty(),"v16 required field")
    # Failed settlement keeps unread state frozen, cold receipt recovery awards once.
    var interrupted:="user://notify-interrupt-%d.json"%Time.get_ticks_usec()
    var cut=Cut.new(interrupted);r=cut.begin_run();cut.record_block("stone",r.token);cut.cut_point="before_primary"
    ck(not cut.finish_run(60,false,r.token) and cut.pending_save() and notes(cut).achievements.is_empty(),"failed settlement no false unread")
    ck(not mark(cut,["start"]),"pending cannot clear")
    var receipt:=read(interrupted+".settlement")
    var recovered=P.new(interrupted)
    ck(not recovered.profile_blocked() and notes(recovered).achievements==["start","surface"] and recovered.snapshot().last_run_id==1,"current interrupted receipt credits unread once")
    var post:=recovered.snapshot()
    ck(not FileAccess.file_exists(interrupted+".settlement") and P.new(interrupted).snapshot()==post,"cold reopen no duplicate mark/credit")
    # Exact legacy v14 receipt shapes: unapplied result is new; already paid isn't.
    var oldpath:="user://notify-legacy-pending-%d.json"%Time.get_ticks_usec()
    receipt.pending.erase("burst");receipt.pending.erase("healthy");receipt.before=old14(receipt.before);put(oldpath,receipt.before);put(oldpath+".settlement",receipt)
    var pending=P.new(oldpath)
    ck(not pending.profile_blocked() and pending.snapshot().last_run_id==1 and notes(pending).achievements==["start","surface"],"v14 unpaid receipt adds only proved newly settled unread marks")
    var paidpath:="user://notify-legacy-paid-%d.json"%Time.get_ticks_usec()
    put(paidpath,old14(post));put(paidpath+".settlement",receipt)
    var paid=P.new(paidpath)
    ck(not paid.profile_blocked() and paid.snapshot().last_run_id==1 and notes(paid).achievements.is_empty(),"v14 already-paid receipt no retroactive notification or loot")
    ck(paid.result_summary().get("depth",-1)==60 and not FileAccess.file_exists(paidpath+".settlement"),"old paid receipt exact result presentation still recovered")
    put(oldpath+".settlement",receipt)
    var after_migration=P.new(oldpath)
    ck(after_migration.snapshot()==pending.snapshot() and after_migration.result_summary().get("depth",-1)==60 and not FileAccess.file_exists(oldpath+".settlement"),"v14 receipt retained after v16 primary rename exact result + unread")
    # Failed paid action never adds unread; real retry and cold launch do.
    var paid_upgrade_path:="user://notify-paid-upgrade-%d.json"%Time.get_ticks_usec()
    var funded:=P.new("").snapshot()
    for id in D.resources():funded.resources[id]=100000
    put(paid_upgrade_path,funded)
    var paid_upgrade=Cut.new(paid_upgrade_path);var paid_bytes:=FileAccess.get_file_as_bytes(paid_upgrade_path)
    paid_upgrade.cut_point="before_primary"
    ck(not paid_upgrade.upgrade("wood","durability") and paid_upgrade.snapshot()==funded and notes(paid_upgrade).achievements.is_empty() and FileAccess.get_file_as_bytes(paid_upgrade_path)==paid_bytes,"failed upgrade no unread and no debit")
    paid_upgrade.cut_point=""
    ck(paid_upgrade.upgrade("wood","durability") and notes(P.new(paid_upgrade_path)).achievements==["upgrade"],"paid upgrade unread committed and survives reopen")
    # An unclaimed historical trial continues to be derived after migration.
    var trial_path:="user://notify-old-trial-%d.json"%Time.get_ticks_usec()
    put(trial_path,old14(post))
    var historical_trial=P.new(trial_path)
    ck(notes(historical_trial)=={"achievements":[],"trials":["depth"]},"v14 earned badges not retroactive, unclaimed old trial remains available")
    # Actual purchase transitions: first upgrade, max tool, craft, base final rank.
    var shop=P.new("")
    for id in D.resources():shop._state.resources[id]=100000
    ck(shop.upgrade("wood","durability") and notes(shop).achievements==["upgrade"],"paid first upgrade marks one badge")
    ck(mark(shop,["upgrade"]),"read first upgrade")
    for i in range(5):assert(shop.upgrade("wood","durability"))
    for i in range(6):assert(shop.upgrade("wood","efficiency"))
    ck(notes(shop).achievements.is_empty(),"new full-tool badge requires mastery too")
    for i in range(6):assert(shop.upgrade("wood","mastery"))
    ck(notes(shop).achievements==["master"] and shop.craft("stone") and notes(shop).achievements==["master","stone"],"max previous and craft mark independently, no duplicate read")
    var late=P.new("");late._state=late._normalize(read("res://tests/bottomless-v11-crafted.json"))
    for id in D.resources():late._state.resources[id]=100000
    late._state.base_levels={"forge":10,"storage":10,"lift":10,"repair":9}
    ck(late.base_upgrade("repair") and notes(late).achievements==["restoration40"],"final actual base rank marks completion only")
    ck(late.base_exchange("stone","gravel",10) and notes(late).achievements==["restoration40"],"exchange cannot invent achievements")
    ck(mark(late,["restoration40"]) and notes(late).achievements.is_empty(),"completion mark read")
    print("Collection notifications ",checks-bad,"/",checks)
    quit(1 if bad else 0)