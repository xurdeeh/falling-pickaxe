extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Isolated actual native R20 Craft source-resolution proof. No save path.
var checks:=0
var failed:=0
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:
        failed+=1
        push_error(what)
func nav_contract(ui:Control,tag:String)->void:
    # User-approved four-column row: preserve exact original icon art,
    # including Worlds grass; only distribute the hit plates/centers.
    var rects:Dictionary={"craft":Rect2(108.875,1451,58,58),"upgrades":Rect2(313.125,1459,53,42),"worlds":Rect2(514.875,1452.5,53,55)}
    var sizes:Dictionary={"craft":Vector2(232,232),"upgrades":Vector2(212,168),"worlds":Vector2(212,220)}
    for id in rects:
        var icon:=ui.get_control("nav_icon_"+id) as TextureRect
        var btn:=ui.get_control("tab_"+id) as Button
        check(is_instance_valid(icon) and icon.texture!=null and icon.texture.get_size()==sizes[id] and icon.texture.resource_path=="res://assets/workshop_ui_glyphs/"+id+".png","actual approved HD menu glyph "+id+" "+tag)
        check(is_instance_valid(icon) and is_instance_valid(btn) and Rect2(icon.position,icon.size)==rects[id] and icon.mouse_filter==Control.MOUSE_FILTER_IGNORE and btn.get_global_rect().encloses(icon.get_global_rect()),"exact menu display/touch geometry "+id+" "+tag)
    var book:=ui.get_control("nav_icon_collection") as TextureRect
    var book_button:=ui.get_control("tab_collection") as Button
    var atlas:=book.texture as AtlasTexture if is_instance_valid(book) else null
    check(atlas!=null and atlas.atlas.resource_path=="res://assets/badges_extra.png" and atlas.region==Rect2(4,330,322,275) and atlas.filter_clip,"same collector book glyph "+tag)
    check(is_instance_valid(book) and is_instance_valid(book_button) and Rect2(book.position,book.size)==Rect2(710.625,1452.5,65,55) and book_button.get_global_rect().encloses(book.get_global_rect()),"exact fourth-column geometry "+tag)
    var grass:=ui.get_control("nav_icon_worlds") as TextureRect
    if not is_instance_valid(grass) or not grass.texture:
        check(false,"actual Worlds grass icon")
        return
    var image:=grass.texture.get_image()
    var inv:=Transform2D(Vector2(93.2,48),Vector2(-93.2,48),Vector2(106,9.6)).affine_inverse()
    var tested:=0
    var bad:=0
    for y in range(101):
        for x in range(212):
            var uv:=inv*Vector2(x+.5,y+.5)
            if uv.x>.04 and uv.x<.96 and uv.y>.04 and uv.y<.96:
                var color:=image.get_pixel(x,y)
                if color.a>200.0/255.0:
                    tested+=1
                    if color.g<color.r or color.g<color.b:bad+=1
    check(tested>6000 and bad==0,"approved Worlds nav top retains green grass "+tag)
