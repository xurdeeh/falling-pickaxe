extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Native UI + real model, in-memory profile, no filesystem player data.
var checks:=0
var failed:=0
func check(condition:bool,label:String)->void:
    checks+=1
    if not condition:
        failed+=1
        push_error(label)
func labels(node:Node)->Array[String]:
    var result:Array[String]=[]
    if node is Label:result.append(node.text)
    for child in node.get_children():result.append_array(labels(child))
    return result
func inventory_geometry(ui:Control,physical_width:int,filter:bool,pager:bool,context:String)->void:
    var header:Control=ui.get_control("inventory_header")
    var body:Control=ui.get_control("inventory_panel")
    var title:Label=ui.get_control("inventory_title")
    if not is_instance_valid(header) or not is_instance_valid(body) or not is_instance_valid(title):
        check(false,"inventory nodes exist "+context)
        return
    var h:=header.get_global_rect()
    var b:=body.get_global_rect()
    var fit_scale:float=ui.get_node("SafeCanvas").scale.x
    check(absf(h.position.x-b.position.x)<=fit_scale+.01 and is_equal_approx(header.size.x,(477.0 if ui._reference_compact else 565.0) if pager else 836.0) and b.grow(.01).encloses(h) and not header is Panel,"R22 actual reference left plaque title "+context)
    var font:Font=title.get_theme_font("font")
    var fs:int=title.get_theme_font_size("font_size")
    check(h.grow(.5).encloses(title.get_global_rect()) and title.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER and font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x<=title.size.x and font.get_height(fs)<=title.size.y,"title fits native plaque "+context)
    var point:=header.get_global_transform_with_canvas()*(header.size*.5)
    check(not header is Button and header.mouse_filter==Control.MOUSE_FILTER_IGNORE and ui._button_at(point)==null,"title has no click target "+context)
    if not pager:
        var right_point:=header.get_global_transform_with_canvas()*Vector2(header.size.x-30,header.size.y*.5)
        check(absf(title.get_global_rect().get_center().x-h.get_center().x)<.05 and ui._button_at(right_point)==null and not is_instance_valid(ui.get_control("inventory_pager")),"single full plaque centered and no old right hit "+context)
    var old_page:int=ui.page
    var down:=InputEventScreenTouch.new();down.index=8;down.position=point;down.pressed=true
    var up:=InputEventScreenTouch.new();up.index=8;up.position=point;up.pressed=false
    ui._input(down);ui._input(up)
    check(ui.page==old_page,"title touch cannot change page "+context)
    var controls:Array[Rect2]=[]
    for key in ["inventory_mode","inventory_prev","inventory_next"]:
        var control:Control=ui.get_control(key)
        var should_exist:bool=false if key=="inventory_mode" else pager
        check(is_instance_valid(control)==should_exist,"correct native inventory action presence "+key+" "+context)
        if not is_instance_valid(control):continue
        var r:=control.get_global_rect()
        check(not r.intersects(h),"title/real control never overlap "+key+" "+context)
        check(control.size.x>=72 and control.size.y>=72,"at least 48dp at 320px native control "+key+" "+context)
        if physical_width==320:
            check(r.size.x*320.0/480.0>=47.5 and r.size.y*320.0/480.0>=47.5,"actual 320px touch target "+key+" "+context)
        for previous in controls:check(not previous.intersects(r),"inventory controls mutually disjoint "+context)
        controls.append(r)
    var indicator:Control=ui.get_control("inventory_page_label")
    check(is_instance_valid(indicator)==pager,"real page indicator only when paging "+context)
    if is_instance_valid(indicator):
        var r:=indicator.get_global_rect()
        var pager_group:Control=ui.get_control("inventory_pager")
        check(is_instance_valid(pager_group) and pager_group.get_global_rect().grow(.5).encloses(r) and not r.grow(-.01).intersects(h) and r.position.x>h.end.x,"grouped right pager and count "+context)
        for previous in controls:check(not previous.grow(-.01).intersects(r),"page count clear of controls "+context)
    check(title.text=="Инвентарь" and not is_instance_valid(ui.get_control("inventory_mode")),"single inventory title no loot filter even with last-run data "+context)
    var first:Rect2=ui.get_control("inventory_slot_0").get_global_rect()
    var last:Rect2=ui.get_control("inventory_slot_6" if ui.active_tab=="craft" and ui.highlighted_tool==ui.model.snapshot().selected_tool and ui._inventory_keys().size()<=7 else "inventory_slot_13").get_global_rect()
    check(absf(first.position.x-b.position.x-(b.end.x-last.end.x))<=6.0*fit_scale+.01 and b.grow(.01).encloses(first) and b.grow(.01).encloses(last),"approved reference grid inside body with bounded inset "+context)
    for previous in controls:check(not previous.intersects(first) and not previous.intersects(last),"controls clear of inventory grid "+context)
    for key in ["craft_action","upgrade_durability","upgrade_efficiency","world_ordinary","world_fire","world_void"]:
        var action:Control=ui.get_control(key)
        if is_instance_valid(action):
            for hit in controls:check(not hit.intersects(action.get_global_rect()),"compact pager clear of existing action "+context)
    check(ui.layout_inside_safe_area(),"native layout stays in safe area "+context)
