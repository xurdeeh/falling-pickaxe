extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Diagnostic only: a validated local fixture selects already-proven unlocks;
# actual scene/contacts/physical ticks determine sampled state, not a mock.
func _initialize()->void:run.call_deferred()
func run()->void:
    var pair:Array[String]=["ordinary","wood"]
    for arg in OS.get_cmdline_user_args():
        if arg=="fire":pair=["fire","fire"]
        elif arg=="void":pair=["void","void"]
    var model=load("res://scripts/progression.gd").new("")
    var profile:Dictionary=model.snapshot()
    if pair[0]!="ordinary":
        profile=Fixtures.historical_all(model,1)
        profile.selected_world=pair[0];profile.selected_tool=pair[1]
    var path:="user://world-diagnostic-profile.json"
    var f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(profile));f.close()
    var s=load("res://game.tscn").instantiate();s.start_in_menu=false;s.progress_path=path
    root.add_child(s);await physics_frame
    if s.active_world!=pair[0] or s.active_tool!=pair[1]:push_error("Bad diagnostic profile");quit(1);return
    s.drop()
    for i in range(145):await physics_frame
    var grid:Array=[];var chips:Array=[]
    for c:Vector2i in s.tiles:grid.append([c.x,c.y,s.tiles[c],s.terrain_texture(c).resource_path.get_file()])
    for q:Dictionary in s.chips:chips.append({"texture":q.tex.resource_path.get_file(),"p":[q.p.x,q.p.y],"size":q.size,"src":[q.src.position.x,q.src.position.y,q.src.size.x,q.src.size.y],"t":q.t})
    var decorations:Array=[]
    for d:Dictionary in s.active_decorations():decorations.append({"x":d.x,"y":d.y,"texture":d.name+".png","width":d.width,"height":d.height,"crop":[d.crop.position.x,d.crop.position.y,d.crop.end.x,d.crop.end.y]})
    var damage:Array=[]
    for c:Vector2i in s.block_damage.damaged:
        damage.append([c.x,c.y,s.block_hp_remaining(c),s.block_crack_stage(c)])
    var result:Dictionary={"damage":damage,"wear_remainder":s.wear_remainder,"world":s.active_world,"tool":s.active_tool,"background":s.bg_tex.resource_path.trim_prefix("res://assets/"),"pickaxe":s.pick_tex.resource_path.trim_prefix("res://assets/"),"max_hp":s.max_durability,"hp":s.durability,"mode":s.mode,"camera_y":s.camera_y,"pick":{"p":[s.pick.position.x,s.pick.position.y],"r":s.pick.rotation},"grid":grid,"chips":chips,"decorations":decorations,"destroyed":s.destroyed_count}
    var written:bool=preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage5-%s-state.json"%pair[0],result)
    s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit(0 if written else 1)
