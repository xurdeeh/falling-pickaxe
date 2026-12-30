extends SceneTree
# Controlled model transactions exercise the same persistent and run contracts
# as a natural run. Natural pace/milestones are separately tested in the route.
const P=preload("res://scripts/progression.gd")
const ORDER=["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func fund(p)->void:
    for id in p._state.resources:p._state.resources[id]=100000
func write_profile(path:String,data:Dictionary)->bool:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    if file==null:return false
    file.store_string(JSON.stringify(data));file.close()
    return true
func finish(p,depth:int)->bool:
    var r:Dictionary=p.begin_run()
    return not r.is_empty() and p.finish_run(depth,false,r.token)
func upgrade_to(p,id:String,kind:String,rank:int)->bool:
    while int(p.snapshot().tools[id][kind+"_rank"])<rank:
        if not p.upgrade(id,kind):return false
    return true
func legacy_v2(p,advanced:bool)->Dictionary:
    var d:Dictionary=p.snapshot()
    d.version=2;d.erase("collection");d.erase("gate_depths");d.erase("grandfathered")
    for id in ORDER:d.tools[id]={"owned":id=="wood","durability_rank":0,"efficiency_rank":0}
    d.tools.wood.durability_rank=1;d.tools.wood.efficiency_rank=2
    for id in d.resources:d.resources[id]=100000
    d.resources.stone=777;d.resources.tnt=9
    d.completed_runs.ordinary=2;d.best_depth.ordinary=44;d.world_completed.ordinary=true
    d.last_run_id=2;d.attempt_serial=5;d.seed_salt="abcdabcdabcdabcdabcdabcdabcdabcd"
    d.recent_layouts.ordinary=["ab".repeat(32)]
    if advanced:
        for id in ["stone","copper","iron","diamond","netherite","fire","void"]:d.tools[id].owned=true
        d.tools.diamond.durability_rank=2;d.tools.diamond.efficiency_rank=1
        d.worlds.fire=true;d.worlds.void=true
        d.completed_runs.fire=1;d.best_depth.fire=44;d.world_completed.fire=true
        d.completed_runs.void=1;d.best_depth.void=44;d.world_completed.void=true
        d.last_run_id=4;d.selected_world="void";d.selected_tool="void"
    preload("res://tests/stage54b_legacy_fixtures.gd").strip_temple(d)
    return d
func run()->void:
    var p=P.new("")
    var d:Dictionary=p.snapshot()
    ck(d.version==17,"fresh v17")
    ck(d.has("grandfathered") and d.has("gate_depths"),"explicit migration/gate records")
    fund(p)
    var initial:Dictionary=p.snapshot()
    ck(not p.can_craft("stone") and not p.craft("stone") and p.snapshot()==initial,"funded non-max predecessor cannot craft")
    var cost:Dictionary=p.get_upgrade_cost("wood","durability")
    ck(not cost.is_empty() and p.upgrade("wood","durability"),"first rank purchased")
    var debit:=true
    for id in cost:debit=debit and p.snapshot().resources[id]==initial.resources[id]-cost[id]
    ck(debit and p.snapshot().tools.wood.durability_rank==1,"rank increments by one with exact one-time resource debit")
    ck(upgrade_to(p,"wood","durability",6),"all six first durability ranks")
    ck(not p.can_craft("stone"),"one max branch is insufficient")
    ck(upgrade_to(p,"wood","efficiency",5),"five efficiency ranks")
    ck(not p.can_craft("stone"),"5/6 never enough")
    ck(upgrade_to(p,"wood","efficiency",6),"last efficiency rank")
    ck(not p.can_upgrade("wood","efficiency"),"rank cap six")
    ck(not p.can_craft("stone") and upgrade_to(p,"wood","mastery",5) and not p.can_craft("stone"),"third branch mandatory through rank five")
    ck(upgrade_to(p,"wood","mastery",6) and p.can_craft("stone") and p.craft("stone"),"maxed wood crafts stone")
    if p.has_method("get_craft_requirements"):
        var req:Dictionary=p.get_craft_requirements("copper")
        ck(req.predecessor=="stone" and req.owned and req.durability_rank==0 and req.efficiency_rank==0 and req.mastery_rank==0 and req.max_rank==6 and req.world_open,"UI craft requirements exact")
    else:ck(false,"UI craft requirements method")
    ck(not p.can_craft("copper"),"next predecessor rank gate")
    for i in range(1,ORDER.size()-1):
        var id:String=ORDER[i]
        var next:String=ORDER[i+1]
        if not p.snapshot().tools[id].owned:
            ck(false,"route cannot reach "+id);break
        ck(upgrade_to(p,id,"durability",6) and upgrade_to(p,id,"efficiency",6) and upgrade_to(p,id,"mastery",6),"18 upgrades "+id)
        if id=="iron":ck(not p.can_craft("diamond"),"gold cannot be bypassed")
        if id=="diamond":
            ck(finish(p,200) and not p.snapshot().worlds.fire,"deep run with wrong permanent pick does not unlock fire")
            ck(p.equip("diamond") and finish(p,95) and not p.snapshot().worlds.fire,"qualifying 95m still locked")
            ck(finish(p,96) and p.snapshot().worlds.fire,"qualifying diamond 96m unlocks fire")
            ck(p.snapshot().best_depth.ordinary==200,"unqualified best remains recorded")
        if id=="fire":
            ck(p.select_world("fire") and p.equip("diamond") and finish(p,300) and not p.snapshot().worlds.void,"wrong permanent tool 300m cannot unlock void")
            ck(p.equip("fire") and finish(p,127) and not p.snapshot().worlds.void,"127m still locked")
            ck(finish(p,128) and p.snapshot().worlds.void,"fire with permanent fire pick128m opens void")
        ck(p.can_craft(next) and p.craft(next),"strict next craft "+next)
    if p.snapshot().tools.void.owned:
        ck(p.equip("void") and p.select_world("void") and finish(p,159) and not p.snapshot().world_completed.void,"optional void gate threshold")
        ck(finish(p,160) and p.snapshot().world_completed.void,"optional void gate earned")
        var valid:Dictionary=p.snapshot()
        ck(p._normalize(valid)==valid,"v3 roundtrip exact")
        var broken:Dictionary=valid.duplicate(true);broken.tools.gold.owned=false;broken.tools.gold.durability_rank=0;broken.tools.gold.efficiency_rank=0;broken.tools.gold.mastery_rank=0
        ck(p._normalize(broken).is_empty(),"invalid fresh diamond ownership without gold rejected")
        broken=valid.duplicate(true);broken.tools.wood.efficiency_rank=5
        ck(p._normalize(broken).is_empty(),"fresh child with non-max predecessor rejected")
        broken=valid.duplicate(true);if broken.has("gate_depths"):broken.gate_depths.fire=127
        ck(p._normalize(broken).is_empty(),"inconsistent opened world with insufficient qualifying proof rejected")
    var old:Dictionary=legacy_v2(P.new(""),true)
    var expected=old.duplicate(true)
    for key in ["completed_runs","best_depth"]:expected[key].temple=0
    expected.worlds.temple=false
    expected.recent_layouts.temple=[]
    for key in ["completed_runs","best_depth"]:expected[key].endless=0
    expected.worlds.endless=false
    expected.recent_layouts.endless=[]
    for id in P.Defs.TEMPLE_IDS:expected.resources[id]=0
    var migrated:Dictionary=p._normalize(old)
    ck(not migrated.is_empty() and migrated.version==17,"v2 grandfather migration accepted")
    if not migrated.is_empty() and migrated.has("grandfathered"):
        ck(migrated.tools.wood.durability_rank==2 and migrated.tools.wood.efficiency_rank==4,"rank migration doubles")
        ck(migrated.tools.diamond.durability_rank==4 and migrated.tools.diamond.efficiency_rank==2,"advanced old rank migration doubles")
        ck(not migrated.tools.gold.owned and migrated.tools.diamond.owned and migrated.tools.void.owned,"missing former optional gold not manufactured or confiscated")
        ck(migrated.selected_tool=="void" and migrated.selected_world=="void" and migrated.worlds==expected.worlds,"already open and equipped retained")
        ck(migrated.resources==expected.resources and migrated.best_depth==expected.best_depth and migrated.completed_runs==expected.completed_runs,"all earned historical data preserved")
        ck(migrated.seed_salt==old.seed_salt and migrated.attempt_serial==old.attempt_serial and migrated.recent_layouts==expected.recent_layouts,"attempt provenance unchanged")
        ck(migrated.world_completed.void,"legacy void optional milestone retained")
        ck(p._normalize(migrated)==migrated,"grandfathered v3 can reload")
        var fake:Dictionary=migrated.duplicate(true)
        fake.grandfathered.tools.gold=true
        ck(p._normalize(fake).is_empty(),"cannot grandfather unowned tool")
        p._state=migrated
        ck(p.can_equip("diamond") and p.equip("diamond"),"can still equip legacy diamond even missing gold")
        ck(not p.can_craft("gold"),"new craft in migrated profile still needs max predecessor")
        fund(p)
        ck(upgrade_to(p,"iron","durability",6) and upgrade_to(p,"iron","efficiency",6) and upgrade_to(p,"iron","mastery",6) and p.craft("gold"),"can fill missing grandfathered gold via normal gate")
        ck(p.snapshot().tools.void.owned and p.snapshot().worlds==expected.worlds,"filling gap never revokes former access")
    else:ck(false,"actual grandfather metadata present")
    var low:Dictionary=p._normalize(legacy_v2(P.new(""),false))
    ck(not low.is_empty() and not low.worlds.fire and not low.world_completed.ordinary and low.best_depth.ordinary==44,"legacy locked world not silently opened at old milestone")
    var old_invalid:Dictionary=old.duplicate(true);old_invalid.tools.wood.durability_rank=6
    ck(p._normalize(old_invalid).is_empty(),"cannot migrate invalid v2 ranks")
    var v1:Dictionary=old.duplicate(true);v1.version=1
    for key in ["seed_salt","attempt_serial","recent_layouts"]:v1.erase(key)
    var v1_new:Dictionary=p._normalize(v1)
    ck(not v1_new.is_empty() and v1_new.version==17 and v1_new.tools.void.owned and v1_new.attempt_serial==4,"legacy v1 migration with old shape and retained access")
    # Exercise actual on-disk read/migration/atomic replacement. No player
    # profile is used: a unique fixture inside the test user's user://.
    var path:="user://54b-migration-%d.json"%Time.get_ticks_usec()
    ck(write_profile(path,old),"legacy fixture write")
    var loaded=P.new(path)
    ck(not loaded.profile_blocked() and loaded.snapshot().version==17 and loaded.snapshot().selected_tool=="void","v2 on-disk load accepted and exposes migrated v17")
    ck(loaded.equip("diamond"),"migrated profile first regular transaction atomically saves")
    var persisted:Dictionary=loaded.snapshot()
    ck(loaded._read_raw(path).version==17 and loaded._read_raw(path+".bak").version==17,"primary and historical backup canonical v17")
    ck(P.new(path).snapshot()==persisted,"post-migration primary reload byte-equivalent model")
    ck(P.new(path+".bak").snapshot().selected_tool=="void","pre-transaction backup retains prior permanent tool")
    var future:Dictionary=persisted.duplicate(true);future.version=18
    var future_path:=path+".future"
    ck(write_profile(future_path,persisted) and write_profile(future_path+".bak",future),"future backup fixture")
    var blocked=P.new(future_path)
    ck(blocked.profile_blocked() and not blocked.equip("wood") and blocked.begin_run().is_empty(),"future-version backup no-overwrite guard remains")
    ck(blocked._read_raw(future_path+".bak").version==18,"unsupported file preserved")
    var forged:Dictionary=persisted.duplicate(true)
    forged.gate_depths.ordinary=int(forged.best_depth.ordinary)+1
    ck(p._normalize(forged).is_empty(),"qualifying depth may not exceed real best depth")
    forged=persisted.duplicate(true);forged.grandfathered.erase("tools")
    ck(p._normalize(forged).is_empty(),"invalid migration metadata rejected without partial reset")
    print("5.4B progression: %d/%d"%[checks-failed,checks])
    quit(0 if failed==0 else 1)
