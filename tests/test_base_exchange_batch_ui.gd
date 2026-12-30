extends SceneTree
# Approved storage quantity extension. Real UI touch, exact batch pricing,
# durable transactions in uniquely named synthetic profiles only.
const P=preload("res://scripts/progression.gd")
const Defs=preload("res://scripts/base_defs.gd")
const QTY:=[1,5,10,50,100]
const SAFE:=Rect2(0,0,480,1040)
const AREAS:=[SAFE,Rect2(18,65,444,915),Rect2(55,160,370,700),Rect2(60,185,360,600),Rect2(80,295,320,450)]
var checks:=0
var bad:=0
var serial:=0
var g:Node
var path:=""
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->bool:
    checks+=1
    if not ok:
        bad+=1;printerr("FAIL: ",label)
    return ok
func put(name:String,value:Dictionary)->void:
    assert(name.begins_with("user://exchange-batch-ui-"))
    var f:=FileAccess.open(name,FileAccess.WRITE)
    assert(f);f.store_string(JSON.stringify(value));f.close()
func bytes(name:String)->PackedByteArray:
    return FileAccess.get_file_as_bytes(name) if FileAccess.file_exists(name) else PackedByteArray()
func image()->Array:
    return [bytes(path),bytes(path+".bak"),bytes(path+".settlement")]
func seed_profile(stone:int=1000,dark:int=35,other:int=220)->Dictionary:
    var p=P.new("")
    var d:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    d.base_levels.storage=2
    for id in d.resources:d.resources[id]=other
    var values:Dictionary={"stone":stone,"dark_stone":dark,"dirt":184,"gravel":102,"coal_ore":43,"copper_ore":16,"iron_ore":12,"red_ore":20,"lapis_ore":6}
    for id in values:d.resources[id]=values[id]
    return d
func setup(data:Dictionary)->void:
    serial+=1
    path="user://exchange-batch-ui-%d-%d.json"%[Time.get_ticks_usec(),serial]
    put(path,data)
    g=load("res://game.tscn").instantiate()
    g.progress_path=path;g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    assert(g.progression.snapshot()==data and g.open_base())
    await tap("base_storage")
    await tap("base_exchange")
    assert(g.front.base_view.exchange_open)
func cleanup()->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    g=null
func tap(id:String)->bool:
    var r:Rect2=g.front.base_view.action_rect(id,g.mobile.safe_area)
    if not ck(r.has_area() and g.tap_target(r.get_center())==id,"real hit "+id):return false
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.index=0;e.position=r.get_center();e.pressed=down
        root.push_input(e,true)
    await process_frame
    return true
func capture(name:String)->void:
    if DisplayServer.get_name()=="headless" or not "--capture" in OS.get_cmdline_user_args():return
    g.front.queue_redraw()
    for i in 3:
        await process_frame;await RenderingServer.frame_post_draw
    var folder:=OS.get_environment("EXCHANGE_CAPTURE")
    if folder.is_empty():folder=ProjectSettings.globalize_path("user://exchange-batch-ui-captures")
    ck(DirAccess.make_dir_recursive_absolute(folder)==OK,"native capture folder")
    var im:=root.get_texture().get_image()
    ck(not im.is_empty() and im.get_size()==Vector2i(480,1040) and im.save_png(folder.path_join(name+".png"))==OK,"native capture "+name)
func layout_guard()->bool:
    var v=g.front.base_view
    var native:Dictionary=v.local_hits()
    var all_present:=true
    for i in QTY.size():
        var id:="base_qty_%d"%QTY[i]
        var r:Rect2=native.get(id,Rect2())
        all_present=ck(r==Rect2(-11+92.5*i,760,92,93),"approved row "+id) and all_present
    if not all_present:return false
    ck(native.base_exchange_review.position.y-native.base_qty_100.end.y==51,"space for issue text before CTA")
    for cell in v.exchange_grid(g):
        ck(cell.rect.end.y<native.base_qty_100.position.y-30.0,"grid leaves label space")
    for safe in AREAS:
        var hits:Dictionary=v.layout(safe).hits
        for id in hits:
            var r:Rect2=hits[id]
            ck(safe.encloses(r) and v.target(r.get_center(),safe)==id,"safe hit "+id)
            for other in hits:
                if id<other:ck(not r.intersects(hits[other]),"disjoint "+id+" / "+other)
    return true
