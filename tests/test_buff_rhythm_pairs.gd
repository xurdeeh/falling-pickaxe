extends SceneTree
## Native paired-seed measurement; exact stage source, no inserted contacts or loot.
## Tools/worlds unlocked only in this test's in-memory fixture, never exported.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const CASES=[ ["ordinary","wood"], ["ordinary","diamond"], ["fire","netherite"], ["fire","fire"], ["void","void"], ["temple","legendary"], ["endless","legendary"] ]
func _initialize()->void:_run.call_deferred()
func prepare(g,world:String,tool:String,seed:String)->void:
    var p=g.progression
    if tool!="wood":
        var d:Dictionary=F.historical_all(p)
        for id:String in d.tools:
            if id!="legendary":d.tools[id].durability_rank=6;d.tools[id].efficiency_rank=6
        for id in p.Artifacts.ITEMS:
            var a:Dictionary=p.Artifacts.ITEMS[id]
            d.collection.seen[a.block]=true
            d.collection.artifacts[id]={"attempts":1,"depth":a.min}
        d.collection.blocks=100
        d.worlds.temple=true
        d.seed_salt=seed.sha256_text().substr(0,32)
        for id in p.Defs.TOOLS.legendary.recipe:d.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
        p._state=d
        assert(p.craft("legendary"),p.last_error)
        p._state.tools.legendary.durability_rank=6;p._state.tools.legendary.efficiency_rank=6
        assert(p.equip(tool),p.last_error)
        assert(p.select_world("temple" if world=="endless" else world),p.last_error)
    else:p._state.seed_salt=seed.sha256_text().substr(0,32)
    g.reset_run()
    if world=="endless":assert(g.menu_endless())
    else:assert(g.menu_play())
func sample(world:String,tool:String,seed:String)->Dictionary:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
    prepare(g,world,tool,seed)
    var fingerprint:String=g.layout.fingerprint()
    var layout_seed:String=g.layout_seed
    var plan:Array=[]
    for c:Vector2i in g.layout.specials:plan.append([g.layout.specials[c],c.x,c.y-g.RunLayout.SURFACE_ROW])
    g.drop();assert(g.mode==g.FALLING,g.progression.last_error)
    var ticks:=0;var last_bench:=0;var last_anvil:=0;var last_tnt:=0;var last_rune:=0;var prev_hp:int=g._health_units();var last_destroyed:=0
    var last_event_tick:=0;var max_quiet:=0;var last_buff_tick:=0;var max_buff_gap:=0;var events:Array=[];var glow_mismatch:=0;var after43:=-1
    var partial_reefs:=0;var w0:=Time.get_ticks_msec()
    while g.mode==g.FALLING and ticks<36000:
        await physics_frame;ticks+=1
        var depth:int=g.depth_m();var rune:=last_rune
        if g.destroyed_count!=last_destroyed:rune=int(g.progression.get_run_loot().get("rune",0))
        if depth>=43 and after43<0:after43=ticks
        if g.bench_count!=last_bench or g.anvil_count!=last_anvil or g.tnt_count!=last_tnt or rune>last_rune:
            var kinds:Array=[];var buff:=false
            if g.bench_count!=last_bench:
                kinds.append("bench");buff=true
                if g.has_method("bench_feedback_strength") and float(g.call("bench_feedback_strength"))<=0.0:glow_mismatch+=1
            if g.anvil_count!=last_anvil:
                kinds.append("anvil");buff=true
                if g.has_method("anvil_feedback_strength") and g._health_units()>prev_hp and float(g.call("anvil_feedback_strength"))<=0.0:glow_mismatch+=1
            if g.tnt_count!=last_tnt:kinds.append("tnt")
            if rune>last_rune:kinds.append("rune_loot")
            events.append({"t":ticks/60.0,"depth":depth,"cell_depth":g.last_hit_cell.y-g.RunLayout.SURFACE_ROW,"kinds":kinds,"hp":g.durability})
            max_quiet=maxi(max_quiet,ticks-last_event_tick);last_event_tick=ticks
            if buff:max_buff_gap=maxi(max_buff_gap,ticks-last_buff_tick);last_buff_tick=ticks
        last_bench=g.bench_count;last_anvil=g.anvil_count;last_tnt=g.tnt_count;last_rune=rune;last_destroyed=g.destroyed_count;prev_hp=g._health_units()
    var summary:Dictionary=g.result_summary();var earned:Dictionary=summary.get("earned",{})
    max_quiet=maxi(max_quiet,ticks-last_event_tick);max_buff_gap=maxi(max_buff_gap,ticks-last_buff_tick)
    var deep_events:=0
    for e:Dictionary in events:
        if int(e.cell_depth)>43 and ("bench" in e.kinds or "anvil" in e.kinds):deep_events+=1
    var out:Dictionary={"world":world,"tool":tool,"seed":seed,"layout_seed":layout_seed,"fingerprint":fingerprint,"plan":plan,"natural":g.mode==g.ENDED,"saved":summary.get("saved",false),"sim_s":ticks/60.0,"wall_ms":Time.get_ticks_msec()-w0,"depth":g.depth_m(),"loot_total":earned.values().reduce(func(a,b):return a+b,0),"loot_types":earned.size(),"earned":earned,"hits":g.contact_count,"destroyed":g.destroyed_count,"anvil":g.anvil_count,"bench":g.bench_count,"tnt":g.tnt_count,"events":events,"max_event_gap_s":max_quiet/60.0,"max_buff_gap_s":max_buff_gap/60.0,"deep_buff_events":deep_events,"after43_s":after43/60.0,"glow_mismatch":glow_mismatch,"peak_chunks":g.peak_chunks,"missing_normals":g.partial_missing_normals}
    g.feedback.set_active(false);g.sfx.stop_all();g.queue_free();await process_frame;await process_frame
    return out
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty() and (args.size()!=2 or not args[0].is_valid_int() or not args[1].is_valid_int() or int(args[0])<0 or int(args[0])>=CASES.size() or int(args[1])<1):
        printerr("Expected group 0..6 and positive repeat count")
        quit(2)
        return
    var first:=0 if args.is_empty() else int(args[0])
    var n:=3 if args.is_empty() else int(args[1])
    var cases:Array=[]
    var groups:=CASES.size() if args.is_empty() else 1
    for index in groups*n:
        var group:=first+index/n
        var i:=index%n
        var result:Dictionary=await sample(CASES[group][0],CASES[group][1],"paired-20261229-%d"%i)
        cases.append(result)
        print("PAIR_SAMPLE ",JSON.stringify(result))
        var f:=FileAccess.open("user://buff_rhythm_pairs.json",FileAccess.WRITE);f.store_string(JSON.stringify(cases,"  "));f.close()
    # Give the native mixer a real-time drain after the accelerated headless
    # sample freed its voices; do not exit while playback refs are pending.
    await process_frame
    OS.delay_msec(300)
    await process_frame
    quit(0 if cases.all(func(r):return r.natural and r.saved and r.glow_mismatch==0) else 1)