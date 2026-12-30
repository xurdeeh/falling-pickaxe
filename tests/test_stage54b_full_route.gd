extends SceneTree
# Approved Stage 5.4B route: no injected loot, no QA, no fixture grants in
# measured runs. One scene per fresh seed, 60Hz live Godot rigid-body physics.
# --contract runs only an explicitly synthetic, fast negative/positive model
# test (never included in measured route times). For reproducible full runs:
# godot --headless --path . --fixed-fps 60 --script res://tests/test_stage54b_full_route.gd -- --seed=example --output=user://stage54b-route.json
# Use isolated XDG/APPDATA paths for all test executions. Multiple comma-
# separated labels (--seeds=a,b) use independently empty profiles, not replays.
const P = preload("res://scripts/progression.gd")
const ORDER: Array[String] = ["wood", "stone", "copper", "iron", "gold", "diamond", "netherite", "fire", "void"]
const RANK_CAP := 6
const KINDS: Array[String] = ["durability", "efficiency", "mastery"]
const GATES: Dictionary = {"fire": {"world":"ordinary", "tool":"diamond", "depth":96}, "void": {"world":"fire", "tool":"fire", "depth":128}}
const TARGET_MIN_S := 8 * 3600
const TARGET_MAX_S := 12 * 3600
var checks := 0
var failures: Array[String] = []
var game
var profile
var seeds: Array[String] = ["stage54b-natural-01"]
var output_path := "user://stage54b-route.json"
var max_attempts := 600
var run_tick_limit := 1200 * 60
var max_active_seconds := 16 * 3600
var wall_limit_ms := 5400 * 1000
var wall_start: int
var upgrade_order := "balanced"
var contract_only := false
var route_reports: Array = []
var report: Dictionary = {}
var route_seconds := 0.0
var attempts := 0
var stages: Array = []
var action_log: Array = []
var samples: Array = []
var seed_seen: Dictionary = {}
var stage_useful_runs := 0
var stage_no_useful_streak := 0
var stage_max_no_useful_streak := 0
var stage_log_index := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> bool:
    checks += 1
    if not ok:
        failures.append(label)
        print("FAIL: ", label)
    return ok

func parse_options() -> bool:
    for arg in OS.get_cmdline_user_args():
        if arg == "--contract": contract_only = true
        elif arg.begins_with("--seed="): seeds = [arg.trim_prefix("--seed=")]
        elif arg.begins_with("--seeds="):
            seeds.clear()
            for label in arg.trim_prefix("--seeds=").split(",",false): seeds.append(label)
        elif arg.begins_with("--output="): output_path = arg.trim_prefix("--output=")
        elif arg.begins_with("--max-attempts="): max_attempts = int(arg.trim_prefix("--max-attempts="))
        elif arg.begins_with("--run-seconds="): run_tick_limit = int(arg.trim_prefix("--run-seconds=")) * 60
        elif arg.begins_with("--active-seconds="): max_active_seconds = int(arg.trim_prefix("--active-seconds="))
        elif arg.begins_with("--wall-seconds="): wall_limit_ms = int(arg.trim_prefix("--wall-seconds=")) * 1000
        elif arg.begins_with("--order="): upgrade_order = arg.trim_prefix("--order=")
        else: return check(false,"unknown argument: " + arg)
    return check(not seeds.is_empty() and not seeds.has("") and max_attempts > 0 and run_tick_limit > 0 and max_active_seconds > 0 and wall_limit_ms > 0 and upgrade_order in ["balanced","efficiency_first","durability_first"] and not output_path.is_empty(),"valid route options")

func same_debit(before: Dictionary, after: Dictionary, cost: Dictionary) -> bool:
    if before.size() != after.size(): return false
    for id in before:
        if not after.has(id) or int(after[id]) != int(before[id]) - int(cost.get(id,0)) or int(after[id]) < 0: return false
    return true

