extends SceneTree
# Recovery contract using only fresh, named synthetic fixtures. A cut rejects
# one real filesystem boundary; all receipts/profile/backup bytes are generated
# by production code and subsequently reopened through the production loader.
const Model=preload("res://scripts/progression.gd")
const Prefs=preload("res://scripts/feedback_preferences.gd")
class Cut extends "res://scripts/progression.gd":
    var cut_point:=""
    func _stage_file(path:String,data:Dictionary)->bool:
        if cut_point=="before_backup" and path==_path+".tmp":return false
        return super._stage_file(path,data)
    func _rename(from:String,to:String)->bool:
        if cut_point=="after_backup" and to==_path:return false
        return super._rename(from,to)
    func _clear_settlement_file()->void:
        if cut_point!="after_primary":super._clear_settlement_file()

var total:=0
var failures:Array[String]=[]

func check(condition:bool,label:String)->void:
    total+=1
    if not condition:failures.append(label);print("FAIL ",label)
func put(path:String,bytes:PackedByteArray)->void:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    assert(file!=null)
    file.store_buffer(bytes)
    file.close()
func put_json(path:String,data:Dictionary)->void:
    put(path,JSON.stringify(data).to_utf8_buffer())
func bytes(path:String)->PackedByteArray:
    return FileAccess.get_file_as_bytes(path)
func raw(path:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(path))
# Godot JSON decodes numbers as float; compare like representations without
# invoking the production normalizer or weakening exact shape/value equality.
func json_form(data:Dictionary)->Dictionary:return JSON.parse_string(JSON.stringify(data))
func _initialize()->void:run.call_deferred()

func cut_fixture(path:String,when:String)->Dictionary:
    var p=Cut.new(path)
    var first:Dictionary=p.begin_run()
    if not check_fixture(not first.is_empty() and p.record_block("coal_ore",first.token) and p.finish_run(8,false,first.token),path+" earned baseline"):return {}
    var old:Dictionary=p.snapshot()
    var second:Dictionary=p.begin_run()
    if not check_fixture(not second.is_empty() and p.record_block("stone",second.token) and p.record_block("stone",second.token) and p.record_block("coal_ore",second.token),path+" actual earned loot"):return {}
    var reserved:Dictionary=p.snapshot()
    p.cut_point=when
    var ended:bool=p.finish_run(19,false,second.token,"manual",12.375,5,2)
    if not check_fixture(ended==(when=="after_primary") and FileAccess.file_exists(path+".settlement"),path+" selected cut retained genuine receipt"):return {}
    var before_receipt:Dictionary=raw(path+".settlement")
    check(before_receipt.before==json_form(reserved) and before_receipt.tally==json_form({"coal_ore":1,"stone":2}),path+" production receipt matches reserved profile and earned items")
    check(raw(path+".bak")==json_form(old if when=="before_backup" else reserved),path+" real backup on this side of file switch")
    var expected:Dictionary=reserved.duplicate(true)
    expected.resources.stone=2;expected.resources.coal_ore=2
    expected.collection={"artifacts":{},"seen":{"stone":true,"coal_ore":true},"depth":27,"blocks":6,"tnt":2,"legacy_runs":0}
    expected.collection.challenges={"blocks":5,"tnt":2,"gold_ore":0,"diamond_ore":0,"claimed":{},"records":{"burst":0,"variety":0,"runes":0,"crystals":0,"legacy_blocks":0,"healthy":0}}
    expected.last_run_id=2;expected.completed_runs.ordinary=2;expected.best_depth.ordinary=19;expected.tool_records.wood=19
    return {"old":old,"reserved":reserved,"expected":expected,"receipt":bytes(path+".settlement")}

func check_fixture(condition:bool,label:String)->bool:
    check(condition,label);return condition

