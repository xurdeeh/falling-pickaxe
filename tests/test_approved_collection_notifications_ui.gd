extends SceneTree
# Approved notification UI: real model settlement, actual front draw and
# page actions, no user profile, no synthetic unread flags.
var checks:=0
var bad:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL "+msg)
func render(g,tag:String="")->void:
    g.front.queue_redraw()
    for i in 3:
        await process_frame
        if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    if tag.is_empty() or DisplayServer.get_name()=="headless" or not "--capture" in OS.get_cmdline_user_args():return
    var folder:=ProjectSettings.globalize_path("user://lock-notification-captures")
    assert(DirAccess.make_dir_recursive_absolute(folder)==OK)
    ck(root.get_texture().get_image().save_png(folder.path_join(tag+".png"))==OK,"native "+tag)
func equal_ids(actual:Array,expected:Array)->bool:
    return actual.size()==expected.size() and expected.all(func(id):return id in actual)
func ids(p,kind:String)->Array:return p.collection_notifications().get(kind,[])
func run():
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=Vector2i(480,1040)
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression;var c=g.front.collection
    ck(p.has_method("collection_notifications") and p.has_method("mark_achievements_seen"),"model API available")
    if not p.has_method("collection_notifications"):
        g.free();quit(1);return
    ck(ids(p,"achievements").is_empty() and ids(p,"trials").is_empty(),"fresh no notifications")
    var ready_api:bool=c.has_method("has_notifications")
    ck(ready_api,"UI main attention helper")
    if ready_api:ck(not c.has_notifications(p),"fresh main no dot")
    # Replay approved actual run ledger through the genuine settlement API.
    var run:Dictionary=p.begin_run()
    ck(not run.is_empty(),"begin actual model run")
    var earned:Dictionary={"amethyst_ore":7,"coal_ore":4,"copper_ore":4,"dark_stone":10,"diamond_ore":3,"dirt":8,"emerald_ore":3,"gold_ore":3,"grass":2,"gravel":8,"iron_ore":12,"lapis_ore":1,"obsidian":2,"stone":39}
    for id in earned:
        for i in int(earned[id]):ck(p.record_block(id,run.token),"record "+id)
    ck(p.finish_run(51,false,run.token,"natural",89.633,109,0),"settle actual run")
    var all_badges:=["start","explore","surface","diamond"]
    ck(equal_ids(ids(p,"achievements"),all_badges),"exact new badges")
    ck(equal_ids(ids(p,"trials"),["depth"]),"genuine unclaimed trial")
    if ready_api:ck(c.has_notifications(p),"main notification active")
    g.mode=g.ENDED;g.menu_open=false
    ck(g.open_main_menu(false),"main route")
    await render(g,"notify-main")
    ck(c.action(g,"main_collection") and c.action(g,"tab1") and c.action(g,"tab3"),"enter/leave unread page without drawing")
    ck(equal_ids(ids(p,"achievements"),all_badges),"not cleared by mere tab switch")
    ck(equal_ids(ids(p,"trials"),["depth"]),"not claimed on viewing")
    await render(g,"notify-trials")
    ck(c.action(g,"tab1"),"open badge page1")
    await render(g,"notify-badges-page1")
    ck(equal_ids(ids(p,"achievements"),all_badges),"new dots stay while viewing page")
    # Failed persistence cannot falsely clear a dot, even when leaving page.
    p._path="user://notification-fail-%d.json"%Time.get_ticks_usec()
    ck(p._commit(p.snapshot()),"isolated persisted fixture")
    var fail_path:=ProjectSettings.globalize_path(p._path+".tmp")
    ck(DirAccess.make_dir_recursive_absolute(fail_path)==OK,"force write failure")
    ck(c.action(g,"tab3"),"leave viewed page, persistence fails")
    ck(equal_ids(ids(p,"achievements"),all_badges),"failed acknowledgement preserves all unread")
    var stock:int=p.snapshot().resources.stone
    ck(c.action(g,"claim_depth"),"attempt real claim through UI")
    ck(equal_ids(ids(p,"trials"),["depth"]) and p.snapshot().resources.stone==stock,"failed claim preserves trial dot and stock")
    await render(g,"notify-failed-trial")
    ck(DirAccess.remove_absolute(fail_path)==OK,"restore writable storage")
    ck(c.action(g,"tab1"),"reopen unread page")
    await render(g)
    ck(c.action(g,"next"),"leave viewed page1 for page2")
    ck(equal_ids(ids(p,"achievements"),["diamond"]),"only actually viewed page1 identities cleared")
    ck(equal_ids(ids(p,"trials"),["depth"]),"unclaimed remains")
    await render(g,"notify-badges-page2")
    ck(c.action(g,"tab1"),"same tab no departure")
    ck(equal_ids(ids(p,"achievements"),["diamond"]),"same-tab tap retains visible dot")
    ck(c.action(g,"back"),"leave viewed page2")
    ck(ids(p,"achievements").is_empty(),"last viewed achievement cleared")
    if ready_api:ck(c.has_notifications(p),"main dot persists unclaimed trial")
    await render(g,"notify-main-trial-only")
    ck(c.action(g,"main_collection") and c.action(g,"tab3"),"return trial")
    await render(g)
    ck(c.action(g,"claim_depth"),"actual successful claim")
    ck(ids(p,"trials").is_empty() and p.snapshot().resources.stone==stock+15,"claim clears only after actual reward")
    ck(not c._hits().has("claim_depth"),"no duplicate claim")
    await render(g,"notify-trials-claimed")
    ck(c.action(g,"back"),"close collection")
    if ready_api:ck(not c.has_notifications(p),"main dot off when all seen and claimed")
    await render(g,"notify-main-cleared")
    print("Approved collection notification UI %d/%d"%[checks-bad,checks])
    root.remove_child(g);g.free();g=null;p=null;c=null;await process_frame
    quit(1 if bad else 0)