func valid_cost(cost: Dictionary, resources: Dictionary) -> bool:
    if cost.is_empty(): return false
    for id in cost:
        if id == "tnt" or not resources.has(id) or typeof(cost[id]) != TYPE_INT or int(cost[id]) <= 0: return false
    return true

# This is intentionally a *synthetic model fixture*, not real play. The
# measured route below never calls begin_run/record_block/finish_run directly.
func synthetic_earn(p, cost: Dictionary, depth: int = 0) -> bool:
    var r: Dictionary = p.begin_run()
    if r.is_empty(): return false
    for id in cost:
        for n in range(int(cost[id])):
            if not p.record_block(id,int(r.token)): return false
    return p.finish_run(depth,false,int(r.token))

func fast_contract() -> bool:
    var start := failures.size()
    var p = P.new("")
    p._state.seed_salt = "stage54b-contract".sha256_text().substr(0,32)
    var defs: Dictionary = p.get_tool_defs()
    var worlds: Dictionary = p.get_world_defs()
    check(int(P.MAX_RANK)==RANK_CAP,"six levels in all three branches")
    check(defs.keys().slice(0,9)==ORDER and defs.keys().slice(9)==["legendary"] and defs.legendary.requires=="void","original nine permanent picks and distinct post-Void legendary tier")
    for i in range(1,ORDER.size()):
        check(defs.has(ORDER[i]) and defs[ORDER[i]].requires==ORDER[i-1],"strict predecessor: "+ORDER[i])
    for gate in GATES:
        var d: Dictionary = GATES[gate]
        check(worlds.has(gate) and int(worlds[gate].depth_required)==d.depth and worlds[gate].requires_tool==d.tool and worlds[gate].requires_world==d.world,"declared qualifying world gate: "+gate)
    var stone_price: Dictionary = defs.stone.recipe
    check(valid_cost(stone_price,p.snapshot().resources),"stone recipe uses positive collectible integer amounts")
    if not check(synthetic_earn(p,stone_price,150),"synthetic negative fixture: affordable stone + deep wood record"): return false
    var before: Dictionary = p.snapshot()
    var can: bool = p.can_craft("stone")
    check(not can,"affordable stone rejected at wood 0/0")
    if not can:
        check(not p.craft("stone") and p.snapshot()==before,"failed craft must leave owned flags/resources unchanged")
    # Don't continue pretending the old rank contract exists. This is the
    # expected test-first RED on unmodified 0.5.12; no type or parse errors.
    if failures.size() != start: return false
    for kind in KINDS:
        for level in range(1,RANK_CAP+1):
            var cost: Dictionary = p.get_upgrade_cost("wood",kind)
            if not check(valid_cost(cost,p.snapshot().resources),"positive wood upgrade cost "+kind+"/"+str(level)): return false
            if not check(synthetic_earn(p,cost),"synthetic earn for negative gate fixture"): return false
            before = p.snapshot()
            if not check(p.upgrade("wood",kind),"one real purchase "+kind+"/"+str(level)): return false
            var after: Dictionary = p.snapshot()
            check(int(after.tools.wood[kind+"_rank"])==level and same_debit(before.resources,after.resources,cost),"exact one rank + exact debit")
            if after.tools.wood.durability_rank<RANK_CAP or after.tools.wood.efficiency_rank<RANK_CAP or after.tools.wood.mastery_rank<RANK_CAP:
                check(not p.can_craft("stone"),"one maxed branch is insufficient")
        check(p.get_upgrade_cost("wood",kind).is_empty() and not p.can_upgrade("wood",kind),"rank seven unreachable")
    var pre: Dictionary = p.snapshot()
    check(not pre.worlds.fire and not pre.worlds.void,"deep wood record does NOT qualify later worlds")
    check(p.can_craft("stone") and p.craft("stone"),"affordable stone succeeds only after wood 6+6+6")
    var post: Dictionary = p.snapshot()
    check(post.tools.stone.owned and same_debit(pre.resources,post.resources,stone_price),"exact craft debit and permanent ownership")
    return failures.size()==start

