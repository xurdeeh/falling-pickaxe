extends SceneTree
# Test-only fixtures. Production state is changed only via the public operations
# under test; the seeded model represents a bank immediately before legendary craft.
const Model=preload("res://scripts/progression.gd")
const Defs=preload("res://scripts/progression_defs.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const MODE:="endless"
const OLD_WORLDS:=["ordinary","fire","void","temple"]
const WORLD_FIELDS:=["worlds","best_depth","completed_runs","world_completed","recent_layouts","gate_depths"]
class Cut extends "res://scripts/progression.gd":
    var interrupt:=false
    func _stage_file(path:String,data:Dictionary)->bool:
        if interrupt and path==_path+".tmp":return false
        return super._stage_file(path,data)
var checks:=0
var failures:=0
func ck(condition:bool,label:String)->void:
    checks+=1
    if not condition:failures+=1;printerr("FAIL ",label)
func put(path:String,data:Dictionary)->void:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    file.store_string(JSON.stringify(data))
    file.close()
func read_json(path:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(path))
func ready(p)->Dictionary:
    var d:Dictionary=p.snapshot()
    d.selected_world="fire"
    d.selected_tool="void"
    for t in d.tools:
        if t!="legendary":d.tools[t]={"owned":true,"durability_rank":6,"efficiency_rank":6,"mastery_rank":6}
    for w in ["ordinary","fire"]:
        d.world_completed[w]=true
        d.gate_depths[w]=96 if w=="ordinary" else 128
        d.best_depth[w]=d.gate_depths[w]
        d.completed_runs[w]=1
    for w in OLD_WORLDS:d.worlds[w]=true
    d.attempt_serial=2;d.last_run_id=2
    for id in p.Artifacts.ITEMS:
        var a:Dictionary=p.Artifacts.ITEMS[id]
        d.collection.seen[a.block]=true
        d.collection.artifacts[id]={"attempts":1,"depth":a.min}
    d.collection.blocks=100
    for id in Defs.TOOLS.legendary.recipe:d.resources[id]=Defs.TOOLS.legendary.recipe[id]
    return d
func v11(d:Dictionary)->Dictionary:
    var result:=d.duplicate(true);result.version=11;Fixtures.strip_mastery(result)
    result.erase("endless_last_attempt")
    result.erase("base_levels")
    result.erase("tool_records")
    result.collection.challenges.erase("records");result.erase("unread_achievements")
    for field in WORLD_FIELDS:result[field].erase(MODE)
    result.grandfathered.worlds.erase(MODE)
    return result
func _initialize()->void:run.call_deferred()
func run()->void:
    var p:Variant=Model.new("")
    if p.VERSION==11 and "--record-v11" in OS.get_cmdline_user_args():
        # Genuine v11 receipt with legendary already owned, captured by the
        # baseline before implementing v12. The test can also recreate its
        # historical shape from a real interrupted ordinary transaction.
        var old=Cut.new("user://stage5-before-v12-fixture.json")
        old._state=ready(old)
        ck(old.craft("legendary"),"old genuine craft")
        var rr:Dictionary=old.begin_run()
        old.record_block("stone",rr.token)
        old.interrupt=true
        ck(not old.finish_run(27,false,rr.token,"manual",2.5),"old genuine cut")
    ck(p.VERSION==17 and p.has_method("can_enter_endless"),"v17 retains separate endgame API")
    if not p.has_method("can_enter_endless"):
        print("Bottomless progression RED ",checks-failures,"/",checks)
        quit(1);return
    var fresh:Dictionary=p.snapshot()
    ck(fresh.version==17 and not p.can_enter_endless() and not p.select_world(MODE),"fresh mode locked")
    ck(p.preview_run(MODE).is_empty() and p.begin_run(MODE).is_empty() and p.snapshot()==fresh,"locked preview/begin do not consume attempt")
    ck(p.preview_run("unknown").is_empty() and p.begin_run("fire").is_empty() and p.snapshot()==fresh,"bad override rejected")
    p._state=ready(p)
    var pre:Dictionary=p.snapshot()
    var legacy_pre:Dictionary=pre.duplicate(true);Fixtures.expect_migrated_mastery(legacy_pre)
    var loaded_pre:Dictionary=p._normalize(v11(pre))
    ck(loaded_pre==legacy_pre and not p.can_enter_endless(),"v11 preserves old ranks but grants no mastery or free unlock")
    var migrated=Model.new("");migrated._state=loaded_pre
    ck(not migrated.can_craft("legendary") and not migrated.can_enter_endless(),"future legacy craft still requires mastery")
    ck(p.craft("legendary") and p.can_enter_endless(),"craft unlocks before any upgrade/equip")
    var unlocked:Dictionary=p.snapshot()
    ck(unlocked.selected_tool=="void" and unlocked.selected_world=="fire" and unlocked.tools.legendary.durability_rank==0 and unlocked.worlds.endless,"no forced equip/world/upgrade")
    var expected_legacy:=unlocked.duplicate(true);expected_legacy.unread_achievements={};Fixtures.expect_migrated_mastery(expected_legacy)
    ck(unlocked.unread_achievements=={"echo_craft":true} and p._normalize(v11(unlocked))==expected_legacy,"already crafted v11 enters without retroactive notifications")
    ck(not p.can_select_world(MODE) and not p.select_world(MODE),"not a Workshop world")
    var foreign:=unlocked.duplicate(true);foreign.selected_world=MODE
    ck(p._normalize(foreign).is_empty(),"malformed selected-world override rejected")
    foreign=pre.duplicate(true);foreign.worlds.endless=true
    ck(p._normalize(foreign).is_empty(),"forged unlock rejected")
    foreign=v11(unlocked);foreign.best_depth.endless=0
    ck(p._normalize(foreign).is_empty(),"v11 does not accept partial v12 fields")
    foreign=v11(unlocked);foreign.tools.legendary="malformed"
    ck(p._normalize(foreign).is_empty(),"malformed v11 legendary ownership rejected")
    var regular:Dictionary=p.preview_run()
    var end:Dictionary=p.preview_run(MODE)
    ck(end.world==MODE and regular.world=="fire" and end.seed!=regular.seed and end==p.preview_run(MODE),"stable domain-separated previews")
    var r:Dictionary=p.begin_run(MODE)
    ck(r.world==MODE and r.tool=="void" and r.seed==end.seed and r.fingerprint==end.fingerprint and r.section==0,"actual endgame reservation")
    ck(not p.can_enter_endless() and p.begin_run(MODE).is_empty(),"no nested run")
    var reserved:Dictionary=p.snapshot()
    ck(reserved.selected_world=="fire" and reserved.recent_layouts.endless==[r.fingerprint] and reserved.recent_layouts.fire==unlocked.recent_layouts.fire,"independent history")
    ck(p.record_block("rune",r.token,89) and p.record_block("stone",r.token,90) and not p.record_block("tnt",r.token,91),"normal block accounting")
    ck(p.finish_run(101,false,r.token,"manual",3.25,3,1),"settle actual run")
    var s:Dictionary=p.snapshot()
    var result:Dictionary=p.result_summary()
    ck(result.world==MODE and result.new_record and result.previous_best_depth==0 and result.earned=={"rune":1,"stone":1} and not result.milestone,"separate results without multiplier")
    ck(s.best_depth.endless==101 and s.completed_runs.endless==1 and s.resources.rune==unlocked.resources.rune+1 and s.resources.stone==unlocked.resources.stone+1 and s.collection.artifacts==unlocked.collection.artifacts,"endgame record and single reward")
    for w in OLD_WORLDS:
        ck(s.best_depth[w]==unlocked.best_depth[w] and s.completed_runs[w]==unlocked.completed_runs[w] and s.gate_depths[w]==unlocked.gate_depths[w] and s.recent_layouts[w]==unlocked.recent_layouts[w],"untouched old world "+w)
    var again:Dictionary=p.begin_run(MODE)
    ck(again.world==MODE and again.section==1 and again.seed!=r.seed and again.fingerprint!=r.fingerprint,"repeat mode, new layout")
    ck(p.finish_run(85,false,again.token) and not p.result_summary().new_record and p.result_summary().previous_best_depth==101,"lower run leaves record intact")
    var normal:Dictionary=p.begin_run()
    ck(normal.world=="fire" and normal.section==1 and p.abort_run(),"normal Play still uses selected world")
    ck(p.snapshot().best_depth.endless==101 and p.snapshot().completed_runs.endless==2,"normal abort preserves endgame")
    var bad:=s.duplicate(true);bad.endless_last_attempt=0
    ck(p._normalize(bad).is_empty(),"missing reservation marker fails closed")
    verify_legacy(fresh)
    verify_cut(unlocked)
    verify_v11(unlocked)
    print("Bottomless progression ",checks-failures,"/",checks)
    quit(1 if failures else 0)
func verify_cut(unlocked:Dictionary)->void:
    for broken_primary in [false,true]:
        var path:="user://bottomless-%s-%d.json"%[str(broken_primary),Time.get_ticks_usec()]
        put(path,unlocked)
        var cut:Variant=Cut.new(path)
        var r:Dictionary=cut.begin_run(MODE)
        if r.is_empty():ck(false,"real reservation");return
        cut.record_block("temple_stone",r.token);cut.record_block("coal_ore",r.token)
        cut.interrupt=true
        ck(not cut.finish_run(197,false,r.token,"manual",7.25,2,0) and FileAccess.file_exists(path+".settlement"),"durable pending receipt")
        var receipt:=read_json(path+".settlement")
        var forged:=receipt.duplicate(true);forged.run.world=unlocked.selected_world;forged.pending.previous_best_depth=unlocked.best_depth[unlocked.selected_world]
        ck(cut._canonical_receipt(forged).is_empty(),"endless reservation cannot become regular receipt")
        if broken_primary:
            var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string("{");f.close()
        var recovered=Model.new(path)
        var s:Dictionary=recovered.snapshot()
        ck(not recovered.profile_blocked() and s.best_depth.endless==197 and s.completed_runs.endless==1 and s.last_run_id==int(unlocked.last_run_id)+1 and s.resources.temple_stone==int(unlocked.resources.temple_stone)+1,"recovered genuine credit once, broken primary="+str(broken_primary))
        ck(recovered.result_summary().world==MODE and recovered.result_summary().earned=={"temple_stone":1,"coal_ore":1} and s.selected_world==unlocked.selected_world,"recovered endgame result only")
        put(path+".settlement",receipt)
        var repeated=Model.new(path)
        ck(not repeated.profile_blocked() and repeated.snapshot()==s and not FileAccess.file_exists(path+".settlement"),"stale post-commit receipt never repays")
func verify_v11(unlocked:Dictionary)->void:
    var path:="user://stage5-before-v12-fixture.json"
    if not FileAccess.file_exists(path+".settlement"):
        path="user://bottomless-old-%d.json"%Time.get_ticks_usec()
        put(path,unlocked)
        var cut:Variant=Cut.new(path);var run:Dictionary=cut.begin_run()
        cut.record_block("stone",run.token);cut.interrupt=true
        ck(not cut.finish_run(27,false,run.token,"manual",2.5),"historical shape from real production write")
        for file in [path,path+".bak"]:put(file,v11(read_json(file)))
        var receipt:=read_json(path+".settlement");receipt.pending.erase("burst");receipt.pending.erase("healthy");receipt.before=v11(receipt.before)
        put(path+".settlement",receipt)
    var receipt:=read_json(path+".settlement")
    ck(receipt.before.version==11 and receipt.run.world=="fire","actual v11 receipt shape")
    var saved=Model.new(path)
    var s:Dictionary=saved.snapshot()
    ck(not saved.profile_blocked() and s.worlds.endless and s.best_depth.endless==0 and s.completed_runs.endless==0 and s.selected_world=="fire" and s.resources.stone==int(receipt.before.resources.stone)+1,"prior ordinary receipt settles without leaking to new mode")
    ck(s.completed_runs.fire==int(receipt.before.completed_runs.fire)+1 and saved.result_summary().earned=={"stone":1} and not FileAccess.file_exists(path+".settlement"),"exact v11 credit and retirement")

func verify_legacy(fresh:Dictionary)->void:
    var p=Model.new("")
    for version in range(1,12):
        var old:=v11(fresh)
        old.version=version
        if version<11:
            old.tools.erase("legendary");old.grandfathered.tools.erase("legendary")
        if version<10:
            for field in WORLD_FIELDS:old[field].erase("temple")
            old.grandfathered.worlds.erase("temple")
            for id in Defs.TEMPLE_IDS:old.resources.erase(id)
        if version<9:old.collection.erase("artifacts")
        if version<8:old.collection.erase("challenges")
        if version in [5,6]:
            old.cosmetics={"aura":0,"trail":0}
            if version==5:old.cosmetics.skin=0
        if version<4:old.erase("collection")
        if version<3:old.erase("grandfathered");old.erase("gate_depths")
        if version<2:old.erase("attempt_serial");old.erase("seed_salt");old.erase("recent_layouts")
        var canonical:Dictionary=p._normalize(old)
        ck(not canonical.is_empty() and canonical.version==17 and canonical.base_levels=={"forge":0,"storage":0,"lift":0,"repair":0} and not canonical.worlds.endless and canonical.best_depth.endless==0 and canonical.endless_last_attempt==0 and canonical.recent_layouts.endless.is_empty(),"exact pre-stage-5 shape v"+str(version))
        old.endless_last_attempt=0
        ck(p._normalize(old).is_empty(),"reject new fields stamped v"+str(version))
    # Shipped, independently obtained historical saves with actual earnings.
    var actual:=[read_json("res://tests/stage5_actual_41_fire_milestone.json").profile,read_json("res://tests/stage55-r2-earned-v3.json")]
    for raw:Dictionary in actual:
        var old_keys:Array=raw.resources.keys()
        var d:Dictionary=p._normalize(raw)
        ck(not d.is_empty() and not d.worlds.endless and d.last_run_id==raw.last_run_id and d.selected_world==raw.selected_world and d.selected_tool==raw.selected_tool,"historical earned v"+str(raw.version)+" keeps selected gear and ordinary runs")
        if d.is_empty():continue
        var identical:=true
        for id in old_keys:identical=identical and d.resources[id]==raw.resources[id]
        for w in raw.best_depth:identical=identical and d.best_depth[w]==raw.best_depth[w] and d.completed_runs[w]==raw.completed_runs[w]
        ck(identical,"all historical earned resources, records and counts preserved v"+str(raw.version))
