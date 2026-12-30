extends SceneTree
# Native viewport / touch router, in-memory profile, no APK or phone changes.
const Layout=preload("res://scripts/mobile_layout.gd")
var g
var checks:=0
var bad:=0
func ck(value:bool,label:String)->bool:
    checks+=1
    if not value:
        bad+=1;print("FAIL ",label)
    return value
func touch(p:Vector2,down:bool,id:int=0,cancelled:bool=false)->void:
    var e:=InputEventScreenTouch.new()
    e.position=p;e.index=id;e.pressed=down;e.canceled=cancelled
    root.push_input(e,true)
func tap(p:Vector2)->void:
    touch(p,true);touch(p,false)
func tab_center(id:String)->Vector2:
    return g.workshop.get_control("tab_"+id).get_global_rect().get_center()
func collection_center(id:String)->Vector2:
    return g.front.collection.fit(g.mobile.safe_area)*g.front.collection._hits()[id].get_center()
func finish()->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(150);await process_frame
    print("Workshop collection navigation ",checks-bad,"/",checks)
    quit(1 if bad else 0)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040)
    g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression
    var run:Dictionary=p.begin_run()
    for id in ["stone","dark_stone","gold_ore","red_ore","dirt","coal_ore","iron_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","grass","gravel","obsidian"]:
        for i in 12:p.record_block(id,run.token)
    ck(p.finish_run(51,false,run.token,"natural",90.0,180,0),"real run awarded resources and unread badges")
    g.reset_run();g.menu_open=true
    var original:Dictionary=p.collection_notifications()
    ck(g.open_workshop(),"workshop from menu opens")
    var w=g.workshop;w.animate_tabs=false
    if not ck(is_instance_valid(w.get_control("tab_collection")),"fourth native Workshop tab exists"):await finish();return
    ck(is_instance_valid(w.get_control("collection_notification_dot")),"workshop dot reflects genuine unread/claimable model")
    for safe in [Layout.LOGICAL,Rect2(0,48,480,996.4),Rect2(0,24,480,1000)]:
        w.set_presentation(safe,false,72.0)
        var used:Array[Rect2]=[]
        for id in ["craft","upgrades","worlds","collection"]:
            var r:Rect2=w.get_control("tab_"+id).get_global_rect()
            ck(safe.encloses(r) and r.size.x*320/480>=48 and r.size.y*320/480>=48,"48dp target "+id+" "+str(safe))
            for prev in used:ck(not r.intersects(prev),"tabs do not overlap "+id)
            used.append(r)
    w.set_presentation(Layout.LOGICAL,false,72.0)
    var main:Dictionary=g.front.menu_button_content("collection",Layout.LOGICAL)
    ck(main.texture==preload("res://assets/badges_extra.png") and main.source==Rect2(4,330,322,275) and is_equal_approx(main.icon.size.x/main.icon.size.y,322.0/275.0),"main uses identical native book with aspect ratio")
    for origin in ["craft","upgrades","worlds"]:
        w._select_tab(origin);w._select_tool("stone");w.page=1;w.refresh();await process_frame
        var state:Array=[w.active_tab,w.highlighted_tool,w.page,g.mode,g.menu_open]
        var t:Vector2=tab_center("collection")
        touch(t,true);touch(t,false,0,true)
        ck(g.workshop_open() and not g.front.collection.opened,"canceled collection tap leaves workshop "+origin)
        touch(t,true);touch(t,true,1);touch(t,false,1);touch(t,false)
        ck(g.workshop_open() and not g.front.collection.opened,"multitouch inert "+origin)
        tap(t);await process_frame
        ck(not g.workshop_open() and g.front.collection.opened,"tab opens Collection "+origin)
        ck(p.collection_notifications()==original,"open does not auto-see/claim "+origin)
        tap(collection_center("world0"));ck(g.front.collection.world==0,"nested world page")
        ck(g.mobile.handle_back_request(false) and g.front.collection.opened and g.front.collection.world==-1,"Back closes child first")
        ck(g.mobile.handle_back_request(false) and not g.front.collection.opened and g.workshop_open(),"Back restores workshop "+origin)
        ck([w.active_tab,w.highlighted_tool,w.page,g.mode,g.menu_open]==state,"exact originating view restored "+origin)
        ck(p.collection_notifications()==original,"world viewing never clears badges or claims")
    # Guard the new doorway at dispatch AND model action. Deliberately
    # inject only the existing read-only guard flags in the test fixture.
    p._version_blocked=true;w.refresh()
    ck(w.get_control("tab_collection").disabled and not g.open_workshop_collection(),"incompatible profile cannot open new collection route")
    p._version_blocked=false;w.refresh()
    p._pending={"test_guard":true}
    ck(not g.open_workshop_collection() and g.workshop_open(),"pending settlement cannot enter via stale button")
    p._pending={};w.refresh()
    var before_badges:Array=p.collection_notifications().achievements
    var before_trials:Array=p.collection_notifications().trials
    tap(tab_center("collection"));tap(collection_center("tab1"));g.front.queue_redraw()
    for i in 3:
        await process_frame
        if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    ck(p.collection_notifications().achievements==before_badges and p.collection_notifications().trials==before_trials,"badges only acknowledged on leaving rendered page, no claim")
    tap(collection_center("back"));await process_frame
    ck(g.workshop_open() and p.collection_notifications().trials==before_trials,"view exit does not claim trials")
    if DisplayServer.get_name()!="headless":
        ck(p.collection_notifications().achievements.size()<before_badges.size(),"actual painted badge page acknowledged on exit")
    ck(is_instance_valid(w.get_control("collection_notification_dot")),"unclaimed reward keeps workshop notification active")
    g.close_workshop(false)
    ck(g.menu_open,"original menu preserved")
    g.mode=g.ENDED;g.menu_open=false
    ck(g.open_workshop(),"open workshop from existing result")
    w._select_tab("upgrades");w._select_tool("stone");w.page=1;w.refresh()
    tap(tab_center("collection"));await process_frame
    ck(g.front.collection.opened and g.mode==g.ENDED and not g.menu_open,"collection not new result/transition")
    tap(collection_center("back"));await process_frame
    ck(g.workshop_open() and w.active_tab=="upgrades" and w.highlighted_tool=="stone" and w.page==1,"visible Collection Back restores originating result workshop")
    g.close_workshop(false)
    ck(g.mode==g.ENDED and not g.menu_open,"closing restored workshop returns original result")
    await finish()