func persist() -> void:
    var out := FileAccess.open(output_path,FileAccess.WRITE)
    if out == null:
        check(false,"cannot write measurement output: "+output_path)
        return
    out.store_string(JSON.stringify({"kind":"actual-natural-physics" if not contract_only else "synthetic-model-contract", "version":ProjectSettings.get_setting("application/config/version"),"godot":Engine.get_version_info().string,"platform":OS.get_name(),"upgrade_order":upgrade_order,"target_seconds":[TARGET_MIN_S,TARGET_MAX_S],"checks":checks,"failures":failures,"complete":(route_reports.size()==seeds.size() and route_reports.all(func(r):return r.complete) if not contract_only else failures.is_empty()),"reports":route_reports,"current":report}))
    out.close()

func open_gates_still_same(before: Dictionary, after: Dictionary) -> bool:
    return before.worlds==after.worlds and before.best_depth==after.best_depth and before.completed_runs==after.completed_runs and before.last_run_id==after.last_run_id

func ordered_kinds(tool: String) -> Array[String]:
    var rank: Dictionary = profile.snapshot().tools[tool]
    if upgrade_order == "durability_first": return ["durability","efficiency","mastery"]
    if upgrade_order == "efficiency_first": return ["efficiency","durability","mastery"]
    var result:Array[String]=["efficiency","durability","mastery"]
    result.sort_custom(func(a:String,b:String):return int(rank[a+"_rank"])<int(rank[b+"_rank"]))
    return result

func buy_upgrades(tool: String, successor: String) -> bool:
    var defs: Dictionary = profile.get_tool_defs()
    var found := true
    while found:
        found = false
        for kind in ordered_kinds(tool):
            var pre: Dictionary = profile.snapshot()
            var old_rank: int = int(pre.tools[tool][kind+"_rank"])
            if old_rank>=RANK_CAP:
                if not check(profile.get_upgrade_cost(tool,kind).is_empty() and not profile.can_upgrade(tool,kind),"cap prevents rank seven: "+tool+"/"+kind): return false
                continue
            var cost: Dictionary = profile.get_upgrade_cost(tool,kind)
            if not check(valid_cost(cost,pre.resources),"valid positive upgrade cost "+tool+"/"+kind+"/"+str(old_rank+1)): return false
            if not profile.can_upgrade(tool,kind): continue
            if not check(profile.upgrade(tool,kind),"affordable upgrade commits: "+tool+"/"+kind): return false
            var post: Dictionary = profile.snapshot()
            if not check(same_debit(pre.resources,post.resources,cost) and int(post.tools[tool][kind+"_rank"])==old_rank+1 and open_gates_still_same(pre,post),"exact upgrade debit/rank; upgrade is not world progress"): return false
            action_log.append({"type":"upgrade","tool":tool,"branch":kind,"rank":old_rank+1,"cost":cost,"at_attempt":attempts,"at_seconds":route_seconds})
            found = true
            break
        var cur: Dictionary = profile.snapshot()
        if str(defs[successor].requires)==tool and (int(cur.tools[tool].durability_rank)<RANK_CAP or int(cur.tools[tool].efficiency_rank)<RANK_CAP or int(cur.tools[tool].mastery_rank)<RANK_CAP):
            if not check(not profile.can_craft(successor),"successor locked before all 6+6+6: "+successor): return false
    return true

