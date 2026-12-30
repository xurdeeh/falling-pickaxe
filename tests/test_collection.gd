extends SceneTree
const Progression:=preload("res://scripts/progression.gd")
var checks:=0
var failed:=0
var tick:=1000
var game

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("FAIL: ",label)

func tap(pos:Vector2)->void:
    for pressed in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.position=pos
        event.pressed=pressed
        tick+=80
        game.mobile.handle_event(event,tick)

func _initialize()->void:run.call_deferred()

func run()->void:
    var path:="user://collection-test-%d.json"%Time.get_ticks_usec()
    var model:=Progression.new(path)
    var cost:=model.get_upgrade_cost("wood","durability")
    var token:int=model.begin_run().token
    for id in cost:
        for i in cost[id]:model.record_block(id,token)
    check(model.finish_run(25,false,token) and model.upgrade("wood","durability"),"earn then spend")
    model=Progression.new(path)
    var state:=model.snapshot()
    check(not cost.is_empty() and state.collection.seen.size()==cost.size(),"retained after reopen")
    for id in cost:check(state.resources[id]==0 and state.collection.seen.has(id),"spent "+id)
    var old:=state.duplicate(true)
    preload("res://tests/stage54b_legacy_fixtures.gd").strip_temple(old)
    old.version=3
    old.erase("collection")
    old.resources.gold_ore=2
    var c:Dictionary=model._normalize(old).collection
    check(c.seen=={"gold_ore":true} and c.depth==0 and c.legacy_runs==1,"v3 migration")
    state.collection.seen.tnt=true
    check(model._normalize(state).is_empty(),"TNT is not a collectible")
    token=model.begin_run().token
    model.record_block("bedrock",token)
    model.abort_run()
    check(not model.snapshot().collection.seen.has("bedrock"),"aborted run")
    game=load("res://game.tscn").instantiate()
    game.progress_path=""
    game.feedback_path=""
    game.start_in_menu=true
    root.add_child(game)
    await physics_frame
    var book=game.front.collection
    var button:Vector2=game.front.menu_action_rect("collection",game.mobile.safe_area).get_center()
    tap(button)
    check(book.opened and book.total==50 and book.profile.collection.seen.is_empty(),"fresh")
    check(book._endless_record()=="—","locked endless record")
    var fresh_profile:Dictionary=book.profile
    book.profile=fresh_profile.duplicate(true)
    book.profile.tools.legendary.owned=true
    check(book._endless_record()=="0 м","unlocked without a run")
    book.profile.best_depth.endless=224
    check(book._endless_record()=="224 м","separate endless depth record")
    book.profile=fresh_profile
    for i in 3:
        tap(book._hits()["world"+str(i)].get_center())
        check(book.world==i and book.page==0,"world")
        for id in book.catalog[i]:check(game.front._result_glyphs.has(id),"art "+id)
        tap(Vector2(368,866))
        check(book.page==1 and book.selected==12,"next")
        tap(Vector2(75,562))
        check(book.selected==12,"select")
        tap(Vector2(110,866))
        check(book.page==0,"previous")
        game.mobile.handle_back_request(false)
        check(book.world==-1 and book.opened,"back to overview")
    book.narrow_width=84
    for i in [1,2,3,4,0]:
        tap(book._hits()["tab"+str(i)].get_center())
        check(book.tab==i,"tab")
        for step in 3:
            var left:=0.0
            var hits:Dictionary=book._hits()
            for j in book.TABS.size():
                var key:="tab"+str(j)
                var r:Rect2=hits[key]
                check(r.position.x==left and r.size.x>=84,"contiguous "+key)
                check(book.target(r.get_center(),Rect2(0,0,480,1040))==key,"touch "+key)
                if step==2:check(r.size.x==(144 if j==i else 84),"expanded "+key)
                left=r.end.x
            check(left==480,"full row")
            if step<2:check(book.advance_tabs(0.075),"animate")
        check(not book.advance_tabs(0.01),"settled")
    tap(Vector2(44,40))
    check(not book.opened and game.menu_open and not game.progression.active(),"back to menu")
    game.menu_play()
    game.drop()
    var cell:=Vector2i(3,10)
    game.tiles[cell]=game.TNT
    game.tiles[cell+Vector2i.RIGHT]=game.TNT
    game.tiles[cell+Vector2i.LEFT]=game.TERRAIN_ART.find("obsidian")
    var n:int=game.break_cluster(cell)
    game.deepest_y=(game.RunLayout.SURFACE_ROW+32)*game.CELL
    game._finish(false,"manual")
    var tnt:int=game.tnt_count
    game.open_main_menu()
    tap(button)
    c=book.profile.collection
    check(c.depth==32 and c.tnt==tnt and tnt>=2 and c.blocks==n and book.profile.last_run_id==1,"TNT chain and settlement")
    check(c.seen.has("obsidian") and not c.seen.has("tnt"),"blast drops")
    for ids in book.catalog.slice(0,3):check("obsidian" in ids,"shared block")
    check(book.achievements()[0][2]==1,"first achievement")
    var icons:Dictionary={}
    for badge in book.achievements():
        var id:String=badge[4]
        check(id in book.ICON_IDS and id!="trophy" and not icons.has(id),"unique icon "+id)
        icons[id]=true
        var lines:Array=book._lines(game.front.HEALTH_FONT,badge[1],206.0)
        check(" ".join(lines)==badge[1] and lines.size()<=2 and not lines[-1].begins_with("000") and not lines[-1].begins_with("м "),"readable caption "+id)
    game.queue_free()
    await process_frame
    # Let the audio thread release the last UI samples before shutdown.
    var cutoff:=Time.get_ticks_msec()+250
    while Time.get_ticks_msec()<cutoff:
        OS.delay_msec(10)
        await process_frame
    print("Collection %d/%d"%[checks-failed,checks])
    quit(int(failed>0))
