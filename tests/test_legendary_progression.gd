extends SceneTree
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const B=preload("res://scripts/achievements.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const RECIPE={"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24}
const RANKS={"durability":[{"temple_stone":120,"moss_stone":50},{"temple_brick":140,"abyss_stone":90},{"temple_stone":180,"gilded_brick":50},{"temple_brick":190,"moss_stone":85},{"temple_stone":250,"abyss_stone":145},{"temple_brick":265,"rune":24}],"efficiency":[{"moss_stone":80,"sun_ore":45},{"abyss_stone":115,"tide_crystal":27},{"gilded_brick":50,"sun_ore":60},{"abyss_stone":130,"tide_crystal":45},{"moss_stone":110,"sun_ore":90},{"gilded_brick":70,"tide_crystal":55}]}
const RECEIPT_PATH="user://legendary-red-v10.json"
class Cut extends "res://scripts/progression.gd":
    var cut:=false
    func _stage_file(path:String,data:Dictionary)->bool:
        if cut and path==_path+".tmp":return false
        return super._stage_file(path,data)
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func put(path:String,data:Dictionary)->void:
    var f=FileAccess.open(path,FileAccess.WRITE)
    f.store_string(JSON.stringify(data))
    f.close()
func old_shape(source:Dictionary)->Dictionary:
    var d:=source.duplicate(true)
    F.strip_endless(d)
    d.version=10
    d.tools.erase("legendary")
    d.grandfathered.tools.erase("legendary")
    return d
func near_ready(p,complete:=true)->Dictionary:
    var d:Dictionary=F.historical_all(p)
    for id in d.tools:
        if id=="legendary":continue
        d.tools[id]={"owned":true,"durability_rank":6,"efficiency_rank":6,"mastery_rank":6}
    d.worlds.temple=complete
    var items:Dictionary=p.Artifacts.ITEMS
    for id in items:
        if not complete and id=="moon":continue
        var a:Dictionary=items[id]
        d.collection.seen[a.block]=true
        d.collection.artifacts[id]={"attempts":1,"depth":a.min}
    d.collection.blocks=100
    d.selected_tool="void"
    d.seed_salt="0123456789abcdef0123456789abcdef"
    for id in D.NAMES:d.resources[id]=0 if id=="tnt" else 10000
    return d
func make_baseline_receipt()->void:
    var m=Cut.new(RECEIPT_PATH)
    if FileAccess.file_exists(RECEIPT_PATH+".settlement"):return
    var run:Dictionary=m.begin_run()
    check(not run.is_empty(),"v10 genuine reservation")
    m.record_block("stone",run.token)
    m.record_block("coal_ore",run.token)
    m.cut=true
    check(not m.finish_run(25,false,run.token,"manual",12.5,2,0),"v10 real interrupted save")
    check(FileAccess.file_exists(RECEIPT_PATH+".settlement"),"v10 genuine receipt on disk")
    print("V10 fixture ",ProjectSettings.globalize_path(RECEIPT_PATH))
func verify_receipt()->void:
    # RED generated the actual v10 receipt. Fresh later runs reconstruct the
    # exact historical shape from a genuine interrupted transaction, with no
    # hand-written fabricated loot or pending fields.
    var path:=RECEIPT_PATH
    if not FileAccess.file_exists(path+".settlement"):
        path="user://legendary-compat-v10-%d.json"%Time.get_ticks_usec()
        var cut=Cut.new(path)
        var attempt:=cut.begin_run()
        check(not attempt.is_empty(),"compat reservation")
        cut.record_block("stone",attempt.token);cut.record_block("coal_ore",attempt.token)
        cut.cut=true
        check(not cut.finish_run(25,false,attempt.token,"manual",12.5,2,0),"compat cut at production boundary")
        var rec:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path+".settlement"))
        rec.pending.erase("burst");rec.pending.erase("healthy");rec.before=old_shape(rec.before)
        put(path+".settlement",rec)
        for file in [path,path+".bak"]:
            if FileAccess.file_exists(file):
                var raw_profile:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
                put(file,old_shape(raw_profile))
    var bytes:=FileAccess.get_file_as_bytes(path+".settlement")
    var r:Dictionary=JSON.parse_string(bytes.get_string_from_utf8())
    check(r.before.version==10 and r.tally=={"stone":1.0,"coal_ore":1.0},"old real receipt version and ledger")
    var candidate:=P.new(path)
    var s:=candidate.snapshot()
    check(not candidate.profile_blocked() and not candidate.pending_save() and s.version==17 and s.resources.stone==1 and s.resources.coal_ore==1 and s.last_run_id==1 and s.completed_runs.ordinary==1 and s.best_depth.ordinary==25,"migrated old receipt settles")
    check(not FileAccess.file_exists(path+".settlement") and P.new(path).snapshot()==s,"old receipt retired, same reopen")
    var f=FileAccess.open(path+".settlement",FileAccess.WRITE)
    f.store_buffer(bytes);f.close()
    check(P.new(path).snapshot()==s and not FileAccess.file_exists(path+".settlement"),"replayed committed v10 receipt cannot pay twice")