# Useful means actual newly credited blocks that reduce a current deficit.
# Use the union of presently purchaseable target prices, not surplus ore that
# happened to be mined. Gate-only runs are reported separately (depth progress).
func deficits(tool: String, successor: String, include_recipe: bool) -> Dictionary:
    var snap: Dictionary = profile.snapshot()
    var needed: Dictionary = {}
    for kind in KINDS:
        if int(snap.tools[tool][kind+"_rank"])<RANK_CAP:
            var cost: Dictionary = profile.get_upgrade_cost(tool,kind)
            for id in cost: needed[id]=int(needed.get(id,0))+int(cost[id])
    if include_recipe:
        var re: Dictionary = profile.get_tool_defs()[successor].recipe
        for id in re: needed[id]=int(needed.get(id,0))+int(re[id])
    for id in needed.keys():
        var remaining := int(needed[id])-int(snap.resources[id])
        if remaining<=0: needed.erase(id)
        else: needed[id]=remaining
    return needed

func time_left() -> bool:
    return Time.get_ticks_msec()-wall_start<wall_limit_ms and attempts<max_attempts and route_seconds<max_active_seconds

func journal_matches(loot: Dictionary) -> bool:
    # Independently reconstruct every erased original material, including
    # off-screen chunks, from deterministic layout and destruction journal.
    var from_cells: Dictionary = {}
    var removed_specials := 0
    for index in game.journal.chunks:
        var generated: PackedInt32Array = game.layout.chunk(index)
        var entries: PackedInt32Array = game.journal.chunks[index]
        if generated.size()!=entries.size(): return false
        for i in generated.size():
            if entries[i]!=-1: continue
            var material: int = generated[i]
            if material<0 or material>=game.TERRAIN_ART.size(): return false
            var id: String = game.TERRAIN_ART[material]
            if id in ["tnt","anvil","workbench"]: removed_specials+=1
            else: from_cells[id]=int(from_cells.get(id,0))+1
    return from_cells==loot and removed_specials==game.special_removed

