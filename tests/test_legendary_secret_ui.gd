extends SceneTree
# Valid in-memory profiles; no persistence. The secret unlock uses both gates.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const COST={"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24}
var checks:=0
var failed:=0
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:
        failed+=1
        push_error(what)
func _initialize()->void:call_deferred("_main")
func _profile(model,artifacts:int,durability:int,efficiency:int,void_owned:=true,mastery:=6)->void:
    Fixtures.through(model,"void",true)
    var rank:Dictionary=model._state.tools.void
    rank.owned=void_owned
    rank.durability_rank=durability if void_owned else 0
    rank.efficiency_rank=efficiency if void_owned else 0
    rank.mastery_rank=mastery if void_owned else 0
    model._state.selected_tool="fire"
    for id in ["ordinary","fire","void"]:model._state.worlds[id]=true
    model._state.collection.artifacts={}
    var n:=0
    for id in Model.Artifacts.ITEMS:
        if n<artifacts:model._state.collection.artifacts[id]={"attempts":1,"depth":Model.Artifacts.ITEMS[id].min}
        n+=1
    model._state.worlds.temple=artifacts==9
    for id in COST:model._state.resources[id]=0
    model._goal_progress={}
func _texts(root:Node)->String:
    var items:=""
    if root is Label or root is Button:items+=root.text+"\n"
    if root is Control:items+=root.tooltip_text+"\n"
    for child in root.get_children():items+=_texts(child)
    return items
func _contains_legendary_texture(root:Node)->bool:
    if root is TextureRect and root.texture and "legendary" in root.texture.resource_path:return true
    if root.has_meta("source_texture") and root.get_meta("source_texture") is Texture2D and "legendary" in root.get_meta("source_texture").resource_path:return true
    for child in root.get_children():
        if _contains_legendary_texture(child):return true
    return false
func _concealed(ui:Control,model,artifact_count:int,durability:int,efficiency:int,tag:String)->void:
    var icon=ui.get_control("tool_icon_legendary")
    var tool=ui.get_control("tool_legendary")
    check(is_instance_valid(icon) and is_instance_valid(tool),"secret slot present "+tag)
    if is_instance_valid(icon) and is_instance_valid(tool):
        check("?" in _texts(icon) and not _contains_legendary_texture(icon),"literal mystery mark, no real art "+tag)
        check("легендар" not in tool.tooltip_text.to_lower() and "эхо глубин" not in tool.tooltip_text.to_lower(),"tooltip no spoiler "+tag)
    var panel=ui.get_control("craft_panel" if ui.active_tab=="craft" else "upgrade_panel")
    check(is_instance_valid(panel),"secret card present "+tag)
    var canvas:=ui.get_node("SafeCanvas")
    var text:=_texts(canvas)
    check("легендар" not in text.to_lower() and "эхо глубин" not in text.to_lower() and "2980" not in text and "3158" not in text,"no name or stats "+tag)
    check(not _contains_legendary_texture(canvas),"no model/art leak anywhere in canvas "+tag)
    check("%d/9"%artifact_count in text,"artifact progress "+tag)
    check("Пустотная" in text and "%d/6"%durability in text and "%d/6"%efficiency in text,"both Void branch progress "+tag)
    for id in COST:
        check(not is_instance_valid(ui.get_control("ingredient_"+id)) and not is_instance_valid(ui.get_control("ingredient_count_"+id)),"secret cost withheld "+id+" "+tag)
    for key in ["recipe_result","recipe_result_icon","craft_durability","craft_power","craft_efficiency","upgrade_stat_durability","upgrade_stat_efficiency","upgrade_stat_mastery","upgrade_durability","upgrade_efficiency","upgrade_mastery"]:
        check(not is_instance_valid(ui.get_control(key)),"no hidden data control "+key+" "+tag)
    var blocked:Button=ui.get_control("craft_action" if ui.active_tab=="craft" else "secret_action")
    check(is_instance_valid(blocked) and blocked.disabled,"secret action disabled "+tag)
    check(ui.layout_inside_safe_area(),"safe-area geometry "+tag)
    check("легендар" not in String(model.next_goal().text).to_lower() and "эхо глубин" not in String(model.next_goal().text).to_lower(),"actual goal retains no spoiler "+tag)