func verify_recovery(path:String,when:String,torn:bool)->void:
    var f:Dictionary=cut_fixture(path,when)
    if f.is_empty():return
    var broken:='{"version":3,"resources":'.to_utf8_buffer()
    if torn:put(path,broken)
    else:check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK,path+" interrupted primary is absent")
    var first=Model.new(path)
    check(not first.profile_blocked() and not first.active() and not first.pending_save(),path+" complete recovery; not permanently locked")
    check(first.snapshot()==f.expected,path+" every bank/UI/seed/history field equals independently expected state")
    var result:Dictionary=first.result_summary()
    check(result.get("earned",{})=={"coal_ore":1,"stone":2} and result.get("depth",-1)==19 and result.get("finish_reason","")=="manual" and result.get("duration",-1)==12.375 and result.get("id",-1)==2,path+" exact original result and awards")
    check(not FileAccess.file_exists(path+".settlement"),path+" consumed receipt")
    if torn:check(FileAccess.file_exists(path+".corrupt") and bytes(path+".corrupt")==broken,path+" preserved exact interrupted source")
    for restart in range(2):
        var reopened=Model.new(path)
        check(not reopened.profile_blocked() and reopened.snapshot()==f.expected and reopened.result_summary().is_empty(),path+" cold reopen no duplicate, complete stable state "+str(restart+1))
    # A surviving post-rename copy cannot be paid a second time.
    put(path+".settlement",f.receipt)
    var stale=Model.new(path)
    check(not stale.profile_blocked() and stale.snapshot()==f.expected and not FileAccess.file_exists(path+".settlement"),path+" committed stale receipt cannot double count")

func reject_mismatch(path:String,kind:String)->void:
    var f:Dictionary=cut_fixture(path,"before_backup")
    if f.is_empty():return
    var backup:Dictionary=f.old.duplicate(true)
    match kind:
        "salt":backup.seed_salt="0123456789abcdef0123456789abcdef" if backup.seed_salt!="0123456789abcdef0123456789abcdef" else "11111111111111111111111111111111"
        "ledger":backup.resources.stone+=1
        "serial":backup.attempt_serial+=1
        "rank":backup.tools.wood.durability_rank+=1
        "layout":backup.recent_layouts.ordinary[0]="0".repeat(64)
    put_json(path+".bak",backup)
    var bad:="{".to_utf8_buffer();put(path,bad)
    var recorded:=bytes(path+".bak")
    var blocked=Model.new(path)
    check(blocked.profile_blocked() and blocked.begin_run().is_empty() and bytes(path)==bad and bytes(path+".bak")==recorded and bytes(path+".settlement")==f.receipt,path+" no automatic award/write for nonmatching ancestry")
    var again=Model.new(path);check(again.profile_blocked() and again.snapshot().resources==backup.resources,path+" remains fail-closed on next launch")

func without_receipt(path:String)->void:
    var p=Model.new(path);var first:Dictionary=p.begin_run();p.record_block("stone",first.token)
    check(p.finish_run(3,false,first.token),path+" completed ordinary run")
    var before:Dictionary=p.snapshot()
    var attempt:Dictionary=p.begin_run()
    check(not attempt.is_empty() and p.abort_run() and raw(path+".bak")==json_form(before),path+" reservation may be lost when backing up")
    put(path,"{".to_utf8_buffer())
    var recovered=Model.new(path);var rotated:Dictionary=recovered.snapshot()
    check(not recovered.profile_blocked() and before.seed_salt!=rotated.seed_salt,path+" preserve no-receipt backup seed rotation")
    rotated.seed_salt=before.seed_salt
    check(rotated==before,path+" all other legitimate earned fields unchanged")