func attempt(tool: String, world: String, needed: Dictionary, gate_goal: String = "", measure: bool = true) -> bool:
    if not check(time_left(),"route watchdog: attempts/active-time/wall-time before "+tool+"/"+world): return false
    var pre: Dictionary = profile.snapshot()
    if not check(pre.selected_tool==tool and pre.selected_world==world and pre.worlds[world] and pre.tools[tool].owned,"real selected permanently owned tool and open world"): return false
    game.reset_run()
    await physics_frame
    game.drop()
    if not check(game.mode==game.FALLING and profile.active(),"actual scene enters FALLING"): return false
    var ticks := 0
    for i in range(run_tick_limit):
        if game.mode==game.ENDED: break
        await physics_frame
        ticks+=1
        if ticks%300==0 and Time.get_ticks_msec()-wall_start>=wall_limit_ms: break
    var ended: bool = game.mode==game.ENDED and game.durability==0 and not game.ended_at_floor and not profile.pending_save() and not profile.active()
    if not check(ended,"physical run ended by durability, no floor/timeout/uncommitted state: "+tool+"/"+world+" ticks="+str(ticks)): return false
    var attempt_index := attempts+1
    if measure:
        attempts += 1
        route_seconds += ticks/60.0
    var post: Dictionary = profile.snapshot()
    var loot: Dictionary = profile.latest_loot
    var latest: Dictionary = profile.latest_run
    var seed: String = game.layout_seed
    var depth: int = int(latest.get("depth",-1))
    var correct: bool = latest.get("id",-1)==pre.last_run_id+1 and post.last_run_id==pre.last_run_id+1 and post.attempt_serial==pre.attempt_serial+1 and latest.get("tool","")==tool and latest.get("world","")==world and depth==game.depth_m() and depth>0 and post.tools==pre.tools and post.completed_runs[world]==pre.completed_runs[world]+1 and game.peak_chunks<=8 and not seed_seen.has(seed)
    seed_seen[seed]=true
    var total := 0
    var useful := 0
    for id in loot:
        var n: int = int(loot[id])
        total+=n
        useful+=mini(n,int(needed.get(id,0)))
        if not pre.resources.has(id) or id in ["tnt","anvil","workbench"] or n<=0: correct=false
    for id in pre.resources:
        if int(post.resources[id])!=int(pre.resources[id])+int(loot.get(id,0)): correct=false
    if not check(correct and total+game.special_removed==game.destroyed_count and game.special_removed==game.bench_count+game.anvil_count+game.tnt_count and journal_matches(loot),"exact original journal/ledger, single committed run, unique seed, permanent tool unchanged, bounded chunks"): return false
    var opened: Array[String] = []
    for gate in GATES:
        var g: Dictionary = GATES[gate]
        if pre.worlds[gate] and not post.worlds[gate]:
            check(false,"previously unlocked world relocked: "+gate);return false
        if not pre.worlds[gate] and post.worlds[gate]:
            if not check(tool==g.tool and world==g.world and depth>=g.depth,"world opened by eligible permanent tool + actual completed depth: "+gate): return false
            opened.append(gate)
        if not post.worlds[gate] and tool==g.tool and world==g.world and depth>=g.depth:
            check(false,"eligible qualifying run failed to open "+gate);return false
    var gate_progress: bool = not gate_goal.is_empty() and (gate_goal in opened or int(post.get("gate_depths",{}).get(world,0))>int(pre.get("gate_depths",{}).get(world,0)))
    var sample: Dictionary = {"attempt":attempt_index,"tool":tool,"world":world,"durability_rank":pre.tools[tool].durability_rank,"efficiency_rank":pre.tools[tool].efficiency_rank,"mastery_rank":pre.tools[tool].mastery_rank,"depth":depth,"ticks":ticks,"seconds":ticks/60.0,"cumulative_seconds":route_seconds,"loot":loot,"useful_loot":useful,"deficits_before":needed,"gate_goal":gate_goal,"gate_progress":gate_progress,"opened":opened,"layout_seed":seed,"peak_chunks":game.peak_chunks,"benches":game.bench_count,"anvils":game.anvil_count,"tnt":game.tnt_count,"permanent_tool":tool,"terminal_effective":game.terminal_effective.duplicate(true)}
    if measure:
        if useful>0 or gate_progress:
            stage_useful_runs+=1;stage_no_useful_streak=0
        else:
            stage_no_useful_streak+=1;stage_max_no_useful_streak=maxi(stage_max_no_useful_streak,stage_no_useful_streak)
        samples.append(sample)
    else:
        report.final_void_smoke=sample
        check(world=="void" and tool=="void" and (depth<160 or post.world_completed.void), "optional final 160m milestone only if actual permanent void run qualifies")
    report.seconds=route_seconds;report.attempts=attempts;report.samples=samples;report.actions=action_log;report.stages=stages
    persist()
    if not measure or attempts%5==0 or not opened.is_empty(): print("54B NATURAL ",report.seed," attempt=",attempt_index," seconds=",roundi(route_seconds)," tool=",tool," ranks=",pre.tools[tool].durability_rank,"/",pre.tools[tool].efficiency_rank," world=",world," depth=",depth," useful=",useful," opened=",opened," smoke=",not measure)
    return true

func qualify_gate(gate: String, tool: String) -> bool:
    var g: Dictionary = GATES[gate]
    if not check(profile.select_world(g.world),"eligible prior world accessible for "+gate): return false
    while not profile.snapshot().worlds[gate]:
        if not await attempt(tool,g.world,{},gate): return false
    return check(profile.select_world(gate),"new world accessible only after qualifying actual run: "+gate)

