extends "res://tests/test_artifacts.gd"
const Layout=preload("res://scripts/run_layout.gd")

func run()->void:
    var g=load("res://game.tscn").instantiate()
    var path:="user://temple-%d.json"%Time.get_ticks_usec()
    g.progress_path=path
    g.feedback_path=""
    g.start_in_menu=true
    root.add_child(g)
    await process_frame
    var p=g.progression
    check(not p.can_select_world("temple") and not p.select_world("temple"),"fresh locked")
    g.open_workshop()
    var ui=g.workshop
    ui.animate_tabs=false
    ui._select_tab("worlds")
    await process_frame
    check(ui.get_control("world_temple").disabled,"disabled")
    await capture("temple-locked")
    g.close_workshop()
    p._state=Fixtures.historical_all(p)
    p._state.seed_salt="0123456789abcdef0123456789abcdef"
    earn(p,["compass","shell","idol"])
    p.select_world("fire")
    earn(p,["heart","crown","key"])
    p.select_world("void")
    earn(p,["bloom","clock"])
    check(not p.select_world("temple"),"8/9 locked")
    var incomplete=p.snapshot()
    incomplete.version=9
    Fixtures.strip_temple(incomplete)
    check(not p._normalize(incomplete).worlds.temple,"old save stays locked")
    earn(p,["moon"])
    check(p.can_select_world("temple"),"9/9 open")
    var ready=p.snapshot()
    var prior=ready.duplicate(true)
    prior.version=9
    Fixtures.strip_temple(prior)
    var expected:Dictionary=ready.duplicate(true)
    for tool in expected.tool_records:expected.tool_records[tool]=0
    expected.unread_achievements={}
    expected.collection.challenges.records=p.Challenges.extra()
    expected.collection.challenges.records.legacy_blocks=expected.collection.challenges.blocks
    check(p._normalize(prior)==expected,"old 9/9 automatically unlocks; unavailable personal records remain unknown")
    check(P.new(path).snapshot()==ready,"disk unlock")
    check(p.equip("void"),"equip")
    g.open_workshop()
    ui._select_tab("worlds")
    await process_frame
    tap(center(ui,"world_temple"))
    await process_frame
    check(p.snapshot().selected_world=="temple","tap selects")
    await capture("temple-live-worlds")
    tap(center(ui,"play"))
    await process_frame
    check(g.active_world=="temple" and not g.workshop_open(),"actual workshop play")
    g.drop()
    check(g.mode==g.FALLING,"start")
    var c:=Vector2i(3,10)
    for x in range(-2,3):
        for y in range(-2,3):g.tiles[c+Vector2i(x,y)]=45
    g.tiles[c]=Layout.RUNE
    g.tiles[c+Vector2i.UP]=g.ANVIL
    g.tiles[c+Vector2i.RIGHT]=Layout.RUNE
    g.tiles[c+Vector2i.DOWN]=g.TNT
    check(g.break_cluster(c)==3 and g.break_cluster(c)==0,"cross once")
    check(g.tiles.has(c+Vector2i(2,0)) and g.tiles.has(c+Vector2i.UP) and g.tiles.has(c+Vector2i.DOWN) and g.tnt_count==0,"no cascade or stolen bonus")
    check(p.get_run_loot().rune==2 and p.get_run_loot().temple_stone==1,"unique loot")
    g._finish(false,"manual")
    check(P.new(path).snapshot().resources.rune==2,"persist rune")
    g.reset_run()
    g.drop()
    if not OS.get_environment("TRIAL_OUTPUT").is_empty():
        for d in [12,38,78,116]:
            while g.mode==g.FALLING and g.depth_m()<d:await physics_frame
            if g.mode==g.FALLING:await capture("temple-depth-"+str(d))
    g._finish(false,"manual")
    check(not p.pending_save() and p.snapshot().completed_runs.temple==2 and P.new(path).snapshot()==p.snapshot(),"temple settlement")
    await capture("temple-live-results")
    g.open_main_menu()
    var b=g.front.collection
    tap(g.front.menu_action_rect("collection",g.mobile.safe_area).get_center())
    check(b.opened and b.catalog[3].size()==8 and b.total==50,"catalog")
    await capture("temple-live-catalog")
    tap(b._hits().world3.get_center())
    check(b.world==3,"temple catalog")
    await capture("temple-live-blocks")
    tap(b._hits().tab2.get_center())
    await capture("temple-live-stats")
    g.queue_free()
    await process_frame
    var layout=Layout.new("temple-fixture","temple")
    for n in 64:
        var cells=layout.base_chunk(n)
        for k in layout.quota(n):check(cells.count(k)==layout.quota(n)[k],"quota")
        var chunk=layout.chunk(n)
        check(chunk==layout.chunk(n),"repeatable")
        check(chunk.count(Layout.RUNE) in [2,3],"rune count")
        for y in 16:
            var soft:=0
            for x in range(2,6):
                if Layout.HP[chunk[y*8+x]]<=10:soft+=1
            check(soft>=2,"passage")
    OS.delay_msec(150)
    await process_frame
    print("Temple ",tests-failures,"/",tests)
    quit(int(failures>0))