func oversized(path:String,where:String)->void:
    var p=Model.new("")
    var ordinary:Dictionary=p.snapshot()
    var future:Dictionary=ordinary.duplicate(true);future.version=18;future.extra="x".repeat(70000)
    var fbytes:=JSON.stringify(future).to_utf8_buffer()
    put_json(path,ordinary);put_json(path+".bak",ordinary)
    var loaded=Model.new(path)
    var target:String=path if where=="primary" or where=="mid" else path+".bak"
    put(target,fbytes)
    if where!="mid":loaded=Model.new(path)
    var main_before:=bytes(path);var backup_before:=bytes(path+".bak")
    var refused:bool=loaded.begin_run().is_empty()
    check(refused and loaded.profile_blocked() and bytes(path)==main_before and bytes(path+".bak")==backup_before,path+" do not replace uninspectable larger schema")
    check(not FileAccess.file_exists(path+".settlement"),path+" no terminal journal appeared")
    check(loaded.snapshot()==ordinary and loaded.get_profile_notice().contains("Не удалось проверить") and loaded.last_error==loaded.get_profile_notice(),path+" readable copy retained and accurate inability-to-inspect notice on blocked action")

func feedback(path:String)->void:
    var p=Prefs.new(path)
    check(p.set_enabled("sound",false) and Prefs.new(path).snapshot()=={"sound":false,"vibration":true},path+" ordinary toggle persists")
    var newer:={"version":Prefs.VERSION+1,"sound":true,"vibration":true,"mix":"custom"}
    var blob:=JSON.stringify(newer).to_utf8_buffer();put(path,blob)
    check(not p.set_enabled("vibration",false) and p.snapshot()=={"sound":false,"vibration":true} and bytes(path)==blob,path+" live instance refuses overwriting newer preference schema")
    put(path,blob)
    var reopened=Prefs.new(path)
    check(not reopened.set_enabled("sound",false) and bytes(path)==blob,path+" cold instance keeps unknown schema bytes")
    newer.extra="s".repeat(1500)
    blob=JSON.stringify(newer).to_utf8_buffer();put(path,blob)
    var large=Prefs.new(path)
    check(large.snapshot()=={"sound":true,"vibration":true} and not large.set_enabled("sound",false) and bytes(path)==blob,path+" oversized unreadable feedback stays intact while game can use defaults")
    put(path,JSON.stringify({"version":1,"sound":true,"vibration":false}).to_utf8_buffer())
    put(path+".tmp","incomplete replacement".to_utf8_buffer())
    check(Prefs.new(path).snapshot()=={"sound":true,"vibration":false},path+" uncommitted settings tmp does not replace valid preferences")

func no_anchor(path:String,torn:bool)->void:
    var f:Dictionary=cut_fixture(path,"before_backup")
    if f.is_empty():return
    for target in [path,path+".bak"]:
        if torn:put(target,"{".to_utf8_buffer())
        else:DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
    var blocked=Model.new(path)
    check(blocked.profile_blocked() and blocked.begin_run().is_empty() and blocked.snapshot().resources.coal_ore==0 and blocked.snapshot().last_run_id==0,path+" receipt alone is not an authoritative bank")
    check(bytes(path+".settlement")==f.receipt and FileAccess.file_exists(path)==torn and FileAccess.file_exists(path+".bak")==torn,path+" no-anchor bytes remain unchanged")
    if torn:check(bytes(path)=="{".to_utf8_buffer() and bytes(path+".bak")=="{".to_utf8_buffer(),path+" preserved both torn files")
    var again=Model.new(path)
    check(again.profile_blocked() and bytes(path+".settlement")==f.receipt,path+" no retry payment without trustworthy state")

func committed_older_fallback(path:String)->void:
    var f:Dictionary=cut_fixture(path,"after_primary")
    if f.is_empty():return
    var live=Model.new(path)
    var next:Dictionary=live.begin_run()
    check(not next.is_empty() and live.abort_run() and raw(path+".bak")==json_form(f.expected),path+" earned bank is the real backup before possible next reservation")
    put(path,"{".to_utf8_buffer());put(path+".settlement",f.receipt)
    var recovered=Model.new(path);var adjusted:Dictionary=recovered.snapshot()
    check(not recovered.profile_blocked() and adjusted.seed_salt!=f.expected.seed_salt and not FileAccess.file_exists(path+".settlement"),path+" already-banked receipt does not suppress anti-repeat fallback rotation")
    adjusted.seed_salt=f.expected.seed_salt
    check(adjusted==f.expected,path+" older result never credited on top of current bank")

