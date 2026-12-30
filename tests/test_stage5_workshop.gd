extends SceneTree
# Standalone contract tests: fake model only supplies data/can_*; Workshop must
# render model-driven controls and emit actions instead of mutating the model.
var failures: Array[String] = []
var count := 0
class Model:
    extends RefCounted
    func pending_save():return false
    func active():return false
    func collection_notifications():return {"achievements":[],"trials":[]}
    var state := {"selected_tool":"wood","selected_world":"ordinary","resources":{"stone":180,"iron_ore":72,"coal_ore":20},"tools":{},"worlds":{"ordinary":true,"fire":false,"void":false},"gate_depths":{"ordinary":0,"fire":0,"void":0},"best_depth":{"ordinary":10,"fire":0,"void":0},"world_completed":{"ordinary":false}}
    var last_error := ""
    var blocked := false
    func profile_blocked(): return blocked
    var defs := {}
    func _init():
        for id in ["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]:
            state.tools[id]={"owned":id=="wood","durability_rank":0,"efficiency_rank":0,"mastery_rank":0}
            defs[id]={"name":"Кирка "+id,"hp":400,"resistance":0,"recipe":{} if id=="wood" else {"stone":155},"requires":"" if id in ["wood","stone"] else "stone","world":"","texture":"res://assets/pickaxe.png"}
    func snapshot(): return state.duplicate(true)
    func get_tool_defs(): return defs
    func get_resource_defs(): return {"stone":{"name":"Камень","texture":"res://assets/stone.png"},"iron_ore":{"name":"Железо","texture":"res://assets/iron_ore.png"},"coal_ore":{"name":"Уголь","texture":"res://assets/coal_ore.png"}}
    func get_tool_stats(id): return {"power":2,"hp":400+40*int(state.tools[id].durability_rank),"resistance":state.tools[id].efficiency_rank,"durability_rank":state.tools[id].durability_rank,"efficiency_rank":state.tools[id].efficiency_rank,"mastery_rank":state.tools[id].mastery_rank}
    func get_ability_charge_required(id,rank: int=-1): return preload("res://scripts/tool_ability.gd").required_for(id,int(state.tools[id].mastery_rank) if rank<0 else rank)
    func get_upgrade_cost(id,kind): return {} if int(state.tools[id][kind+"_rank"])>=6 else {"stone":60}
    func get_world_defs(): return {"ordinary":{"name":"Обычный","requires_tool":"","requires_world":"","texture":"res://assets/background.png","description":"Шахта"},"fire":{"name":"Огненный","requires_tool":"diamond","requires_world":"ordinary","depth_required":96,"texture":"res://assets/background.png","description":"Лава"},"void":{"name":"Край","requires_tool":"fire","requires_world":"fire","depth_required":128,"texture":"res://assets/background.png","description":"Пустота"}}
    func get_craft_requirements(id):
        var pre:String=defs[id].requires
        return {"predecessor":pre,"owned":pre=="" or state.tools[pre].owned,"max_rank":6,"durability_rank":6 if pre=="" else state.tools[pre].durability_rank,"efficiency_rank":6 if pre=="" else state.tools[pre].efficiency_rank,"mastery_rank":6 if pre=="" else state.tools[pre].mastery_rank,"world_open":true}
    func can_craft(id):return not blocked and not state.tools[id].owned and id=="stone" and state.resources.stone>=155
    func can_equip(id):return not blocked and state.tools[id].owned
    func can_upgrade(id,kind):return not blocked and state.tools[id].owned and int(state.tools[id][kind+"_rank"])<6 and state.resources.stone>=60
    func can_select_world(id):return not blocked and state.worlds[id]
func check(value:bool,message:String)->void:
    count+=1
    if not value: failures.append(message); push_error(message)
func _initialize()->void:
    call_deferred("_run")
func _run()->void:
    if not ResourceLoader.exists("res://scripts/workshop.gd"):
        check(false,"Workshop module missing")
        quit(1)
        return
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(880,1787)
    var model := Model.new()
    var ui = load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.configure(model,{"stone":12})
    var actions:Array[Dictionary]=[]
    var closes:Array[bool]=[]
    var plays:Array[bool]=[]
    ui.action_requested.connect(func(a,p): actions.append({"action":a,"payload":p}))
    ui.close_requested.connect(func():closes.append(true))
    ui.play_requested.connect(func():plays.append(true))
    check(ui.get_node_or_null("SafeCanvas")!=null,"native child tree exists")
    check(not is_instance_valid(ui.get_control("craft_action")) and is_instance_valid(ui.get_control("equipped_stats")),"already equipped cannot craft or equip again")
    var visited:Dictionary={}
    var first_x:=0.0
    var first_y:=0.0
    var baseline_actions:=actions.size()
    for page_index in range(2):
        var slots:Array[Rect2]=[]
        for id in model.defs:
            var slot:Button=ui.get_control("tool_"+id)
            if not is_instance_valid(slot):continue
            visited[id]=true
            check(slot.size.x>=72 and slot.size.y>=72,"thumb-friendly logical target "+id)
            var rect:=slot.get_global_rect()
            if slots.is_empty():
                if page_index==0:
                    first_x=rect.position.x
                    first_y=rect.position.y
                else:
                    check(is_equal_approx(first_x,rect.position.x) and is_equal_approx(first_y,rect.position.y),"tool pages share one fixed row")
            check(is_equal_approx(rect.position.y,first_y),"tool "+id+" aligned with single E1 strip")
            var ability_box:Rect2=ui.get_control("ability_name").get_parent().get_global_rect()
            check(rect.position.y==ui.get_control("hero").get_global_rect().end.y and rect.end.y<=ability_box.position.y,"strip between hero and ability")
            check(ability_box.end.y<=ui.get_control("craft_panel").get_global_rect().position.y,"ability above stats")
            var icon:Control=ui.get_control("tool_icon_"+id)
            check(is_instance_valid(icon) and icon is TextureRect and icon.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED and icon.size.x<=90 and icon.size.y<=90 and Rect2(Vector2(10,10),slot.size-Vector2(20,20)).encloses(Rect2(icon.position,icon.size)),"fitted full tool icon padded "+id)
            if id in ["wood","stone","copper","iron","gold"]:
                check(icon.texture.resource_path=="res://assets/workshop_tool_glyphs/"+id+".png" and icon.get_meta("source_texture",null)!=null and icon.size.x<=74,"R19 exact decorative tool glyph and original actual source "+id)
            else:
                check(icon.texture.resource_path=="res://assets/workshop_tool_glyphs/"+id+".png" and icon.get_meta("source_texture").resource_path==model.defs[id].texture,"R22 actual UI tool identity "+id)
            slots.append(rect)
            check(slot.get_theme_stylebox("normal") is StyleBoxTexture,"native beveled stone slot frame, not flat app card")
        check(slots.size()==(5 if page_index==0 else 4),"five or four real tools shown per page")
        var pager:Button=ui.get_control("tool_page")
        check(is_instance_valid(pager) and pager.size.x>=72 and pager.size.y>=72,"native accessible tool pager")
        slots.append(pager.get_global_rect())
        for i in range(slots.size()):
            for j in range(i+1,slots.size()):
                check(not slots[i].intersects(slots[j]),"nonoverlapping tool targets %d/%d"%[i,j])
        pager.pressed.emit()
        check(is_instance_valid(ui.get_control("tool_"+ui.highlighted_tool)),"page switch keeps new preview visible")
    check(visited.size()==9,"all nine real tool targets reachable")
    check(actions.size()==baseline_actions and model.state.selected_tool=="wood","paging cannot craft or equip")
    var equipped_badge=ui.get_control("tool_badge_wood")
    var craftable_badge=ui.get_control("tool_badge_stone")
    check(is_instance_valid(equipped_badge) and equipped_badge.kind=="equipped" and equipped_badge.fill==Color("#a3e45c"),"equipped green inset check badge")
    check(is_instance_valid(craftable_badge) and craftable_badge.kind=="craftable" and craftable_badge.fill==Color("#d0ef83"),"craftable gold inset plus badge")
    check(not is_instance_valid(ui.get_control("tool_badge_gold")),"locked tool has no false craft badge")
    var hdr:Control=ui.get_control("header_panel")
    check(not is_instance_valid(hdr) and not is_instance_valid(ui.get_control("back")) and ui._button_at(Vector2(70,80))==null,"approved no visible or hidden workshop header touch")
    var hero:Control=ui.get_control("hero")
    check(is_instance_valid(hero) and hero.get("tool_id")=="wood","hero represents equipped tool, not preview")
    check(hero.mouse_filter==Control.MOUSE_FILTER_IGNORE,"native decoration never consumes input")
    check(is_instance_valid(ui.get_control("hero_scene")) and hero.get("tabletop_scene_texture")==ui.get_control("hero_scene").texture,"common exact E1 native scene")
    check(is_instance_valid(ui.get_control("hero_material")) and hero.get("material_texture")==ui.get_control("hero_material").texture,"equipped wood material patch, not original iron")
    check(hero.get("material_rect")==Rect2(300,255,307,210),"local native material patch exactly aligned to common scene")
    check(not is_instance_valid(ui.get_control("hero_contact")),"no duplicate contact shadows or alternate hero")
    var inv:Control=ui.get_control("inventory_slot_0")
    check(is_instance_valid(inv) and inv.size==Vector2(109,107),"native square inventory cell")
    var inventory_body:Control=ui.get_control("inventory_panel")
    var inventory_header:Control=ui.get_control("inventory_header")
    var inventory_title:Label=ui.get_control("inventory_title")
    check(is_instance_valid(inventory_header) and is_instance_valid(inventory_title),"inventory has integrated noninteractive title plate")
    if is_instance_valid(inventory_header) and is_instance_valid(inventory_title):
        var body_rect:=inventory_body.get_global_rect()
        var title_rect:=inventory_header.get_global_rect()
        check(absf(title_rect.position.x-body_rect.position.x)<=1 and body_rect.encloses(title_rect) and not inventory_header is Panel and title_rect.end.y>body_rect.position.y and title_rect.size.x==(565.0 if is_instance_valid(ui.get_control("inventory_pager")) else 836.0),"R059 shared inventory heading spans full width only without pager")
        check(inventory_header.rotation==0 and inventory_title.rotation==0 and inventory_title.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER and inventory_header.get_global_rect().encloses(inventory_title.get_global_rect()),"inventory title left aligned within single plaque")
        check(inventory_header.mouse_filter==Control.MOUSE_FILTER_IGNORE and inventory_title.mouse_filter==Control.MOUSE_FILTER_IGNORE and not (inventory_header is Button),"inventory heading not an invented button")
    var first_slot_rect:=inv.get_global_rect()
    var last_slot_rect:Rect2=ui.get_control("inventory_slot_6").get_global_rect()
    check(first_slot_rect.position.x-inventory_body.get_global_rect().position.x==22.0 and inventory_body.get_global_rect().end.x-last_slot_rect.end.x==21.0,"inventory grid equal left/right inset")
    check(inventory_body.get_global_rect().encloses(first_slot_rect) and inventory_body.get_global_rect().encloses(last_slot_rect),"inventory grid stays inside body frame")
    check(not is_instance_valid(ui.get_control("inventory_mode")) and inventory_title.text=="Инвентарь","one common inventory even with latest loot")
    var qty:Label=ui.get_control("inventory_quantity_0")
    check(is_instance_valid(qty) and qty.get_theme_color("font_color")==Color("#fdebb9") and qty.get_theme_constant("outline_size")==3 and qty.horizontal_alignment==HORIZONTAL_ALIGNMENT_RIGHT and qty.get_theme_constant("shadow_offset_x")==2,"R19.1 centered warm cream quantity with separate baseline and dark shadow, no chip")
    check(inv.get_global_rect().encloses(qty.get_global_rect()),"R19.1 measured native quantity fits slot bounds")
    var rim:StyleBox=inv.get_theme_stylebox("panel")
    check(rim is StyleBoxTexture,"R16 narrow native beveled inventory rim")
    var cube:Control
    for child in inv.get_children():
        if child is Control and child!=qty and child.get("tex") is Texture2D:cube=child
    check(inv.get_global_rect().position.y==1297.0 and inv.size.x==109 and is_instance_valid(cube) and cube.size==Vector2(57,57) and cube.position.is_equal_approx(Vector2(26,12)),"R19.1 exact contained reference cube box")
    if is_instance_valid(cube):
        var shown:Texture2D=cube.get("display_texture") if "display_texture" in cube else null
        check(shown!=null and shown.resource_path=="res://assets/collection_glyphs/small/stone.png" and cube.tex.resource_path=="res://assets/stone.png","R19 actual stone glyph lookup and source identity")
        var fs:=qty.get_theme_font_size("font_size")
        var digit_top:=qty.position.y+qty.get_theme_font("font").get_ascent(fs)-ceilf(fs*.76)
        check(cube.position.x>=10 and cube.position.y>=5 and cube.position.y+cube.size.y<=digit_top and inv.get_global_rect().encloses(qty.get_global_rect()),"inventory icon separated from amount")
    if rim is StyleBoxTexture:
        check(rim.texture.resource_path=="res://assets/workshop_r20/skins/inventory_00.png" and rim.get_texture_margin(SIDE_LEFT)==16,"R18 exact reference-derived slot skin")
    var prev:Control=ui.get_control("inventory_prev")
    check(not is_instance_valid(prev) or not prev.visible,"irrelevant one-page pagination hidden")
    for nav in ["craft","upgrades","worlds","collection"]:
        var glyph=ui.get_control("nav_icon_"+nav)
        var button=ui.get_control("tab_"+nav)
        var expected={"craft":Vector2(58,58),"upgrades":Vector2(53,42),"worlds":Vector2(53,55),"collection":Vector2(65,55)}
        check(is_instance_valid(glyph) and glyph.size==expected[nav] and button.get_global_rect().encloses(glyph.get_global_rect()) and absf(button.get_global_rect().get_center().x-glyph.get_global_rect().get_center().x)<1,"native game navigation icon "+nav)
    var mine:Button=ui.get_control("play")
    var mine_group:Control=ui.get_control("mine_content_group")
    var mine_label:Label=ui.get_control("mine_label")
    check(is_instance_valid(mine_label) and mine_label.text=="В шахту" and mine.get_global_rect().encloses(mine_label.get_global_rect()),"mine icon/text group centered on actual CTA")
    var pair:TextureRect=ui.get_control("mine_icon_pair")
    check(is_instance_valid(pair) and pair.texture.resource_path=="res://assets/workshop_ui_glyphs/mine.png" and pair.get_global_rect()==Rect2(176,1628,99,75),"R18 exact crossed decoration, no overlapping gameplay tool icons")
    check(mine.size.x>=370 and mine.size.y>=72 and mine_label.get_theme_font_size("font_size")>=42,"R19 prominent reference-sized shared mine target")
    var mine_style:StyleBoxTexture=mine.get_theme_stylebox("normal")
    check(mine_style.texture.resource_path=="res://assets/workshop_r20/skins/mine.png" and mine_style.get_texture_margin(SIDE_LEFT)==30 and mine_style.axis_stretch_vertical==StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,"R18 exact reference Mine skin")
    for nav in ["craft","upgrades","worlds"]:
        var glyph:Control=ui.get_control("nav_icon_"+nav)
        check(glyph is TextureRect and glyph.texture.resource_path=="res://assets/workshop_ui_glyphs/"+nav+".png","R18 actual decorative reference glyph "+nav)
    ui.get_control("tool_page").pressed.emit()
    var netherite:Button=ui.get_control("tool_netherite")
    check(is_instance_valid(netherite),"netherite on second tool page")
    if is_instance_valid(netherite):
        netherite.pressed.emit()
        check(ui.highlighted_tool=="netherite" and ui.get_control("craft_action").disabled,"locked netherite is previewable, not craftable")
        check(ui.get_control("hero").get("tool_id")=="wood","locked item preview never replaces equipped hero")
    ui.get_control("tool_page").pressed.emit()
    ui.get_control("tool_stone").pressed.emit()
    check(not ui.get_control("craft_action").disabled,"can craft stone")
    var ingredient:Control=ui.get_control("ingredient_stone")
    var output:Control=ui.get_control("recipe_result")
    if is_instance_valid(ingredient) and is_instance_valid(output):
        var group:=ingredient.get_global_rect().merge(output.get_global_rect())
        check(absf(group.get_center().x-454.0)<=3.0,"single ingredient recipe+output group centered")
        check(ingredient.size==Vector2(157,149) and output.size==Vector2(162,149),"approved V3 recipe and output slots preserve inset sizes")
        var icon:Control
        for child in ingredient.get_children():
            if child is Control and child.get("tex") is Texture2D:icon=child
        var amount:Control=ui.get_control("ingredient_count_stone")
        check(is_instance_valid(icon) and icon.size.x==90 and icon.size.y==90 and icon.get_global_rect().end.y==890.0 and amount.get_global_rect().end.y<=ingredient.get_global_rect().end.y,"R16 contained recipe cube / quantity")
        var shown:Texture2D=icon.get("display_texture") if is_instance_valid(icon) and "display_texture" in icon else null
        check(shown!=null and shown.resource_path=="res://assets/collection_glyphs/small/stone.png" and icon.tex.resource_path=="res://assets/stone.png","R19 exact large recipe glyph, original actual source retained")

    else:
        check(false,"native ingredient/output geometry exposed")
        check(false,"recipe and output square slots")
    var button_rect:Rect2=ui.get_control("craft_action").get_global_rect()
    check(absf(button_rect.get_center().x-439.5)<=2 and button_rect.size.x>=651.0,"enlarged centered craft CTA")
    var button:Button=ui.get_control("craft_action")
    check(button.size.y>=72,"CTA touch height remains at least 48dp")
    var plaque:StyleBoxTexture=button.get_theme_stylebox("normal")
    check(plaque.texture.resource_path=="res://assets/workshop_r20/skins/create.png" and plaque.get_texture_margin(SIDE_LEFT)==27 and plaque.get_expand_margin(SIDE_TOP)==-13 and button.get_global_rect().end.y==1068,"larger Create visual inside same native touch region")
    var enough:Label=ui.get_control("ingredient_count_stone")
    check(is_instance_valid(enough) and enough.text=="180/155" and enough.get_theme_color("font_color")==Color("#b0e65f") and enough.get_theme_font_size("font_size")>=16,"true sufficient recipe quantity green and readable")
    ui.get_control("craft_action").pressed.emit()
    check(actions.size()==1 and actions[0].action=="craft" and actions[0].payload.tool_id=="stone","craft emits one request")
    check(model.state.resources.stone==180 and not model.state.tools.stone.owned,"UI cannot spend or grant resources")
    model.state.resources.stone=25
    ui.refresh()
    check(ui.get_control("craft_action").disabled,"insufficiency disables crafting")
    var shortage:Label=ui.get_control("ingredient_count_stone")
    check(is_instance_valid(shortage) and shortage.text=="25/155" and shortage.get_theme_color("font_color")==Color("#f07878"),"true shortage recipe quantity red")
    ui.get_control("tool_gold").pressed.emit()
    check(ui.get_control("craft_action").disabled,"locked prerequisite disables crafting")
    model.state.tools.stone.owned=true
    ui.refresh()
    check(not is_instance_valid(ui.get_control("tool_badge_stone")),"owned unequipped tool has no gray dot")
    ui.get_control("tool_stone").pressed.emit()
    check(ui.get_control("craft_action").text=="Экипировать" and not ui.get_control("craft_action").disabled,"owned tool equips")
    var old_equip:Button=ui.get_control("craft_action")
    var before_stale:=actions.size()
    ui.get_control("tool_wood").pressed.emit()
    check(not old_equip.is_inside_tree(),"rebuilt craft button detached")
    old_equip.pressed.emit()
    check(actions.size()==before_stale,"detached equip callback cannot target newly highlighted tool")
    actions.resize(before_stale)
    ui.get_control("tool_stone").pressed.emit()
    ui.get_control("craft_action").pressed.emit()
    check(actions.size()==2 and actions[1].action=="equip","equip request")
    ui.get_control("tab_upgrades").pressed.emit()
    check(ui.get_control("upgrade_durability").disabled,"insufficient upgrade")
    model.state.resources.stone=180
    ui.refresh()
    check(not ui.get_control("upgrade_durability").disabled,"upgrade becomes available")
    var old_upgrade:Button=ui.get_control("upgrade_durability")
    before_stale=actions.size()
    ui.get_control("tool_wood").pressed.emit()
    old_upgrade.pressed.emit()
    check(actions.size()==before_stale,"detached upgrade callback cannot target newly highlighted tool")
    actions.resize(before_stale)
    ui.get_control("tool_stone").pressed.emit()
    ui.get_control("upgrade_durability").pressed.emit()
    check(actions.size()==3 and actions[2].action=="upgrade" and actions[2].payload.kind=="durability" and actions[2].payload.tool_id=="stone","upgrade request")
    model.state.tools.stone.durability_rank=6
    ui.refresh()
    check(ui.get_control("upgrade_durability").disabled,"upgrade capped")
    ui.get_control("tab_worlds").pressed.emit()
    check(ui.get_control("world_fire").disabled,"world locked")
    model.state.worlds.fire=true
    ui.refresh()
    ui.get_control("world_fire").pressed.emit()
    check(actions.size()==4 and actions[3].action=="select_world" and actions[3].payload.world_id=="fire","world request")
    ui.get_control("play").pressed.emit()
    check(plays.size()==1 and closes.is_empty() and not is_instance_valid(ui.get_control("back")),"direct Mine intent and no obsolete visible back; system Back tested in Game integration")
    ui.get_control("tab_craft").pressed.emit()
    check(not is_instance_valid(ui.get_control("inventory_mode")) and ui.get_control("inventory_title").text=="Инвентарь","workshop no last-run filter")
    check(ui._visible_inventory()==model.state.resources and ui.latest_loot=={"stone":12},"common inventory actual resources; credited tally retained but not rendered")
    ui.set_safe_area(Rect2(10,38,460,952))
    await process_frame
    check(ui.layout_inside_safe_area(),"interactive controls stay inside inset canvas")
    # Test explicit mobile tap handling with emulation disabled. Touch is
    # consumed only while workshop visible, no stale-down or multitouch action.
    var b:Button=ui.get_control("tab_worlds")
    var p:=b.get_global_rect().get_center()
    var down:=InputEventScreenTouch.new()
    down.position=p; down.index=0; down.pressed=true
    var up:=InputEventScreenTouch.new()
    up.position=p; up.index=0; up.pressed=false
    ui._input(down); ui._input(up)
    check(ui.active_tab=="worlds","direct screen touch selects tab")
    # Tap begun on one button and dragged off neither changes state nor
    # triggers another action; two simultaneous fingers cannot choose a tab.
    b=ui.get_control("tab_craft")
    p=b.get_global_rect().get_center()
    down.position=p; up.position=p
    ui._input(down)
    var drag:=InputEventScreenDrag.new()
    drag.position=p+Vector2(80,0);drag.index=0
    ui._input(drag);ui._input(up)
    check(ui.active_tab=="worlds","drag cancels tab action")
    ui._input(down)
    var second:=InputEventScreenTouch.new()
    second.position=p;second.index=1;second.pressed=true
    ui._input(second);ui._input(up)
    second.pressed=false;ui._input(second)
    check(ui.active_tab=="worlds","multitouch cancels tab action")
    ui._input(down);ui.set_safe_area(Rect2(12,40,456,950));ui._input(up)
    check(ui.active_tab=="worlds","safe area change cancels pending touch")
    # Keep physical contacts quarantined even when safe rect or views change.
    p=ui.get_control("tab_craft").get_global_rect().get_center()
    down.position=p;up.position=p
    ui._input(down)
    ui.set_safe_area(Rect2(15,42,450,948))
    second.position=ui.get_control("tab_craft").get_global_rect().get_center()
    second.pressed=true
    ui._input(second);second.pressed=false;ui._input(second)
    check(ui.active_tab=="worlds","second finger after safe-area change remains quarantined")
    ui._input(up)
    check(ui.active_tab=="worlds","last held finger release cannot activate")
    p=ui.get_control("tab_craft").get_global_rect().get_center()
    down.position=p;up.position=p
    ui._input(down);ui._input(up)
    check(ui.active_tab=="craft","fresh tap after all invalidated contacts release works")
    ui.get_control("tab_worlds").pressed.emit()
    p=ui.get_control("tab_craft").get_global_rect().get_center()
    down.position=p;up.position=p
    ui._input(down);ui.refresh()
    second.position=ui.get_control("tab_craft").get_global_rect().get_center()
    second.pressed=true;ui._input(second);second.pressed=false;ui._input(second);ui._input(up)
    check(ui.active_tab=="worlds","refresh rebuild does not clear physically held contact quarantine")
    ui.get_control("tab_worlds").pressed.emit()
    p=ui.get_control("tab_craft").get_global_rect().get_center()
    down.position=p;up.position=p
    ui._input(down);ui.resized.emit()
    second.position=p;second.pressed=true;ui._input(second);second.pressed=false;ui._input(second);ui._input(up)
    check(ui.active_tab=="worlds","resize invalidation quarantines another finger")
    ui._input(down);ui.resized.emit();ui._input(up)
    check(ui.active_tab=="worlds","single contact down before resize cannot activate")
    ui.get_control("tab_worlds").pressed.emit()
    p=ui.get_control("tab_craft").get_global_rect().get_center()
    down.position=p;up.position=p
    ui._input(down);ui._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    second.position=p;second.pressed=true;ui._input(second);second.pressed=false;ui._input(second);ui._input(up)
    check(ui.active_tab=="worlds","duplicate active notification quarantines physically held touch")
    ui.get_control("tab_worlds").pressed.emit()
    ui.hide();ui._input(down);ui._input(up);ui.show()
    check(ui.active_tab=="worlds","hidden workshop consumes no action")
    ui.get_control("tab_craft").pressed.emit()
    check(ui.layout_inside_safe_area(),"craft touch geometry within inset canvas")
    # Fixture has three gathered resources, not fake resources or currency.
    check(ui._inventory_keys().size()==3,"inventory lists actual acquired resources")
    model.state.resources={"stone":0,"iron_ore":72,"coal_ore":0}
    ui.refresh()
    check(ui._inventory_keys()==["iron_ore"],"empty stacks not shown")
    # Exercise every approved runtime texture via a fixture-owned selected
    # tool. This changes only the test model, never production balances.
    var saved_state:Dictionary=model.state.duplicate(true)
    var saved_defs:Dictionary=model.defs.duplicate(true)
    var actions_before:int=actions.size()
    var materials:Dictionary={}
    var base:Texture2D=ui._texture("res://assets/workshop_r20/craft_iron_backdrop.png")
    var base_im:Image=base.get_image()
    var base_hash:=base_im.get_data().hex_encode().sha256_text()
    var exact_region:=base_im.get_region(Rect2i(300,255,307,210))
    exact_region.convert(Image.FORMAT_RGBA8)
    var mask:Image=ui._texture("res://assets/workshop_r21/hero_material_mask.png").get_image()
    var special:Image=ui._texture("res://assets/workshop_r21/hero_special_mask.png").get_image()
    check(mask.get_size()==Vector2i(307,210) and special.get_size()==mask.get_size(),"native material and accents mask exact local dimensions")
    var data=JSON.parse_string(FileAccess.get_file_as_string("res://docs/workshop_material_palettes.json"))
    check(data is Dictionary and data.palettes.size()==9,"palette source provenance for all nine")
    for id in model.defs:
        var stem:String="fire_obsidian" if id=="fire" else id
        var source_path:="res://assets/tools/pickaxe_%s.png"%stem
        model.defs[id]["texture"]=source_path
        model.state.tools[id].owned=true
        model.state.selected_tool=id
        ui.configure(model)
        var equipped=ui.get_control("hero")
        check(equipped.tool_id==id and equipped.source_texture.resource_path==source_path,"all nine actual equipped texture IDs "+id)
        var expected_scene:Texture2D=base
        check(equipped.tabletop_scene_texture==expected_scene and ui.get_control("hero_scene").texture==expected_scene,"exact approved equipped scene "+id)
        check(not is_instance_valid(ui.get_control("hero_contact")),"no duplicated hero shadow "+id)
        var material:Texture2D=equipped.material_texture
        if id=="iron":
            check(material==null and not is_instance_valid(ui.get_control("hero_material")),"iron exact identity bypass, no material overlay")
        else:
            check(material!=null and is_instance_valid(ui.get_control("hero_material")) and ui.get_control("hero_material").texture==material,"native actual material patch "+id)
            if material:
                check(equipped.material_rect==Rect2(300,255,307,210) and ui.get_control("hero_material").get_global_rect().size.x>0,"same fixed patch placement "+id)
                var rendered:Image=material.get_image()
                var changed:=0
                var escaped:=0
                var altered_alpha:=0
                var changed_shaft:=0
                var special_tier:bool=id in ["netherite","fire","void"]
                for yy in range(210):
                    for xx in range(307):
                        var original:=exact_region.get_pixel(xx,yy)
                        var pixel:=rendered.get_pixel(xx,yy)
                        var m:=mask.get_pixel(xx,yy)
                        if pixel.a!=original.a:altered_alpha+=1
                        if pixel!=original:
                            changed+=1
                            if m.r<=0.0 and (not special_tier or m.g+m.b<=0.0):escaped+=1
                            if m.r<=0.0 and m.g+m.b>0.0:changed_shaft+=1
                check(escaped==0 and altered_alpha==0,"byte-exact unmasked pixels and alpha "+id)
                check(changed>1000,"distinct approved material visibly changes head "+id)
                check((changed_shaft>100)==special_tier,"only special tiers alter shaft material "+id)
                materials[id]=rendered.get_data().hex_encode().sha256_text()
                check(ui._reference_materials.texture_for(id,base,ui._texture("res://assets/workshop_r21/hero_material_mask.png"),ui._texture("res://assets/workshop_r21/hero_special_mask.png"))==material,"cache reuses native material texture "+id)
        var palette:Dictionary=ui._reference_materials.PALETTES[id]
        var anchors_match:=true
        for key in palette:
            var rows:Array=palette[key]
            var manifest_rows:Array=data.palettes[id][key]
            if rows.size()!=manifest_rows.size():anchors_match=false
            else:
                for rr in range(rows.size()):
                    for cc in range(rows[rr].size()):
                        if int(rows[rr][cc])!=int(manifest_rows[rr][cc]):anchors_match=false
        check(anchors_match,"native palette anchors exact approved sprite manifest "+id)
        check(ui._button_at(equipped.get_global_transform_with_canvas()*Vector2(440,385))==null,"hero never becomes a touch target "+id)
        if id in ["iron","wood"]:
            ui.get_control("tool_gold").pressed.emit()
            check(ui.highlighted_tool=="gold" and ui.get_control("hero").tool_id==id and ui.get_control("hero").material_texture==material and ui.get_control("hero_scene").texture==expected_scene,"inspect another recipe preserves exact equipped scene "+id)
            ui.get_control("tab_worlds").pressed.emit()
            check(not is_instance_valid(ui.get_control("hero_scene")) and not is_instance_valid(ui.get_control("hero_material")),"worlds does not show tabletop prop "+id)
            ui.get_control("tab_craft").pressed.emit()
            check(ui.get_control("hero").tool_id==id and ui.get_control("hero").material_texture==material,"return to craft restores exact equipped scene "+id)
    var distinct:Dictionary={}
    for id in materials:distinct[materials[id]]=true
    check(materials.size()==8 and distinct.size()==8,"all eight material patches distinct; iron raw ninth")
    check(ui._reference_materials.build_count==8 and ui._reference_materials.cached_count()==8,"exactly eight cached builds across all refreshes; no iron transform")
    check(base.get_image().get_data().hex_encode().sha256_text()==base_hash,"shared original E1 base never mutated")
    check(actions.size()==actions_before,"hero material refresh never emits gameplay actions")
    model.state=saved_state
    model.defs=saved_defs
    ui.configure(model)
    model.blocked=true
    model.last_error="Несовместимая версия сохранения"
    ui.configure(model)
    check(ui.get_control("play").disabled,"incompatible profile blocks play")
    check(ui.get_control("notice").visible and "Несовместимая" in ui.get_control("notice").text,"profile warning exposed")
    ui.get_control("tool_stone").pressed.emit()
    check(ui.get_control("craft_action").disabled,"incompatible profile blocks equip")
    ui.set_notice("")
    check(ui.get_control("notice").visible,"persistent profile warning cannot be dismissed by refresh")
    print("Stage5 Workshop: ",count-failures.size(),"/",count," checks")
    ui.queue_free(); await process_frame
    quit(0 if failures.is_empty() else 1)
