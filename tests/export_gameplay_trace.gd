extends SceneTree
# Diagnostic only. Runs exactly the unmodified game scene on the engine's
# fixed-step physics and samples current world/HUD state before render.
const TICKS := 960
const START_AT := 36
const SAMPLE_INTERVAL := 2

func _initialize() -> void:
    run.call_deferred()

func point(v: Vector2) -> Array:
    return [v.x,v.y]

func capture(scene:Node,old:Dictionary,seen_removed:Dictionary,tick:int)->Dictionary:
    var removed:Array=[]
    # Culling is not mining: record actual destroyed journal cells once.
    for index in scene.journal.chunks:
        var entries:PackedInt32Array=scene.journal.chunks[index]
        for i in entries.size():
            if entries[i]!=-1:continue
            var c:=Vector2i(i%scene.COLS,scene.RunLayout.chunk_start(index)+floori(float(i)/scene.COLS))
            if not seen_removed.has(c):removed.append([c.x,c.y]);seen_removed[c]=true
    var loaded:Array=[];var unloaded:Array=[]
    for c in old.keys():
        if not scene.tiles.has(c):
            if not seen_removed.has(c):unloaded.append([c.x,c.y])
            old.erase(c)
    for c in scene.tiles:
        if not old.has(c):
            old[c]=scene.tiles[c];loaded.append([c.x,c.y,scene.tiles[c],scene.terrain_texture(c).resource_path.get_file()])
    var chips:Array=[]
    for f:Dictionary in scene.chips:
        chips.append({"p":point(f.p),"v":point(f.v),"t":f.t,"life":f.life,"size":f.size,"tex":f.tex.resource_path.get_file(),"cell":[f.cell.x,f.cell.y],"src":[f.src.position.x,f.src.position.y,f.src.size.x,f.src.size.y]})
    var damage:Array=[]
    for c:Vector2i in scene.block_damage.damaged:
        damage.append([c.x,c.y,scene.block_hp_remaining(c),scene.block_crack_stage(c)])
    return {"damage":damage,"wear_remainder":scene.wear_remainder,"last_hit_tick":scene.last_hit_tick,"last_hit_cell":[scene.last_hit_cell.x,scene.last_hit_cell.y],"last_hit_power":scene.last_hit_power,"tick":tick,"time":tick/60.0,"pick":{"p":point(scene.pick.position),"r":scene.pick.rotation,"v":point(scene.pick.linear_velocity),"w":scene.pick.angular_velocity},"camera_y":scene.absolute_camera_y(),"local_camera_y":scene.camera_y,"row_offset":scene.row_offset,"depth_m":scene.depth_m(),"hp":scene.durability,"max_hp":scene.max_durability,"effective_tool":scene.effective_tool,"pickaxe":scene.pick_tex.resource_path.trim_prefix("res://assets/"),"anvils":scene.anvil_count,"benches":scene.bench_count,"tnt":scene.tnt_count,"special_removed":scene.special_removed,"void_overcharge":scene.void_overcharge,"score":scene.scores,"mode":scene.mode,"depth":scene.deepest_y,"hits":scene.contact_count,"destroyed":scene.destroyed_count,"floor":scene.ended_at_floor,"removed":removed,"loaded":loaded,"unloaded":unloaded,"chips":chips}

func run() -> void:
    var scene = load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    scene.progression._state.seed_salt="53b01a5edb625f4931c348e0cf09d341"
    scene.reset_run();await physics_frame
    var initial_decor:Array=scene.active_decorations()
    var initial_pickaxe:String=scene.pick_tex.resource_path.trim_prefix("res://assets/");var initial_hp:int=scene.max_durability
    var prev: Dictionary = scene.tiles.duplicate()
    var grid: Array = []
    for c: Vector2i in prev:
        grid.append([c.x,c.y,prev[c],scene.terrain_texture(c).resource_path.get_file()])
    var frames: Array = []
    var seen_removed:Dictionary={}
    for tick in range(TICKS):
        if tick == START_AT:
            # Uses the exact same public input dispatch called by touch/mouse.
            scene.press_action()
        if tick % SAMPLE_INTERVAL == 0:
            frames.append(capture(scene,prev,seen_removed,tick))
        await physics_frame
    var decorations: Array = []
    for d: Dictionary in initial_decor:
        decorations.append({"x":d.x,"y":d.y,"texture":d.name+".png","width":d.width,"height":d.height,"crop":[d.crop.position.x,d.crop.position.y,d.crop.end.x,d.crop.end.y]})
    var version:String=ProjectSettings.get_setting("application/config/version")
    var trace := {"source":"Godot 4.8 headless actual game scene / physics state","schema_version":5,"background":scene.bg_tex.resource_path.trim_prefix("res://assets/"),"pickaxe":initial_pickaxe,"max_hp":initial_hp,"version":version,"decorations":decorations,"width":480,"height":1040,"cell":scene.CELL,"physics_fps":60,"sample_fps":30,"drop_tick":START_AT,"terrain":scene.TERRAIN_ART,"seed":scene.layout_seed,"physics_rng_seed":scene.SEED,"spawn":point(scene.START),"grid":grid,"frames":frames}
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/gameplay-trace-%s.json" % version,trace):
        push_error("Could not write gameplay trace")
        quit(1)
        return
    print("Trace: ", frames.size(), " frames; ", grid.size(), " initial cells; ", scene.destroyed_count, " destroyed; ", scene.scores, " points; HP ", scene.durability, "; final mode ",scene.mode)
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100) # headless fixed-FPS runs faster than the audio thread
    await process_frame
    quit(0)
