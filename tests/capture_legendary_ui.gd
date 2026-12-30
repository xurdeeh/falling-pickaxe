extends SceneTree
# Native visual evidence of live workshop and real results drawing, with an
# in-memory prepared profile. No personal saves; not a natural progression test.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
const Front=preload("res://scripts/front.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const COST={"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24}
class ResultState extends RefCounted:
    var progression
    func depth_m()->int:return 141
    func result_summary()->Dictionary:
        return {"saved":true,"depth":141,"previous_best_depth":153,"new_record":false,"finish_reason":"natural","earned":{"temple_stone":15,"temple_brick":14,"moss_stone":11,"rune":3},"next_goal":progression.next_goal()}
class ResultView extends Front:
    func _draw()->void:
        var safe:=Rect2(Vector2.ZERO,get_viewport_rect().size).grow(-3)
        _draw_end(safe)
var outdir:="res://artifacts/legendary-ui"
func _initialize()->void:call_deferred("_main")
func _shot(name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    var path:=outdir+"/"+name+".png"
    var err:=image.save_png(path)
    print("CAPTURE ",name," ",image.get_size()," ",err)
func _main()->void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(outdir))
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(480,1040)
    var model=Model.new("")
    Fixtures.through(model,"void",true)
    model._state.selected_tool="void"
    for id in ["ordinary","fire","void","temple"]:model._state.worlds[id]=true
    for id in Model.Artifacts.ITEMS:model._state.collection.artifacts[id]={"attempts":1,"depth":Model.Artifacts.ITEMS[id].min}
    for id in COST:model._state.resources[id]=0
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
            ui._build()
            await _shot(mode+"-four-"+str(width))
    root.size=Vector2i(360,780)
    await process_frame
    ui._textures.erase(ui.R20_SCENE)
    ui.set_safe_area(Rect2(0,0,360,780))
    for id in COST:model._state.resources[id]=COST[id]
    model._state.tools.void.efficiency_rank=5
    ui.refresh()
    await _shot("legendary-locked-rank-360")
    model._state.tools.void.efficiency_rank=6
    ui.refresh()
    await _shot("legendary-craftable-360")
    model._state.tools.legendary.owned=true
    model._state.selected_tool="legendary"
    ui.configure(model)
    await _shot("legendary-equipped-360")
    ui._select_tab("upgrades")
    await _shot("legendary-upgrades-360")
    ui.hide()
    model._state.tools.legendary.owned=false
    model._state.selected_tool="void"
    for id in COST:model._state.resources[id]=1
    model._goal_progress={}
    model.latest_run={"new_record":false,"previous_best_depth":153,"tool":"void"}
    var rs:=ResultState.new()
    rs.progression=model
    var result:=ResultView.new()
    result.game=rs
    root.add_child(result)
    await process_frame
    for width in [320,360,480]:
        root.size=Vector2i(width,roundi(width*1040.0/480))
        await process_frame
        result.queue_redraw()
        await _shot("legendary-results-"+str(width))
    quit()