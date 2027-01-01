extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label); print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func save_fixture(path:String,state:Dictionary)->void:
    var f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(state));f.close()
func funds(snapshot:Dictionary)->Dictionary:
    for k in snapshot.resources:snapshot.resources[k]=1000000
    return snapshot
func earned(state:Dictionary)->Dictionary:
    var result:Dictionary=state.duplicate(true)
    for key in ["seed_salt","attempt_serial","recent_layouts"]:result.erase(key)
    return result
func legacy_v1(state:Dictionary)->Dictionary:
    return Fixtures.legacy_shape(state,1)
func run()->void:
    var script=load("res://scripts/progression.gd") if ResourceLoader.exists("res://scripts/progression.gd") else null
    check(script!=null,"Progression model exists")
    if script==null:quit(1);return
    var p=script.new("")
    var initial:Dictionary=p.snapshot()
    check(initial.version==18 and initial.selected_tool=="wood" and initial.selected_world=="ordinary", "fresh versioned profile")
    check(initial.tools.size()==10 and initial.tools.wood.owned and initial.worlds=={"ordinary":true,"fire":false,"void":false,"temple":false,"endless":false},"wood and ordinary only")
    check(initial.resources.size()==51 and initial.resources.values().all(func(n):return n==0),"all typed resource counts initially zero")
    check(p.get_tool_stats("wood").hp==400 and p.get_tool_stats("gold").hp==977 and p.get_tool_stats("gold").resistance==4,"baseline and gold stats")
    check(p.get_tool_defs().stone.recipe.size()>=2 and p.get_tool_defs().stone.requires=="wood" and p.get_tool_defs().diamond.requires=="gold" and p.get_tool_defs().diamond.recipe.size()>=2,"multi-material recipes and sequential ladder")
    check(not p.craft("stone") and not p.equip("iron") and not p.select_world("fire") and not p.craft("garbage") and p.snapshot()==initial,"locked/unknown/poor actions do not mutate")
    var r:Dictionary=p.begin_run()
    check(r.tool=="wood" and r.world=="ordinary" and r.section==0 and r.hp==400 and r.id==1,"snapshot run config")
    check(not p.equip("wood") and not p.select_world("ordinary") and not p.upgrade("wood","durability") and p.begin_run().is_empty(),"run excludes profile actions")
    for mat in ["stone","stone","gold_ore","tnt"]:check(p.record_block(mat,p.active_token())==(mat!="tnt"),"only collectible erased material tally")
    check(not p.record_block("unknown",p.active_token()) and earned(p.snapshot())==earned(initial) and p.snapshot().attempt_serial==1,"pending run not banked; attempt reserved only")
    check(p.finish_run(12,false,p.active_token()) and p.snapshot().resources.stone==2 and p.snapshot().resources.gold_ore==1 and p.snapshot().resources.tnt==0,"terminal credits actual tally")
    check(not p.finish_run(12,false,p.active_token()) and p.snapshot().resources.stone==2 and p.snapshot().last_run_id==1,"duplicate finish never double credits")
    check(p.snapshot().best_depth.ordinary==12 and p.snapshot().completed_runs.ordinary==1,"run achievement tracked")
    check(p.begin_run().section==1 and p.record_block("stone",p.active_token()) and p.abort_run() and p.snapshot().resources.stone==2,"interrupted run gives no loot")
    var base="user://stage5-fixture.json"
    save_fixture(base,funds(initial.duplicate(true)))
    p=script.new(base)
    check(not p.can_craft("stone") and not p.can_craft("iron"),"ownership alone cannot bypass predecessor ranks")
    for tool in ["stone","copper","iron","gold","diamond","netherite","fire","void"]:
        var predecessor:String=p.get_tool_defs()[tool].requires
        for kind in ["durability","efficiency","mastery"]:
            for level in range(6):
                var before:Dictionary=p.snapshot()
                var cost:Dictionary=p.get_upgrade_cost(predecessor,kind)
                check(not cost.is_empty() and p.upgrade(predecessor,kind),"buy rank "+predecessor+"/"+kind+"/"+str(level+1))
                for k in cost:check(p.snapshot().resources[k]==before.resources[k]-cost[k],"exact upgrade debit "+k)
            check(not p.can_upgrade(predecessor,kind) and not p.upgrade(predecessor,kind),"cannot exceed six ranks")
        if tool=="netherite" or tool=="void":
            var world:="fire" if tool=="netherite" else "void"
            var depth:=96 if world=="fire" else 128
            check(not p.can_craft(tool) and not p.select_world(world),"world remains locked before qualified run "+world)
            check(p.equip(predecessor) and not p.begin_run().is_empty() and p.finish_run(depth,false,p.active_token()),"qualified run "+world)
            check(p.snapshot().worlds[world] and p.select_world(world),"qualified world opens "+world)
        var before:Dictionary=p.snapshot();var recipe:Dictionary=p.get_tool_defs()[tool].recipe
        check(p.craft(tool) and p.snapshot().tools[tool].owned,"craft permanently owns "+tool)
        for k in recipe:check(p.snapshot().resources[k]==before.resources[k]-recipe[k],"exact debit "+tool+"/"+k)
        var owned:Dictionary=p.snapshot();check(not p.craft(tool) and p.snapshot()==owned,"duplicate craft not charged")
    check(p.equip("void"),"equip permanent final pick")
    for kind in ["durability","efficiency","mastery"]:
        for i in range(6):check(p.upgrade("void",kind),"buy optional endgame rank")
        check(not p.can_upgrade("void",kind) and not p.upgrade("void",kind),"endgame rank cap "+kind)
    var base_void:Dictionary=p.get_tool_defs().void
    check(p.get_tool_stats("void").hp==floori(float(base_void.hp*106)/100.0) and p.get_tool_stats("void").resistance==base_void.resistance+6,"exact capped HP and efficiency")
    var final:Dictionary=p.snapshot();check(script.new(base).snapshot()==final,"all progression reloads exactly")
    var previous:Dictionary=script.new(base+".bak").snapshot()
    var f=FileAccess.open(base,FileAccess.WRITE);f.store_string("{broken");f.close()
    check(earned(script.new(base).snapshot())==earned(previous),"corrupted primary falls back previous valid earned snapshot")
    for bad in ["negative","fraction","unknown_key","rank","bool","inconsistent_world","schema"]:
        var candidate:Dictionary=initial.duplicate(true)
        match bad:
            "negative":candidate.resources.stone=-1
            "fraction":candidate.resources.stone=1.5
            "unknown_key":candidate.resources.unknown=42
            "rank":candidate.tools.wood.efficiency_rank=99
            "bool":candidate.tools.wood.owned=1
            "inconsistent_world":candidate.worlds.void=true
            "schema":candidate.version=999
        var path="user://bad-"+bad+".json";save_fixture(path,candidate)
        check(earned(script.new(path).snapshot())==earned(initial),"reject invalid "+bad)
    var poor=script.new("user://no-such-directory/progress.json")
    check(poor.begin_run().is_empty() and not poor.active() and poor.snapshot().attempt_serial==0,"failed reservation cannot start or consume attempt")
    poor=script.new("")
    check(not poor.begin_run().is_empty() and poor.record_block("stone",poor.active_token()),"failed-terminal-write fixture started")
    poor._path="user://no-such-directory/progress.json"
    check(not poor.finish_run(1,false,poor.active_token()) and poor.snapshot().resources.stone==0 and not poor.abort_run(),"failed write no credit and no discard completed result")
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://no-such-directory"))
    check(poor.finish_run(44,true,poor.active_token()) and poor.snapshot().best_depth.ordinary==1 and not poor.snapshot().world_completed.ordinary and poor.snapshot().resources.stone==1,"retry commits original result only")
    check(not poor.finish_run(1,false,poor.active_token()) and poor.snapshot().resources.stone==1,"retry not double credit")
    var cap_state:Dictionary=initial.duplicate(true);cap_state.resources.stone=1000000000
    var cap_path="user://cap.json";save_fixture(cap_path,cap_state)
    var cap=script.new(cap_path);cap.begin_run();cap.record_block("stone",cap.active_token())
    check(cap.finish_run(1,false,cap.active_token()) and cap.snapshot().resources.stone==1000000000 and not cap.active(),"resource cap saturates without terminal deadlock")
    var future:Dictionary=initial.duplicate(true);future.version=19
    var future_path="user://future-backup.json";save_fixture(future_path+".bak",future)
    var no_overwrite=script.new(future_path)
    check(no_overwrite.profile_blocked() and no_overwrite.begin_run().is_empty() and not no_overwrite.can_equip("wood"),"future schema backup fails closed")
    check(no_overwrite.has_method("active_token"),"explicit transient run token")
    check(cap.latest_run.overflow=={"stone":1},"overflow explicitly reported without duplicated credit")
    var fresh=script.new("");var old:Dictionary=fresh.begin_run();fresh.record_block("stone",old.token)
    check(fresh.abort_run(),"abort previous attempt")
    var newer:Dictionary=fresh.begin_run();fresh.record_block("copper_ore",newer.token)
    check(old.id==newer.id and old.token!=newer.token,"transient token differs even after interrupted attempt")
    check(not fresh.record_block("diamond_ore",old.token) and not fresh.finish_run(44,true,old.token) and fresh.active(),"stale event cannot alter newer run")
    check(fresh.finish_run(2,false,newer.token) and fresh.snapshot().resources.copper_ore==1 and fresh.snapshot().resources.diamond_ore==0 and not fresh.snapshot().world_completed.ordinary,"only actual newer run commits")
    var recovered_profile=script.new(base)
    check(recovered_profile.has_method("get_profile_notice"),"load recovery has stable visible notice")
    if recovered_profile.has_method("get_profile_notice"):
        var note:String=recovered_profile.get_profile_notice()
        check(not note.is_empty(),"previous valid recovery notice available")
        var recovered_run:Dictionary=recovered_profile.begin_run()
        recovered_profile.record_block("stone",recovered_run.token)
        check(recovered_profile.finish_run(1,false,recovered_run.token) and FileAccess.get_file_as_string(base+".corrupt")=="{broken","first new commit preserves corrupt primary bytes")
        check(recovered_profile.get_profile_notice().is_empty(),"successful durable commit clears stale load notice")
    check("верси" in no_overwrite.last_error.to_lower(),"blocked run keeps precise incompatible version reason")
    var legacy:Dictionary=legacy_v1(initial)
    for id in ["magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","shroomlight","bone_block","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","crying_obsidian","magenta_glass","purple_shulker","bedrock","end_portal_frame"]:legacy.resources.erase(id)
    legacy.resources.stone=17
    var legacy_path="user://legacy-26.json";save_fixture(legacy_path,legacy)
    var migrated:Dictionary=script.new(legacy_path).snapshot()
    check(migrated.resources.size()==51 and migrated.resources.stone==17 and migrated.resources.get("purple_shulker",-1)==0,"strict legacy26 migration adds only zero new resources")
    legacy.resources.erase("stone");save_fixture("user://legacy-bad.json",legacy)
    check(earned(script.new("user://legacy-bad.json").snapshot())==earned(initial),"reject arbitrary missing old key")
    var legacy41:Dictionary=legacy_v1(initial);legacy41.resources.erase("bedrock");legacy41.resources.erase("end_portal_frame");legacy41.resources.crying_obsidian=31
    var legacy41_path="user://legacy-41.json";save_fixture(legacy41_path,legacy41)
    var grew:Dictionary=script.new(legacy41_path).snapshot()
    check(grew.resources.size()==51 and grew.resources.crying_obsidian==31 and grew.resources.get("bedrock",-1)==0 and grew.resources.get("end_portal_frame",-1)==0,"strict legacy41→43 preserves all counts")
    legacy41.resources.erase("stone");legacy41.resources.unknown=2;save_fixture("user://legacy41-bad.json",legacy41)
    check(earned(script.new("user://legacy41-bad.json").snapshot())==earned(initial),"malformed same-size legacy41 rejected")
    print("Stage5 progression: %d / %d checks passed"%[checks-failures.size(),checks]);quit(0 if failures.is_empty() else 1)
