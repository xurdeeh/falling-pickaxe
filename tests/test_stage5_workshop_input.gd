extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Regression: real Game scene, actual viewport touch dispatch, isolated in-memory save.
# No model actions via emits except fixture setup of resources, and no UI coordinates
# duplicated: all hit locations are centers of actual native controls.
var tests:=0
var failures:=0
func check(ok:bool,label:String)->void:
    tests+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func contact(pos:Vector2,index:int,pressed:bool)->void:
    var e:=InputEventScreenTouch.new();e.position=pos;e.index=index;e.pressed=pressed
    root.push_input(e,true)
func tap(pos:Vector2,index:int=0)->void:
    contact(pos,index,true);contact(pos,index,false)
func center(ui:Control,key:String)->Vector2:
    var c:Control=ui.get_control(key)
    return c.get_global_transform_with_canvas()* (c.size*0.5)
func hero_path(ui:Control)->String:
    # The texture used by the actual draw node, not merely a model title.
    var hero:Control=ui.get_control("hero")
    if not is_instance_valid(hero):return ""
    var scene:Control=ui.get_control("hero_scene")
    var overlay:Control=ui.get_control("hero_material")
    if not is_instance_valid(scene) or scene.texture!=hero.tabletop_scene_texture:return ""
    if scene.texture.resource_path!="res://assets/workshop_r20/craft_iron_backdrop.png":return ""
    if hero.tool_id=="iron":
        if is_instance_valid(overlay) or hero.material_texture!=null:return ""
    else:
        if not is_instance_valid(overlay) or overlay.texture!=hero.material_texture:return ""
        if hero.material_rect!=Rect2(300,255,307,210):return ""
    for p in hero.get_property_list():
        if p.name in ["source_texture","tex","texture"]:
            var t=hero.get(p.name)
            if t is Texture2D:return t.resource_path
    return ""
