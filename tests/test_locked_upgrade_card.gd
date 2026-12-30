extends SceneTree
# Unowned upgrade card: production model, real native touch events, no save files.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const Artifacts=preload("res://scripts/artifacts.gd")
var checks:=0
var failed:=0
var ui:Control
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:
        failed+=1
        printerr("FAIL: ",msg)
func label(key:String)->String:
    var node:Control=ui.get_control(key)
    return node.text if is_instance_valid(node) and (node is Label or node is Button) else ""
func tap_at(at:Vector2)->void:
    for pressed in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.position=at
        event.index=0
        event.pressed=pressed
        root.push_input(event,true)
func tap(key:String)->void:
    var button:Control=ui.get_control(key)
    if is_instance_valid(button):tap_at(button.get_global_transform_with_canvas()*(button.size*.5))
func show_tool(p,id:String)->void:
    ui.configure(p,{},{"tab":"upgrades","tool":id})
func check_card(p,id:String,reference:bool=true)->void:
    var stats:Dictionary=p.get_tool_stats(id)
    var cta:Button=ui.get_control("locked_upgrade_craft")
    check(not is_instance_valid(ui.get_control("upgrade_durability")) and not is_instance_valid(ui.get_control("upgrade_efficiency")) and not is_instance_valid(ui.get_control("upgrade_mastery")),"remove duplicate disabled upgrade actions: "+id)
    for branch in ["durability","efficiency","mastery"]:
        check(not is_instance_valid(ui.get_control("upgrade_rank_"+branch)) and not is_instance_valid(ui.get_control("upgrade_gauge_"+branch)),"unowned has no fake rank/progress: "+id+branch)
    check(label("upgrade_stat_durability")=="Запас: %d"%stats.hp and label("upgrade_stat_efficiency")=="Экономия: %d%%"%stats.resistance,"actual base stats: "+id)
    check(label("locked_upgrade_status")=="Кирка не создана" and is_instance_valid(ui.get_control("locked_upgrade_lock")),"one truthful lock and status: "+id)
    check(is_instance_valid(cta) and not cta.disabled and label("locked_upgrade_caption")=="Перейти к крафту","one real shortcut: "+id)
    if is_instance_valid(cta):
        var panel:Control=ui.get_control("upgrade_panel")
        check(is_instance_valid(panel) and panel.get_global_rect().grow(.5).encloses(cta.get_global_rect()),"CTA contained in card: "+id)
        check(cta.get_theme_stylebox("normal").texture.resource_path.ends_with("/upgrade_enabled.png"),"approved native green CTA")
        if reference:
            check((cta.get_global_rect().position-panel.get_global_rect().position).is_equal_approx(Vector2(52,368)) and cta.size.is_equal_approx(Vector2(738,134)),"approved exact source CTA geometry")
            check(ui.get_control("upgrade_stat_durability").position.is_equal_approx(Vector2(474,84)) and ui.get_control("upgrade_stat_efficiency").position.is_equal_approx(Vector2(474,147)) and ui.get_control("upgrade_stat_mastery").position.is_equal_approx(Vector2(474,210)),"approved stat rows")
