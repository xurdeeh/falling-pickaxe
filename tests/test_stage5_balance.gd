extends SceneTree
# Real physics progression from empty inventory. No fixture grants, no
# direct currency edits. Fresh deterministic seeded layouts run the publicly used scene.
var s
var failures:Array[String]=[]
var count:=0
var run_count:=0
var seconds:float=0
var milestones:Dictionary={}
var samples:Array=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
    count+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func attempt()->bool:
    s.reset_run();await physics_frame
    s.drop()
    var ticks:=0
    for i in range(36000):
        if s.mode==s.ENDED:break
        ticks=i
        await physics_frame
    if s.mode!=s.ENDED or s.ended_at_floor or s.durability!=0 or s.progression.pending_save():return false
    run_count+=1;seconds+=ticks/60.0
    var loot:Dictionary=s.progression.latest_loot
    samples.append({"run":run_count,"tool":s.active_tool,"world":s.active_world,"section":s.section,"depth":s.progression.latest_run.depth,"floor":s.ended_at_floor,"loot":loot,"seconds":ticks/60.0,"hp":s.durability,"seed":s.layout_seed,"peak_chunks":s.peak_chunks,"benches":s.bench_count,"anvils":s.anvil_count,"tnt":s.tnt_count})
    return loot.values().reduce(func(a,b):return a+b,0)+s.special_removed==s.destroyed_count and not loot.has("tnt") and not loot.has("anvil") and not loot.has("workbench") and s.progression.snapshot().last_run_id==run_count
func run()->void:
    s=load("res://game.tscn").instantiate();s.start_in_menu=false;s.progress_path=""
    root.add_child(s);await physics_frame
    s.progression._state.seed_salt="53b01a5edb625f4931c348e0cf09d341"
    # Bounded physical smoke. Full 8–12h route including all 96 mandatory
    # purchases and late-world rare loot windows lives in the 5.4B route.
    var first_purchase:=0
    var hashes:Dictionary={}
    for i in range(6):
        var before:Dictionary=s.progression.snapshot()
        var ok:bool=await attempt()
        check(ok,"real run: natural depletion, finite loot/Specials counted once "+str(i))
        if not ok:break
        var sample:Dictionary=samples.back();var after:Dictionary=s.progression.snapshot()
        for mat in before.resources:
            check(after.resources[mat]==before.resources[mat]+int(sample.loot.get(mat,0)),"exact physical earned delta "+mat)
        check(not hashes.has(sample.seed) and sample.depth>0 and sample.peak_chunks<=8,"new random mine and bounded window")
        hashes[sample.seed]=true
        if not first_purchase:
            for kind in ["durability","efficiency"]:
                if s.progression.can_upgrade("wood",kind):
                    var cost:Dictionary=s.progression.get_upgrade_cost("wood",kind)
                    check(s.progression.upgrade("wood",kind),"actual first purchased upgrade")
                    for mat in cost:check(s.progression.snapshot().resources[mat]==after.resources[mat]-cost[mat],"exact first purchase debit "+mat)
                    first_purchase=i+1;milestones["first_upgrade"]={"runs":first_purchase,"seconds":seconds,"kind":kind};break
        check(not s.progression.can_craft("stone") and not s.progression.snapshot().tools.stone.owned,"one upgrade cannot skip the ladder")
    check(run_count==6 and first_purchase>=2 and first_purchase<=3,"early meaningful upgrade on actual run two or three")
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage5-balance.json",{"milestones":milestones,"samples":samples,"checks":count,"failures":failures}):check(false,"write balance report")
    print("Stage5 balance: %d / %d checks passed"%[count-failures.size(),count]);s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit(0 if failures.is_empty() else 1)