func _revealed(ui:Control,model,tag:String)->void:
    var icon:TextureRect=ui.get_control("tool_icon_legendary")
    check(is_instance_valid(icon) and icon.texture!=null and icon.texture.resource_path=="res://assets/workshop_tool_glyphs/legendary.png","real approved glyph immediately revealed "+tag)
    check("Эхо глубин" in _texts(ui.get_node("SafeCanvas")) and "Эхо глубин кирка" not in _texts(ui.get_node("SafeCanvas")),"real name revealed "+tag)
    check(ui.get_control("tool_legendary").tooltip_text=="Эхо глубин","real tooltip "+tag)
    if ui.active_tab=="craft":
        check(is_instance_valid(ui.get_control("recipe_result_icon")),"approved output glyph revealed "+tag)
        for id in COST:check(ui.get_control("ingredient_count_"+id).text=="0/%d"%COST[id],"real recipe before resources "+id+" "+tag)
        check(ui.get_control("craft_action").text=="Создать" and ui.get_control("craft_action").disabled,"shortage distinct from access "+tag)
        if ui.get_node("SafeCanvas").size==Workshop.REFERENCE_CRAFT.size:
            var top_chip:Rect2=ui.get_control("ingredient_diamond_ore").get_global_rect()
            var stat:Rect2=ui.get_control("craft_durability").get_global_rect()
            var title:Rect2=ui.get_control("craft_title").get_global_rect()
            var min_gap:=5.0 if root.size.x>=360 else 4.0
            check(top_chip.position.y-stat.end.y>=min_gap,"clear physical stat-to-frames breathing space "+tag)
            check(stat.position.y-title.end.y>=2.0,"title and stat have distinct spacing "+tag)
    else:
        check("2980" in ui.get_control("upgrade_stat_durability").text,"base HP revealed "+tag)
        check("9%" in ui.get_control("upgrade_stat_efficiency").text,"base efficiency revealed "+tag)
        check(not is_instance_valid(ui.get_control("upgrade_durability")) and not is_instance_valid(ui.get_control("upgrade_efficiency")) and is_instance_valid(ui.get_control("locked_upgrade_craft")) and not ui.get_control("locked_upgrade_craft").disabled,"unowned has only the recipe shortcut "+tag)
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(480,1040)
    var model=Model.new("")
    _profile(model,8,6,6)
    var ui=Workshop.new()
    root.add_child(ui)
    await process_frame
    ui.animate_tabs=false
    ui.configure(model)
    ui._select_tool("legendary")
    for mode in ["reference","fallback"]:
        if mode=="fallback":ui._textures[ui.R20_SCENE]=null
        for width in [320,360,480]:
            root.size=Vector2i(width,roundi(width*1040.0/480))
            await process_frame
            ui.set_safe_area(Rect2(3,8,width-6,root.size.y-16))
            for scenario in [[8,6,6,true],[9,5,6,true],[9,6,5,true],[9,0,0,false],[9,6,6,true,5]]:
                _profile(model,scenario[0],scenario[1],scenario[2],scenario[3],scenario[4] if scenario.size()>4 else 6)
                ui.refresh()
                for tab in ["craft","upgrades"]:
                    ui._select_tab(tab)
                    _concealed(ui,model,scenario[0],scenario[1],scenario[2],mode+" "+str(width)+" "+str(scenario)+" "+tab)
            _profile(model,9,6,6)
            ui.refresh()
            for tab in ["craft","upgrades"]:
                ui._select_tab(tab)
                _revealed(ui,model,mode+" "+str(width)+" "+tab)
    print("LEGENDARY SECRET %d/%d (failures %d)"%[checks-failed,checks,failed])
    quit(1 if failed>0 else 0)
