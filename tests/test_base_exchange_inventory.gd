extends SceneTree
# Real BaseView / ScreenTouch routing, isolated synthetic late save only.
const NativeCollection:=preload("res://scripts/collection.gd")
const AREAS:=[Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(55,160,370,700),Rect2(60,185,360,600),Rect2(80,295,320,450)]
var checks:=0
var bad:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,what:String)->bool:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",what)
    return ok
func tap(point:Vector2)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.index=0;e.position=point;e.pressed=down
        root.push_input(e,true)
    await process_frame
func native(g,id:String)->bool:
    var rect:Rect2=g.front.base_view.action_rect(id,g.mobile.safe_area)
    if not ck(rect.has_area() and g.tap_target(rect.get_center())==id,"real exchange hit "+id):return false
    await tap(rect.get_center());return true
func capture(name:String)->void:
    if DisplayServer.get_name()=="headless" or not "--capture" in OS.get_cmdline_user_args():return
    await process_frame;await RenderingServer.frame_post_draw
    var folder:=ProjectSettings.globalize_path("user://exchange-grid-captures")
    ck(DirAccess.make_dir_recursive_absolute(folder)==OK,"native capture folder")
    ck(root.get_texture().get_image().save_png(folder.path_join(name+".png"))==OK,"actual native "+name)
func back(g)->void:
    g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    await process_frame
func layout_guard(g)->void:
    var v=g.front.base_view
    var local:Dictionary=v.local_hits()
    var qty:Rect2=local.base_qty_10
    var cta:Rect2=local.base_exchange_review
    var gap:=cta.position.y-qty.end.y
    ck(gap==51.0,"dedicated status before CTA")
    ck((local.base_world_prev as Rect2).position.y==95.0 and (local.base_choose_from as Rect2).position.y==191.0,"accepted Collection header and world/pair positions")
    for cell in v.exchange_grid(g):
        ck((cell.rect as Rect2).end.y<qty.position.y-30.0,"all world grids leave quantity label space")
    for safe in AREAS:
        var l:Dictionary=v.layout(safe)
        ck(safe.encloses(l.panel),"native outer frame inside safe area")
        for a in l.hits:
            var r:Rect2=l.hits[a]
            ck(safe.encloses(r) and v.target(r.get_center(),safe)==a,"safe exact native hit "+a)
            for b in l.hits:
                if a<b:ck(not r.intersects(l.hits[b]),"disjoint "+a+" / "+b)
        var header:=Rect2(Vector2.ZERO,Vector2(480,94))
        var h:Dictionary=v.exchange_header_layout()
        ck(h.back==Rect2(0,0,94,94) and h.title.get_center()==Vector2(268,43),"exact native Collection back and title placement")
        ck(header.encloses(h.back) and header.encloses(h.title) and not h.back.intersects(h.title),"header native band contains disjoint back and title")
        ck(not (h.subtitle as Rect2).has_area(),"no duplicate rank/subtitle")
        var t:Transform2D=NativeCollection.new().fit(safe)
        var expected:=Rect2(t*(h.back as Rect2).position,(h.back as Rect2).size*t.get_scale())
        var actual:Rect2=l.hits.base_back
        ck(actual.position.is_equal_approx(expected.position) and actual.size.is_equal_approx(expected.size),"back visual/hit matches exact Collection safe transform")
        var world:Rect2=l.hits.base_world_prev
        var world_gap:float=(world.position.y-actual.end.y)/t.get_scale().y
        ck(world_gap>=8.0 and world_gap<=30.0,"world selector begins beneath native header without excess gap")
func finish(g)->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    OS.delay_msec(80);await process_frame
    print("Inventory exchange native ",checks-bad,"/",checks)
    quit(1 if bad>0 else 0)
