extends "res://tests/test_stage54b_full_route.gd"
# Optional Void endgame. This runner accepts ONLY a completed, unassisted base
# route with zero starting inventory and matching native primary + smoke ledgers.
# The separate core-route target stops at purchasing Void; optional ranks must not
# silently be counted against 8-12 hours.
func run()->void:
    var input_path:=""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--from="):input_path=arg.trim_prefix("--from=")
        elif arg.begins_with("--output="):output_path=arg.trim_prefix("--output=")
        else:print("Unknown argument: ",arg);quit(2);return
    if input_path.is_empty() or output_path=="user://stage54b-route.json" or input_path==output_path:
        print("Usage: -- --from=<completed, independent raw route JSON> --output=<different JSON>");quit(2);return
    var raw=JSON.parse_string(FileAccess.get_file_as_string(input_path))
    if not raw is Dictionary or raw.get("kind","")!="actual-natural-physics" or not raw.get("complete",false) or not raw.has("reports") or raw.reports.size()!=1 or not raw.get("failures",["missing"]).all(func(x):return str(x).begins_with("approved full route target 8–12 active simulated hours, actual=")):
        print("No completed passing source route");quit(2);return
    var route:Dictionary=raw.reports[0]
    if not route.get("complete",false) or bool(route.get("target_met",false))!=(float(route.seconds)>=28800.0 and float(route.seconds)<=43200.0) or not route.get("final_void_smoke_pass",false) or route.samples.is_empty() or not route.initial_inventory.values().all(func(v):return v==0):
        print("Invalid source route baseline");quit(2);return
    wall_start=Time.get_ticks_msec();max_attempts=150;max_active_seconds=36000;upgrade_order="alternating-postgame"
    game=load("res://game.tscn").instantiate();game.start_in_menu=false
    game.progress_path="";game.feedback_path="";root.add_child(game);await physics_frame
    profile=game.progression
    var starting:Dictionary=profile._normalize(route.after_smoke_profile)
    if not check(not starting.is_empty() and starting.selected_tool=="void" and starting.selected_world=="void" and starting.tools.void.owned and starting.tools.void.efficiency_rank==0 and starting.tools.void.durability_rank==0 and starting.resources.tnt==0,"authentic valid checkpoint, newly acquired Void"):quit(2);return
    # Verify the only difference from the earned end-of-route inventory is
    # exactly one documented natural smoke run, not extra fixture resources.
    var resume_ok:bool=int(starting.last_run_id)==int(route.final_profile.last_run_id)+1
    for id in starting.resources:
        resume_ok=resume_ok and int(starting.resources[id])==int(route.final_profile.resources[id])+int(route.final_void_smoke.loot.get(id,0))
    if not check(resume_ok,"source final-smoke inventory reconciliation"):quit(2);return
    profile._state=starting.duplicate(true)
    for row in route.samples:seed_seen[row.layout_seed]=true
    seed_seen[route.final_void_smoke.layout_seed]=true
    report={"seed":route.seed,"samples":[],"actions":[],"attempts":0,"seconds":0.0,"complete":false}
    var funds_used:Dictionary={}
    for action in route.actions:
        for id in action.cost:funds_used[id]=int(funds_used.get(id,0))+int(action.cost[id])
    var main_funds_count:=funds_used.size()
    for rank in range(1,7):
        for kind in KINDS if rank%2 else ["efficiency","durability"]:
            var cost:Dictionary=profile.get_upgrade_cost("void",kind)
            check(valid_cost(cost,profile.snapshot().resources),"real explicit Void cost no bonus items")
            while not profile.can_upgrade("void",kind):
                var before:Dictionary=profile.snapshot()
                var need:Dictionary={}
                for id in cost:
                    var deficit:=int(cost[id])-int(before.resources[id])
                    if deficit>0:need[id]=deficit
                if not await attempt("void","void",need):persist();quit(1);return
            var pre:Dictionary=profile.snapshot()
            if not check(profile.upgrade("void",kind),"actual optional void upgrade"):persist();quit(1);return
            var post:Dictionary=profile.snapshot()
            check(same_debit(pre.resources,post.resources,cost) and int(post.tools.void[kind+"_rank"])==rank,"actual Void purchase exact debit and correct rank")
            for id in cost:funds_used[id]=int(funds_used.get(id,0))+int(cost[id])
            action_log.append({"type":"upgrade","tool":"void","branch":kind,"rank":rank,"cost":cost,"at_attempt":attempts,"at_seconds":route_seconds})
    var final:Dictionary=profile.snapshot()
    var ids:Dictionary=profile.get_resource_defs()
    check(funds_used.size()==42 and funds_used.keys().all(func(id):return ids.has(id) and funds_used[id]>0),"every one of 42 materials actually spent in natural progression including optional ranks")
    check(final.tools.values().all(func(t):return t.owned and t.efficiency_rank==6 and t.durability_rank==6) and final.resources.tnt==0 and not profile.can_upgrade("void","efficiency") and not profile.can_upgrade("void","durability"),"all nine picks at both actual caps only from earned input")
    report.complete=failures.is_empty();report.samples=samples;report.actions=action_log;report.final_profile=final;report.seconds=route_seconds;report.attempts=attempts
    report.main_funds_count=main_funds_count;report.all_funds_count=funds_used.size();report.funds_used=funds_used
    report.base_active_seconds=route.seconds;report.base_attempts=route.attempts;report.base_target_met=route.target_met
    report.one_void_smoke_between_s=float(route.final_void_smoke.seconds)
    report.after_smoke_profile=starting
    report.failures=failures.duplicate();route_reports.append(report);report={};persist()
    print("OPTIONAL_VOID_NATURAL ",checks-failures.size(),"/",checks,"; additional runs=",attempts," seconds=",route_seconds,"; used resource IDs=",funds_used.size())
    game.sfx.stop_all();game.feedback.set_active(false);game.queue_free();await process_frame
    OS.delay_msec(80);await process_frame;await physics_frame
    quit(0 if failures.is_empty() else 1)