func _initialize()->void:
    call_deferred("_main")
func _main()->void:
    var model=load("res://scripts/progression.gd").new("")
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    ui.configure(model)
    await process_frame
    check(ui._inventory_keys().is_empty(),"fresh profile empty")
    inventory_geometry(ui,480,false,false,"empty 480")
    check(not is_instance_valid(ui.get_control("craft_action")) and is_instance_valid(ui.get_control("equipped_stats")),"wood initial equipped")
    check(ui.get_control("hero").get("tool_id")=="wood","actual equipped hero wood")
    check(is_instance_valid(ui.get_control("tool_page")),"real tool pager present")
    ui.get_control("tool_page").pressed.emit()
    var netherite:Button=ui.get_control("tool_netherite")
    check(is_instance_valid(netherite),"real netherite slot present")
    if is_instance_valid(netherite):
        netherite.pressed.emit()
        var defs:Dictionary=model.get_tool_defs()
        check(ui.highlighted_tool=="netherite","real netherite previewable")
        check(ui.get_control("hero").get("tool_id")=="wood","locked preview leaves hero unchanged")
        check(ui.get_control("craft_action").disabled,"netherite prerequisites respected")
        check(ui._tool_path("netherite")==String(defs.netherite.texture),"netherite texture from model")
        var strings:=labels(ui)
        for material in defs.netherite.recipe:
            var required:=int(defs.netherite.recipe[material])
            var have:=int(model.snapshot().resources[material])
            check(strings.has("%d/%d"%[have,required]),"real netherite recipe count "+String(material))
    ui.get_control("tool_page").pressed.emit()
    ui.get_control("tool_stone").pressed.emit()
    check(ui.get_control("craft_action").disabled,"stone requires resources")
    Fixtures.max_existing(model,"wood")
    var stone_price:Dictionary=model.get_tool_defs().stone.recipe
    var run:Dictionary=model.begin_run()
    check(Fixtures.record_cost(model,run.token,stone_price),"earned entire current stone craft recipe")
    check(model.finish_run(26,false,run.token),"test-only banked stone recipe")
    ui.configure(model,model.latest_loot)
    inventory_geometry(ui,480,true,false,"filter only 480")
    var single_page_profile:Dictionary=model.snapshot()
    for tab in ["upgrades","worlds","craft"]:
        ui.get_control("tab_"+tab).pressed.emit()
        if tab=="worlds":
            check(not is_instance_valid(ui.get_control("inventory_panel")),"Worlds omits even single-page inventory")
        else:
            inventory_geometry(ui,480,true,false,"shared single page "+tab)
    check(model.snapshot()==single_page_profile,"single page shared tabs and inert title preserve profile")
    ui.get_control("tool_stone").pressed.emit()
    check(not ui.get_control("craft_action").disabled,"real affordability shown")
    # Same contract used by production core handler.
    ui.action_requested.connect(func(action,payload):
        match action:
            "craft":model.craft(payload.tool_id)
            "equip":model.equip(payload.tool_id)
            "upgrade":model.upgrade(payload.tool_id,payload.kind)
            "select_world":model.select_world(payload.world_id)
        ui.refresh()
        ui.set_notice(model.last_error)
    )
    ui.get_control("craft_action").pressed.emit()
    check(model.snapshot().resources.stone==0 and model.snapshot().tools.stone.owned,"manual craft exact debit")
    check(ui.get_control("hero").get("tool_id")=="wood","crafted but unequipped stone leaves hero unchanged")
    check(ui.get_control("craft_action").text=="Экипировать","own state reflected")
    check(not is_instance_valid(ui.get_control("ingredient_stone")) and not is_instance_valid(ui.get_control("ingredient_count_stone")) and not is_instance_valid(ui.get_control("r20_arrow_recipe_arrow")),"permanent craft hides obsolete recipe immediately, even stock zero")
    check(absf(ui.get_control("recipe_result").position.x+ui.get_control("recipe_result").size.x*.5-440.0)<.05,"owned reference result centered")
    var owned_profile:Dictionary=model.snapshot()
    ui.get_control("tool_wood").pressed.emit()
    ui.get_control("tool_stone").pressed.emit()
    check(model.snapshot()==owned_profile and not labels(ui).has("0/%d"%int(stone_price.stone)) and ui.get_control("craft_action").text=="Экипировать","reselect owned unequipped stone without cost or debit")
    ui.get_control("craft_action").pressed.emit()
    check(model.snapshot().resources==owned_profile.resources,"actual equip never charges again")
    check(model.snapshot().selected_tool=="stone","manual equip")
    check(ui.get_control("hero").get("tool_id")=="stone","actual equip updates hero")
    check(ui.get_control("hero").get("source_texture")==ui._texture(String(model.get_tool_defs().stone.texture)),"equipped hero uses exact model texture")
    check(not is_instance_valid(ui.get_control("craft_action")) and is_instance_valid(ui.get_control("equipped_stats")),"selected state reflected")
    ui.get_control("tool_wood").pressed.emit()
    ui.get_control("tool_stone").pressed.emit()
    check(is_instance_valid(ui.get_control("equipped_stats")) and not labels(ui).has("0/%d"%int(stone_price.stone)) and not is_instance_valid(ui.get_control("r20_arrow_recipe_arrow")),"equipped reselect also hides old cost")
    # Explicitly exercise supported non-reference path with a missing scene
    # cache entry only; original actual resources, profile, and art unchanged.
    var scene_path:String=ui.R20_SCENE
    var exact_scene:Texture2D=ui._texture(scene_path)
    ui._textures[scene_path]=null
    ui.refresh()
    check(not is_instance_valid(ui.get_control("ingredient_stone")) and not labels(ui).has("0/%d"%int(stone_price.stone)) and not labels(ui).has("➜"),"fallback owned tool hides obsolete cost and arrow")
    check(is_instance_valid(ui.get_control("equipped_stats")) and not is_instance_valid(ui.get_control("recipe_result")),"fallback equipped stats replace duplicate")
    ui.get_control("tool_copper").pressed.emit()
    check(model.get_tool_defs().copper.recipe.keys().all(func(k):return is_instance_valid(ui.get_control("ingredient_count_"+k))) and labels(ui).has("➜"),"fallback locked tool keeps real recipe")
    ui._textures[scene_path]=exact_scene
    ui.refresh()
    ui.get_control("tool_stone").pressed.emit()
    ui.get_control("tab_upgrades").pressed.emit()
    check(ui.get_control("upgrade_durability").disabled,"upgrade insufficient")
    var cost:Dictionary=model.get_upgrade_cost("stone","durability")
    var cost_key:String=cost.keys()[0]
    var cost_red:Label=ui.get_control("upgrade_cost_durability_"+cost_key)
    check(is_instance_valid(cost_red) and cost_red.text=="0/%d"%cost[cost_key] and cost_red.get_theme_color("font_color")==Color("#f07878"),"real upgrade shortage red")
    run=model.begin_run()
    check(Fixtures.record_cost(model,run.token,cost),"ledger exact upgrade recipe")
    check(model.finish_run(28,false,run.token),"test-only banked rank price")
    ui.refresh()
    check(not ui.get_control("upgrade_durability").disabled,"upgrade exact price available")
    var cost_green:Label=ui.get_control("upgrade_cost_durability_"+cost_key)
    check(is_instance_valid(cost_green) and cost_green.text=="%d/%d"%[cost[cost_key],cost[cost_key]] and cost_green.get_theme_color("font_color")==Color("#b0e65f"),"real upgrade affordability green")
    ui.get_control("upgrade_durability").pressed.emit()
    check(model.snapshot().tools.stone.durability_rank==1 and model.snapshot().resources.stone==0,"upgrade exact atomic debit")
    check(model.get_tool_stats("stone").hp==floori(float(model.get_tool_defs().stone.hp)*1.01),"upgrade HP from real model")
    ui.get_control("tab_worlds").pressed.emit()
    check(ui.get_control("world_fire").disabled and ui.get_control("world_void").disabled,"locked worlds reflect model")
    for safe in [Rect2(0,0,480,1040),Rect2(24,60,432,920)]:
        ui.set_safe_area(safe)
        for id in ["fire","void"]:
            var card:Button=ui.get_control("world_"+id)
            var world:Dictionary=model.get_world_defs()[id]
            var expected:=["%s · 0/%d м"%[model.get_world_defs()[world.requires_world].name,world.depth_required],"Кирка на старте: "+String(model.get_tool_defs()[world.requires_tool].name)]
            var found:Array[Label]=[]
            for index in range(2):
                var child:Label=ui.get_control("world_requirement_"+id+"_"+str(index))
                if is_instance_valid(child) and expected.has(child.text.replace("\n"," ")):
                    found.append(child)
                    var font:Font=child.get_theme_font("font")
                    var fs:int=child.get_theme_font_size("font_size")
                    check(font.get_multiline_string_size(child.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x<=child.size.x-1,"requirement width fits "+id)
                    check(font.get_height(fs)*child.get_line_count()<=child.size.y,"requirement height fits "+id)
                    check(card.get_global_rect().grow(.01).encloses(child.get_global_rect()),"requirement within actual card "+id)
            check(found.size()==2,"both separate native requirement lines "+id)
            if found.size()==2:
                check(not found[0].get_global_rect().intersects(found[1].get_global_rect()),"requirement lines do not overlap "+id)
    for safe in [Rect2(0,0,480,1040),Rect2(12,40,456,950),Rect2(4,75,472,890)]:
        ui.set_safe_area(safe)
        for tab in ["craft","upgrades","worlds"]:
            ui.get_control("tab_"+tab).pressed.emit()
            check(ui.layout_inside_safe_area(),"safe viewport "+tab+" "+str(safe))
    # Resize the actual window override to small portrait: canvas logical
    # size is held by existing project setting, not raw physical pixels.
    root.size=Vector2i(320,694)
    await process_frame
    ui.set_safe_area(Rect2(0,0,480,1040))
    ui.get_control("tab_craft").pressed.emit()
    check(ui.layout_inside_safe_area(),"320px portrait craft retains fit")
    var seen:Dictionary={}
    for i in range(2):
        for id in ["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]:
            var b:Button=ui.get_control("tool_"+id)
            if not is_instance_valid(b):continue
            seen[id]=true
            check(b.get_global_rect().size.x*320.0/480.0>=47.5 and b.get_global_rect().size.y*320.0/480.0>=47.5,"320dp 48+ target "+id)
        var page_button:Button=ui.get_control("tool_page")
        check(page_button.get_global_rect().size.x*320.0/480.0>=47.5 and page_button.get_global_rect().size.y*320.0/480.0>=47.5,"320dp 48+ pager")
        page_button.pressed.emit()
    check(seen.size()==9,"all 9 real tools reachable at small portrait")
    var previous:Dictionary=model.snapshot()
    ui.get_control("tool_page").pressed.emit()
    ui.get_control("tool_void").pressed.emit()
    ui.refresh()
    check(is_instance_valid(ui.get_control("tool_void")) and ui.highlighted_tool=="void","selected page retained during model refresh")
    check(model.snapshot()==previous,"navigation never grants resources or equips")
    ui.get_control("tool_page").pressed.emit()
    # Long portrait and inset contexts preserve the logical design.
    for resolution in [Vector2i(720,1560),Vector2i(720,1600)]:
        root.size=resolution
        await process_frame
        ui.set_safe_area(Rect2(10,38,460,952))
        check(ui.layout_inside_safe_area(),"long portrait safe fit "+str(resolution))
        ui.get_control("tool_page").pressed.emit()
        check(ui.layout_inside_safe_area(),"late tool page safe fit "+str(resolution))
        ui.get_control("tool_page").pressed.emit()
    ui.set_safe_area(Rect2(0,0,480,1040))
    # Real model fixture banks one of each registered material only for
    # verifying inventory rendering/pagination; no production resource grants.
    model._state.resources.tnt=27
    var expected:Array=model.snapshot().resources.keys()
    expected.erase("tnt")
    run=model.begin_run()
    var before_special:Dictionary=model.get_run_loot()
    check(not model.record_block("tnt",run.token) and not model.record_block("anvil",run.token) and not model.record_block("workbench",run.token) and model.get_run_loot()==before_special,"specials cannot be recorded as loot")
    for id in expected:check(model.record_block(id,run.token),"inventory accepts "+id)
    check(model.finish_run(1,false,run.token),"fixture bank all 50 collectible resource IDs")
    ui.configure(model,model.latest_loot)
    check(ui._inventory_keys()==expected and ui._inventory_keys().size()==50 and not ui._inventory_keys().has("tnt"),"50 owned resource types visible in unchanged order")
    check(model.snapshot().resources.size()==51 and model.snapshot().resources.tnt==27 and not model.latest_loot.has("tnt"),"hidden legacy TNT survives bank without new collectible award")
    var inventory_before:Dictionary=model.snapshot()
    for resolution in [Vector2i(480,1040),Vector2i(320,694),Vector2i(720,1600)]:
        root.size=resolution
        await process_frame
        ui.set_safe_area(Rect2(0,0,480,1040))
        inventory_geometry(ui,resolution.x,true,true,"filter+pager "+str(resolution))
        if resolution.x==720:
            ui.set_safe_area(Rect2(10,38,460,952))
            inventory_geometry(ui,resolution.x,true,true,"filter+pager inset "+str(resolution))
    ui.set_safe_area(Rect2(0,0,480,1040))
    ui.configure(model,{})
    inventory_geometry(ui,720,false,true,"pager only")
    ui.configure(model,model.latest_loot)
    check(model.snapshot()==inventory_before,"inventory layout, resizing and title taps never mutate model")
    check(ui._visible_inventory()==model.snapshot().resources and ui.latest_loot==model.latest_loot,"real credited last-run tally retained while common inventory displays actual stock")
    var mixed=load("res://scripts/progression.gd").new("")
    var copper_price:Dictionary=mixed.get_tool_defs().copper.recipe
    var first_mat:String=copper_price.keys()[0];var second_mat:String=copper_price.keys()[1]
    var mixed_run:Dictionary=mixed.begin_run()
    for i in range(copper_price[first_mat]):mixed.record_block(first_mat,mixed_run.token)
    check(mixed.finish_run(1,false,mixed_run.token),"mixed affordability fixture banks exact stone")
    ui.configure(mixed,mixed.latest_loot)
    ui.get_control("tool_copper").pressed.emit()
    var enough_recipe:Label=ui.get_control("ingredient_count_"+first_mat)
    var insufficient_recipe:Label=ui.get_control("ingredient_count_"+second_mat)
    check(is_instance_valid(enough_recipe) and enough_recipe.text=="%d/%d"%[copper_price[first_mat],copper_price[first_mat]] and enough_recipe.get_theme_color("font_color")==Color("#b0e65f"),"mixed recipe sufficient resource independent of other shortage")
    check(is_instance_valid(insufficient_recipe) and insufficient_recipe.text=="0/%d"%copper_price[second_mat] and insufficient_recipe.get_theme_color("font_color")==Color("#f07878"),"mixed recipe shortage independent per-resource")
    check(ui.get_control("craft_action").disabled,"real mixed recipe and missing prerequisite cannot craft")
    check(ui.get_control("craft_action").text=="Нужна каменная кирка\nПрочность 0/6 · Эфф. 0/6 · Мастерство 0/6" and is_instance_valid(ui.get_control("craft_lock")),"actual unmet predecessor shown inside disabled CTA")
    check(is_instance_valid(ui.get_control("craft_title")) and ui.get_control("craft_title").horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER and ui.get_control("craft_durability").text==Fixtures.stats_caption(mixed,"copper"),"centered title and truthful durability")
    ui.configure(model,model.latest_loot)

    for i in range(3):
        check(not ui.get_control("inventory_next").disabled,"inventory forward page "+str(i))
        ui.get_control("inventory_next").pressed.emit()
    check(ui.page==3 and ui.get_control("inventory_next").disabled,"50 inventory items use four pages")
    for i in range(3):ui.get_control("inventory_prev").pressed.emit()
    check(ui.page==0 and ui.get_control("inventory_prev").disabled,"inventory pagination clamps at first page")
    print("Stage5 Workshop model: ",checks-failed,"/",checks)
    ui.queue_free(); await process_frame
    quit(1 if failed>0 else 0)
