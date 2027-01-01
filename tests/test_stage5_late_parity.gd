extends SceneTree
# Replay only the altered End from a previously earned real 89-run profile.
# No fixture grants: the inventory is the measured preceding simulation.
const Progression:=preload("res://scripts/progression.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var fixture:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/stage5_actual_41_fire_milestone.json"))
    # Godot JSON numbers parse as floats. Compare exact typed integral fields
    # to the model's normalized int snapshot (no change to their values).
    var expected:Dictionary=fixture.profile.duplicate(true)
    expected.version=int(expected.version);expected.last_run_id=int(expected.last_run_id)
    for id in expected.resources:expected.resources[id]=int(expected.resources[id])
    for id in expected.tools:
        expected.tools[id].durability_rank=int(expected.tools[id].durability_rank)
        expected.tools[id].efficiency_rank=int(expected.tools[id].efficiency_rank)
    for id in expected.best_depth:
        expected.best_depth[id]=int(expected.best_depth[id]);expected.completed_runs[id]=int(expected.completed_runs[id])
    # Prior earned v1 fixture remains byte/source pinned; only its replay
    # world is now independently seeded. Old fixed-floor attempt counts and
    # exact seconds do not describe an endless shaft.
    var checkpoint_run:int=expected.last_run_id
    var historical_total:int=int(fixture.previous_void_craft_run)
    var historical_attempts:int=historical_total-checkpoint_run
    var path:="user://parity-replay.json"
    var file:=FileAccess.open(path,FileAccess.WRITE);file.store_string(JSON.stringify(expected));file.close()
    var s=load("res://game.tscn").instantiate();s.start_in_menu=false;s.progress_path=path
    root.add_child(s);await physics_frame
    var migrated:Dictionary=s.progression.snapshot()
    var earned:Dictionary=migrated.duplicate(true)
    for key in ["seed_salt","attempt_serial","recent_layouts","gate_depths","grandfathered","collection"]:earned.erase(key)
    for id in expected.tools:
        for field in ["durability_rank","efficiency_rank"]:expected.tools[id][field]*=2
    preload("res://tests/stage54b_legacy_fixtures.gd").strip_temple(earned)
    earned.version=1
    check(migrated.version==18 and earned==expected and migrated.attempt_serial==checkpoint_run and s.active_world=="void" and s.active_tool=="fire","exact previously earned v1 progression migrated")
    s.progression._state.seed_salt="53b01a5edb625f4931c348e0cf09d341"
    var fingerprints:Dictionary={}
    var samples:Array=[];var seconds:float=0;var runs:=0
    for n in range(6):
        s.reset_run();await physics_frame;s.drop()
        var ticks:=0
        for i in range(36000):
            if s.mode==s.ENDED:break
            ticks=i;await physics_frame
        var loot:Dictionary=s.progression.latest_loot
        var committed:Dictionary=s.progression.snapshot()
        var expected_id:int=checkpoint_run+runs+1
        check(s.mode==s.ENDED and not s.ended_at_floor and s.durability==0 and not s.progression.pending_save() and committed.last_run_id==expected_id and s.progression.latest_run.get("id",-1)==expected_id and committed.completed_runs.void==expected.completed_runs.void+runs+1,"physical void attempt finishes and saves exactly once "+str(n))
        # Check actual crystal removals against the original generated cells
        # in the absolute journal, not a fictional old finite map maximum.
        var crystal_cells:=0
        for index in s.journal.chunks:
            var base:PackedInt32Array=s.layout.chunk(index)
            var journal_cells:PackedInt32Array=s.journal.chunks[index]
            for i in base.size():
                if base[i]==s.VOID_CRYSTAL and journal_cells[i]==-1:crystal_cells+=1
        check(int(loot.get("void_crystal",0))==crystal_cells,"actual crystal yield equals uniquely erased generated cells "+str(n))
        var fingerprint:String=s.layout.fingerprint()
        check(not fingerprints.has(fingerprint) and s.peak_chunks<=8,"fresh distinct layout and bounded window "+str(n))
        fingerprints[fingerprint]=true
        check(loot.values().reduce(func(a,b):return a+b,0)+s.special_removed==s.destroyed_count and not loot.has("tnt") and not loot.has("anvil") and not loot.has("workbench"),"actual ledger amount equals removed tiles "+str(n))
        runs+=1;seconds+=ticks/60.0;samples.append({"run":checkpoint_run+runs,"section":s.section,"seconds":ticks/60.0,"loot":loot,"depth":s.depth_m(),"seed":s.layout_seed})
    # This previously earned fire pick has not bought 6/6 in both branches.
    # Migration retains the accessible Void world, not a bypass for a new pick.
    var gate:Dictionary=s.progression.get_craft_requirements("void")
    check(gate.predecessor=="fire" and gate.owned and gate.world_open and (int(gate.durability_rank)<6 or int(gate.efficiency_rank)<6),"grandfathered world is open but original fire ranks do not satisfy a new craft")
    var before_denial:Dictionary=s.progression.snapshot()
    check(not s.progression.craft("void") and not s.progression.equip("void") and s.progression.snapshot()==before_denial,"remaining new craft obeys max-rank predecessor; failed craft cannot spend")
    var crystal_total:=0
    var all_cycles_positive:=true
    for i in range(samples.size()):
        crystal_total+=int(samples[i].loot.get("void_crystal",0))
        if i>=3:
            var cycle:=0
            for k in range(i-3,i+1):cycle+=int(samples[k].loot.get("void_crystal",0))
            all_cycles_positive=all_cycles_positive and cycle>=2
    check(runs==6 and crystal_total>=2 and all_cycles_positive,"real migrated profile earns ongoing crystal yields across every four-attempt window")
    var baseline_seconds:float=float(fixture.previous_void_seconds)-float(fixture.previous_fire_seconds)
    var baseline_per_attempt:float=baseline_seconds/float(historical_attempts)
    var mean_seconds:=seconds/float(maxi(1,runs))
    check(mean_seconds>2 and mean_seconds<600,"actual attempts complete under ten simulated minutes, no stuck shaft")
    var crafted:Dictionary=s.progression.snapshot()
    s.reset_run();await physics_frame;s.drop()
    for i in range(36000):
        if s.mode==s.ENDED:break
        await physics_frame
    var finished:Dictionary=s.progression.snapshot()
    var final_run_id:int=checkpoint_run+runs+1
    check(s.mode==s.ENDED and not s.ended_at_floor and s.durability==0 and not s.progression.pending_save() and crafted.last_run_id==checkpoint_run+runs and crafted.selected_tool=="fire" and finished.last_run_id==final_run_id and s.progression.latest_run.get("id",-1)==final_run_id and finished.completed_runs.void==expected.completed_runs.void+runs+1,"retained equipped Fire tool in Void, genuine depletion and exact next run ID")
    # Read a fresh model from the primary persisted profile, not the live one.
    var reloaded:=Progression.new(path)
    check(reloaded.snapshot()==finished and reloaded.get_profile_notice().is_empty(),"final stored progression reloads exactly, no backup recovery")
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage5-late-parity.json",{"checks":checks,"failures":failures,"samples":samples,"new_attempts":runs,"total_after_replay":checkpoint_run+runs,"fall_seconds":seconds,"platform":OS.get_name(),"historical_total_to_craft":historical_total,"historical_attempts":historical_attempts,"mean_seconds_per_attempt":seconds/float(maxi(1,runs)),"baseline_seconds_per_attempt":baseline_per_attempt,"expected_final_run_id":final_run_id,"actual_final_run_id":finished.last_run_id,"checkpoint_sha256":fixture.source_sha256}):check(false,"write late parity report")
    print("Stage5 late parity: %d / %d checks passed; %d new attempts, total=%d, seconds=%.2f"%[checks-failures.size(),checks,runs,checkpoint_run+runs,seconds]);s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit(0 if failures.is_empty() else 1)