func run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040)
    var g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path="";root.add_child(g)
    await process_frame;g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression;var v=g.front.base_view
    ck(not g.open_base(),"fresh base locked")
    var data:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    data.base_levels.storage=2
    for id in data.resources:data.resources[id]=220
    var ordinary:Dictionary={"stone":220,"dark_stone":35,"dirt":184,"gravel":102,"coal_ore":43,"copper_ore":16,"iron_ore":12,"red_ore":20,"lapis_ore":6}
    for id in ordinary:data.resources[id]=ordinary[id]
    p._state=data;g.reset_run();g.menu_open=true
    var entry:Rect2=g.front.menu_action_rect("base",g.mobile.safe_area)
    await tap(entry.get_center())
    ck(g.base_open(),"actual late base entry")
    await native(g,"base_storage");await native(g,"base_exchange")
    ck(v.exchange_open,"actual exchange screen")
    var feature:bool=v.has_method("exchange_grid") and v.has_method("exchange_header_layout")
    ck(feature,"direct inventory grid and aligned header API")
    ck(v.action_rect("base_choose_from",g.mobile.safe_area).has_area() and v.action_rect("base_choose_to",g.mobile.safe_area).has_area(),"both sides direct selection")
    ck(not v.action_rect("base_from_prev",g.mobile.safe_area).has_area() and not v.action_rect("base_to_next",g.mobile.safe_area).has_area(),"resource carousel removed")
    if not feature:await finish(g);return
    ck(p.has_method("base_exchange_cost"),"exact batch-cost API")
    if not p.has_method("base_exchange_cost"):await finish(g);return
    var before:Dictionary=p.snapshot()
    ck(v.choosing_from,"source active initially")
    await native(g,"base_qty_10")
    ck(v._pair(g).debit==77 and v._pair(g).qty==10,"rank2 batch77 for10")
    layout_guard(g)
    await capture("01-source-active")
    if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
        var prior_safe:Rect2=g.mobile.safe_area
        g.mobile.safe_area=AREAS[3];g.front.queue_redraw()
        await capture("06-short-safe")
        g.mobile.safe_area=prior_safe;g.front.queue_redraw()
    await native(g,"base_choose_to")
    ck(not v.choosing_from and p.snapshot()==before,"target selection no spend")
    await capture("02-target-active")
    var disabled:Dictionary={}
    for c in v.exchange_grid(g):
        if c.id==v._pair(g).from:disabled=c
    ck(not disabled.is_empty() and not disabled.enabled and not v.action_rect(disabled.action,g.mobile.safe_area).has_area(),"same resource is disabled")
    if not disabled.is_empty():
        var pt:Vector2=v.layout(g.mobile.safe_area).transform*(disabled.rect as Rect2).get_center()
        ck(g.tap_target(pt)=="blocked","disabled material not a touch target")
        await tap(pt);ck(v._pair(g).from!=v._pair(g).to and p.snapshot()==before,"disabled tap does nothing")
    await native(g,"base_grid_2")
    ck(v._pair(g).to=="dirt" and p.snapshot()==before,"direct choice changes only target")
    await native(g,"base_choose_from");await native(g,"base_grid_3")
    ck(v._pair(g).from=="gravel" and v._pair(g).to=="dirt" and p.snapshot()==before,"direct choice changes only source")
    for world_no in range(p.base_exchange_options().size()):
        var cells:Array=v.exchange_grid(g);var group:Array=v._choices(g);var seen:Dictionary={}
        ck(cells.size()==group.size(),"all same-world resources visible")
        for cell in cells:
            ck(cell.id in group and not seen.has(cell.id),"unique permitted material "+str(cell.id))
            seen[cell.id]=true
        layout_guard(g)
        if group.size()==14:await capture("07-fire-grid")
        await native(g,"base_world_next")
    ck(v._world(g)=="ordinary","world cycles without changing profile")
    for qty in [1,5,10]:
        await native(g,"base_qty_%d"%qty)
        ck(v._pair(g).debit==p.base_exchange_cost(qty),"quote exact model batch "+str(qty))
    ck(p.snapshot()==before,"all choices preserve profile")
    p._state.resources.stone=54
    g.front.queue_redraw()
    await capture("03-shortage")
    await native(g,"base_exchange_review")
    ck(v.confirmation.is_empty() and p.snapshot().resources.stone==54,"shortage never opens commit")
    ck(v.status=="Не хватает 23 блоков" and not v.status_ok,"shortage reports exact missing batch")
    p._state.resources.stone=220
    p._state.resources.dark_stone=p.LIMIT
    await native(g,"base_exchange_review")
    ck(v.confirmation.is_empty() and v.status=="Нет места для получения","full output rejects review without misleading shortage")
    p._state.resources.dark_stone=35
    await native(g,"base_exchange_review")
    ck(v.confirmation.debit==77 and v.confirmation.qty==10 and v.confirmation.rank==2 and p.snapshot()==before,"frozen exact review no debit")
    ck(not v.action_rect("base_choose_to",g.mobile.safe_area).has_area() and not v.action_rect("base_grid_2",g.mobile.safe_area).has_area(),"confirmation has exclusive input layer")
    await capture("04-review")
    await back(g)
    ck(v.exchange_open and v.confirmation.is_empty() and p.snapshot()==before,"Android Back cancels intent")
    await native(g,"base_exchange_review")
    p._state.base_levels.storage=3
    var changed:Dictionary=p.snapshot()
    await native(g,"base_exchange_commit")
    ck(v.confirmation.is_empty() and p.snapshot()==changed,"changed rank rejects stale quote")
    p._state.base_levels.storage=2
    await native(g,"base_exchange_review")
    var intent:Dictionary=v.confirmation.duplicate(true)
    await native(g,"base_exchange_commit")
    before.resources[intent.from]-=77;before.resources[intent.to]+=10
    ck(v.confirmation.is_empty() and p.snapshot()==before and not g.base_action("base_exchange_commit"),"only exact approved debit/credit once")
    await capture("05-exchanged")
    await native(g,"base_back");ck(g.base_open() and not v.exchange_open,"real Collection-style Back tap returns to restoration")
    await back(g);ck(not g.base_open() and g.menu_open and p.snapshot()==before,"Back base returns only to menu")
    await finish(g)