func stage(tool: String, successor: String) -> bool:
    var defs: Dictionary = profile.get_tool_defs()
    var initial_seconds := route_seconds
    var initial_attempts := attempts
    stage_useful_runs=0;stage_no_useful_streak=0;stage_max_no_useful_streak=0
    var from_world: String = defs[tool].world
    var target_world: String = defs[successor].world
    if not check(profile.equip(tool) and profile.select_world(from_world),"equipped current permanent predecessor and source world"): return false
    while true:
        if not buy_upgrades(tool,successor): return false
        var current: Dictionary = profile.snapshot()
        if current.tools[tool].durability_rank==RANK_CAP and current.tools[tool].efficiency_rank==RANK_CAP and current.tools[tool].mastery_rank==RANK_CAP: break
        if not await attempt(tool,from_world,deficits(tool,successor,from_world==target_world)): return false
    if target_world!=from_world:
        if not await qualify_gate(target_world,tool): return false
    var cost: Dictionary = defs[successor].recipe
    if not check(valid_cost(cost,profile.snapshot().resources),"positive collectible craft recipe "+successor): return false
    while not profile.can_craft(successor):
        if not await attempt(tool,target_world,deficits(tool,successor,true)): return false
    var before: Dictionary = profile.snapshot()
    if not check(before.tools[tool].owned and before.tools[tool].durability_rank==RANK_CAP and before.tools[tool].efficiency_rank==RANK_CAP and before.tools[tool].mastery_rank==RANK_CAP,"exact preceding tool 6+6+6 before craft "+successor): return false
    if not check(profile.craft(successor),"actually craft "+successor+" from earned inventory"): return false
    var after: Dictionary = profile.snapshot()
    if not check(after.tools[successor].owned and same_debit(before.resources,after.resources,cost) and open_gates_still_same(before,after) and int(after.tools[successor].durability_rank)==0 and int(after.tools[successor].efficiency_rank)==0 and int(after.tools[successor].mastery_rank)==0,"exact next-tier ownership/debit without unlocking worlds or ranks"): return false
    if not check(profile.equip(successor),"equip newly crafted tool "+successor): return false
    action_log.append({"type":"craft","tool":successor,"predecessor":tool,"cost":cost,"at_attempt":attempts,"at_seconds":route_seconds,"world":target_world})
    var span := attempts-initial_attempts
    stages.append({"from":tool,"to":successor,"source_world":from_world,"craft_world":target_world,"attempts":span,"seconds":route_seconds-initial_seconds,"cumulative_attempts":attempts,"cumulative_seconds":route_seconds,"useful_attempts":stage_useful_runs,"max_no_useful_streak":stage_max_no_useful_streak,"first_action_index":stage_log_index,"last_action_index":action_log.size()-1})
    stage_log_index=action_log.size()
    print("54B MILESTONE ",report.seed," acquired ",successor," attempts=",attempts," active_seconds=",roundi(route_seconds)," stage_attempts=",span," useful=",stage_useful_runs)
    persist()
    return true

func rare_window_summary() -> Dictionary:
    # Preserve the old reachability lower bounds as physical diagnostics,
    # measured from the new actual attempt series (never synthesized grants).
    var summary: Dictionary = {}
    for bucket in ["diamond_fire","all_fire","all_void"]:
        var yields: Array[int] = []
        var resource := "void_crystal" if bucket=="all_void" else "fire_ore"
        for row in samples:
            if bucket=="diamond_fire" and not (row.world=="fire" and row.tool=="diamond"): continue
            if bucket=="all_fire" and row.world!="fire": continue
            if bucket=="all_void" and row.world!="void": continue
            yields.append(int(row.loot.get(resource,0)))
        var goal := 2 if bucket=="all_void" else 4
        var minimum := -1
        var windows := 0
        var low := 0
        for i in range(yields.size()-3):
            var amount: int = yields[i]+yields[i+1]+yields[i+2]+yields[i+3]
            minimum=amount if minimum<0 else mini(minimum,amount)
            windows+=1
            if amount<goal: low+=1
        summary[bucket]={"resource":resource,"attempts":yields.size(),"window_count":windows,"minimum_4":minimum,"old_lower_bound":goal,"windows_below_bound":low,"yields":yields}
        if windows>0: check(low==0,"four physical run lower bound "+bucket+": "+str(low)+" insufficient windows")
    return summary

