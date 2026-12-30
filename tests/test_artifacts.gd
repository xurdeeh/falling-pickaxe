extends "res://tests/test_challenges.gd"
const A=preload("res://scripts/artifacts.gd")

class Cut extends "res://scripts/progression.gd":
    var cut:=false
    func _commit(next:Dictionary)->bool:
        return false if cut else super._commit(next)

func earn(p,ids:Array)->void:
    var run=p.begin_run()
    for id in ids:
        var a=A.ITEMS[id]
        for j in a.cap:p.record_block(a.block,run.token,a.min+2)
    check(p.finish_run(180,false,run.token),"settle "+str(ids))
    check(p.new_artifacts.size()==ids.size(),"notify "+str(ids))
    for id in ids:
        check(p.snapshot().collection.artifacts[id].depth==A.ITEMS[id].min+2,"actual depth "+id)

func run()->void:
    var path:="user://artifacts-%d.json"%Time.get_ticks_usec()
    var p=Cut.new(path)
    p._state.seed_salt="0123456789abcdef0123456789abcdef"
    var legacy=p.snapshot()
    Fixtures.strip_temple(legacy)
    legacy.version=8
    legacy.collection.erase("artifacts")
    check(p._normalize(legacy)==p.snapshot(),"v8 migration")
    var r=p.begin_run()
    for i in 100:
        p.record_block("iron_ore",r.token,19)
        p.record_block("obsidian",r.token,120)
    check(p._artifact_changes.is_empty(),"depth and world gates")
    for i in 48:p.record_block("iron_ore",r.token,23)
    check(p.abort_run() and p.snapshot().collection.artifacts.is_empty(),"abort")
    r=p.begin_run()
    p.record_block("iron_ore",r.token,30)
    check(p.finish_run(30,false,r.token),"save misses")
    p=Cut.new(path)
    check(p.snapshot().collection.artifacts.compass=={"attempts":1,"depth":0},"retain pity")
    r=p.begin_run()
    for i in 47:p.record_block("iron_ore",r.token,68)
    p.cut=true
    check(not p.finish_run(68,false,r.token) and p.new_artifacts.is_empty(),"no award on failed save")
    p=P.new(path)
    var won=p.snapshot()
    check(won.collection.artifacts.compass.depth==68 and p.new_artifacts==["compass"],"recover exact find")
    p=P.new(path)
    check(p.snapshot()==won and p.new_artifacts.is_empty(),"restart after recovery")
    r=p.begin_run()
    for i in 70:p.record_block("iron_ore",r.token,102)
    check(p.finish_run(102,false,r.token) and p.new_artifacts.is_empty() and p.snapshot().collection.artifacts==won.collection.artifacts,"no duplicate")
    for id in A.ITEMS:
        var cap:int=A.ITEMS[id].cap
        check(A.chance(cap,cap)==1.0 and A.chance(cap,cap-1)<1,"guarantee "+id)
        for i in range(2,cap+1):check(A.chance(cap,i)>A.chance(cap,i-1),"ramp "+id)
    var g=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=""
    g.start_in_menu=true
    root.add_child(g)
    await process_frame
    p=g.progression
    p._state=Fixtures.historical_all(p)
    p._state.seed_salt="0123456789abcdef0123456789abcdef"
    earn(p,["compass","shell"])
    p.select_world("fire")
    earn(p,["heart","crown"])
    p.select_world("void")
    earn(p,["bloom"])
    var menu=g.front.menu_action_rect("collection",g.mobile.safe_area).get_center()
    var b=g.front.collection
    tap(menu)
    tap(b._hits().tab4.get_center())
    check(b.opened and b.tab==4 and b._hits().has("artifact8"),"touch open")
    await capture("relics-live")
    for i in 9:
        tap(b._hits()["artifact"+str(i)].get_center())
        check(b.item==i,"detail "+str(i))
        if i==0:await capture("relics-found")
        if i==5:await capture("relics-hint")
        tap(b._hits()["artifact"+str((i/3)*3)].get_center())
        check(b.item==(i/3)*3,"switch")
        g.mobile.handle_back_request(false)
        check(b.opened and b.item==-1,"back")
    g.mobile.handle_back_request(false)
    earn(p,["clock","moon"])
    p.select_world("fire")
    earn(p,["key"])
    p.select_world("ordinary")
    check(g.menu_play(),"play")
    g.reset_run()
    g.drop()
    for i in 40:p.record_block("emerald_ore",g.run_token,83)
    g.deepest_y=(g.RunLayout.SURFACE_ROW+83)*g.CELL
    g._finish()
    check(A.complete(p.snapshot().collection.artifacts) and p.new_artifacts==["idol"],"complete")
    g.front.queue_redraw()
    await capture("relics-result")
    g.open_main_menu()
    tap(menu)
    tap(b._hits().tab4.get_center())
    await capture("relics-complete")
    g.queue_free()
    await process_frame
    g=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=""
    g.start_in_menu=false
    root.add_child(g)
    await physics_frame
    g.drop()
    var center:=Vector2i(3,g.RunLayout.SURFACE_ROW+19)
    for dx in range(-1,2):
        for dy in range(-1,2):
            g.tiles[center+Vector2i(dx,dy)]=g.TERRAIN_ART.find("stone")
    g.tiles[center]=g.TNT
    g.tiles[center+Vector2i.UP]=g.TERRAIN_ART.find("iron_ore")
    g.tiles[center+Vector2i.DOWN]=g.TERRAIN_ART.find("iron_ore")
    check(g.break_cluster(center)==9 and g.break_cluster(center)==0,"TNT consumes once")
    g._finish(false,"manual")
    var saved=g.progression.snapshot()
    check(saved.resources.iron_ore==2 and saved.collection.artifacts.compass.attempts==1,"only the ore at 20 m qualifies")
    g.queue_free()
    await process_frame
    OS.delay_msec(220)
    await process_frame
    print("Artifacts ",tests-failures,"/",tests)
    quit(int(failures>0))
