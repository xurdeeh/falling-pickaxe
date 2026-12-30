extends SceneTree
# Completed workshop card: real model and native touch dispatch, no save IO.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const Artifacts=preload("res://scripts/artifacts.gd")
var count:=0
var failed:=0
var ui:Control
func check(ok:bool,msg:String)->void:
    count+=1
    if not ok:
        failed+=1
        printerr("FAIL: ",msg)
func label(key:String)->String:
    var node:Control=ui.get_control(key)
    return node.text if is_instance_valid(node) and (node is Label or node is Button) else ""
func tap(key:String)->void:
    var button:Control=ui.get_control(key)
    if not is_instance_valid(button):return
    var where:Vector2=button.get_global_transform_with_canvas()*(button.size*.5)
    for pressed in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.position=where
        event.index=0
        event.pressed=pressed
        root.push_input(event,true)
func show_tool(p,id:String)->void:
    ui.configure(p,{},{"tab":"upgrades","tool":id})
func check_card(p,id:String)->void:
    var stats:Dictionary=p.get_tool_stats(id)
    for kind in ["durability","efficiency","mastery"]:
        var b:Button=ui.get_control("upgrade_"+kind)
        check(is_instance_valid(b) and b.disabled and b.text=="Максимум" and label("upgrade_rank_"+kind)=="6/6","approved completed row: "+id+"/"+kind)
    check(label("upgrade_stat_durability")=="Запас: %d"%stats.hp and label("upgrade_stat_efficiency")=="Экономия: %d%%"%stats.resistance and ("Заряд: "+ui._charge_blocks(p.get_ability_charge_required(id)))==label("upgrade_stat_mastery"),"actual ranked stats: "+id)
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
    var actions:Array=[]
    ui.action_requested.connect(func(a,payload):actions.append([a,payload]))
    # Partial states are not redesigned; both directions must preserve old action.
    for ranks in [[5,6],[6,5],[0,0]]:
        p._state.tools.wood.durability_rank=ranks[0]
        p._state.tools.wood.efficiency_rank=ranks[1]
        show_tool(p,"wood")
        check(is_instance_valid(ui.get_control("upgrade_durability")) and is_instance_valid(ui.get_control("upgrade_efficiency")) and not is_instance_valid(ui.get_control("max_upgrade_next")),"partial card untouched: "+str(ranks))
    Fixtures.max_existing(p,"wood")
    show_tool(p,"wood")
    check_card(p,"wood")
    check(label("max_upgrade_next_caption")=="К крафту каменной кирки","approved wood CTA")
    check(not p.can_craft("stone") and not p._state.tools.stone.owned,"fixture: next recipe unavailable by materials only")
    var before:Dictionary=p.snapshot()
    var cta:Button=ui.get_control("max_upgrade_next")
    check(is_instance_valid(cta) and not cta.disabled,"insufficient ingredients still permits navigation")
    if is_instance_valid(cta):
        var bounds:Rect2=ui.get_control("upgrade_panel").get_global_rect()
        check(bounds.grow(.5).encloses(cta.get_global_rect()) and not is_instance_valid(ui.get_control("max_upgrade_next_icon")) and cta.get_global_rect().encloses(ui.get_control("max_upgrade_next_caption").get_global_rect()),"approved simpler CTA and caption inside card")
        tap("max_upgrade_next")
        check(ui.active_tab=="craft" and ui.highlighted_tool=="stone" and is_instance_valid(ui.get_control("tool_stone")),"touch navigates, next preview selected")
        check(is_instance_valid(ui.get_control("craft_action")) and ui.get_control("craft_action").disabled,"still no automatic craft")
        cta.pressed.emit()
        check(ui.active_tab=="craft" and ui.highlighted_tool=="stone","detached signal cannot trigger a duplicate transition")
    check(p.snapshot()==before and actions.is_empty(),"navigation never mutates profile or emits model intent")
    # A quick repeated touch at the previous CTA position must not purchase
    # the newly shown recipe if it is already affordable.
    for mat in p.get_tool_defs().stone.recipe:p._state.resources[mat]=p.get_tool_defs().stone.recipe[mat]
    show_tool(p,"wood")
    check(p.can_craft("stone"),"funded recipe for repeat-tap proof")
    if is_instance_valid(ui.get_control("max_upgrade_next")):
        var repeat_target:Control=ui.get_control("max_upgrade_next")
        var repeat_point:=repeat_target.get_global_transform_with_canvas()*(repeat_target.size*.5)
        tap("max_upgrade_next")
        check(ui._button_at(repeat_point)==ui.get_control("craft_action"),"old/new CTA coordinates overlap in real layout")
        for pressed in [true,false]:
            var event:=InputEventScreenTouch.new();event.position=repeat_point;event.index=0;event.pressed=pressed;root.push_input(event,true)
        check(actions.is_empty(),"immediate repeated tap must not buy on the new page")
        OS.delay_msec(330)
        tap("craft_action")
        check(actions.size()==1 and actions[0][0]=="craft","deliberate later craft remains possible")
    actions.clear()
    # Full chain; all current tiers own exact model requirements and page follows preview.
    var chain:=["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]
    for i in range(chain.size()-1):
        p=Model.new("")
        var current:String=chain[i]
        var next:String=chain[i+1]
        Fixtures.through(p,current,true)
        p._state.worlds.fire=true;p._state.worlds.void=true
        p._state.selected_tool=current
        show_tool(p,current)
        check_card(p,current)
        check(is_instance_valid(ui.get_control("max_upgrade_next")),"reachable model successor: "+next)
        before=p.snapshot()
        tap("max_upgrade_next")
        check(ui.active_tab=="craft" and ui.highlighted_tool==next and is_instance_valid(ui.get_control("tool_"+next)),"next preview/page selected "+next)
        check(p.snapshot()==before and actions.is_empty(),"all tiers navigation no mutation: "+next)
    # Closed next world and already owned next are honest neutral, no false CTA.
    p=Model.new("")
    Fixtures.through(p,"diamond",true)
    show_tool(p,"diamond")
    check_card(p,"diamond")
    check(not is_instance_valid(ui.get_control("max_upgrade_next")) and not label("max_upgrade_status").is_empty(),"closed fire world neutral status")
    p._state.tools.netherite.owned=true
    p._state.worlds.fire=true
    show_tool(p,"diamond")
    check(not is_instance_valid(ui.get_control("max_upgrade_next")) and not label("max_upgrade_status").is_empty(),"owned successor no repeat craft CTA")
    # Hidden secret remains non-actionable even with Void 6/6.
    p=Model.new("")
    Fixtures.through(p,"void",true)
    show_tool(p,"void")
    check_card(p,"void")
    check(not is_instance_valid(ui.get_control("max_upgrade_next")) and not is_instance_valid(ui.get_control("max_upgrade_next_icon")) and "Эхо" not in label("max_upgrade_status"),"hidden next remains hidden")
    # When genuinely revealed, navigation works; after final tool, no fabricated CTA.
    for artifact in Artifacts.ITEMS:p._state.collection.artifacts[artifact]={"attempts":1,"depth":100}
    p._state.worlds.temple=true
    show_tool(p,"void")
    check(is_instance_valid(ui.get_control("max_upgrade_next")),"after actual secret gate only then navigate")
    before=p.snapshot()
    tap("max_upgrade_next")
    check(ui.active_tab=="craft" and ui.highlighted_tool=="legendary" and p.snapshot()==before,"revealed successor navigation only")
    p._state.tools.legendary.owned=true
    Fixtures.max_existing(p,"legendary")
    show_tool(p,"legendary")
    check_card(p,"legendary")
    check(not is_instance_valid(ui.get_control("max_upgrade_next")) and not label("max_upgrade_status").is_empty(),"last tool neutral maximum")
    # Exact reference safe bounds on smaller and larger screens.
    p=Model.new("")
    Fixtures.through(p,"netherite",true)
    p._state.worlds.fire=true
    for dimensions in [Vector2i(360,800),Vector2i(1080,2340),Vector2i(880,1787)]:
        root.size=dimensions
        await process_frame
        var safe:=Rect2(Vector2(5,20),Vector2(dimensions)-Vector2(10,40))
        ui.set_safe_area(safe)
        show_tool(p,"netherite")
        var next_btn:Control=ui.get_control("max_upgrade_next")
        check(is_instance_valid(next_btn) and ui.layout_inside_safe_area() and safe.encloses(next_btn.get_global_rect()),"CTA inside safe area: "+str(dimensions))
        if is_instance_valid(next_btn):
            var cap:Label=ui.get_control("max_upgrade_next_caption")
            check(cap.get_theme_font("font").get_string_size(cap.text,HORIZONTAL_ALIGNMENT_LEFT,-1,cap.get_theme_font_size("font_size")).x<=cap.size.x,"long target label fits: "+str(dimensions))
    # Legacy fallback same semantics and bounded native hit area.
    ui._textures[Workshop.R20_SCENE]=null
    show_tool(p,"netherite")
    check(ui.get_node("SafeCanvas").size.is_equal_approx(Vector2(480,1040)),"legacy fallback fixture")
    check_card(p,"netherite")
    check(is_instance_valid(ui.get_control("max_upgrade_next")) and ui.layout_inside_safe_area(),"legacy retains safe next button")
    # Real Game Back closes workshop without changing save, including after CTA.
    root.remove_child(ui);ui.queue_free()
    var game=load("res://game.tscn").instantiate()
    game.progress_path="";game.feedback_path="";game.start_in_menu=false
    root.add_child(game)
    await process_frame
    game.sfx.stop_all();game.feedback.set_preferences(false,false)
    Fixtures.max_existing(game.progression,"wood")
    check(game.open_workshop(),"game opens real workshop")
    ui=game.workshop
    ui.animate_tabs=false
    ui._select_tab("upgrades")
    before=game.progression.snapshot()
    tap("max_upgrade_next")
    check(ui.active_tab=="craft" and ui.highlighted_tool=="stone","real game navigation")
    game.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    await process_frame
    check(not game.workshop_open() and game.progression.snapshot()==before,"system Back no mutation after navigation")
    game.sfx.stop_all()
    game.feedback.set_active(false)
    game.queue_free();ui=null;p=null;cta=null
    await process_frame;await process_frame
    print("Completed workshop: %d/%d"%[count-failed,count])
    quit(1 if failed>0 else 0)
