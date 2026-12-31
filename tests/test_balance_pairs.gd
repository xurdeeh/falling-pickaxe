extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false
    g.progress_path=""
    g.feedback_path=""
    root.add_child(g)
    await physics_frame
    g.sfx.set_enabled(false)
    g.feedback.set_preferences(false,false)
    var p=g.progression
    var defs:Dictionary=p.get_tool_defs()
    var ids:Array=defs.keys()
    var failures:=0
    var first_only:bool="--first" in OS.get_cmdline_user_args()
    var offset:=int(OS.get_environment("BALANCE_OFFSET")) if first_only else 0
    for sample in range(1+offset,13+offset if first_only else ids.size()):
        var i:=1 if first_only else sample
        var prev:String=ids[i-1]
        var next:String=ids[i]
        var a:=g.Progression.ranked_stats(prev,6,6) as Dictionary
        var b:=g.Progression.ranked_stats(next,0,0) as Dictionary
        var ratio:float=float(b.hp)*(100-a.resistance)/(a.hp*(100-b.resistance))
        print(prev," -> ",next," ratio ",ratio)
        if ratio<1.10 or ratio>1.15 or b.power<a.power or defs[next].requires!=prev:failures+=1
        var seed:=""
        for id in [prev,next]:
            p._state=Fixtures.historical_all(p)
            # This controlled pair test installs the title's true existing
            # world prerequisites rather than misrepresenting an old v2 save.
            if next=="legendary":
                for key in p.Artifacts.ITEMS:
                    var artifact:Dictionary=p.Artifacts.ITEMS[key]
                    p._state.collection.seen[artifact.block]=true
                    p._state.collection.artifacts[key]={"attempts":1,"depth":artifact.min}
                p._state.collection.blocks=100
                p._state.worlds.temple=true
                p._state.tools.void.durability_rank=6
                p._state.tools.void.efficiency_rank=6
                p._state.tools.void.mastery_rank=6
                if id=="legendary":
                    # Use the real craft so mastery and derived Endless access stay valid.
                    for mat in defs.legendary.recipe:p._state.resources[mat]=defs.legendary.recipe[mat]
                    if not p.craft("legendary"):failures+=1
            p._state.seed_salt=("balance-v%d"%(sample if first_only else 1)).sha256_text().substr(0,32)
            p._state.selected_tool=id
            p._state.selected_world=defs[next].world
            var rank:=6 if id==prev else 0
            p._state.tools[id].durability_rank=rank
            p._state.tools[id].efficiency_rank=rank
            g.reset_run()
            await physics_frame
            g.drop()
            if seed!="" and seed!=g.layout_seed:failures+=1
            seed=g.layout_seed
            var ticks:=0
            while g.mode==g.FALLING and ticks<90000:
                await physics_frame
                ticks+=1
            print(id," rank ",rank," depth ",g.depth_m()," blocks ",g.destroyed_count," ticks ",ticks," anvils ",g.anvil_count," benches ",g.bench_count)
            if g.mode!=g.ENDED or g.durability!=0 or p.pending_save():failures+=1
    print("Pair test failures: ",failures)
    g.sfx.stop_all()
    g.feedback.set_active(false)
    g.queue_free()
    await process_frame
    await physics_frame
    OS.delay_msec(150)
    await process_frame
    quit(1 if failures else 0)
