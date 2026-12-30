extends SceneTree
# Real native Workshop controls, preview-only gestures; no user profile.
const Workshop=preload("res://scripts/workshop.gd")
var checks:=0
var bad:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL "+msg)
func lock_present(ui,id:String)->bool:
    var node:Control=ui.get_control("tool_lock_"+id)
    if not is_instance_valid(node):return false
    return node is Workshop.RecipeLock and node.mouse_filter==Control.MOUSE_FILTER_IGNORE and ui.get_control("tool_"+id)==node.get_parent()
func verify_page(g,ids:Array,locked:Array,secret:Array=[])->void:
    var ui=g.workshop
    for id:String in ids:
        var button:Control=ui.get_control("tool_"+id)
        ck(is_instance_valid(button),"slot "+id)
        ck(lock_present(ui,id)==(id in locked),"locked mark exact "+id)
        if id in locked and lock_present(ui,id):
            var lock:Control=ui.get_control("tool_lock_"+id)
            var vr:=Rect2(Vector2.ZERO,button.size)
            var lr:=Rect2(lock.position,lock.size*lock.scale)
            ck(vr.encloses(lr) and lr.get_center().x>button.size.x*.65 and lr.get_center().y<button.size.y*.36,"small top-right "+id)
            ck(ui.get_control("tool_badge_"+id)==null,"no simultaneous badge "+id)
    for id:String in secret:
        ck(not lock_present(ui,id) and ui.get_control("tool_icon_"+id).has_meta("secret"),"secret glyph untouched "+id)
func capture(g,tag:String)->void:
    if DisplayServer.get_name()=="headless" or not "--capture" in OS.get_cmdline_user_args():return
    var folder:=ProjectSettings.globalize_path("user://lock-notification-captures")
    assert(DirAccess.make_dir_recursive_absolute(folder)==OK)
    g.front.queue_redraw()
    await process_frame;await RenderingServer.frame_post_draw
    ck(root.get_texture().get_image().save_png(folder.path_join(tag+".png"))==OK,"native "+tag)
func run():
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=Vector2i(480,1040)
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression
    g.menu_open=true
    ck(g.open_workshop(),"fresh Workshop")
    g.workshop.animate_tabs=false
    g.workshop._select_tool("stone")
    var before:Dictionary=p.snapshot()
    verify_page(g,["wood","stone","copper","iron","gold"],["stone","copper","iron","gold"])
    ck(g.workshop.get_control("tool_badge_wood").kind=="equipped","equipped tick kept")
    await capture(g,"locks-fresh")
    g.workshop._select_tool("diamond")
    verify_page(g,["diamond","netherite","fire","void","legendary"],["diamond","netherite","fire","void"],["legendary"])
    await capture(g,"locks-secret")
    ck(before==p.snapshot(),"previewing locked and hidden tool does not mutate")
    g.close_workshop(false)
    for id in p._state.resources:p._state.resources[id]=100000
    for id:String in ["wood","stone"]:
        if id=="stone":ck(p.craft(id) and p.equip(id),"buy/equip stone")
        for rank in 6:
            ck(p.upgrade(id,"durability") and p.upgrade(id,"efficiency") and p.upgrade(id,"mastery"),id+" upgrade "+str(rank))
    for id in p._state.resources:p._state.resources[id]=300
    ck(p.can_craft("copper"),"genuine craftable copper")
    g.reset_run();g.menu_open=true
    ck(g.open_workshop(),"mixed Workshop")
    g.workshop._select_tool("copper")
    verify_page(g,["wood","stone","copper","iron","gold"],["iron","gold"])
    ck(g.workshop.get_control("tool_badge_stone").kind=="equipped","mixed equipped tick")
    ck(g.workshop.get_control("tool_badge_copper").kind=="craftable","craftable plus")
    ck(g.workshop.get_control("tool_badge_wood")==null,"owned unequipped no badge")
    await capture(g,"locks-mixed")
    # Open gate with insufficient materials is not craftable; lock replaces plus.
    p._state.resources.copper_ore=0
    g.close_workshop(false)
    ck(g.open_workshop(),"shortage Workshop")
    g.workshop._select_tool("copper")
    verify_page(g,["wood","stone","copper","iron","gold"],["copper","iron","gold"])
    ck(g.workshop.get_control("tool_badge_copper")==null,"no plus on shortage")
    await capture(g,"locks-shortage")
    # Same UI controls are present while switching tabs and paging.
    g.workshop._select_tab("upgrades")
    verify_page(g,["wood","stone","copper","iron","gold"],["copper","iron","gold"])
    print("Approved tool locks %d/%d"%[checks-bad,checks])
    g.close_workshop(false)
    root.remove_child(g);g.free();g=null;p=null;await process_frame
    quit(1 if bad else 0)
