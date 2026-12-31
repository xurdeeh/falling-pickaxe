extends SceneTree
# Native workshop, deterministic in-memory profile, no filesystem saves.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func words(node:Control)->String:
    return node.text if is_instance_valid(node) and (node is Label or node is Button) else ""
func _initialize()->void:
    call_deferred("_main")
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    root.size=Vector2i(880,1787)
    var model:=Model.new("")
    for k in model.get_resource_defs(): model._state.resources[k]=10000
    model._state.tools.wood.durability_rank=5
    model._state.tools.wood.efficiency_rank=6
    var ui:=Workshop.new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.configure(model)
    check(ui.get_node("SafeCanvas").size==Vector2(880,1787),"Uses approved reference workshop")
    var shared_keys:=["inventory_panel","tab_craft","tab_upgrades","tab_worlds","play"]
    var geometry:={}
    for k in shared_keys: geometry[k]=ui.get_control(k).get_global_rect()
    ui._select_tool("stone")
    var b:=ui.get_control("craft_action") as Button
    var cap:=words(b)
    check(b.disabled and is_instance_valid(ui.get_control("craft_lock")),"Funded successor remains visibly locked at 5/6 + 6/6")
    check(cap=="Прокачайте деревянную кирку\nПрочность 5/6 · Мастерство 0/6","Lock gives a plain instruction and missing ranks")
    # All predecessor names remain grammatical, including the long final
    # compound adjective, and both forms fit the original button plate.
    var names:=["деревянная","каменная","медная","железная","золотая","алмазная","незеритовая","огненно-обсидиановая","пустотная"]
    var target_names:=["деревянную","каменную","медную","железную","золотую","алмазную","незеритовую","огненно-обсидиановую","пустотную"]
    for i in range(1,Workshop.TOOL_IDS.size()):
        var id:String=Workshop.TOOL_IDS[i]
        var parent_id:String=Workshop.TOOL_IDS[i-1]
        var originally_owned:bool=model._state.tools[parent_id].owned
        for parent_owned in ([true] if parent_id=="wood" else [false,true]):
            model._state.tools[parent_id].owned=parent_owned
            ui.refresh()
            ui._select_tool(id)
            var button:=ui.get_control("craft_action") as Button
            var lock:=ui.get_control("craft_lock")
            var lines:=button.text.split("\n")
            var longest:=0.0
            for line in lines:longest=maxf(longest,Workshop.FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x)
            var first:String="Прокачайте "+target_names[i-1]+" кирку" if parent_owned else "Нужна "+names[i-1]+" кирка"
            if id=="legendary":
                check(is_instance_valid(lock) and button.disabled and button.text=="Закрыто" and ui.get_control("secret_title").text=="Неизвестная кирка" and ui.get_control("secret_artifacts").text=="Артефакты: 0/9" and "Пустотная" in ui.get_control("secret_void").text and not is_instance_valid(ui.get_control("recipe_result_icon")),"Legendary remains a mystery until both access conditions: "+str(parent_owned))
            else:
                check(is_instance_valid(lock) and button.disabled and lines.size()==2 and lines[0]==first,"Sequential predecessor shown grammatically: "+id+" / "+str(parent_owned))
            check(longest<=534 and button.get_theme_font_size("font_size")>=21 and is_instance_valid(lock) and button.get_global_rect().encloses(lock.get_global_rect()),"Lock text + graphic fit R16 plate: "+id)
        model._state.tools[parent_id].owned=originally_owned
        ui.refresh()
    ui._select_tool("stone")
    b=ui.get_control("craft_action")
    var intents:Array=[]
    ui.action_requested.connect(func(a,p):intents.append([a,p]))
    b.pressed.emit()
    check(intents.is_empty(),"Locked action cannot dispatch")
    ui._select_tool("wood")
    var stats:Dictionary=model.get_tool_stats("wood")
    check(words(ui.get_control("craft_durability"))=="Прочность" and words(ui.get_control("craft_mastery"))=="Мастерство","Compact equipped rank names")
    ui._select_tab("upgrades")
    check(words(ui.get_control("upgrade_rank_durability"))=="5/6" and words(ui.get_control("upgrade_rank_efficiency"))=="6/6","Both ranks render out of six")
    check(words(ui.get_control("upgrade_durability"))=="Улучшить" and not ui.get_control("upgrade_durability").disabled,"5/6 can upgrade")
    check(words(ui.get_control("upgrade_efficiency"))=="Максимум" and ui.get_control("upgrade_efficiency").disabled,"6/6 is maximum")
    var efficiency_captions:=["0","1","2","3","4","5","6"]
    var stat_rect:=ui.get_control("upgrade_stat_efficiency").get_global_rect()
    for rank in range(efficiency_captions.size()):
        model._state.tools.wood.efficiency_rank=rank
        ui.refresh()
        var efficiency_label:=ui.get_control("upgrade_stat_efficiency") as Label
        check(words(efficiency_label)=="Экономия: %s%%"%efficiency_captions[rank],"Truthful percentage efficiency at rank "+str(rank))
        check(ui.get_control("upgrade_panel").get_global_rect().encloses(efficiency_label.get_global_rect()) and efficiency_label.get_theme_font("font").get_string_size(efficiency_label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,efficiency_label.get_theme_font_size("font_size")).x<=efficiency_label.size.x,"Efficiency caption fits dynamic row at rank "+str(rank))
    for mat in model.get_upgrade_cost("wood","durability"):
        var chip:Control=ui.get_control("upgrade_cost_chip_durability_"+mat)
        check(is_instance_valid(chip) and not chip.get_global_rect().intersects(ui.get_control("upgrade_durability").get_global_rect()),"Cost chip clear of button: "+mat)
    model._state.tools.wood.durability_rank=6
    model._state.tools.wood.mastery_rank=6
    ui.refresh()
    ui._select_tab("craft")
    ui._select_tool("stone")
    b=ui.get_control("craft_action")
    check(not b.disabled and words(b)=="Создать" and not is_instance_valid(ui.get_control("craft_lock")),"Exactly 6/6 + 6/6 + 6/6 opens funded recipe")
    b.pressed.emit()
    check(intents.size()==1 and intents[0][0]=="craft","Eligible action works")
    for k in model.get_resource_defs(): model._state.resources[k]=0
    ui.refresh()
    check(ui.get_control("craft_action").disabled and words(ui.get_control("craft_action"))=="Создать" and not is_instance_valid(ui.get_control("craft_lock")),"Shortage distinct from predecessor lock")
    model._state.tools.stone.owned=true
    for owned_selected in [false,true]:
        model._state.selected_tool="stone" if owned_selected else "wood"
        ui.refresh()
        if owned_selected:
            check(not is_instance_valid(ui.get_control("craft_action")) and is_instance_valid(ui.get_control("equipped_stats")),"Stats replace selected button")
        else:check(words(ui.get_control("craft_action"))=="Экипировать","Owned action valid even if recipe unaffordable")
        for mat in model.get_tool_defs().stone.recipe: check(not is_instance_valid(ui.get_control("ingredient_"+mat)),"Owned card hides ingredient "+mat)
    model._state.tools.diamond.owned=true
    model._state.best_depth.ordinary=201
    model._state["gate_depths"]={"ordinary":19,"fire":2,"void":0}
    ui.refresh()
    ui._select_tab("worlds")
    var r0:=words(ui.get_control("world_requirement_fire_0"))
    var r1:=words(ui.get_control("world_requirement_fire_1"))
    var v0:=words(ui.get_control("world_requirement_void_0"))
    var v1:=words(ui.get_control("world_requirement_void_1"))
    check("19/96 м" in r0 and "Верхний мир" in r0 and "201" not in r0,"Qualifying depth, not absolute record, displayed for Fire")
    check("Алмазная" in r1 and "кирка" in r1.to_lower(),"Fire explains equipped tool even if already owned")
    check("2/128 м" in v0 and "Огненный мир" in v0 and "Огненно-обсидиановая" in v1,"Void explains qualified goal and tool")
    for id in ["fire","void"]:
        for n in [0,1]:
            var line:=ui.get_control("world_requirement_"+id+"_"+str(n)) as Label
            check(is_instance_valid(line) and line.get_theme_font("font").get_multiline_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,line.get_theme_font_size("font_size")).x<=line.size.x and line.get_line_count()<=n+1,"World requirement fits: "+id+str(n))
    model._state.worlds.fire=true
    model._state.best_depth.fire=17
    ui.refresh()
    check(words(ui.get_control("world_status_fire"))=="Открыт" and not ui.get_control("world_fire").disabled,"Old open world retained")
    check(not is_instance_valid(ui.get_control("world_requirement_fire_0")) and "17 м" in words(ui.get_control("world_record_fire")),"Old open world shows current record, no new requirements")
    for k in shared_keys:
        if k=="inventory_panel":check(not is_instance_valid(ui.get_control(k)),"Worlds hides inventory")
        else:check(ui.get_control(k).get_global_rect()==geometry[k],"Shared approved geometry unchanged: "+k)
    # Rebuild at both handset widths and ensure real controls stay tappable
    # inside the safe area, including the worst late-tier Russian caption.
    for size_ in [Vector2i(360,800),Vector2i(1080,2400)]:
        root.size=size_
        await process_frame
        var safe:=Rect2(Vector2(0,20),Vector2(size_)-Vector2(0,40))
        ui.set_safe_area(safe)
        ui._select_tab("craft")
        ui._select_tool("void")
        var lock:=ui.get_control("craft_lock")
        check(is_instance_valid(lock) and ui.get_control("craft_action").get_global_rect().encloses(lock.get_global_rect()) and safe.encloses(ui.get_control("craft_action").get_global_rect()),"Lock + CTA inside safe area: "+str(size_))
        ui._select_tab("upgrades")
        check(is_instance_valid(ui.get_control("locked_upgrade_craft")) and safe.encloses(ui.get_control("locked_upgrade_craft").get_global_rect()) and not is_instance_valid(ui.get_control("upgrade_durability")) and not is_instance_valid(ui.get_control("upgrade_efficiency")),"Unowned recipe shortcut inside safe area: "+str(size_))
    # If reference art is unavailable, the fallback must communicate the
    # same lock and stats; this does not alter any source assets or profile.
    ui._textures[Workshop.R20_SCENE]=null
    ui._textures[Workshop.R21_WORLDS_SCENE]=null
    ui._select_tab("craft")
    ui._select_tool("void")
    check(ui.get_node("SafeCanvas").size==Vector2(480,1040) and is_instance_valid(ui.get_control("craft_lock")) and "Нужна огненно-обсидиановая кирка" in words(ui.get_control("craft_action")),"Fallback: named predecessor lock")
    ui._select_tool("wood")
    ui._select_tab("upgrades")
    check(words(ui.get_control("upgrade_durability"))=="Максимум" and words(ui.get_control("upgrade_efficiency"))=="Максимум" and words(ui.get_control("upgrade_mastery"))=="Максимум" and words(ui.get_control("upgrade_rank_durability"))=="6/6" and words(ui.get_control("upgrade_rank_efficiency"))=="6/6" and words(ui.get_control("max_upgrade_status"))=="Следующая кирка уже создана","Fallback: completed gauges and owned successor status")
    model._state.tools.wood.efficiency_rank=3
    ui.refresh()
    check(words(ui.get_control("upgrade_stat_efficiency"))=="Экономия: 3%","Fallback: same localized percentage")
    ui._select_tab("worlds")
    check("17 м" in words(ui.get_control("world_record_fire")) and "2/128 м" in words(ui.get_control("world_requirement_void_0")),"Fallback: old open world and qualified progress")
    print("Stage 5.4B native workshop: %d/%d"%[total-failed,total])
    quit(1 if failed>0 else 0)