func _initialize()->void:_run.call_deferred()
func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    root.size=Vector2i(880,1787)
    ui=Workshop.new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.animate_tabs=false
    var p:=Model.new("")
    Fixtures.through(p,"stone",true)
    p._state.selected_tool="stone"
    var actions:Array=[]
    var feedback:Array=[]
    ui.action_requested.connect(func(a,payload):actions.append([a,payload]))
    ui.ui_feedback.connect(func(kind):feedback.append(kind))
    show_tool(p,"copper")
    check_card(p,"copper")
    var before:Dictionary=p.snapshot()
    var cta:Button=ui.get_control("locked_upgrade_craft")
    if is_instance_valid(cta):
        tap("locked_upgrade_craft")
        check(ui.active_tab=="craft" and ui.highlighted_tool=="copper" and is_instance_valid(ui.get_control("tool_copper")),"same highlighted copper, correct page")
        check(is_instance_valid(ui.get_control("craft_action")) and ui.get_control("craft_action").disabled,"recipe visible, shortage still disabled")
        check(feedback==["tab"],"one native tab feedback event")
        cta.pressed.emit()
        check(feedback==["tab"],"old detached action cannot fire again")
    check(p.snapshot()==before and actions.is_empty(),"preview navigation only, no purchase or equip")
    # Future/world/predecessor gates: always show the real Craft requirement,
    # never let the shortcut become an upgrade or a bypass.
    for id in ["iron","gold","diamond","netherite","fire","void"]:
        show_tool(p,id)
        check_card(p,id)
        before=p.snapshot()
        tap("locked_upgrade_craft")
        check(ui.active_tab=="craft" and ui.highlighted_tool==id and is_instance_valid(ui.get_control("tool_"+id)),"same locked tool/page: "+id)
        check(is_instance_valid(ui.get_control("craft_action")) and ui.get_control("craft_action").disabled and is_instance_valid(ui.get_control("craft_lock")),"real gate shown: "+id)
        check(p.snapshot()==before and actions.is_empty(),"locked preview nonmutating: "+id)
    # Fully funded copper: guard accidental second tap in the overlapping
    # recipe button; intentional later purchase remains available.
    for mat in p.get_tool_defs().copper.recipe:p._state.resources[mat]=p.get_tool_defs().copper.recipe[mat]
    show_tool(p,"copper")
    check(p.can_craft("copper"),"funded fixture")
    cta=ui.get_control("locked_upgrade_craft")
    if is_instance_valid(cta):
        var repeat_point:=cta.get_global_transform_with_canvas()*(cta.size*.5)
        tap_at(repeat_point)
        check(ui._button_at(repeat_point)==ui.get_control("craft_action"),"actual CTA overlap proven")
        tap_at(repeat_point)
        check(actions.is_empty(),"immediate repeated tap does not purchase")
        OS.delay_msec(330)
        tap("craft_action")
        check(actions.size()==1 and actions[0][0]=="craft" and actions[0][1].tool_id=="copper","intentional later correct craft possible")
    actions.clear();feedback.clear()
    # Stale ownership must not create another purchase/navigation.
    show_tool(p,"copper")
    cta=ui.get_control("locked_upgrade_craft")
    p._state.tools.copper.owned=true
    if is_instance_valid(cta):cta.pressed.emit()
    check(ui.active_tab=="upgrades" and ui.highlighted_tool=="copper" and is_instance_valid(ui.get_control("upgrade_durability")) and not is_instance_valid(ui.get_control("locked_upgrade_craft")),"stale locked action refreshes owned state")
    check(actions.is_empty(),"no stale model intent")
    # Owned partial and fully maxed remain separate approved cards.
    p._state.tools.copper.durability_rank=6;p._state.tools.copper.efficiency_rank=5
    show_tool(p,"copper")
    check(is_instance_valid(ui.get_control("upgrade_durability")) and is_instance_valid(ui.get_control("upgrade_efficiency")) and not is_instance_valid(ui.get_control("locked_upgrade_craft")),"partial card unchanged")
    Fixtures.max_existing(p,"copper")
    show_tool(p,"copper")
    check(label("upgrade_rank_mastery")=="6/6" and label("upgrade_mastery")=="Максимум" and is_instance_valid(ui.get_control("max_upgrade_next")) and not is_instance_valid(ui.get_control("locked_upgrade_craft")),"approved max card unchanged")
    # Concealed legendary route remains unchanged; only after both historical
    # access gates does the ordinary unowned helper become applicable.
    p=Model.new("")
    Fixtures.through(p,"void",true)
    p._state.worlds.ordinary=true;p._state.worlds.fire=true;p._state.worlds.void=true
    show_tool(p,"legendary")
    check(is_instance_valid(ui.get_control("secret_action")) and ui.get_control("secret_action").disabled and not is_instance_valid(ui.get_control("locked_upgrade_craft")),"secret remains gated")
    check(not is_instance_valid(ui.get_control("upgrade_stat_durability")) and not is_instance_valid(ui.get_control("upgrade_stat_efficiency")),"no hidden stats")
    for artifact in Artifacts.ITEMS:p._state.collection.artifacts[artifact]={"attempts":1,"depth":100}
    p._state.worlds.temple=true
    show_tool(p,"legendary")
    check_card(p,"legendary")
    before=p.snapshot()
    tap("locked_upgrade_craft")
    check(ui.active_tab=="craft" and ui.highlighted_tool=="legendary" and is_instance_valid(ui.get_control("recipe_result_icon")) and p.snapshot()==before,"only revealed next recipe navigation")
    # Compact and fallback layout boundaries.
    p=Model.new("")
    for dimensions in [Vector2i(360,800),Vector2i(938,2048),Vector2i(880,1787)]:
        root.size=dimensions
        await process_frame
        var safe:=Rect2(Vector2(5,20),Vector2(dimensions)-Vector2(10,40))
        ui.set_safe_area(safe)
        show_tool(p,"fire")
        cta=ui.get_control("locked_upgrade_craft")
        check(is_instance_valid(cta) and ui.layout_inside_safe_area() and safe.grow(.5).encloses(cta.get_global_rect()),"safe compact reference: "+str(dimensions))
    ui._textures[Workshop.R20_SCENE]=null
    show_tool(p,"stone")
    check(ui.get_node("SafeCanvas").size.is_equal_approx(Vector2(480,1040)),"fallback fixture")
    check_card(p,"stone",false)
    cta=ui.get_control("locked_upgrade_craft")
    check(is_instance_valid(cta) and cta.size.y>=68 and ui.layout_inside_safe_area(),"fallback large native CTA")
    before=p.snapshot()
    tap("locked_upgrade_craft")
    check(ui.active_tab=="craft" and ui.highlighted_tool=="stone" and p.snapshot()==before,"fallback routes, no mutation")
    # Real Game: Back closes the workshop; no durable profile mutation.
    root.remove_child(ui);ui.queue_free()
    var game=load("res://game.tscn").instantiate()
    game.progress_path="";game.feedback_path="";game.start_in_menu=false
    root.add_child(game)
    await process_frame
    game.sfx.stop_all();game.feedback.set_preferences(false,false)
    check(game.open_workshop(),"real game workshop opens")
    ui=game.workshop;ui.animate_tabs=false
    ui._select_tool("stone");ui._select_tab("upgrades")
    before=game.progression.snapshot()
    tap("locked_upgrade_craft")
    check(ui.active_tab=="craft" and ui.highlighted_tool=="stone","real game shortcut")
    game.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    await process_frame
    check(not game.workshop_open() and game.progression.snapshot()==before,"Back no save mutation")
    game.sfx.stop_all();game.feedback.set_active(false);game.queue_free();ui=null;p=null;cta=null
    await process_frame;await process_frame
    print("Locked workshop: %d/%d"%[checks-failed,checks])
    quit(1 if failed>0 else 0)