func future_during_run(path:String)->void:
    var p=Model.new(path);var r:Dictionary=p.begin_run()
    check(not r.is_empty() and p.record_block("coal_ore",r.token),path+" real active reserved run")
    var newer:Dictionary=p.snapshot();newer.version=18
    var blob:=JSON.stringify(newer).to_utf8_buffer();put(path,blob)
    check(not p.finish_run(20,false,r.token,"manual",2.5) and p.profile_blocked() and bytes(path)==blob and not FileAccess.file_exists(path+".settlement"),path+" do not create an old journal alongside a newer restored profile")
    check(p.last_error==p.get_profile_notice(),path+" keep precise blocked-file message")

func capped_recovery(path:String)->void:
    var seed=Model.new("").snapshot();seed.resources.stone=Model.LIMIT-1
    put_json(path,seed)
    var p=Cut.new(path);var r:Dictionary=p.begin_run()
    check(not r.is_empty() and p.record_block("coal_ore",r.token),path+" capped inventory fixture begins")
    for i in range(3):check(p.record_block("stone",r.token),path+" actual ledger item "+str(i))
    p.cut_point="after_backup"
    check(not p.finish_run(12,false,r.token,"manual",3),path+" original result persisted before failed primary rename")
    put(path,"{".to_utf8_buffer())
    var recovered=Model.new(path);var result:Dictionary=recovered.result_summary()
    check(not recovered.profile_blocked() and result.get("earned",{})=={"coal_ore":1,"stone":1} and result.get("overflow",{})=={"stone":2},path+" recovered cap never mints discarded units")
    check(recovered.snapshot().resources.stone==Model.LIMIT and recovered.snapshot().resources.coal_ore==1 and Model.new(path).snapshot()==recovered.snapshot(),path+" fixed cap and once-only other item survive cold restart")

func future_receipt_protected(path:String)->void:
    var f:Dictionary=cut_fixture(path,"after_backup")
    if f.is_empty():return
    var huge:Dictionary=f.reserved.duplicate(true);huge.version=18;huge.extension="p".repeat(90000)
    var serialized:=JSON.stringify(huge).to_utf8_buffer();put(path,serialized)
    var previous:=bytes(path+".bak")
    var blocked=Model.new(path)
    check(blocked.profile_blocked() and blocked.begin_run().is_empty() and blocked.snapshot()==f.reserved and blocked.get_profile_notice().contains("Не удалось проверить"),path+" uninspectable primary blocks even with exact valid backup and genuine receipt")
    check(bytes(path)==serialized and bytes(path+".bak")==previous and bytes(path+".settlement")==f.receipt,path+" foreign schema, real backup and receipt all kept intact")
    # Recoverable bounded corruption: once the original oversized source is
    # safely restored to this fixture's schema, the same receipt still works.
    put(path,"{".to_utf8_buffer())
    var recovered=Model.new(path)
    check(not recovered.profile_blocked() and recovered.snapshot()==f.expected,path+" bounded corruption still recovers from proven backup")

func feedback_ui(path:String)->void:
    var next:={"version":Prefs.VERSION+1,"sound":false,"vibration":false,"mix":"future"}
    var blob:=JSON.stringify(next).to_utf8_buffer();put(path,blob)
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=path
    root.add_child(g);await process_frame
    var bank:Dictionary=g.progression.snapshot()
    check(g.menu_open and g.feedback_preferences.snapshot()=={"sound":true,"vibration":true} and bytes(path)==blob,path+" main game opens with known defaults; no rewrite at startup")
    check(g.open_settings() and g.settings_open(),path+" settings modal works")
    var c:Control=g.settings.get_control("sound")
    var pos:Vector2=c.get_global_transform_with_canvas()*(c.size*0.5)
    for pressed in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.position=pos;event.index=0;event.pressed=pressed;root.push_input(event,true)
    await process_frame
    var notice:Label=g.settings.get_control("notice")
    check(notice.visible and notice.text=="Не удалось сохранить настройку" and c.text=="Вкл",path+" real tap shows a write refusal and previous switch value")
    check(bytes(path)==blob and g.feedback.sound_enabled and g.feedback.vibration_enabled and g.progression.snapshot()==bank,path+" incompatible settings never change the bank or audio/haptics state")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free()
    await process_frame
    OS.delay_msec(150)
    await process_frame

