extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Actual deterministic seeded native physics; old finite-floor counts are not
# equivalent. Exact earned ledgers, finite buffs, real reachability and
# bounded contacts/chunks are the gates. Prior .9 matrix is historical only.
const PAIRS:Array=[["wood","ordinary"],["stone","ordinary"],["copper","ordinary"],["iron","ordinary"],["gold","ordinary"],["diamond","ordinary"],["diamond","fire"],["netherite","fire"],["fire","fire"],["fire","void"],["void","void"],["diamond","ordinary",true],["fire","fire",true]]
var samples:Array=[]
var failures:Array=[]
var checks:=0
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:failures.append(what);print("FAIL ",what)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    var defs:Dictionary=g.progression.get_tool_defs()
    var rare_yields:Dictionary={};var depths:Dictionary={};var fps_slow:Dictionary={}
    var fingerprints:Dictionary={}
    for pair in PAIRS:
        var ranked:bool=pair.size()==3
        var group:="%s/%s"%[pair[0],pair[1]]+("/max" if ranked else "")
        for n in range(4):
            var p=g.progression
            if ranked:
                # A max-rank modern account, no grandfathered gate flags. Keep the
                # same serials as the zero-rank physical controls for paired seeds.
                p._state=p._defaults()
                Fixtures.through(p,pair[0],true)
                p._state.completed_runs.ordinary=12
                p._state.last_run_id=12;p._state.attempt_serial=12
                if pair[1]=="fire":
                    p._state.worlds.fire=true;p._state.world_completed.ordinary=true
                    p._state.gate_depths.ordinary=96;p._state.best_depth.ordinary=96
                check(not p._normalize(p.snapshot()).is_empty(),"strict modern rank fixture "+group+":"+str(n))
            else:
                p._state=Fixtures.historical_all(p)
            p._state.seed_salt=("stage53-matrix-%d"%n).sha256_text().substr(0,32)
            p._state.selected_tool=pair[0];p._state.selected_world=pair[1]
            g.reset_run();await physics_frame;var expected_seed:String=g.layout_seed;var fingerprint:String=g.layout.fingerprint();g.drop()
            var ticks:=0;var slow:=0;var streak:=0;var max_streak:=0
            for i in range(36000):
                if g.mode==g.ENDED:break
                ticks=i+1
                if g.pick.linear_velocity.length()<25:
                    slow+=1;streak+=1;max_streak=maxi(max_streak,streak)
                else:streak=0
                await physics_frame
            var loot:Dictionary=g.progression.latest_loot if g.mode==g.ENDED else g.progression.get_run_loot()
            var total:int=loot.values().reduce(func(a,b):return a+b,0)
            var row={"ranked_gate_sample":ranked,"tool":pair[0],"world":pair[1],"seed":expected_seed,"fingerprint":fingerprint,"ticks":ticks,"hp":g.durability,"floor":g.ended_at_floor,"mode":g.mode,"depth":g.depth_m(),"destroyed":g.destroyed_count,"loot":loot,"contacts":g.contact_count,"special_removed":g.special_removed,"anvils":g.anvil_count,"benches":g.bench_count,"tnt":g.tnt_count,"terminal_effective":g.terminal_effective.duplicate(true),"peak_chunks":g.peak_chunks,"rebases":g.rebases,"partial_rebounds":g.partial_rebounds,"missing_normals":g.partial_missing_normals,"slow_fraction":float(slow)/maxi(1,ticks),"max_slow_ticks":max_streak,"ledger_exact":total+g.special_removed==g.destroyed_count and not loot.has("tnt") and not loot.has("anvil") and not loot.has("workbench")}
            samples.append(row)
            var key:="%s/%d"%[group,n]
            check(g.mode==g.ENDED and g.durability==0 and not g.ended_at_floor and not g.progression.pending_save() and row.ledger_exact and g.progression.snapshot().last_run_id==13,"real depleted terminal exact ledger "+key)
            check(g.contact_count>0 and ticks>120 and ticks<36000 and g.depth_m()>0 and g.progression.latest_run.get("depth",-1)==g.depth_m(),"real movement and accepted strikes "+key)
            check(g.layout_seed==expected_seed and g.progression.snapshot().recent_layouts[pair[1]]==[fingerprint] and g.peak_chunks<=8 and max_streak<180,"reserved deterministic layout, bounded window and motion "+key)
            if ranked:
                var opened:String="fire" if pair[1]=="ordinary" else "void"
                var threshold:=96 if opened=="fire" else 128
                check(g.progression.snapshot().worlds[opened]==(g.depth_m()>=threshold) and g.progression.snapshot().gate_depths[pair[1]]==g.depth_m(),"actual reached depth condition controls previously locked world "+key)
            depths[group]=maxi(int(depths.get(group,0)),g.depth_m())
            if pair[1]!="ordinary":rare_yields[group]=int(rare_yields.get(group,0))+int(loot.get("fire_ore" if pair[1]=="fire" else "void_crystal",0))
            print("MATRIX ",JSON.stringify(row))
    check(samples.all(func(r):return r.anvils<=3 and r.benches<=3 and r.special_removed==r.anvils+r.benches+r.tnt),"finite consumed specials accounted exactly")
    check(samples.any(func(r):return r.anvils>0) and samples.any(func(r):return r.benches>0) and samples.any(func(r):return r.tnt>0),"all three buffs actually encountered")
    check(depths.get("diamond/ordinary",0)>=44 and depths.get("fire/fire",0)>=44,"historical zero-rank equipment still reaches prior baseline depth")
    check(depths.get("diamond/ordinary/max",0)>=96 and depths.get("fire/fire/max",0)>=128,"modern max-rank permanent prerequisite picks actually reach the new milestones")
    for group in rare_yields:check(rare_yields[group]>=2,"rare recipe material reachable across four seeded attempts "+group)
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage53-block-matrix.json",{"version":ProjectSettings.get_setting("application/config/version"),"platform":OS.get_name(),"samples":samples,"max_depths":depths,"rare_yields":rare_yields,"checks":checks,"failures":failures}):check(false,"write seeded matrix report")
    print("Stage5.3 seeded matrix: %d / %d checks passed"%[checks-failures.size(),checks])
    g.sfx.stop_all();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    quit(1 if not failures.is_empty() else 0)