func run()->void:
    var s=load("res://game.tscn").instantiate();s.start_in_menu=false
    s.progress_path=""
    root.add_child(s);await process_frame
    # In-memory profile fixture: make the stone craft action genuinely enabled.
    Fixtures.max_existing(s.progression,"wood")
    var stone_price:Dictionary=s.progression.get_tool_defs().stone.recipe
    var r:Dictionary=s.progression.begin_run()
    check(Fixtures.record_cost(s.progression,r.token,stone_price),"earned entire current stone craft recipe")
    check(s.progression.finish_run(23,false,r.token),"fixture earns exact crafting resources")
    tap(s.front.workshop_rect(s.mobile.safe_area).get_center());await process_frame
    check(s.workshop_open() and s.mode==s.READY,"real viewport touch opens Workshop without dropping")
    var ui:Control=s.workshop
    var defs:Dictionary=s.progression.get_tool_defs()
    var wood_path:String=defs.wood.texture
    var stone_path:String=defs.stone.texture
    check(hero_path(ui)==wood_path,"hero uses actual equipped wood texture initially")
    var wood_material:Texture2D=ui.get_control("hero").material_texture
    var scene_texture:Texture2D=ui.get_control("hero").tabletop_scene_texture
    check(is_instance_valid(wood_material) and ui._reference_materials.build_count==1,"initial wood local material cached once")
    var before_page:Dictionary=s.progression.snapshot()
    var pager:Control=ui.get_control("tool_page")
    check(is_instance_valid(pager),"single row has actual tool pager")
    if is_instance_valid(pager):
        var first:Control=ui.get_control("tool_wood")
        check(is_instance_valid(first) and not is_instance_valid(ui.get_control("tool_void")),"first page shows first five only")
        contact(center(ui,"tool_page"),0,true);contact(center(ui,"tool_page"),0,false);await process_frame
        check(ui.highlighted_tool=="diamond" and is_instance_valid(ui.get_control("tool_void")) and not is_instance_valid(ui.get_control("tool_wood")),"second page actual touch reveals all late tools")
        check(s.progression.snapshot()==before_page,"page touch changes only preview, no equip, cost or reward")
        check(hero_path(ui)==wood_path,"equipped hero stays wood while page previews diamond")
        check(ui.get_control("hero").material_texture==wood_material and ui.get_control("hero").tabletop_scene_texture==scene_texture,"actual render reuses same wood patch and exact scene when paging")
        tap(center(ui,"tool_void"));await process_frame
        check(ui.highlighted_tool=="void" and ui.get_control("craft_action").disabled,"late locked tool preview remains selectable but not craftable")
        check(s.progression.snapshot()==before_page,"locked preview never mutates profile")
        check(hero_path(ui)==wood_path,"equipped hero stays wood while void preview is locked")
        tap(center(ui,"tool_page"));await process_frame
        check(ui.highlighted_tool=="wood" and is_instance_valid(ui.get_control("tool_wood")) and not is_instance_valid(ui.get_control("tool_void")),"pager wraps to first five, visible selection")
        check(s.progression.snapshot()==before_page,"page wrap never mutates profile")
        check(hero_path(ui)==wood_path,"equipped hero stays wood when pager wraps")
    tap(center(ui,"tool_stone"));await process_frame
    check(ui.highlighted_tool=="stone" and not ui.get_control("craft_action").disabled,"stone pick and real craft enabled")
    check(hero_path(ui)==wood_path,"equipped hero stays wood while craftable stone highlighted")
    var old:Vector2=center(ui,"craft_action")
    contact(old,0,true)
    ui.set_safe_area(Rect2(10,36,460,966))
    var new:Vector2=center(ui,"craft_action")
    contact(new,1,true);contact(new,1,false);contact(old,0,false);await process_frame
    check(s.progression.snapshot().resources.stone==int(stone_price.stone) and not s.progression.snapshot().tools.stone.owned,"inset changes with a held finger quarantine entire contact sequence")
    tap(center(ui,"craft_action"));await process_frame
    check(s.progression.snapshot().resources.stone==0 and s.progression.snapshot().tools.stone.owned,"fresh actual touch crafts once and debits exact price")
    check(s.progression.snapshot().selected_tool=="wood" and hero_path(ui)==wood_path,"craft owned stone does not change equipped hero")
    check(ui.get_control("hero").material_texture==wood_material and ui._reference_materials.build_count==1,"craft without equip reuses original wood patch")
    tap(center(ui,"craft_action"));await process_frame
    check(s.progression.snapshot().selected_tool=="stone","fresh actual touch equips owned tool")
    check(hero_path(ui)==stone_path,"only actual equip changes hero texture to stone")
    var stone_material:Texture2D=ui.get_control("hero").material_texture
    check(is_instance_valid(stone_material) and stone_material!=wood_material and ui._reference_materials.build_count==2,"equip produces exactly one distinct material patch")
    check(ui.get_control("hero").tabletop_scene_texture==scene_texture,"equip preserves exact approved tabletop scene geometry")
    tap(center(ui,"tab_upgrades"));await process_frame
    check(ui.active_tab=="upgrades" and ui.get_control("upgrade_durability").disabled,"touch navigates upgrades and affordability preserved")
    check(hero_path(ui)==stone_path,"equipped hero retained in upgrades")
    tap(center(ui,"tab_worlds"));await process_frame
    check(ui.active_tab=="worlds" and ui.get_control("world_fire").disabled,"touch navigates locked worlds")
    tap(center(ui,"world_fire"));await process_frame
    check(s.progression.snapshot().selected_world=="ordinary","disabled world never selected")
    tap(center(ui,"tab_craft"));await process_frame
    check(ui.active_tab=="craft" and ui.layout_inside_safe_area(),"screen tap restores craft inside safe area")
    check(hero_path(ui)==stone_path,"return from worlds restores actual equipped stone hero")
    check(ui.get_control("hero").material_texture==stone_material and ui._reference_materials.build_count==2,"tabs/rebuild restore exact equipped material and stable cache")
    tap(center(ui,"tool_wood"));await process_frame
    check(ui.highlighted_tool=="wood" and s.progression.snapshot().selected_tool=="stone" and hero_path(ui)==stone_path,"highlight owned wood does not replace equipped stone hero")
    tap(center(ui,"play"));await process_frame
    check(not s.workshop_open() and s.mode==s.READY and s.pick.freeze,"actual play button closes Workshop without spurious drop")
    check(s.max_durability==500 and s.durability==500,"equipped tool reflected after return to Ready")
    s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage5 workshop actual viewport input: %d / %d checks passed"%[tests-failures,tests]);quit(0 if failures==0 else 1)
