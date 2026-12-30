extends SceneTree
# Direct results shortcut. It must not restart, settle twice or claim.
var g
var checks:=0
var bad:=0
func ck(value:bool,label:String)->bool:
    checks+=1
    if not value:bad+=1;print("FAIL ",label)
    return value
func tap(point:Vector2,cancel:=false)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.index=0;e.position=point;e.pressed=down;e.canceled=cancel and not down
        root.push_input(e,true)
func point_for(id:String)->Vector2:
    return g.front.collection.fit(g.mobile.safe_area)*g.front.collection._hits()[id].get_center()
func finish()->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(150);await process_frame
    print("Result collection navigation ",checks-bad,"/",checks)
    quit(1 if bad else 0)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040)
    g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression;var run:Dictionary=p.begin_run()
    for id in ["stone","dark_stone","gold_ore","red_ore","dirt","coal_ore","iron_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","grass","gravel","obsidian"]:
        p.record_block(id,run.token)
    ck(p.finish_run(11,false,run.token,"natural",35.0,15,0),"genuine multiple-page result")
    g.mode=g.ENDED;g.menu_open=false
    var guide:Dictionary=p.result_guidance()
    if not ck(g.has_method("open_result_collection"),"result collection route exists"):await finish();return
    if not ck(g.front.result_action_rect("collection",g.mobile.safe_area).has_area(),"approved direct collection target exists: "+str(guide)):await finish();return
    g.front.loot_page=1
    var old:Dictionary=p.snapshot()
    var result:Dictionary=g.result_summary()
    var t:Vector2=g.front.result_action_rect("collection",g.mobile.safe_area).get_center()
    ck(g.tap_target(t)=="result_collection","real visible result button dispatches Collection")
    tap(t,true)
    ck(not g.front.collection.opened,"canceled result tap inert")
    tap(t);await process_frame
    ck(g.front.collection.opened and not g.workshop_open(),"direct Collection opens from result")
    ck(g.mode==g.ENDED and g.front.loot_page==1 and p.snapshot()==old and g.result_summary()==result,"opening preserves result, loot page, attempt, saves")
    tap(point_for("world0"))
    ck(g.front.collection.world==0,"normal collection nested route")
    ck(g.mobile.handle_back_request(false) and g.front.collection.opened,"Android Back navigates child page")
    ck(g.mobile.handle_back_request(false) and not g.front.collection.opened,"Android Back returns results")
    ck(g.mode==g.ENDED and not g.menu_open and not g.workshop_open() and g.front.loot_page==1 and p.snapshot()==old and g.result_summary()==result,"exact result restored without writes")
    tap(t);tap(point_for("back"))
    ck(not g.front.collection.opened and g.front.loot_page==1,"visible Collection Back restores page again")
    p._pending={"test_guard":true}
    ck(not g.open_result_collection(),"pending settlement blocks direct route")
    p._pending={}
    p._version_blocked=true
    ck(not g.open_result_collection(),"incompatible profile blocks direct route")
    p._version_blocked=false
    g.menu_open=true
    ck(not g.open_result_collection(),"route never opens from menu")
    await finish()