func run_seed(label: String) -> bool:
    var fail_count := failures.size()
    game = load("res://game.tscn").instantiate();game.start_in_menu=false
    game.progress_path="";game.feedback_path=""
    root.add_child(game)
    await physics_frame
    profile=game.progression
    profile._state.seed_salt=label.sha256_text().substr(0,32)
    var initial: Dictionary=profile.snapshot()
    route_seconds=0.0;attempts=0;stages=[];samples=[];action_log=[];seed_seen={};stage_log_index=0
    report={"seed":label,"salt":profile.snapshot().seed_salt,"seconds":0.0,"attempts":0,"samples":samples,"actions":action_log,"stages":stages,"complete":false,"target_met":false,"initial_inventory":initial.resources}
    var okay := check(initial.last_run_id==0 and initial.attempt_serial==0 and initial.selected_tool=="wood" and initial.selected_world=="ordinary" and initial.worlds.ordinary and not initial.worlds.fire and not initial.worlds.void,"fresh unassisted profile")
    for id in initial.resources: okay=check(int(initial.resources[id])==0,"starts with zero "+id) and okay
    for id in ORDER: okay=check(initial.tools[id].owned==(id=="wood") and initial.tools[id].durability_rank==0 and initial.tools[id].efficiency_rank==0 and initial.tools[id].mastery_rank==0,"unassisted initial ownership/ranks: "+id) and okay
    if okay:
        for i in range(1,ORDER.size()):
            if not await stage(ORDER[i-1],ORDER[i]): okay=false;break
    report.complete=okay and profile.snapshot().tools.void.owned
    report.seconds=route_seconds;report.attempts=attempts;report.samples=samples;report.actions=action_log;report.stages=stages;report.final_profile=profile.snapshot()
    if report.complete:
        report.target_met=route_seconds>=TARGET_MIN_S and route_seconds<=TARGET_MAX_S
        check(report.target_met,"approved full route target 8–12 active simulated hours, actual="+str(route_seconds/3600.0))
        check(stages.size()==ORDER.size()-1,"every mandatory tier including gold acquired")
        report.rare_windows=rare_window_summary()
        var added_fire := 0
        var added_void := 0
        for row in samples:
            if row.world=="fire":
                for id in ["magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","shroomlight","bone_block"]: added_fire+=int(row.loot.get(id,0))
            elif row.world=="void":
                for id in ["end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","crying_obsidian","magenta_glass","purple_shulker"]: added_void+=int(row.loot.get(id,0))
        check(added_fire>0 and added_void>0,"expanded fire/void blocks actually harvested and journal-verified")
        report.expanded_resources={"fire":added_fire,"void":added_void}
        if check(profile.equip("void") and profile.select_world("void"),"final void tool equipped in native final world"):
            report.final_void_smoke_pass=await attempt("void","void",{},"",false)
        else: report.final_void_smoke_pass=false
        report.after_smoke_profile=profile.snapshot()
    report.failures=failures.slice(fail_count)
    route_reports.append(report)
    report={}
    persist()
    game.sfx.stop_all();game.feedback.set_active(false);game.queue_free()
    await process_frame
    await physics_frame
    game=null
    profile=null
    OS.delay_msec(350)
    await process_frame
    return okay

func run() -> void:
    wall_start=Time.get_ticks_msec()
    if not parse_options(): quit(2);return
    if not check(Engine.physics_ticks_per_second==60,"production/test physics at 60Hz"):
        quit(2);return
    var contract_ok := fast_contract()
    if contract_only or not contract_ok:
        persist();print("54B CONTRACT ",checks-failures.size(),"/",checks," checks; synthetic only; no natural timing measured");quit(0 if failures.is_empty() else 1);return
    for label in seeds:
        var ok: bool = await run_seed(label)
        if not ok: break
    persist()
    print("54B ROUTE ",checks-failures.size(),"/",checks," checks; completed profiles=",route_reports.size(),"/",seeds.size(),"; failures=",failures.size())
    quit(0 if failures.is_empty() else 1)
