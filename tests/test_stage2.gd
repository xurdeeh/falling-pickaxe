extends SceneTree
# Runs against the actual game scene, physics bodies, collision signals and input.
var failures: Array[String] = []
var count := 0

func check(ok: bool, label: String) -> void:
    count += 1
    if not ok:
        failures.append(label)
        push_error(label)

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    check(scene.has_method("drop"), "playable scene exposes drop")
    if not scene.has_method("drop"):
        quit(1)
        return
    check(scene.mode == scene.READY and scene.pick.freeze and scene.durability == 400, "fresh run waits for tap")
    check(scene.pick is RigidBody2D and scene.pick.get_child_count() >= 3, "compound physical pickaxe")
    check(scene.TERRAIN_ART.size() == 57 and scene.TERRAIN_ART.slice(43,45)==["anvil","workbench"] and scene.TERRAIN_ART.slice(45,53)==["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"] and scene.TERRAIN_ART.slice(0,16)==["stone","dark_stone","gold_ore","red_ore","dirt","tnt","coal_ore","iron_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","grass","gravel","obsidian"], "16 original material IDs and legacy buff indices unchanged; exactly eight Temple IDs appended")
    var present := {}
    var near_spawn := {}
    for c: Vector2i in scene.tiles:
        present[scene.tiles[c]] = true
        if c.y >= 0 and c.y <= 16:
            near_spawn[scene.tiles[c]] = true
    check(range(16).all(func(k):return present.has(k)) and near_spawn.has(scene.GRASS) and near_spawn.has(scene.STONE), "all original materials occur in initial generated window and grassy surface is visible")
    check(scene.HARDNESS[scene.OBSIDIAN] > scene.HARDNESS[scene.GRAVEL] and scene.REWARD[scene.DIAMOND] > scene.REWARD[scene.COAL], "hardness and reward differ per material")
    var complete := true
    for tex: Texture2D in scene.art:
        complete = complete and tex != null and tex.get_size() == Vector2(128,128)
    check(complete and scene.art.size()==57, "57 actual mine textures loaded")
    var expected_assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/approved_natural_assets.json"))
    var hd:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/approved_hd_056_assets.json")).files
    var exact_assets := true
    for path in expected_assets:
        var asset:="assets/"+String(path)
        var expected:String=expected_assets[path]
        if hd.has(asset):
            exact_assets=exact_assets and hd[asset].prior_sha256==expected
            expected=hd[asset].sha256
        exact_assets = exact_assets and FileAccess.file_exists("res://"+asset) and FileAccess.get_sha256("res://"+asset)==expected
    check(exact_assets, "every deployed PNG matches approved file bytes")
    check(scene.pick.position.distance_to(scene.START) < 0.01 and scene.depth_m()==0 and scene.pick.position.y<Array(scene.layout.surface_heights).min()*scene.CELL and absf(scene.pick.rotation)<0.001, "spawn above generated surface at depth zero")
    var exact_map := true
    var exact_variants: bool = scene.has_method("terrain_texture")
    var seen_variants := {}
    for chunk:int in scene.loaded_chunks:
        var cells:PackedInt32Array=scene.layout.chunk(chunk)
        for i in cells.size():
            var c:=Vector2i(i%scene.COLS,scene.RunLayout.chunk_start(chunk)+i/scene.COLS)
            exact_map=exact_map and scene.tiles.get(c,-1)==cells[i]
            if cells[i]>=0:
                var tex:Texture2D=scene.terrain_texture(c)
                var v:int=posmod(c.x*7+c.y*13+c.x*c.y*3+scene.layout.variant_salt,scene.VARIANT_COUNTS[cells[i]])
                exact_variants=exact_variants and tex==scene.variants[cells[i]][v] and scene.colliders.has(c)
                if cells[i]==scene.STONE:seen_variants[tex.resource_path]=true
    check(exact_map, "every streamed material and air cell matches seeded layout")
    check(exact_variants and seen_variants.size()==6, "exact deterministic variant mapping and six stone versions")
    check(scene.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST, "explicit nearest terrain filter")
    var pick_image := Image.new()
    pick_image.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/pickaxe.png"))
    check(pick_image.get_size()==Vector2i(128,128) and pick_image.get_used_rect()==Rect2i(10,10,108,108), "approved exact pickaxe alpha bounds")
    var visual = scene.pick.get_child(scene.pick.get_child_count()-1)
    var span_ok: bool = visual.has_method("visible_rect")
    if span_ok:
        var vr: Rect2=visual.visible_rect()
        span_ok = absf(maxf(vr.size.x,vr.size.y)-69.0)<0.01 and vr.get_center().length()<0.01 and visual.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST
    check(span_ok, "visible pickaxe exactly 1.15 cells with centered pivot, nearest")
    check(span_ok and collision_matches(scene.pick,pick_image), "physical capsules follow the opaque pickaxe, not transparent canvas")
    check(scene.has_method("active_decorations") and scene.active_decorations().size()>=2 and scene.active_decorations().size()<=3, "seeded anchored visual tufts")
    if scene.has_method("active_decorations"):
        for d in scene.active_decorations():
            check(scene.tiles[Vector2i(d.x,d.y)]==scene.GRASS, "decoration supported by live grass")
    check(ProjectSettings.get_setting("application/config/version")=="0.5.37", "version 0.5.37")
    var cfg := ConfigFile.new()
    check(cfg.load("res://export_presets.cfg")==OK and cfg.get_value("preset.0.options","version/code")==45 and cfg.get_value("preset.0.options","version/name")=="0.5.37","Android upgrade version code 45")
    check(cfg.get_value("preset.0","export_path")=="artifacts/Falling-Pickaxe-0.5.37-debug.apk","Android export goes to the current release artifact path")
    check(scene.progression.get_tool_defs().diamond.texture=="res://assets/tools/pickaxe_diamond.png" and FileAccess.file_exists("res://assets/licenses/REFI-pickaxe.txt") and FileAccess.file_exists("res://assets/licenses/REFI-pickaxe-tiers.txt"), "selected licensed sprite and distribution notice")
    var first_grid: int = scene.tiles.hash()
    var first_seed:String=scene.layout_seed
    var start: Vector2 = scene.pick.position
    scene.press_action()
    check(scene.mode == scene.FALLING and not scene.pick.freeze, "tap releases rigid body")
    await ticks(18)
    check(scene.pick.position.y - start.y > 15.0, "fall under gravity")
    check(absf(scene.pick.rotation) > 0.08, "free rotation")
    await ticks(882)
    check(scene.destroyed_count > 4 and scene.contact_count>scene.destroyed_count and scene.durability<=scene.max_durability, "real collision breaks tiles and consumes durability")
    check(scene.camera_y > 50 and scene.deepest_y > start.y + 160, "camera advances with descent")
    check(scene.scores > 0, "ore earns actual resource points")
    check(scene.contact_count > 0 and scene.chips.size() <= scene.MAX_CHIPS, "contact events and bounded debris")
    print("Physical run at 900 ticks: breaks=", scene.destroyed_count, " hits=", scene.contact_count, " score=",scene.scores," hp=",scene.durability," camera=",scene.camera_y, " deepest=",scene.deepest_y)
    for _i in range(12000):
        if scene.mode==scene.ENDED:break
        await physics_frame
    check(scene.mode == scene.ENDED and scene.durability==0 and not scene.ended_at_floor, "no stuck path; run exhausts durability")
    check(scene.durability >= 0 and scene.durability <= 400, "durability stays bounded")
    scene.press_action()
    check(scene.mode == scene.READY and scene.durability == 400 and scene.scores == 0, "tap after end resets the run")
    check(scene.layout_seed!=first_seed and scene.tiles.hash()!=first_grid and scene.pick.position.distance_to(start) < 0.1, "new attempt layout, unchanged spawn")
    var tnt_cell := find_cell(scene,scene.TNT)
    scene.drop()
    var prior: int = scene.tiles.size()
    check(scene.tiles[tnt_cell] == scene.TNT, "sample shaft includes marked TNT cell")
    var popped: int = scene.break_cluster(tnt_cell)
    check(popped > 1 and prior - scene.tiles.size() == popped, "TNT damages neighbouring cells exactly once")
    check(scene.break_cluster(tnt_cell) == 0, "repeated contact cannot break/update a removed cell")
    check(scene.chips.size() <= scene.MAX_CHIPS, "TNT debris stays bounded")
    if scene.has_method("active_decorations"):
        var d:Dictionary=scene.active_decorations()[0]
        var grass_cell:=Vector2i(d.x,d.y)
        var decor_before: int = scene.active_decorations().size()
        scene.break_cluster(grass_cell)
        check(scene.active_decorations().size()==decor_before-1, "tuft disappears with grass support")
    if span_ok:
        var current_visual = scene.pick.get_child(scene.pick.get_child_count()-1)
        var current_vr: Rect2 = current_visual.visible_rect()
        check(absf(current_vr.size.x-69.0)<0.01, "approved pickaxe size survives restart")

    if failures.is_empty():
        print("PASS ", count, " checks")
    else:
        print("FAIL ",failures)
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100) # headless fixed-FPS runs faster than the audio thread
    await process_frame
    quit(0 if failures.is_empty() else 1)

