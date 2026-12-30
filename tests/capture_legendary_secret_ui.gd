extends SceneTree
# Native UI evidence only, an in-memory prepared profile.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const COST={"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24}
const OUTPUT="res://secret-evidence"
func _initialize()->void:call_deferred("_main")
func _shot(name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    var err:=image.save_png(OUTPUT+"/"+name+".png")
    print("CAPTURE ",name," ",image.get_size()," ",err)
func _main()->void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(480,1040)
    var model=Model.new("")
    Fixtures.through(model,"void",true)
    model._state.selected_tool="void"
    for id in ["ordinary","fire","void"]:model._state.worlds[id]=true
    for id in Model.Artifacts.ITEMS:model._state.collection.artifacts[id]={"attempts":1,"depth":Model.Artifacts.ITEMS[id].min}
    var last_artifact:String=Model.Artifacts.ITEMS.keys().back()
    var last_value:Dictionary=model._state.collection.artifacts[last_artifact]
    model._state.collection.artifacts.erase(last_artifact)
    model._state.worlds.temple=false
    model._state.tools.void.efficiency_rank=5
    for id in COST:model._state.resources[id]=0
    var ui=Workshop.new()
    root.add_child(ui)
    await process_frame
    ui.animate_tabs=false
    ui.configure(model)
    ui._select_tool("legendary")
    for width in [320,360]:
        root.size=Vector2i(width,roundi(width*1040.0/480))
        await process_frame
        ui.set_safe_area(Rect2(0,0,width,root.size.y))
        ui._select_tab("craft")
        await _shot("legendary-secret-"+str(width))
        ui._select_tab("upgrades")
        await _shot("legendary-secret-upgrades-"+str(width))
    ui._select_tab("craft")
    model._state.collection.artifacts[last_artifact]=last_value
    model._state.worlds.temple=true
    model._state.tools.void.efficiency_rank=6
    for id in COST:model._state.resources[id]=COST[id]
    ui.refresh()
    for width in [320,360,480]:
        root.size=Vector2i(width,roundi(width*1040.0/480))
        await process_frame
        ui.set_safe_area(Rect2(0,0,width,root.size.y))
        assert(not ui.get_control("craft_action").disabled)
        assert(ui.get_control("ingredient_count_rune").text=="24/24")
        await _shot("legendary-revealed-craftable-"+str(width))
    for id in COST:model._state.resources[id]=0
    ui.refresh()
    root.size=Vector2i(360,780)
    await process_frame
    ui.set_safe_area(Rect2(0,0,360,780))
    assert(ui.get_control("craft_action").disabled)
    assert(ui.get_control("craft_title").text=="Эхо глубин")
    await _shot("legendary-revealed-unfunded-360")
    quit()