func check_pair(qty:int,rank:int)->void:
    var v=g.front.base_view
    var expected:=ceili(float((25-rank)*qty)/3.0)
    var pair:Dictionary=v._pair(g)
    ck(pair.qty==qty and pair.rank==rank and pair.debit==expected,"exact visible quote q=%d rank=%d"%[qty,rank])
    ck(g.progression.base_exchange_cost(qty)==expected,"actual model quote q=%d rank=%d"%[qty,rank])
func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040)
    await setup(seed_profile())
    var v=g.front.base_view
    var p=g.progression
    # RED fails on the exact missing quantities and approved button geometry,
    # not a parser error; existing functionality is still exercised.
    if not layout_guard():
        await tap("base_qty_50");await tap("base_qty_100")
        await cleanup()
        print("Exchange batch UI ",checks-bad,"/",checks)
        quit(1);return
    var before:Dictionary=p.snapshot()
    var disk:=image()
    await tap("base_qty_10")
    check_pair(10,2)
    await capture("02-after-10")
    await tap("base_qty_50")
    check_pair(50,2)
    await capture("03-after-50")
    await tap("base_qty_100")
    check_pair(100,2)
    await capture("04-after-100")
    if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
        var safe_before:Rect2=g.mobile.safe_area
        g.mobile.safe_area=AREAS[3]
        await capture("07-compact-100")
        g.mobile.safe_area=safe_before
        g.front.queue_redraw()
    ck(p.snapshot()==before and image()==disk,"selection cannot debit or write")
    for r in range(1,11):
        # Read-only synthetic rank projection; restore before any write.
        p._state.base_levels.storage=r
        for q in QTY:
            await tap("base_qty_%d"%q)
            check_pair(q,r)
    p._state.base_levels.storage=2
    ck(p.snapshot()==before and image()==disk,"quote all ranks leaves profile unchanged")
    # All four grids and irregular Fire14 rows remain separated from quantity.
    for world in range(4):
        layout_guard()
        await tap("base_world_next")
    ck(v.world_index==0 and v.quantity==100,"switching worlds retains quantity only")
    for q in [50,100]:
        ck(not p.base_can_exchange("stone","basalt",q) and not p.base_exchange("stone","basalt",q),"cross-world rejected "+str(q))
        ck(not p.base_can_exchange("stone","stone",q) and not p.base_exchange("stone","stone",q),"identical resource rejected "+str(q))
        ck(not p.base_can_exchange("stone","diamond_ore",q) and not p.base_exchange("stone","diamond_ore",q),"rare rejected "+str(q))
    ck(p.snapshot()==before and image()==disk,"forbidden pairs do not write")
    await tap("base_exchange_review")
    ck(v.confirmation=={"from":"stone","to":"dark_stone","qty":100,"rank":2,"debit":767},"frozen exact review")
    ck(v.local_hits().size()==2 and not v.action_rect("base_qty_50",SAFE).has_area(),"review exclusive input")
    await capture("06-review-100")
    await tap("base_exchange_cancel")
    ck(v.confirmation.is_empty() and p.snapshot()==before and image()==disk,"cancel no write")
    await tap("base_exchange_review");await tap("base_exchange_commit")
    var expected:=before.duplicate(true);expected.resources.stone-=767;expected.resources.dark_stone+=100
    ck(p.snapshot()==expected and P.new(path).snapshot()==expected,"100 commits exact atomic debit/credit and reopens")
    ck(not g.base_action("base_exchange_commit") and p.snapshot()==expected,"duplicate commit rejected")
    await cleanup()
    # Actual shortage saved at setup rather than altered after loading.
    await setup(seed_profile(600));v=g.front.base_view;p=g.progression
    before=p.snapshot();disk=image()
    await tap("base_qty_100");check_pair(100,2)
    ck(not p.base_can_exchange("stone","dark_stone",100) and "167" in v._exchange_issue(g,v._pair(g)),"exact shortage")
    await capture("05-shortage-100")
    await tap("base_exchange_review")
    ck(v.confirmation.is_empty() and p.snapshot()==before and image()==disk,"insufficient review cannot spend")
    await tap("base_qty_50");check_pair(50,2)
    await tap("base_exchange_review");await tap("base_exchange_commit")
    expected=before.duplicate(true);expected.resources.stone-=384;expected.resources.dark_stone+=50
    ck(p.snapshot()==expected and P.new(path).snapshot()==expected,"50 commits exactly once and persists")
    await cleanup()
    # Capacity fence: 100 cannot overflow, 50 can reach exactly LIMIT.
    await setup(seed_profile(1000,int(P.LIMIT)-50));v=g.front.base_view;p=g.progression
    before=p.snapshot();disk=image()
    await tap("base_qty_100");await tap("base_exchange_review")
    ck(v.confirmation.is_empty() and not p.base_can_exchange("stone","dark_stone",100) and image()==disk,"cap rejects 100 before review")
    await tap("base_qty_50");await tap("base_exchange_review");await tap("base_exchange_commit")
    ck(p.snapshot().resources.dark_stone==P.LIMIT and P.new(path).snapshot()==p.snapshot(),"50 reaches cap without overflow")
    await cleanup()
    # Real purchase invalidates a prepared quote; retry must use new rank.
    await setup(seed_profile(3000,3500,3000));v=g.front.base_view;p=g.progression
    await tap("base_qty_100");await tap("base_exchange_review")
    assert(p.base_upgrade("storage"))
    before=p.snapshot();disk=image()
    await tap("base_exchange_commit")
    ck(v.confirmation.is_empty() and p.snapshot()==before and image()==disk,"changed rank rejects stale frozen quote")
    await tap("base_exchange_review")
    ck(v.confirmation.debit==734 and v.confirmation.rank==3,"fresh rank3 review")
    # Force actual filesystem stage failure in this unique test profile.
    var tmp:=ProjectSettings.globalize_path(path+".tmp")
    assert(DirAccess.make_dir_absolute(tmp)==OK)
    await tap("base_exchange_commit")
    ck(v.confirmation.is_empty() and not v.status_ok and p.snapshot()==before and image()==disk,"failed durable write has no debit/credit")
    assert(DirAccess.remove_absolute(tmp)==OK)
    await tap("base_exchange_review");await tap("base_exchange_commit")
    expected=before.duplicate(true);expected.resources.stone-=734;expected.resources.dark_stone+=100
    ck(p.snapshot()==expected and P.new(path).snapshot()==expected,"retry writes new quote once")
    await cleanup()
    # Concurrent same-version writer changes the bank/rank; stale UI must
    # preserve the new durable state rather than settling its old 50 quote.
    await setup(seed_profile(3000,3500,3000));v=g.front.base_view;p=g.progression
    await tap("base_qty_50");await tap("base_exchange_review")
    var writer=P.new(path);assert(writer.base_upgrade("storage"))
    expected=writer.snapshot();disk=image()
    await tap("base_exchange_commit")
    ck(p.profile_blocked() and v.confirmation.is_empty() and image()==disk and P.new(path).snapshot()==expected,"stale writer cannot overwrite newer save")
    await cleanup()
    print("Exchange batch UI ",checks-bad,"/",checks)
    quit(1 if bad>0 else 0)