func ticks(n: int) -> void:
    for _i in range(n):
        await physics_frame

func collision_matches(body: RigidBody2D, image: Image) -> bool:
    var bbox: Rect2i=image.get_used_rect()
    var solid := 0
    var covered := 0
    var hull := 0
    var outside := 0
    for iy in range(35):
        for ix in range(35):
            var p := Vector2(ix*2-34,iy*2-34)
            var pixel := Vector2i((p+Vector2(34.5,34.5))/69.0*Vector2(bbox.size))+bbox.position
            pixel=pixel.clamp(bbox.position,bbox.end-Vector2i.ONE)
            var is_opaque := image.get_pixelv(pixel).a>0.5
            var inside := false
            for n in body.get_children():
                if n is CollisionShape2D and n.shape is CapsuleShape2D:
                    var q: Vector2=n.transform.affine_inverse()*p
                    var cap: CapsuleShape2D=n.shape
                    var along := maxf(0.0,cap.height*0.5-cap.radius)
                    if q.distance_to(Vector2(0,clampf(q.y,-along,along)))<=cap.radius:
                        inside=true
                        break
            if is_opaque:
                solid+=1
                if inside:
                    covered+=1
            if inside:
                hull+=1
                if not is_opaque:
                    var close := false
                    for oy in range(-5,6):
                        for ox in range(-5,6):
                            var z:=pixel+Vector2i(ox,oy)
                            if bbox.has_point(z) and image.get_pixelv(z).a>0.5 and Vector2(ox,oy).length()<=5.2:
                                close=true
                    if not close:
                        outside+=1
    print("Capsules coverage=",float(covered)/maxi(1,solid),", outside tolerance=",float(outside)/maxi(1,hull))
    return solid>0 and hull>0 and float(covered)/solid>=0.65 and float(outside)/hull<=0.10

# Select an actual generated tile; never assume the old authored coordinates.
func find_cell(g,kind:int)->Vector2i:
    for c:Vector2i in g.tiles:
        if g.tiles[c]==kind:return c
    assert(false,"required generated material "+str(kind))
    return Vector2i(-1,-1)
