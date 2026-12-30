extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Real-model source-resolution Upgrades/Worlds visual proof fixture. No save.
var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func _initialize()->void:
    call_deferred("_main")
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    root.size=Vector2i(880,1787)
    var model=load("res://scripts/progression.gd").new("")
    Fixtures.through(model,"iron")
    model._state.selected_tool="iron"
    for id in model.get_resource_defs():model._state.resources[id]=20
    model._state.resources.stone=720
    model._state.tools.iron.efficiency_rank=1
    var durability:Dictionary=model.get_upgrade_cost("iron","durability")
    var efficiency:Dictionary=model.get_upgrade_cost("iron","efficiency")
    # Keep every previously visible material visible; fund one branch
    # precisely and leave the other short on a real ingredient.
    for k in efficiency:model._state.resources[k]=1
    for k in durability:model._state.resources[k]=durability[k]
    # Independent rare ingredient budget is intentionally insufficient for E2.
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.configure(model)
    ui.get_control("tool_gold").pressed.emit()
    var shared_keys:=["inventory_panel","inventory_header","inventory_slot_0","inventory_slot_13","tab_craft","tab_upgrades","tab_worlds","play"]
    var initial:Dictionary={}
    for key in shared_keys:initial[key]=ui.get_control(key).get_global_rect()
    check(not is_instance_valid(ui.get_control("header_panel")) and not is_instance_valid(ui.get_control("back")),"Craft header removed")
    var scene=ui.get_control("hero_scene").texture
    var baseline:Dictionary=model.snapshot()
    var intents:Array=[]
    ui.action_requested.connect(func(a,p):intents.append([a,p]))
    ui.get_control("tab_upgrades").pressed.emit()
    ui.get_control("tool_iron").pressed.emit()
    check(ui.get_node("SafeCanvas").size==Vector2(880,1787) and ui.get_node("SafeCanvas").scale==Vector2.ONE,"Upgrades exact source viewport")
    check(ui.get_control("hero").tool_id=="iron" and ui.get_control("hero_scene").texture==scene,"Upgrades preserves actual equipped iron scene")
    check(not is_instance_valid(ui.get_control("header_panel")) and not is_instance_valid(ui.get_control("back")),"Upgrades header removed")
    for key in shared_keys:check(ui.get_control(key).get_global_rect()==initial[key],"Upgrades shared source geometry "+key)
    for kind in ["durability","efficiency","mastery"]:
        var price:Dictionary=model.get_upgrade_cost("iron",kind)
        for k in price:check(ui.get_control("upgrade_cost_"+kind+"_"+k).text=="%d/%d"%[model._state.resources[k],price[k]],"exact current "+kind+" cost "+k)
    check(not ui.get_control("upgrade_durability").disabled and ui.get_control("upgrade_efficiency").disabled,"actual enabled and disabled upgrades")
    for kind in ["durability","efficiency","mastery"]:
        var heading:Label=ui.get_control("upgrade_title_"+kind)
        var rank:Label=ui.get_control("upgrade_rank_"+kind)
        var stat:Label=ui.get_control("upgrade_stat_"+kind)
        check(is_instance_valid(heading) and heading.text=={"durability":"Прочность","efficiency":"Эффективность","mastery":"Мастерство"}[kind] and is_instance_valid(rank) and rank.text==("1/6" if kind=="efficiency" else "0/6") and rank.get_theme_font_size("font_size")>=33,"distinct upgrade heading and actual rank "+kind)
        if is_instance_valid(heading) and is_instance_valid(rank):
            check(not heading.get_global_rect().intersects(rank.get_global_rect()) and stat.get_global_rect().position.y>heading.get_global_rect().position.y and stat.get_theme_font_size("font_size")>=28 and stat.get_theme_font_size("font_size")<heading.get_theme_font_size("font_size"),"R21.1 clear primary/secondary hierarchy "+kind)
        var price:Dictionary=model.get_upgrade_cost("iron",kind)
        var rects:Array[Rect2]=[]
        for mat in price:
            var chip:Control=ui.get_control("upgrade_cost_chip_"+kind+"_"+mat)
            check(is_instance_valid(chip),"real ingredient chip "+kind+mat)
            if not is_instance_valid(chip):continue
            for other in rects:check(not chip.get_global_rect().intersects(other),"separately spaced real resource chips "+kind)
            rects.append(chip.get_global_rect())
            var glyph:Control=ui.get_control("upgrade_glyph_"+kind+"_"+mat)
            var amount:Label=ui.get_control("upgrade_cost_"+kind+"_"+mat)
            check(glyph.size==Vector2(46,46) and not glyph.get_global_rect().intersects(amount.get_global_rect()),"R21.2 larger resource glyph without overlap "+kind+mat)
            check(chip.get_global_rect().position.y>=stat.get_global_rect().end.y and not chip.get_global_rect().intersects(ui.get_control("upgrade_"+kind).get_global_rect()),"R21.1 no stat/cost/button overlap "+kind)
    check(is_instance_valid(ui.get_control("upgrade_section_divider")),"R21.1 distinct rows via subtle divider")

    ui.get_control("upgrade_efficiency").pressed.emit()
    check(intents.is_empty() and model.snapshot()==baseline,"insufficient upgrade cannot purchase")
    var old_btn:Button=ui.get_control("upgrade_durability")
    old_btn.pressed.emit()
    check(intents.size()==1 and intents[0][0]=="upgrade" and intents[0][1].tool_id=="iron" and intents[0][1].kind=="durability" and model.snapshot()==baseline,"real explicit upgrade intent only")
    ui.get_control("tab_worlds").pressed.emit()
    old_btn.pressed.emit()
    check(intents.size()==1,"stale upgrade cannot purchase across tabs")
    check(ui.get_node("SafeCanvas").size==Vector2(880,1787) and not is_instance_valid(ui.get_control("hero")) and not is_instance_valid(ui.get_control("hero_scene")),"Worlds exact source and no equipped iron prop")
    check(not is_instance_valid(ui.get_control("header_panel")) and not is_instance_valid(ui.get_control("back")),"Worlds header removed")
    for key in shared_keys:
        if key.begins_with("inventory_"):check(not is_instance_valid(ui.get_control(key)),"no inventory on Worlds "+key)
        else:check(ui.get_control(key).get_global_rect()==initial[key],"Worlds shared source geometry "+key)
    var panorama:Control=ui.get_control("world_panorama")
    var panorama_texture:TextureRect=ui.get_control("world_panorama_texture")
    var expected:=Rect2(20,66,840,416)
    check(is_instance_valid(panorama) and panorama.get_global_rect().is_equal_approx(expected),"larger Worlds panorama")
    var scenic:=panorama_texture.texture as AtlasTexture
    check(is_instance_valid(panorama_texture) and scenic!=null and scenic.atlas.resource_path==model.get_world_defs().ordinary.texture and scenic.region.is_equal_approx(Rect2(0,scenic.atlas.get_height()*125.0/1846.0,scenic.atlas.get_width(),scenic.atlas.get_width()*384.0/808.0)) and scenic.filter_clip and panorama_texture.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_COVERED,"actual approved scenic panorama crop/texture")
    check(ui.get_control("world_ordinary").disabled and ui.get_control("world_fire").disabled and ui.get_control("world_void").disabled,"active and locked worlds disabled truthfully")
    ui.get_control("world_fire").pressed.emit()
    check(intents.size()==1 and model.snapshot()==baseline,"locked world cannot switch or purchase")
    Fixtures.through(model,"diamond");model.equip("diamond")
    var run:Dictionary=model.begin_run();check(model.finish_run(96,false,run.token),"unlock fire via permanent qualified record")
    model.equip("iron")
    ui.refresh()
    check(not ui.get_control("world_fire").disabled,"actually unlocked world enabled")
    var before:Dictionary=model.snapshot()
    ui.get_control("world_fire").pressed.emit()
    check(intents.size()==2 and intents[1][0]=="select_world" and intents[1][1].world_id=="fire" and model.snapshot()==before,"world selection intent only, no purchase or resources")
    Fixtures.through(model,"fire");model.equip("fire");model.select_world("fire")
    run=model.begin_run();check(model.finish_run(128,false,run.token),"unlock void via permanent qualified record")
    model.equip("iron");model.select_world("ordinary")
    ui.refresh()
    for key in ["inventory_prev","inventory_next"]:
        var void_button:Button=ui.get_control("world_void")
        var pager_button:Button=ui.get_control(key)
        check(not void_button.disabled and not is_instance_valid(pager_button) and ui._button_at(void_button.get_global_rect().get_center())==void_button,"unlocked Void card without pager "+key)
    ui.get_control("tab_craft").pressed.emit()
    ui.get_control("tool_gold").pressed.emit()
    check(ui.get_control("hero_scene").texture==scene,"return Craft preserves approved literal scene")
    for key in shared_keys:check(ui.get_control(key).get_global_rect()==initial[key],"return Craft shared source geometry "+key)
    model._state.selected_tool="wood"
    ui.refresh()
    check(ui.get_control("hero").tool_id=="wood" and ui.get_node("SafeCanvas").size==Vector2(880,1787) and ui.get_control("hero").material_texture!=null,"other tiers use truthful reference scene material")
    print("R21 native reference tabs checks: %d/%d"%[total-failed,total])
    quit(1 if failed>0 else 0)
