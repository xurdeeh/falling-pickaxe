extends SceneTree
# Independent deterministic adversarial persistence corpus; synthetic test
# files only. A malformed field must reject without engine script errors.
const P=preload("res://scripts/progression.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var bad:=0
var mutations:=0
var report:Dictionary={}
func ck(ok:bool,what:String)->bool:
    checks+=1
    if not ok:
        bad+=1
        if bad<=35:printerr("FAIL: ",what)
    return ok
func _initialize()->void:main.call_deferred()
func read_json(name:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(name))
func raw_put(path:String,text_:String)->void:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    file.store_string(text_);file.close()
func parent_at(data:Dictionary,path:Array):
    var cursor:Variant=data
    for i in range(path.size()-1):cursor=cursor[path[i]]
    return cursor
func at(data:Dictionary,path:Array):
    var cursor:Variant=data
    for key in path:cursor=cursor[key]
    return cursor
func label(path:Array)->String:
    return "/".join(Array(path).map(func(x):return str(x)))
func reject(p,seed:Dictionary,path:Array,value:Variant,is_receipt:bool,tag:String)->void:
    var raw:=seed.duplicate(true)
    parent_at(raw,path)[path[-1]]=value
    var canonical:Dictionary=p._canonical_receipt(raw) if is_receipt else p._normalize(raw)
    mutations+=1
    ck(canonical.is_empty(),tag+" malformed "+label(path)+" -> "+str(value).left(30))
func unknown(p,seed:Dictionary,path:Array,is_receipt:bool,tag:String)->void:
    var raw:=seed.duplicate(true)
    at(raw,path)["__unexpected_stage8__"]=true
    var result:Dictionary=p._canonical_receipt(raw) if is_receipt else p._normalize(raw)
    mutations+=1
    ck(result.is_empty(),tag+" unexpected "+label(path))
func missing(p,seed:Dictionary,path:Array,is_receipt:bool,tag:String)->void:
    var raw:=seed.duplicate(true)
    parent_at(raw,path).erase(path[-1])
    var result:Dictionary=p._canonical_receipt(raw) if is_receipt else p._normalize(raw)
    mutations+=1
    ck(result.is_empty(),tag+" missing "+label(path))
func flexible(path:Array)->bool:
    # These are genuine associative ledgers: a missing optional entry may
    # be legitimate, so only shape/value/unknown IDs are adversarial.
    return not path.is_empty() and path[-1] in ["seen","artifacts","claimed","tally","unread_achievements"]
func walk(p,seed:Dictionary,path:Array,is_receipt:bool,tag:String)->void:
    var original:Variant=at(seed,path)
    if original is Dictionary:
        unknown(p,seed,path,is_receipt,tag)
        if not path.is_empty():
            for wrong in [null,true,"{}",-1,[]]:reject(p,seed,path,wrong,is_receipt,tag)
        for key in original:
            var child:=path.duplicate();child.append(key)
            if not flexible(path):missing(p,seed,child,is_receipt,tag)
            walk(p,seed,child,is_receipt,tag)
    elif original is Array:
        for wrong in [null,true,"[]",-1,{},[null],["x"],["0".repeat(64),"0".repeat(64)]]:
            reject(p,seed,path,wrong,is_receipt,tag)
    elif typeof(original)==TYPE_BOOL:
        for wrong in [null,0,1,"true",{},[]]:reject(p,seed,path,wrong,is_receipt,tag)
    elif typeof(original) in [TYPE_INT,TYPE_FLOAT]:
        for wrong in [null,true,-1,.25,"1",{},[],9223372036854775807,NAN,INF]:
            reject(p,seed,path,wrong,is_receipt,tag)
    elif typeof(original)==TYPE_STRING:
        for wrong in [null,true,0,[],{},"__invalid_stage8__"]:
            reject(p,seed,path,wrong,is_receipt,tag)
func profile_version(p,version:int)->Dictionary:
    var d:Dictionary=p.snapshot()
    d.version=version
    if version<18:d.erase("advanced_goals")
    if version<17:F.strip_mastery(d)
    if version<16:d.collection.challenges.erase("records")
    if version<15:d.erase("unread_achievements")
    if version<14:F.strip_records(d)
    if version<13:F.strip_base(d)
    if version<12:F.strip_endless(d)
    if version<11:
        d.tools.erase("legendary");d.grandfathered.tools.erase("legendary")
    if version<10:F.strip_temple(d)
    if version<9:d.collection.erase("artifacts")
    if version<8:d.collection.erase("challenges")
    if version in [5,6]:
        d.cosmetics={"aura":0,"trail":0}
        if version==5:d.cosmetics.skin=0
    if version<4:d.erase("collection")
    if version<3:d.erase("grandfathered");d.erase("gate_depths")
    if version<2:d.erase("attempt_serial");d.erase("seed_salt");d.erase("recent_layouts")
    return d
func on_disk(p)->void:
    # Real late v12 interrupted receipt from exact previous shipped code.
    var old:Dictionary=read_json("res://tests/base-v12-before.json")
    var old_receipt:Dictionary=read_json("res://tests/base-v12-receipt.json")
    ck(old.version==12 and old_receipt.before==old,"actual prior disk fixtures")
    var expected:Dictionary=p._normalize(old)
    for i in range(12):
        var path:="user://fuzz-backup-%d.json"%i
        var raw:=expected.duplicate(true)
        match i:
            0:raw.base_levels.forge=-1
            1:raw.base_levels.storage=1.5
            2:raw.resources.stone="zero"
            3:raw.tools.legendary={"owned":false}
            4:raw.recent_layouts.endless=[null]
            5:raw.collection.artifacts["fake"]={"attempts":1,"depth":99}
            6:raw.collection.challenges.claimed.fake=true
            7:raw.grandfathered=null
            8:raw.world_completed=[]
            9:raw.best_depth.ordinary=1e20
            10:raw.endless_last_attempt=-1
            11:raw.selected_world="endless"
        var primary:=JSON.stringify(raw);var backup:=JSON.stringify(expected)
        raw_put(path,primary);raw_put(path+".bak",backup)
        var model=P.new(path)
        var from_disk:Dictionary=model.snapshot()
        ck(not model.profile_blocked() and model.get_profile_notice().contains("Восстановлено"),"bounded corrupt primary uses valid known backup "+str(i))
        ck(from_disk.seed_salt!=expected.seed_salt,"backup rotation prevents old layout replay")
        from_disk.seed_salt=expected.seed_salt
        ck(from_disk==expected and FileAccess.get_file_as_string(path)==primary and FileAccess.get_file_as_string(path+".bak")==backup,"no startup rewrite or resource loss "+str(i))
        var run:Dictionary=model.begin_run()
        ck(not run.is_empty() and model.abort_run() and FileAccess.get_file_as_string(path+".corrupt")==primary,"real later commit preserves original corrupted bytes "+str(i))
        var recovered=P.new(path)
        ck(not recovered.profile_blocked() and recovered.snapshot()==model.snapshot(),"reopen exact recovered account "+str(i))
    for variant in ["unknown_world","bad_tally","future_before","foreign_seed","bad_depth","invalid_pending"]:
        var path:String="user://fuzz-receipt-"+str(variant)+".json"
        var invalid:Dictionary=old_receipt.duplicate(true)
        match variant:
            "unknown_world":invalid.run.world="fire"
            "bad_tally":invalid.tally.tnt=1
            "future_before":invalid.before.version=19
            "foreign_seed":invalid.before.seed_salt="a".repeat(32)
            "bad_depth":invalid.pending.previous_best_depth=10
            "invalid_pending":invalid.pending=null
        raw_put(path,JSON.stringify(old))
        var bytes:=JSON.stringify(invalid);raw_put(path+".settlement",bytes)
        var model=P.new(path)
        ck(model.profile_blocked() and model.begin_run().is_empty() and not model.base_upgrade("storage") and not model.base_exchange("stone","dark_stone",1),"malformed receipt blocks all writes "+variant)
        ck(model.snapshot()==expected and FileAccess.get_file_as_string(path+".settlement")==bytes,"malformed receipt no credit/delete "+variant)
func main()->void:
    var p=P.new("")
    if not ck(p.VERSION==18,"target strict current save schema"):quit(1);return
    for ver in range(1,18):
        var raw:=profile_version(p,ver)
        var canon:Dictionary=p._normalize(raw)
        if not ck(not canon.is_empty() and canon.version==18,"valid exact prior profile shape "+str(ver)):continue
        var start:=mutations;var old_bad:=bad
        walk(p,raw,[],false,"v"+str(ver))
        report["v"+str(ver)]={"mutations":mutations-start,"bad":bad-old_bad}
    var rich:Dictionary=p._normalize(read_json("res://tests/base-v12-before.json"))
    rich.base_levels={"forge":10,"storage":7,"lift":3,"repair":1}
    rich.unread_achievements={"echo_craft":true}
    ck(p._normalize(rich)==rich,"actual migrated late bank and nonzero levels valid")
    var start:=mutations;walk(p,rich,[],false,"late-v17");report["late-v17"]={"mutations":mutations-start}
    var old_receipt:Dictionary=read_json("res://tests/base-v12-receipt.json")
    ck(not p._canonical_receipt(old_receipt).is_empty(),"real v12 interrupted receipt accepted")
    start=mutations;walk(p,old_receipt,[],true,"real-v12-receipt");report["receipt-v12"]={"mutations":mutations-start}
    var modern:Dictionary=old_receipt.duplicate(true);modern.pending.burst=0;modern.pending.healthy=0;modern.before=p._normalize(old_receipt.before);modern.before.base_levels={"forge":1,"storage":1,"lift":1,"repair":1}
    ck(not p._canonical_receipt(modern).is_empty(),"equivalent current receipt with purchased base levels valid")
    start=mutations;walk(p,modern,[],true,"v17-receipt");report["receipt-v17"]={"mutations":mutations-start}
    on_disk(p)
    print("FUZZ_REPORT ",JSON.stringify(report))
    print("Stage8 strict save fuzz ",checks-bad,"/",checks,"; ",mutations," malformed variants")
    quit(1 if bad>0 else 0)