func run()->void:
    if P.VERSION==10:
        make_baseline_receipt()
    var fresh=P.new("")
    check(P.VERSION==17 and fresh.snapshot().tools.size()==10 and fresh.snapshot().tools.has("legendary"),"version 17 tenth tool")
    check(D.TOOLS.has("legendary"),"legendary definition")
    if not D.TOOLS.has("legendary"):
        print("Legendary progression RED ",checks-failures,"/",checks)
        quit(1);return
    var def:Dictionary=D.TOOLS.legendary
    check(def.name=="Эхо глубин","approved revealed name")
    check(def.hp==2980 and def.resistance==9 and def.power==5 and def.requires=="void" and def.world=="temple" and def.recipe==RECIPE,"exact definition")
    check(D.UPGRADES.legendary.durability==RANKS.durability and D.UPGRADES.legendary.efficiency==RANKS.efficiency and D.MASTERY_UPGRADES.legendary.size()==6,"twelve existing exact ranks plus six mastery ranks")
    verify_receipt()
    var p=P.new("")
    var closed:Dictionary=near_ready(p,false)
    p._state=closed.duplicate(true)
    check(not p.can_craft("legendary") and not p.craft("legendary"),"8/9 artifacts lock")
    check(p.next_goal().kind=="world" and p.next_goal().world=="temple","closed temple goal uses artifacts")
    check("эхо глубин" not in String(p.next_goal().text).to_lower() and "легендар" not in String(p.next_goal().text).to_lower(),"name concealed before Temple access")
    var ready:=near_ready(p,true)
    p._state=ready.duplicate(true)
    check(p._normalize(ready)==ready and p.can_craft("legendary"),"open temple 9/9 and previous full")
    var old:=old_shape(ready)
    var migrated:Dictionary=p._normalize(old)
    check(not migrated.is_empty() and old_shape(migrated)==old and not migrated.grandfathered.tools.legendary and migrated.tools.void.mastery_rank==0 and migrated.mastery_legacy_owned.void and migrated.mastery_legacy_maxed.void,"v10 migration preserves old ownership/earned max, starts new mastery0")
    var malformed:=old.duplicate(true);malformed.tools.erase("void")
    check(p._normalize(malformed).is_empty(),"reject incomplete v10")
    malformed=old.duplicate(true);malformed.tools.legendary=ready.tools.legendary
    check(p._normalize(malformed).is_empty(),"reject injected new tool in prior profile")
    malformed=old.duplicate(true);malformed.grandfathered.tools.legendary=false
    check(p._normalize(malformed).is_empty(),"reject injected new mark in prior profile")
    malformed=ready.duplicate(true);malformed.grandfathered.tools.legendary=true
    check(p._normalize(malformed).is_empty(),"reject legendary legacy mark")
    malformed=ready.duplicate(true);malformed.version=18
    check(p._normalize(malformed).is_empty(),"reject future")
    for kind in ["durability","efficiency","mastery"]:
        p._state=ready.duplicate(true);p._state.tools.void[kind+"_rank"]=5
        check(not p.can_craft("legendary") and not p.craft("legendary"),"previous "+kind+" 5/6 lock")
        check("эхо глубин" not in String(p.next_goal().text).to_lower() and "легендар" not in String(p.next_goal().text).to_lower(),"name concealed before Void rank "+kind)
    for id in RECIPE:
        p._state=ready.duplicate(true);p._state.resources[id]=RECIPE[id]-1
        var snapshot:Dictionary=p.snapshot()
        check(not p.can_craft("legendary") and not p.craft("legendary") and p.snapshot()==snapshot,"shortage "+id)
    p._state=ready.duplicate(true)
    check(p.next_goal().kind=="craft" and p.next_goal().tool=="legendary","legendary goal")
    check(p.next_goal().text=="Создайте кирку «Эхо глубин»","grammatical craft goal")
    var pending:=p.begin_run()
    check(not pending.is_empty() and not p.can_craft("legendary") and not p.craft("legendary"),"active run blocks craft")
    check(p.abort_run(),"abort fixture")
    p._state=ready.duplicate(true)
    check(p.craft("legendary"),"craft once")
    var expected:Dictionary=ready.duplicate(true)
    for id in RECIPE:expected.resources[id]-=RECIPE[id]
    expected.tools.legendary.owned=true
    expected.worlds.endless=true # new mode unlocks on this actual craft
    expected.unread_achievements.echo_craft=true
    check(p.snapshot()==expected and p.snapshot().selected_tool=="void","exact four debits and no implicit equip")
    check(not p.craft("legendary") and p.snapshot()==expected,"double craft refused")
    check(p.next_goal().tool=="legendary" and p.next_goal().kind=="upgrade","new tool ranks next (completed void legacy fixture)")
    check(p.next_goal().text=="Прокачайте кирку «Эхо глубин»","grammatical upgrade goal")
    var badge:Dictionary={}
    for b in B.list(ready):badge[b[4]]=b
    check(badge.arsenal[2]==badge.arsenal[3] and badge.all[2]==badge.all[3],"earned old arsenal and mastery stay earned")
    var spent:Dictionary={}
    for kind in RANKS:
        for i in 6:
            var cost:Dictionary=RANKS[kind][i]
            check(p.get_upgrade_cost("legendary",kind)==cost,"cost "+kind+str(i))
            var before:=p.snapshot()
            for id in cost:spent[id]=int(spent.get(id,0))+cost[id]
            check(p.upgrade("legendary",kind),"paid "+kind+str(i))
            for id in cost:before.resources[id]-=cost[id]
            before.tools.legendary[kind+"_rank"]+=1
            check(before==p.snapshot(),"debit exact "+kind+str(i))
        check(p.get_upgrade_cost("legendary",kind).is_empty() and not p.upgrade("legendary",kind),"cap "+kind)
    check(spent.size()==8 and spent.keys().all(func(id):return id in D.TEMPLE_IDS),"all existing temple materials used")
    check(not p.snapshot().unread_achievements.has("echo_max"),"two old branches alone do not max a freshly crafted Echo")
    for i in 6:
        var cost:Dictionary=D.MASTERY_UPGRADES.legendary[i]
        check(p.get_upgrade_cost("legendary","mastery")==cost and not cost.is_empty(),"mastery cost "+str(i))
        var before:Dictionary=p.snapshot()
        check(p.upgrade("legendary","mastery"),"paid mastery "+str(i))
        for id in cost:before.resources[id]-=cost[id]
        before.tools.legendary.mastery_rank+=1
        if i==5:before.unread_achievements.echo_max=true
        check(before==p.snapshot(),"exact mastery debit and new max badge "+str(i))
    check(p.get_upgrade_cost("legendary","mastery").is_empty() and not p.upgrade("legendary","mastery"),"mastery cap")
    for d in 7:
        for e in 7:
            var s:=P.ranked_stats("legendary",d,e)
            check(s.hp==floori(2980*(100+d)/100.0) and s.resistance==9+e and s.power==5,"rank stats "+str(d)+":"+str(e))
    check(p.get_tool_stats("legendary").hp==3158 and p.get_tool_stats("legendary").resistance==15 and p.get_tool_stats("legendary").mastery_rank==6 and p.equip("legendary") and p.select_world("temple"),"max and equip")
    check(p.next_goal().kind=="record","next record after old and new progression")
    var path:="user://legendary-profile-%d.json"%Time.get_ticks_usec()
    put(path,p.snapshot())
    check(P.new(path).snapshot()==p.snapshot(),"reload exact legendary state")
    print("Legendary progression ",checks-failures,"/",checks)
    quit(1 if failures else 0)