func _initialize()->void:
    call_deferred("_main")
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    root.size=Vector2i(880,1787)
    var model=load("res://scripts/progression.gd").new("")
    Fixtures.through(model,"iron",true)
    model._state.selected_tool="iron"
    for id in model.get_resource_defs():model._state.resources[id]=20
    model._state.resources.stone=720
    model._state.resources.gold_ore=250
    var recipe:Dictionary=model.get_tool_defs().gold.recipe
    for key in recipe:model._state.resources[key]=maxi(int(model._state.resources[key]),int(recipe[key]))
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.configure(model)
    ui.get_control("tool_gold").pressed.emit()
    check(ui.get_node("SafeCanvas").size==Vector2(880,1787),"reference canvas uses exact source coordinates")
    check(ui.get_node("SafeCanvas").scale.is_equal_approx(Vector2.ONE),"native 880×1787 reference proof is 1:1")
    nav_contract(ui,"880×1787")
    var hero:Control=ui.get_control("hero")
    check(hero.get("tool_id")=="iron" and ui.get_control("hero_scene").texture.resource_path=="res://assets/workshop_r20/craft_iron_backdrop.png","actual iron-only reference backdrop; not highlighted gold")
    var panel:Control=ui.get_control("craft_panel")
    check(panel.get_global_rect()==Rect2(20,699,842,392),"exact source Craft panel")
    check(ui.get_control("craft_title").horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER and ui.get_control("craft_durability").text==Fixtures.stats_caption(model,"gold"),"R059 centered title and separate real durability")
    check(ui.get_control("inventory_header").get_global_rect()==Rect2(23,1097,565,79),"exact source inventory plaque")
    check(ui.get_control("inventory_slot_0").get_global_rect().position.is_equal_approx(Vector2(45,1181)),"exact source grid origin")
    check(ui.get_control("ingredient_stone").get_global_rect()==Rect2(45,785,150,149),"exact source recipe ingredient frame")
    check(ui.get_control("ingredient_count_stone").text=="%d/%d"%[model._state.resources.stone,recipe.stone] and ui.get_control("ingredient_count_gold_ore").text=="%d/%d"%[model._state.resources.gold_ore,recipe.gold_ore],"actual native recipe quantities")
    # R20.2 exact equal-shape UI-only glyphs at source coordinates. Existing
    # actual item texture identity and dynamic counts remain authoritative.
    var keys:Array=ui._inventory_keys()
    var common_alpha:=PackedByteArray()
    for i in range(14):
        var slot:Control=ui.get_control("inventory_slot_"+str(i))
        var cube:Control
        for child in slot.get_children():
            if child is Control and "display_texture" in child:cube=child
        var mat:String=keys[i]
        var expected:=Rect2(71+114*(i%7),1193 if i<7 else 1304,57,57)
        check(is_instance_valid(cube) and cube.get_global_rect()==expected and cube.display_texture.resource_path=="res://assets/workshop_r202_resources/"+mat+".png","R20.2 uniform native inventory bbox and actual key "+mat)
        if is_instance_valid(cube) and cube.display_texture:
            var im:Image=cube.display_texture.get_image()
            im.convert(Image.FORMAT_RGBA8)
            var alpha:=PackedByteArray()
            var raw:=im.get_data()
            for px in range(3,raw.size(),4):alpha.append(raw[px])
            if i==0:common_alpha=alpha
            check(im.get_size()==Vector2i(116,116) and alpha==common_alpha and cube.tex.resource_path==model.get_resource_defs()[mat].texture,"R20.2 exact common silhouette and original gameplay source "+mat)
    var recipe_alpha:=PackedByteArray()
    for mat in ["stone","gold_ore","red_ore"]:
        var ingredient:Control=ui.get_control("ingredient_"+mat)
        var cube:Control
        for child in ingredient.get_children():
            if child is Control and "display_texture" in child:cube=child
        var expected:=Rect2({"stone":79,"gold_ore":249,"red_ore":413}[mat],800,90,90)
        var glyph_path:String="res://assets/workshop_r202_resources/"+("" if mat=="red_ore" else "recipe/")+mat+".png"
        check(is_instance_valid(cube) and cube.get_global_rect()==expected and cube.display_texture.resource_path==glyph_path,"R20.2 equal recipe cube bbox "+mat)
        if is_instance_valid(cube) and cube.display_texture:
            var im:Image=cube.display_texture.get_image()
            im.convert(Image.FORMAT_RGBA8)
            var alpha:=PackedByteArray()
            var raw:=im.get_data()
            for px in range(3,raw.size(),4):alpha.append(raw[px])
            if mat=="stone":recipe_alpha=alpha
            check(((im.get_size()==Vector2i(116,116) and alpha==common_alpha) if mat=="red_ore" else (im.get_size()==Vector2i(180,180) and alpha==recipe_alpha)) and cube.tex.resource_path==model.get_resource_defs()[mat].texture,"R20.2 recipe silhouette and original gameplay source "+mat)

    check(not ui.get_control("craft_action").disabled and ui.get_control("craft_action").text=="Создать","live affordability")
    check(ui.layout_inside_safe_area(),"all native touch actions inside exact safe area")
    check(not is_instance_valid(ui.get_control("r20_arrow_header_back")) and not is_instance_valid(ui.get_control("back")) and not is_instance_valid(ui.get_control("header_panel")),"approved header/arrow removed")
    var arrows:Dictionary={
        "tool_next":Rect2(793,586,21,33),
        "inventory_prev":Rect2(621,1114,31,45),"inventory_next":Rect2(801,1114,31,45),
        "recipe_arrow":Rect2(576,838,54,38)}
    for id in arrows:
        var glyph:TextureRect=ui.get_control("r20_arrow_"+id)
        check(is_instance_valid(glyph) and glyph.texture.resource_path=="res://assets/workshop_r20/glyphs/"+id+".png" and glyph.get_global_rect()==arrows[id] and glyph.mouse_filter==Control.MOUSE_FILTER_IGNORE,"exact source-native decorative arrow "+id)
    var prev_glyph:TextureRect=ui.get_control("r20_arrow_inventory_prev")
    var next_glyph:TextureRect=ui.get_control("r20_arrow_inventory_next")
    check(is_instance_valid(prev_glyph) and is_instance_valid(next_glyph) and prev_glyph.modulate.r<.8 and next_glyph.modulate==Color.WHITE,"actual disabled/active arrows displayed truthfully")
    ui.get_control("inventory_next").pressed.emit()
    prev_glyph=ui.get_control("r20_arrow_inventory_prev")
    check(ui.page==1 and is_instance_valid(prev_glyph) and prev_glyph.modulate==Color.WHITE,"real page action updates arrow state")
    ui.get_control("inventory_prev").pressed.emit()
    ui.get_control("tool_page").pressed.emit()
    var tool_glyph:TextureRect=ui.get_control("r20_arrow_tool_next")
    check(is_instance_valid(tool_glyph) and tool_glyph.flip_h,"last real tool page arrow uses mirrored source glyph")
    ui.get_control("tool_page").pressed.emit()
    ui.get_control("tool_gold").pressed.emit()

    var before:Dictionary=model.snapshot()
    var intents:Array=[]
    ui.action_requested.connect(func(a,p):intents.append([a,p]))
    ui.get_control("craft_action").pressed.emit()
    check(intents.size()==1 and intents[0][0]=="craft" and intents[0][1].tool_id=="gold" and model.snapshot()==before,"manual live craft intent only")
    var prior:Button=ui.get_control("craft_action")
    ui.get_control("tool_wood").pressed.emit()
    prior.pressed.emit()
    check(intents.size()==1 and ui.get_control("hero").tool_id=="iron","stale button suppressed and recipe never changes equipped hero")
    ui.get_control("tool_gold").pressed.emit()
    model._state.resources.gold_ore=1
    ui.refresh()
    check(ui.get_control("craft_action").disabled and ui.get_control("ingredient_count_gold_ore").text=="1/%d"%recipe.gold_ore,"actual shortage disables action and updates count")
    var pager:Control=ui.get_control("inventory_next")
    check(is_instance_valid(pager) and not pager.get_global_rect().intersects(ui.get_control("inventory_slot_0").get_global_rect()) and not pager.get_global_rect().intersects(ui.get_control("craft_action").get_global_rect()),"expanded pager cannot overlap action or cell")
    for key in ["inventory_prev","inventory_next"]:
        var hit:Control=ui.get_control(key)
        check(not hit.get_global_rect().intersects(ui.get_control("inventory_header").get_global_rect()) and not hit.get_global_rect().intersects(ui.get_control("inventory_page_label").get_global_rect()),"pager hit avoids inert title and actual count")
    ui.set_safe_area(Rect2(0,0,480,1040))
    check(ui.get_node("SafeCanvas").scale.is_equal_approx(Vector2.ONE*(480.0/880.0)),"different viewport uniformly contains source aspect")
    check(ui.layout_inside_safe_area(),"uniform fit preserves actionable safe area")
    root.size=Vector2i(320,694)
    await process_frame
    ui.set_safe_area(Rect2(0,0,320,694))
    check(ui._reference_compact,"R21.2 narrow physical viewport enables compact pager")
    for key in ["inventory_prev","inventory_next"]:
        var hit:Control=ui.get_control(key)
        check(hit.size==Vector2(132,132) and hit.get_global_rect().size.x>=47.99 and hit.get_global_rect().size.y>=47.99,"R21.2 physically 48px pager hit "+key)
        for other in ["inventory_header","inventory_page_label","craft_action","inventory_slot_0","inventory_slot_6"]:
            check(not hit.get_global_rect().intersects(ui.get_control(other).get_global_rect()),"R21.2 compact pager nonoverlap "+key+other)
    check(ui.layout_inside_safe_area(),"R21.2 compact safe area")
    nav_contract(ui,"320×694")
    model._state.selected_tool="wood"
    ui.refresh()
    check(ui.get_control("hero").tool_id=="wood" and ui.get_control("hero_scene").texture.resource_path=="res://assets/workshop_r20/craft_iron_backdrop.png" and ui.get_control("hero").material_texture!=null,"other actual equipped material never displays incorrect exact iron backdrop")
    print("R20 native reference Craft checks: %d/%d"%[checks-failed,checks])
    quit(1 if failed>0 else 0)