# Optional separate-process matrix. Run the five phases in order with the
# SAME isolated user:// directory; other tests use their own fresh directory.
func process_phase(phase:String)->void:
    for when in ["before_backup","after_backup","after_primary"]:
        for torn in [true,false]:
            var path:="user://stage7-process-%s-%s.json"%[when,str(torn)]
            if phase=="prepare":
                var f:Dictionary=cut_fixture(path,when)
                if f.is_empty():continue
                put_json(path+".expected-test",f.expected)
                put(path+".receipt-test",f.receipt)
                if torn:put(path,"{".to_utf8_buffer())
                else:check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK,path+" remove synthetic primary")
                continue
            if not check_fixture(FileAccess.file_exists(path+".expected-test"),path+" prior process fixture available"):continue
            var expected:=raw(path+".expected-test")
            var model=Model.new(path)
            check(not model.profile_blocked() and not model.active() and not model.pending_save() and json_form(model.snapshot())==expected,path+" independently read complete bank/history/seed, once")
            check(not FileAccess.file_exists(path+".settlement"),path+" original or stale receipt consumed without replay")
            var result:Dictionary=model.result_summary()
            if phase in ["recover","stale"]:
                check(result.get("earned",{})=={"coal_ore":1,"stone":2} and result.get("id",-1)==2 and result.get("depth",-1)==19 and result.get("duration",-1)==12.375 and result.get("finish_reason","")=="manual",path+" recovered recorded original result only")
            else:check(result.is_empty(),path+" no result shown again on quiet restart")
            if phase=="reopen1":
                put(path+".settlement",bytes(path+".receipt-test"))
    print("Stage7 separate process %s: %d/%d"%[phase,total-failures.size(),total]);quit(0 if failures.is_empty() else 1)

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()==1 and args[0] in ["prepare","recover","reopen1","stale","reopen2"]:
        process_phase(args[0]);return
    print("Stage7 save audit: isolated synthetic profiles only")
    # The corruption cases intentionally leave damaged and future-version files.
    # Only the separate-process phases above share a namespace.
    var root_path:="user://audit-%d-%d/"%[OS.get_process_id(),Time.get_unix_time_from_system()*1000]
    if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(root_path))!=OK:
        push_error("Could not isolate save fixtures")
        quit(1)
        return
    for when in ["before_backup","after_backup","after_primary"]:
        for torn in [true,false]:
            verify_recovery(root_path+"stage7-save-%s-%s.json"%[when,str(torn)],when,torn)
    for kind in ["salt","ledger","serial","rank","layout"]:reject_mismatch(root_path+"stage7-mismatch-"+kind+".json",kind)
    without_receipt(root_path+"stage7-no-receipt.json")
    for where in ["primary","backup","mid"]:oversized(root_path+"stage7-large-"+where+".json",where)
    for torn in [true,false]:no_anchor(root_path+"stage7-noanchor-"+str(torn)+".json",torn)
    committed_older_fallback(root_path+"stage7-committed-fallback.json")
    future_during_run(root_path+"stage7-future-during.json")
    capped_recovery(root_path+"stage7-capped.json")
    future_receipt_protected(root_path+"stage7-future-with-receipt.json")
    feedback(root_path+"stage7-feedback.json")
    await feedback_ui(root_path+"stage7-future-settings-ui.json")
    print("Stage7 save recovery: %d/%d"%[total-failures.size(),total]);quit(0 if failures.is_empty() else 1)
