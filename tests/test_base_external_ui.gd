extends SceneTree
# Native ScreenTouch via independent hit rectangles; no direct UI actions
# or forged bank writes after the explicit late-game fixture is loaded.
const P=preload("res://scripts/progression.gd")
const ZERO:={"forge":0,"storage":0,"lift":0,"repair":0}
const AREAS:=[Rect2(0,0,480,1040),Rect2(12,30,456,960),Rect2(30,96,420,820),Rect2(50,150,380,700),Rect2(60,185,360,600),Rect2(70,260,340,520),Rect2(80,295,320,450)]
var checks:=0
var failures:=0
func ck(ok:bool,what:String)->bool:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",what)
    return ok
func _initialize()->void:main.call_deferred()
func tap(point:Vector2)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.index=0;e.position=point;e.pressed=down
        root.push_input(e,true)
    await process_frame
func native(g,id:String)->bool:
    var rect:Rect2=g.front.base_view.action_rect(id,g.mobile.safe_area)
    if not ck(rect.has_area() and g.tap_target(rect.get_center())==id,"real native hit target "+id):return false
    await tap(rect.get_center());return true
func back(g)->void:
    g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    await process_frame
func geometry(g,tag:String)->void:
    for safe in AREAS:
        var actions:Dictionary={}
        for raw_id in g.front.base_view.local_hits():
            var id:=String(raw_id)
            var r:Rect2=g.front.base_view.action_rect(id,safe)
            if r.has_area() and g.front.base_view.target(r.get_center(),safe)==id:
                ck(safe.encloses(r),tag+" visible hit contained "+id+"/"+str(safe))
                actions[id]=r
        for a in actions:
            for b in actions:
                if a<b:ck(not actions[a].intersects(actions[b]),tag+" reachable actions disjoint "+a+"/"+b)
        ck(actions.size()>0,tag+" has reachable controls at "+str(safe))
func close_scene(g)->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    OS.delay_msec(100);await process_frame
func main()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040)
    root.add_child(g);await process_frame;await physics_frame
    var p=g.progression
    if not ck(P.VERSION==16 and g.front.get("base_view")!=null,"native stage6 base available"):await close_scene(g);quit(1);return
    ck(not g.open_base() and not g.front.menu_action_rect("base",g.mobile.safe_area).has_area(),"fresh player cannot open or tap base")
    var data:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    # Not a real starting balance: fund the late fixture to exercise a paid
    # purchase and explicitly confirmed exchange without multi-hour playing.
    for id in data.resources:
        if id!="tnt":data.resources[id]=10000
    p._state=data;g.reset_run();g.menu_open=true
    var original:Dictionary=p.snapshot()
    for safe in AREAS:
        var hits:Rect2=g.front.menu_action_rect("base",safe)
        ck(hits.has_area() and safe.encloses(hits) and hits.size.y>=72,"dedicated base card with minimum target inside safe area")
        var menu:Dictionary=g.front.main_menu_layout(safe)
        var logo:Rect2=menu.title
        # The existing title artwork's actual visible alpha bbox, measured
        # from 880×410 menu_title.png (not transparent margins).
        var scale_v:=logo.size/Vector2(880,410)
        var visible_logo:=Rect2(logo.position+Vector2(133,132)*scale_v,Vector2(620,233)*scale_v)
        ck(not visible_logo.intersects(menu.visuals.base),"base card cannot cover visible title in inset display "+str(safe))
        var content:Dictionary=g.front.menu_button_content("base",safe)
        ck(content.visual.encloses(content.icon) and content.visual.encloses(content.text_rect) and content.visual.encloses(content.record_rect),"base label, progress and icon contained "+str(safe))
        ck(not content.text_rect.intersects(content.record_rect) and not content.icon.intersects(content.text_rect) and not content.icon.intersects(content.record_rect),"base label/content never overlap each other "+str(safe))
        for id in ["play","endless","settings","workshop","collection"]:
            ck(not hits.intersects(g.front.menu_action_rect(id,safe)),"base never overlaps "+id)
    var entry:Rect2=g.front.menu_action_rect("base",g.mobile.safe_area)
    if not ck(g.tap_target(entry.get_center())=="main_base","actual main menu touch routes to base"):
        await close_scene(g);quit(1);return
    await tap(entry.get_center())
    if not ck(g.base_open() and g.menu_open and g.mode==g.READY and not p.active() and p.snapshot()==original,"base is a modal, entering never spends or reserves"):
        await close_scene(g);quit(1);return
    var under:Rect2=g.front.menu_action_rect("play",g.mobile.safe_area)
    var target:String=g.tap_target(under.get_center())
    ck(target=="blocked" or target.begins_with("base_"),"underlying Play is never a tap target")
    if target=="blocked":
        await tap(under.get_center())
        ck(g.base_open() and g.menu_open and g.mode==g.READY and p.snapshot()==original,"actual tap on blocked underlying Play cannot reserve a run")
    geometry(g,"restoration")
    if not await native(g,"base_storage"):await close_scene(g);quit(1);return
    var cost:Dictionary=p.base_next_cost("storage")
    var expected:Dictionary=p.snapshot()
    for id in cost:expected.resources[id]-=cost[id]
    expected.base_levels.storage=1
    if not await native(g,"base_upgrade"):await close_scene(g);quit(1);return
    ck(p.snapshot()==expected and p.base_exchange_cost(5)==40,"actual UI upgrade exactly one level and exact debit")
    if not await native(g,"base_exchange"):await close_scene(g);quit(1);return
    ck(p.snapshot()==expected,"opening exchange alone never debits")
    geometry(g,"exchange")
    if not await native(g,"base_qty_5"):await close_scene(g);quit(1);return
    if not await native(g,"base_exchange_review"):await close_scene(g);quit(1);return
    ck(p.snapshot()==expected,"review is intent only")
    geometry(g,"confirm")
    await back(g)
    ck(g.base_open() and p.snapshot()==expected,"Android Back cancels confirmation without spending")
    if not await native(g,"base_exchange_review"):await close_scene(g);quit(1);return
    if not await native(g,"base_exchange_commit"):await close_scene(g);quit(1);return
    var after:Dictionary=p.snapshot()
    var debit:=[];var credit:=[]
    for id in expected.resources:
        var delta:int=after.resources[id]-expected.resources[id]
        if delta<0:debit.append([id,-delta])
        if delta>0:credit.append([id,delta])
    ck(debit.size()==1 and credit.size()==1,"only the two selected materials change")
    if debit.size()==1 and credit.size()==1:
        ck(debit[0][1]==40 and credit[0][1]==5,"confirmation executes exact rank1 batch-5 transaction once")
        expected.resources[debit[0][0]]-=40;expected.resources[credit[0][0]]+=5
        ck(after==expected,"no profiles, records or bonus loot changed by trade")
    for i in 3:
        if not g.base_open():break
        await back(g)
    ck(not g.base_open() and g.menu_open and g.mode==g.READY and p.snapshot()==after,"Back leaves native base to original menu only")
    await tap(g.front.menu_action_rect("play",g.mobile.safe_area).get_center())
    ck(not g.menu_open and not g.base_open() and g.active_world==after.selected_world and g.depth_m()==0 and not p.active(),"main Play preserves old selection and surface")
    await close_scene(g)
    print("Independent native base flow ",checks-failures,"/",checks)
    quit(1 if failures>0 else 0)
