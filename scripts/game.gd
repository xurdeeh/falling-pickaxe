extends Node2D
# Infinite shaft: absolute cell IDs, bounded local scene, exact damage journal.
const READY := 0
const FALLING := 1
const ENDED := 2
const STONE := 0
const DARK := 1
const GOLD := 2
const RED := 3
const DIRT := 4
const TNT := 5
const COAL := 6
const IRON := 7
const COPPER := 8
const LAPIS := 9
const EMERALD := 10
const DIAMOND := 11
const AMETHYST := 12
const GRASS := 13
const GRAVEL := 14
const OBSIDIAN := 15
const FIRE_STONE := 16
const BASALT := 17
const BLACKSTONE := 18
const SOUL_SAND := 19
const QUARTZ := 20
const GLOWSTONE := 21
const FIRE_ORE := 22
const END_STONE := 23
const PURPUR := 24
const VOID_CRYSTAL := 25
const MAGMA := 26
const NETHER_BRICKS := 27
const RED_NETHER_BRICKS := 28
const SOUL_SOIL := 29
const CRIMSON_NYLIUM := 30
const WARPED_NYLIUM := 31
const SHROOMLIGHT := 32
const BONE_BLOCK := 33
const END_STONE_BRICKS := 34
const PURPUR_PILLAR := 35
const CHORUS_PLANT := 36
const CHORUS_FLOWER := 37
const CRYING_OBSIDIAN := 38
const MAGENTA_GLASS := 39
const PURPLE_SHULKER := 40
const BEDROCK := 41
const END_PORTAL_FRAME := 42
const ANVIL := 43
const WORKBENCH := 44
const NEXT_TIER := {"wood":"stone","stone":"copper","copper":"iron","iron":"gold","gold":"diamond","diamond":"netherite","netherite":"fire","fire":"void"}
# Exact J alpha bands in 128px source units. No invisible square anvil.
const ANVIL_RECTS := [Rect2(1,0,126,47),Rect2(36,47,56,36),Rect2(24,83,80,9),Rect2(13,92,102,36)]
# Added durability cost per impact and points on break are separate. A brittle
# lapis vein is valuable; a hard barren obsidian vein only wears the tool.
const HARDNESS := [2,3,3,2,1,1,2,4,3,2,4,5,3,0,1,8,3,5,6,2,4,2,8,5,6,9,3,5,6,2,3,3,2,3,5,6,1,2,8,1,3,10,7,0,0,6,7,8,4,10,8,6,8,0,0,0,0]
const REWARD := [0,0,10,5,0,0,2,5,4,9,14,20,11,0,0,0,0,0,0,0,8,6,18,0,0,25,0,0,0,0,0,0,4,0,0,0,0,0,0,2,0,0,0,0,0,0,0,14,0,25,0,20,8,0,0,0,0]
const CELL := 60
const COLS := 8
const MAX_CHIPS := 88
const SEED := 46217
const TERRAIN_ART := ["stone","dark_stone","gold_ore","red_ore","dirt","tnt","coal_ore","iron_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","grass","gravel","obsidian","fire_stone","basalt","blackstone","soul_sand","quartz_ore","glowstone","fire_ore","end_stone","purpur","void_crystal","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","shroomlight","bone_block","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","crying_obsidian","magenta_glass","purple_shulker","bedrock","end_portal_frame","anvil","workbench","temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick","buff_size","buff_damage","buff_teleport","buff_shield"]
const START := Vector2(240,80)
const VARIANT_COUNTS := [6,5,4,1,3,1,2,1,1,1,1,2,1,3,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1]
const DECORATIONS := [
    {"x":1,"y":1,"name":"grass_tuft","width":55,"height":42,"crop":Rect2(2,26,60,38)},
    {"x":2,"y":2,"name":"grass_tuft_1","width":49,"height":39,"crop":Rect2(2,14,60,50)},
    {"x":7,"y":5,"name":"flower_tuft","width":57,"height":42,"crop":Rect2(2,29,60,35)}
]
const ToolAbility:=preload("res://scripts/tool_ability.gd")
const EnergyBuffs:=preload("res://scripts/energy_buffs.gd")
const BonusPickupToast:=preload("res://scripts/bonus_pickup_toast.gd")
var bonus_toast
var energy:=EnergyBuffs.new()
const WarpLanding:=preload("res://scripts/warp_landing.gd")
signal warp_landed(entry_absolute:Vector2,exit_absolute:Vector2,cleared:Array[Vector2i],reward_count:int)
var _warp_cells:Array[Vector2i]=[]
var layout_version:=3
var _energy_size:=1.0
var _energy_warped:=false
# Runtime only: never serialize a transient post-Warp collision mode.
var _warp_ray_frame:=-1
var _warp_ray_resume_step:=false
var _energy_warp_flash_left:=0
var _energy_warp_failed_left:=0
var _last_warp_award:=0
const ENERGY_COLORS:=[Color("#b2ea66"),Color("#ffe09a"),Color("#b5aaff"),Color("#97d9ff")]
var _energy_shimmer:=ShaderMaterial.new()
var _energy_shimmer_seconds:=0.0
var ability:=ToolAbility.new()
var mine_audio:=preload("res://scripts/mine_audio.gd").new()
var ability_ready_at:=-1.0
var ability_message:=""
var _announced_charge:=false
const BlockDurability := preload("res://scripts/block_durability.gd")
const BLOCK_HP := BlockDurability.HP
const STRIKE_TICKS := 9
const STRONG_IMPACT := 45
const PickRenderer := preload("res://scripts/pick_render.gd")
const FrontRenderer := preload("res://scripts/front.gd")
const BackRenderer := preload("res://scripts/back.gd")
const TntVfx := preload("res://scripts/tnt_vfx.gd")
const MobileController := preload("res://scripts/mobile_controller.gd")
const SoundDirector := preload("res://scripts/sound_director.gd")
const FeedbackDirector := preload("res://scripts/feedback_director.gd")
const FeedbackPreferences := preload("res://scripts/feedback_preferences.gd")
const FeedbackSettings := preload("res://scripts/feedback_settings.gd")
const Progression := preload("res://scripts/progression.gd")
const RunLayout:=preload("res://scripts/run_layout.gd")
const ChunkJournal:=preload("res://scripts/chunk_journal.gd")
const STREAM_MARGIN:=2
const REBASE_ROWS:=256
const Workshop := preload("res://scripts/workshop.gd")
var workshop:Control
var _collection_from_workshop:=false
var settings:Control
var feedback:Node
var feedback_preferences
var feedback_backend # Optional platform backend; normal app uses Android implementation.
var feedback_path:String="user://feedback.json"
var progression
var progress_path: String="user://progress.json"
var active_world: String="ordinary"
# Dedicated main-menu entry/replay context. The workshop's selected normal
# world remains persistent and is never repurposed as this mode flag.
var _run_world_override:=""
# Rank values are copied at each READY preview and actual run reservation.
# Campaign runs use zero ranks regardless of the account's base progression.
var _base_run_levels:Dictionary={"forge":0,"storage":0,"lift":0,"repair":0}
var active_tool: String="wood"
# Permanent active_tool and the progression run token never change mid-run.
var effective_tool: String="wood"
var bench_count:=0
var anvil_count:=0
# Presentation-only, bounded feedback in unpaused wall seconds. Never spent
# as currency, never read by contact/physics, damage, loot or RNG.
const BUFF_FEEDBACK_SECONDS:=0.9
var _anvil_feedback_left:=0.0
var _bench_feedback_left:=0.0
# Presentation only. The seen band follows the same authoritative high-water
# depth and cap as actual wear. Clock counts unpaused real UI seconds.
const PRESSURE_NOTICE_SECONDS:=2.0
var _pressure_notice_band:=0
var _pressure_notice_left:=0.0
var tnt_count:=0
const AdvancedGoals=preload("res://scripts/advanced_goals.gd")
var goals=AdvancedGoals.new()
var trial_burst:=0
var trial_healthy:=0
const Trials:=preload("res://scripts/challenges.gd")
const TRIAL_NOTICE_SECONDS:=2.0
var _trial_preview:Dictionary={}
var _trial_targets:Array[String]=[]
var _trial_queue:Array[String]=[]
var _trial_left:=0.0
var _trial_sample:=Vector3i(-1,-1,-1)
var special_removed:=0
var void_overcharge:=0
var original_max_hp:=400
var original_resistance:=0.0
var original_power:=2
var original_durability_rank:=0
var original_efficiency_rank:=0
var terminal_effective:Dictionary={}
var layout
var layout_seed:String=""
var loaded_chunks:Dictionary={}
var journal:=ChunkJournal.new()
var row_offset:int=0
var peak_chunks:int=0
var rebases:int=0
var partial_rebounds:int=0
var partial_missing_normals:int=0
var pick_face:Node2D
var section:int=0
var max_durability:int=400
var run_resistance:float=0.0
var run_power:int=2
var run_token:int=-1
var mode := READY
# Explicit opt-in fixture for historical test scenes; real startup always
# enters the main menu regardless of whether the progression path is empty.
var start_in_menu:bool=true
var menu_open:bool=true
var end_confirm_open:bool=false
var manual_paused:=false
var active_run_seconds:float=0.0
# Transient READY-only failure; never part of the durable profile.
var run_start_error: String=""
const RUN_SPEEDS := [1.0,1.5,2.0]
var speed_index:=0
var speed_limit:=0
var _base_ticks:=0
var _speed_path:=""

var run_best_m:=0
var record_crossed_at:=-1.0
var tutorial_visible:bool:
    get:
        if not start_in_menu or progression==null or mode!=READY or menu_open or progression.profile_blocked():return false
        var profile:Dictionary=progression.snapshot()
        return int(profile.attempt_serial)==0 and int(profile.last_run_id)==0
var durability := 400
var scores := 0
var deepest_y := START.y
var camera_y := 0.0
# Independent presentation camera: never drives collision/stream/depth coordinates.
var render_camera_abs:float=-315.0
var render_camera_v:float=0.0
var render_camera_a:float=0.0
var contact_count := 0
# Audio observation only: the previous tick velocity and real newly entered
# body motion never participate in strike power, forces, physics or rewards.
var contact_previous_velocity:=Vector2.ZERO
var contact_entry_motion:Dictionary={}
var last_contact_candidate_tick:=-10000
var destroyed_count := 0
var tiles: Dictionary = {}
var colliders: Dictionary = {}
var pending: Array[Vector2i] = []
var block_damage:=BlockDurability.new()
var crack_art:Array[Texture2D]=[]
var wear_remainder:=0
var wear_percent_remainder:=0
var mining_tick:=0
# Persisted run-local clock: no launch impulse or free-air steering.
var edge_lane:=-1
var edge_lane_from:=0
var edge_next_tick:=0
var next_strike_tick:=0
var last_hit_cell:=Vector2i(-1,-1)
var last_hit_tick:=-1
var last_hit_power:=0
var chips: Array[Dictionary] = []
var tnt_vfx:TntVfx
var art: Array[Texture2D] = []
var variants: Array[Array] = []
var decor_art: Dictionary = {}
var pick_tex: Texture2D
var heart_tex: Texture2D
var bg_tex: Texture2D
var pick: RigidBody2D
var collider_root: Node2D
var camera: Camera2D
var front: Node2D
var back: Node2D
var mobile: Node
var sfx: Node
var fx_rng := RandomNumberGenerator.new()
var rng := RandomNumberGenerator.new()
var tile_shape := RectangleShape2D.new()
var rock_material := PhysicsMaterial.new()
var demo_delay := -1.0
var end_time := 0.0
var previous_speed := 0.0
var ended_at_floor := false

func _load_speed()->void:
    if progress_path.is_empty():return
    _speed_path=progress_path+".speed"
    if not FileAccess.file_exists(_speed_path):return
    var file:=FileAccess.open(_speed_path,FileAccess.READ)
    if file and file.get_length()==1:
        var saved:=file.get_8()
        if saved<RUN_SPEEDS.size():speed_index=saved

func cycle_speed()->void:
    if mode!=FALLING or speed_limit==0 or manual_paused or get_tree().paused or mobile.inactive() or mobile.resume_required:return
    speed_index=(speed_index+1)%(speed_limit+1)
    sync_run_speed()
    front.queue_redraw()
    feedback.ui("tap")
    if not _speed_path.is_empty():
        var file:=FileAccess.open(_speed_path,FileAccess.WRITE)
        if file:file.store_8(speed_index)

func sync_run_speed()->void:
    if mode!=FALLING or get_tree().paused or speed_index==0:
        _restore_clock()
        return
    # Keep each physics step at 1/60 simulated second, including contacts.
    if _base_ticks==0:_base_ticks=Engine.physics_ticks_per_second
    Engine.physics_ticks_per_second=roundi(_base_ticks*RUN_SPEEDS[speed_index])
    Engine.time_scale=RUN_SPEEDS[speed_index]

func _restore_clock()->void:
    if _base_ticks==0:return
    Engine.time_scale=1.0
    Engine.physics_ticks_per_second=_base_ticks
    _base_ticks=0

func _exit_tree()->void:
    _restore_clock()

# Scene-level construction seam: one authoritative progression instance,
# created once before any preview/recovery UI. Specialized test scenes can
# override the factory without a second profile read or receipt settlement.
# The service is scene-owned and the Android worker is process-owned. Never
# start a network check until checkpoint/receipt handling and UI setup finish.
var updater:Node
var _updater_menu_visible:=false
var _updater_action_key:=""

func _create_updater()->Node:
    return preload("res://scripts/game_updater.gd").new()

func _update_menu_context()->bool:
    return menu_open and mode==READY and not manual_paused and not end_confirm_open and is_instance_valid(mobile) and is_instance_valid(front) and not mobile.inactive() and not mobile.resume_required and not get_tree().paused and not progression.active() and not progression.pending_save() and not progression.profile_blocked() and not workshop_open() and not settings_open() and not base_open() and not front.collection.opened

func _sync_update_menu(allow_enter:bool=true)->void:
    if not is_instance_valid(updater):return
    var safe:=_update_menu_context()
    if safe==_updater_menu_visible or (safe and not allow_enter):return
    _updater_menu_visible=safe
    mobile.gesture.invalidate_active()
    updater.set_menu_visible(safe)
    front.queue_redraw()

func _on_updater_changed()->void:
    if not is_instance_valid(updater):return
    var data:Dictionary=updater.snapshot()
    # Progress bytes may change several times during a valid held Cancel tap.
    # Only a new action context invalidates the physical cohort, never clears it.
    var state:=String(data.get("state",""))
    var key:=state+":"+String(data.get("version","")) if is_instance_valid(front) and front.update_dialog.visible(state) else ""
    if key!=_updater_action_key:
        _updater_action_key=key
        if _updater_menu_visible and is_instance_valid(mobile):mobile.gesture.invalidate_active()
    if is_instance_valid(front):front.queue_redraw()

func update_modal_snapshot()->Dictionary:
    if not is_instance_valid(updater) or not _updater_menu_visible or not _update_menu_context():return {}
    var data:Dictionary=updater.snapshot()
    return data if front.update_dialog.visible(String(data.get("state",""))) else {}

func update_modal_visible()->bool:
    return not update_modal_snapshot().is_empty()

# Input is already gesture-validated. Revalidate the action against the live
# dialog rather than ever falling through to Play, including Android Back.
func update_modal_action(action:String)->bool:
    var data:=update_modal_snapshot()
    if data.is_empty():return false
    if action=="update_blocked":return true
    var valid:bool=action==front.update_dialog.back_action(data)
    for button in front.update_dialog.layout(mobile.safe_area,data).buttons:
        if button.action==action:valid=true
    if not valid:return true
    mobile.gesture.invalidate_active()
    match action:
        "update_download":updater.request_download()
        "update_cancel":updater.cancel_download()
        "update_dismiss":updater.dismiss()
        "update_install","update_permission":updater.request_install()
    return true

func update_modal_back()->bool:
    var data:=update_modal_snapshot()
    if data.is_empty():return false
    return update_modal_action(front.update_dialog.back_action(data))

func _create_progression()->RefCounted:
    return Progression.new(progress_path)

var warp_vfx:Node2D
func painted_camera_y()->float:
    return visual_camera_y() + (warp_vfx.camera_offset() if is_instance_valid(warp_vfx) else 0.0)

func _ready() -> void:
    warp_vfx=preload("res://scripts/warp_vfx.gd").new();warp_vfx.game=self;add_child(warp_vfx);warp_landed.connect(warp_vfx.open_warp)
    var display_clock:=preload("res://scripts/display_frame_rate.gd").new()
    display_clock.name="DisplayFrameRate"
    add_child(display_clock)
    progression=_create_progression()
    _load_speed()
    var recovered_result:Dictionary=progression.result_summary()
    menu_open=start_in_menu and recovered_result.is_empty()
    if DisplayServer.get_name()!="headless" and OS.get_name() in ["Windows","Linux","macOS"]:DisplayServer.window_set_title("Falling Pickaxe")
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _energy_shimmer.shader=preload("res://scripts/energy_shimmer.gdshader")
    for i in TERRAIN_ART.size():
        var label: String = TERRAIN_ART[i]
        var faces: Array[Texture2D] = []
        for v in VARIANT_COUNTS[i]:
            var stem := label if v==0 else "%s_%d" % [label,v]
            faces.append(_load_texture("res://assets/%s.png" % stem))
        variants.append(faces)
        art.append(faces[0])
    for stage in range(1,11):
        crack_art.append(_load_texture("res://assets/cracks/crack_stage_%02d.png"%stage))
    for d: Dictionary in DECORATIONS:
        decor_art[d.name] = load("res://assets/%s.png" % d.name)
    pick_tex = load("res://assets/pickaxe.png")
    heart_tex = load("res://assets/heart.png")
    bg_tex = load("res://assets/background.png")
    tile_shape.size = Vector2(CELL,CELL)
    rock_material.friction = 0.34
    rock_material.bounce = 0.24
    camera = Camera2D.new()
    camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
    camera.position_smoothing_enabled = false
    add_child(camera)
    var bg_layer := CanvasLayer.new()
    bg_layer.layer = -6
    add_child(bg_layer)
    back = BackRenderer.new()
    back.game = self
    bg_layer.add_child(back)
    tnt_vfx=TntVfx.new()
    add_child(tnt_vfx)
    var foreground := CanvasLayer.new()
    foreground.layer = 5
    add_child(foreground)
    front = FrontRenderer.new()
    front.game = self
    foreground.add_child(front)
    var toast_layer:=CanvasLayer.new()
    toast_layer.layer=6
    add_child(toast_layer)
    bonus_toast=BonusPickupToast.new()
    bonus_toast.name="BonusPickupToast"
    toast_layer.add_child(bonus_toast)
    sfx=SoundDirector.new()
    sfx.name="SoundDirector"
    add_child(sfx)
    # Separate preferences, with explicit isolation when a test scene uses
    # an in-memory progression. Never write the progression as preferences.
    var pref_path:=feedback_path
    if feedback_path==progress_path or (progress_path.is_empty() and feedback_path=="user://feedback.json"):
        pref_path=""
    feedback_preferences=FeedbackPreferences.new(pref_path)
    feedback=FeedbackDirector.new()
    feedback.name="FeedbackDirector"
    if feedback_backend!=null:feedback.backend=feedback_backend
    add_child(feedback)
    add_child(mine_audio)
    _apply_feedback_preferences()
    if not recovered_result.is_empty():
        # Whether recovery committed now or a write still failed, show the
        # actual recovered result once. Build inert preview geometry without
        # aborting a held tally or reserving a different attempt.
        _run_world_override="endless" if recovered_result.get("world","")=="endless" else ""
        _build_ready_preview()
        run_token=progression.active_token();active_run_seconds=float(recovered_result.get("duration",0.0))
        deepest_y=maxf(deepest_y,(RunLayout.SURFACE_ROW+int(recovered_result.get("depth",0)))*CELL)
        menu_open=false;mode=ENDED;pick.freeze=true
    else:reset_run()
    mobile=MobileController.new()
    mobile.name="MobileController"
    mobile.game=self
    mobile.process_mode=Node.PROCESS_MODE_ALWAYS
    add_child(mobile)
    var workshop_layer:=CanvasLayer.new()
    workshop_layer.layer=10
    add_child(workshop_layer)
    workshop=Workshop.new()
    workshop.name="Workshop"
    workshop.hide()
    workshop_layer.add_child(workshop)
    workshop.action_requested.connect(_workshop_action)
    workshop.close_requested.connect(close_workshop)
    workshop.play_requested.connect(_workshop_play)
    workshop.ui_feedback.connect(_workshop_view_feedback)
    var settings_layer:=CanvasLayer.new()
    settings_layer.layer=11
    add_child(settings_layer)
    settings=FeedbackSettings.new()
    settings.name="FeedbackSettings"
    settings_layer.add_child(settings)
    settings.hide()
    settings.level_changed.connect(_change_volume)
    settings.preference_changed.connect(_change_feedback_preference)
    settings.close_requested.connect(close_settings)
    var checkpoint:=Progression.Checkpoint.read(progression)
    if not checkpoint.is_empty():
        Progression.Checkpoint.restore(self,checkpoint)
        _checkpoint_at=active_run_seconds
    elif "--demo" in OS.get_cmdline_user_args():
        menu_open=false;mobile.refresh_safe_area();demo_delay = 0.65
    updater=_create_updater()
    updater.name="GameUpdater"
    updater.changed.connect(_on_updater_changed)
    add_child(updater)
    _on_updater_changed()

func _load_texture(path:String)->Texture2D:
    if ResourceLoader.exists(path):return load(path)
    push_error("Required approved asset missing: "+path)
    return null

func _make_static(parent: Node, pos: Vector2, shape: Shape2D) -> StaticBody2D:
    var body := StaticBody2D.new()
    body.position = pos
    body.collision_layer = 1
    body.collision_mask = 2
    body.physics_material_override = rock_material
    # Same body, layer, material, physical shape and identity transform.
    # A dedicated child node for a static, immutable single shape has no
    # gameplay role. Compound anvils and the pick keep their fitted shapes.
    var owner_id:=body.create_shape_owner(body)
    body.shape_owner_add_shape(owner_id,shape)
    parent.add_child(body)
    return body

func _make_tile_body(cell:Vector2i,kind:int)->StaticBody2D:
    var pos:=cell_to_local(cell)+Vector2.ONE*(CELL*0.5)
    if kind!=ANVIL:return _make_static(collider_root,pos,tile_shape)
    var body:=StaticBody2D.new()
    body.position=pos;body.collision_layer=1;body.collision_mask=2
    body.physics_material_override=rock_material
    for rect:Rect2 in ANVIL_RECTS:
        var child:=CollisionShape2D.new()
        var shape:=RectangleShape2D.new();shape.size=rect.size*(CELL/128.0)
        child.shape=shape
        child.position=rect.get_center()*(CELL/128.0)-Vector2.ONE*(CELL*0.5)
        body.add_child(child)
    collider_root.add_child(body)
    return body

func _make_pick() -> RigidBody2D:
    var rigid := RigidBody2D.new()
    rigid.position = START
    rigid.rotation = 0.0
    rigid.z_index = 2
    rigid.freeze = true
    rigid.mass = 1.15
    rigid.gravity_scale = 1.28
    rigid.collision_layer = 2
    rigid.collision_mask = 1
    rigid.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
    rigid.contact_monitor = true
    rigid.max_contacts_reported = 12
    rigid.can_sleep = false
    rigid.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
    rigid.linear_damp = 0.04
    rigid.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
    rigid.angular_damp = 0.11
    var mat := PhysicsMaterial.new()
    mat.bounce = 0.23
    mat.friction = 0.36
    rigid.physics_material_override = mat
    # Four fitted capsules follow the opaque 69px REFI head and shaft.
    # No collider is added for the transparent margin nor the concave gap.
    _segment(rigid, Vector2(-15.5,-25.5),Vector2(11.1,-28.0),5.9)
    _segment(rigid, Vector2(-22.5,-23.0),Vector2(-28.5,-14.0),6.2)
    _segment(rigid, Vector2(-28.0,-15.0),Vector2(-29.2,12.0),5.0)
    _segment(rigid, Vector2(-10.0,-8.0),Vector2(29.5,29.5),4.7)
    var face := PickRenderer.new()
    face.texture = pick_tex
    pick_face=face
    rigid.add_child(face)
    add_child(rigid)
    rigid.body_entered.connect(_on_contact)
    return rigid

func _segment(body: RigidBody2D, a: Vector2, b: Vector2, radius: float) -> void:
    var hull := CapsuleShape2D.new()
    hull.radius = radius
    hull.height = a.distance_to(b) + 2.0 * radius
    var link := CollisionShape2D.new()
    link.shape = hull
    link.position = (a+b)*0.5
    link.rotation = (b-a).angle() - PI*0.5
    body.add_child(link)

func reset_run() -> void:
    if manual_paused or end_confirm_open:return
    # A completed unsaved result is never discarded by a new tap/debug reset.
    # Retry must be explicit, not disguised as a restart gesture.
    if progression.pending_save():
        if is_instance_valid(front):front.queue_redraw()
        return
    if not progression.abort_run():return
    _build_ready_preview()

func _capture_base_run_levels()->void:
    _base_run_levels={"forge":0,"storage":0,"lift":0,"repair":0}
    if active_world=="endless":_base_run_levels=progression.base_levels()

func _lifted_capacity(hp:int)->int:
    # Capacity is an integer HP value, rounded down once at the tool tier.
    return hp*(1000+4*int(_base_run_levels.lift))/1000

var restored_pause:=false
var _checkpoint_at:=0.0
func save_checkpoint()->void:
    if mode==FALLING and not progression._path.is_empty():
        if Progression.Checkpoint.save(self):_checkpoint_at=active_run_seconds

func _build_ready_preview(recovered_seed:String="",recovered_layout_version:int=3)->void:
    _restore_warp_shape_ccd()
    layout_version=recovered_layout_version
    if is_instance_valid(warp_vfx):warp_vfx.cancel()
    if is_instance_valid(bonus_toast):bonus_toast.clear()
    energy.reset();_energy_size=1.0;_energy_warped=false
    _energy_shimmer_seconds=0.0
    _energy_warp_flash_left=0;_energy_warp_failed_left=0;_last_warp_award=0
    _warp_cells.clear()
    _checkpoint_at=0.0
    restored_pause=false
    run_start_error=""
    _restore_clock()
    if is_instance_valid(front):front.loot_page=0
    run_token=-1
    var profile:Dictionary=progression.snapshot()
    active_world=String(profile.selected_world) if _run_world_override.is_empty() else _run_world_override
    active_tool=profile.selected_tool
    ability.reset(active_tool,int(profile.tools[active_tool].mastery_rank))
    _announced_charge=false
    ability_ready_at=-1.0
    section=progression.current_section() if _run_world_override.is_empty() else int(profile.completed_runs[active_world])%4
    var stats:Dictionary=progression.get_tool_stats(active_tool)
    _capture_base_run_levels()
    max_durability=_lifted_capacity(int(stats.hp))
    run_resistance=float(stats.resistance);run_power=int(stats.power)
    original_max_hp=max_durability;original_resistance=run_resistance;original_power=run_power
    original_durability_rank=int(stats.durability_rank);original_efficiency_rank=int(stats.efficiency_rank)
    effective_tool=active_tool
    _clear_trial_notices()
    goals.reset()
    bench_count=0;anvil_count=0;tnt_count=0;trial_burst=0;trial_healthy=0;special_removed=0;void_overcharge=0
    terminal_effective.clear()
    _clear_buff_feedback()
    _clear_pressure_notice()
    pick_tex=_load_texture(progression.get_tool_defs()[active_tool].texture)
    # The Temple gameplay surface is a dedicated portrait. Keep the shared
    # panorama entirely unchanged for Collection and world-preview routing.
    var background_path:String="res://assets/background_temple_surface_hd.png" if active_world=="temple" else progression.get_world_defs()[active_world].texture
    bg_tex=_load_texture(background_path)
    if is_instance_valid(pick):
        remove_child(pick)
        pick.queue_free()
    if is_instance_valid(collider_root):
        remove_child(collider_root)
        collider_root.queue_free()
    collider_root = Node2D.new()
    add_child(collider_root)
    tiles.clear()
    colliders.clear()
    pending.clear()
    contact_entry_motion.clear();contact_previous_velocity=Vector2.ZERO;last_contact_candidate_tick=-10000
    block_damage.clear()
    loaded_chunks.clear();journal.clear();row_offset=0;peak_chunks=0;rebases=0
    partial_rebounds=0;partial_missing_normals=0
    wear_remainder=0
    wear_percent_remainder=0
    mining_tick=0
    edge_lane=-1;edge_lane_from=0;edge_next_tick=0
    next_strike_tick=0
    last_hit_cell=Vector2i(-1,-1)
    last_hit_tick=-1
    last_hit_power=0
    chips.clear()
    tnt_vfx.clear()
    if is_instance_valid(sfx):
        sfx.reset()
    if is_instance_valid(feedback):feedback.cancel_gameplay()
    mode = READY
    end_confirm_open=false
    active_run_seconds=0.0
    durability = max_durability
    scores = 0
    deepest_y = START.y
    camera_y = 0
    contact_count = 0
    destroyed_count = 0
    previous_speed = 0
    end_time = 0
    ended_at_floor = false
    rng.seed = SEED
    fx_rng.seed = SEED ^ 0x49fa76
    var preview:Dictionary=progression.preview_run() if _run_world_override.is_empty() else progression.preview_run(_run_world_override)
    # A blocked profile can still draw a harmless preview, never drop.
    layout_seed=String(preview.get("seed","preview-%s"%active_world))
    if not recovered_seed.is_empty():layout_seed=recovered_seed
    layout=RunLayout.new(layout_seed,active_world,active_tool,layout_version)
    for sign_x in [-1,1]:
        var boundary:=WorldBoundaryShape2D.new()
        boundary.normal=Vector2(sign_x,0)
        boundary.distance=0
        _make_static(collider_root,Vector2(0 if sign_x==1 else COLS*CELL,0),boundary)
    pick = _make_pick()
    _sync_window()
    render_camera_abs=-315.0;render_camera_v=0.0;render_camera_a=0.0
    camera.position = Vector2(0,visual_camera_y())
    camera.force_update_scroll()
    queue_redraw()
    front.queue_redraw()
    back.update_depth()
    back.queue_redraw()

func absolute_pick_y()->float:return pick.position.y+row_offset*CELL
func visual_camera_y()->float:
    return render_camera_abs-row_offset*CELL

func _process(dt:float)->void:
    if mode!=FALLING or manual_paused or not is_instance_valid(pick):return
    # The game remains a 60 Hz simulation. Only the painted pick (and HUD
    # anchor) gets intermediate poses when the active display rate is higher.
    if Engine.max_fps>Engine.physics_ticks_per_second:
        pick_face.present_pose(pick.transform,row_offset,Engine.get_physics_frames(),Engine.get_physics_interpolation_fraction())
    else:pick_face.clear_pose()
    # 120 Hz maximum integrator step; render camera stays continuous at 30/60/144.
    var before:=painted_camera_y()
    warp_vfx.advance(dt/maxf(Engine.time_scale,.01))
    var remain:=minf(dt,0.1)
    while remain>0.000001:
        var step:=minf(remain,1.0/120.0)
        remain-=step
        var py:=absolute_pick_y()
        var sy:=py-render_camera_abs
        # Follow downward progress without chasing each small rebound. Extreme
        # upwards bounce invokes a continuous safety correction, not a snap.
        var relative_y:=pick.linear_velocity.y-render_camera_v
        var predicted_y:=sy+clampf(relative_y*.15,-150.0,150.0)
        var top:=smoothstep(0.0,1.0,clampf((300.0-minf(sy,predicted_y))/140.0,0.0,1.0))
        var bottom:=smoothstep(0.0,1.0,clampf((maxf(sy,predicted_y)-625.0)/180.0,0.0,1.0))
        var target:=maxf(-315.0,deepest_y-520.0)
        var normal_a:=clampf(3.5*3.5*(target-render_camera_abs)-2.0*3.5*render_camera_v,-3500.0,3500.0)
        # Near real screen edges, continuous predictive velocity feedforward
        # catches fast motion without teleporting the camera or the body.
        var danger:=maxf(top,bottom)
        var goal_y:=350.0 if top>bottom else 580.0
        var goal_v:=clampf(pick.linear_velocity.y+5.0*(sy-goal_y),-1450.0,1450.0)
        var safety_a:=clampf((goal_v-render_camera_v)/.12,-6500.0,6500.0)
        var wanted_a:=lerpf(normal_a,safety_a,danger)
        render_camera_a=move_toward(render_camera_a,wanted_a,(10000.0+45000.0*danger)*step)
        var nv:=clampf(render_camera_v+render_camera_a*step,-1450.0,1450.0)
        render_camera_abs+=(render_camera_v+nv)*0.5*step
        render_camera_v=nv
    camera.position.y=painted_camera_y();camera.force_update_scroll()
    if floori(before/CELL)!=floori(painted_camera_y()/CELL):queue_redraw()
    front.queue_redraw();back.queue_redraw()

func absolute_camera_y()->float:return camera_y+row_offset*CELL
func cell_to_local(cell:Vector2i)->Vector2:return Vector2(cell.x*CELL,(cell.y-row_offset)*CELL)
func depth_m()->int:
    return maxi(0,floori((deepest_y-RunLayout.SURFACE_ROW*CELL)/CELL))

func _endless_pressure_band()->int:
    return mini(5,depth_m()/64)

func _clear_trial_notices()->void:
    _trial_preview={}
    _trial_targets.clear()
    _trial_queue.clear()
    _trial_left=0.0
    _trial_sample=Vector3i(-1,-1,-1)

func _start_trial_notices(profile:Dictionary)->void:
    _clear_trial_notices()
    # Use a private projection. Only the normal settlement may update the bank.
    _trial_preview={"best_depth":profile.best_depth.duplicate(),
        "collection":{"challenges":profile.collection.challenges.duplicate(true)}}
    for id in Trials.GOALS:
        if Trials.progress(profile,id)<Trials.GOALS[id].goal:_trial_targets.append(id)
    # Restored runs already include the loot and depth earned before suspension.
    _sample_trials(false)

func _sample_trials(announce:bool)->void:
    if _trial_targets.is_empty():return
    var sample:=Vector3i(depth_m(),destroyed_count,trial_healthy)
    if sample==_trial_sample:return
    _trial_sample=sample
    var depths:Dictionary=_trial_preview.best_depth
    depths[active_world]=maxi(depths[active_world],sample.x)
    var stats:={"blocks":destroyed_count,"tnt":tnt_count,"burst":trial_burst,"healthy":trial_healthy}
    Trials.record(_trial_preview.collection.challenges,stats,progression.get_run_loot(),active_world)
    for id in _trial_targets.duplicate():
        if Trials.progress(_trial_preview,id)<Trials.GOALS[id].goal:continue
        _trial_targets.erase(id)
        if announce:
            if _trial_queue.is_empty():_trial_left=TRIAL_NOTICE_SECONDS
            _trial_queue.append(id)

func trial_notice()->String:
    if mode!=FALLING or manual_paused or _trial_queue.is_empty() or get_tree().paused:return ""
    if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return ""
    return _trial_queue[0]

func _advance_trial_notices(real_dt:float)->void:
    if mode!=FALLING or manual_paused or get_tree().paused:return
    if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return
    if not _trial_queue.is_empty():
        _trial_left-=real_dt
        if _trial_left<=0.000001:
            _trial_queue.pop_front()
            _trial_left=0.0 if _trial_queue.is_empty() else TRIAL_NOTICE_SECONDS
    _sample_trials(true)

func _clear_pressure_notice()->void:
    _pressure_notice_band=0
    _pressure_notice_left=0.0

func _advance_pressure_notice(dt:float)->void:
    if mode!=FALLING or active_world!="endless" or manual_paused or not is_inside_tree() or get_tree().paused:return
    if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return
    var band:=_endless_pressure_band()
    if band>_pressure_notice_band:
        # If a high-water update skips bands, show only the current cumulative
        # wear, never queue outdated percentages. A rebase/bounce cannot undo it.
        _pressure_notice_band=band
        _pressure_notice_left=PRESSURE_NOTICE_SECONDS
    elif _pressure_notice_left>0.0:
        _pressure_notice_left=maxf(0.0,_pressure_notice_left-maxf(0.0,dt)/float(RUN_SPEEDS[speed_index]))
        if _pressure_notice_left<0.000001:_pressure_notice_left=0.0

func pressure_notice_percent()->int:
    if mode!=FALLING or active_world!="endless" or _pressure_notice_left<=0.0 or manual_paused or not is_inside_tree() or get_tree().paused:return 0
    if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return 0
    return 6*_pressure_notice_band

func pressure_notice_alpha()->float:
    if pressure_notice_percent()==0:return 0.0
    return smoothstep(0.0,.28,_pressure_notice_left)

func pressure_notice_scale()->float:
    if pressure_notice_percent()==0:return 1.0
    var age:=PRESSURE_NOTICE_SECONDS-_pressure_notice_left
    return 1.0+.07*(1.0-smoothstep(0.0,.22,age))

func _material_at(x:int,y:int)->int:
    return layout.cell_at(Vector2i(x,y)) if layout!=null else -1

func _load_chunk(index:int)->void:
    if loaded_chunks.has(index) or index < -1:return
    var materials:PackedInt32Array=layout.chunk(index)
    var first:int=RunLayout.chunk_start(index)
    for i in materials.size():
        var k:int=materials[i]
        if k<0:continue
        var c:=Vector2i(i%COLS,first+floori(float(i)/COLS))
        if journal.destroyed(c):continue
        tiles[c]=k
        var body:=_make_tile_body(c,k)
        body.set_meta(&"cell",c);colliders[c]=body
        if EnergyBuffs.is_energy(k):
            var shimmer:=Sprite2D.new()
            shimmer.texture=terrain_texture(c)
            shimmer.scale=Vector2.ONE*CELL/float(shimmer.texture.get_width())
            shimmer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
            shimmer.material=_energy_shimmer
            shimmer.self_modulate=ENERGY_COLORS[k-EnergyBuffs.GROWTH]
            body.add_child(shimmer)
        var saved:Dictionary=journal.damage(c)
        if not saved.is_empty():block_damage.damaged[c]=saved
    loaded_chunks[index]=true

func _remove_tile_body(cell:Vector2i)->void:
    if not colliders.has(cell):return
    var body:StaticBody2D=colliders[cell]
    colliders.erase(cell)
    if is_instance_valid(body):
        # Detach immediately; queued stale contact identities are rejected.
        if body.get_parent()==collider_root:collider_root.remove_child(body)
        body.queue_free()

func _unload_chunk(index:int)->void:
    if not loaded_chunks.has(index):return
    var first:int=RunLayout.chunk_start(index)
    for y in range(first,first+RunLayout.CHUNK_ROWS):
        for x in COLS:
            var c:=Vector2i(x,y)
            if block_damage.damaged.has(c):journal.save_damage(c,block_damage.damaged[c])
            block_damage.erase(c);tiles.erase(c);_remove_tile_body(c)
    loaded_chunks.erase(index)

func _sync_window()->void:
    if layout==null or not is_instance_valid(pick):return
    var abs_y:=absolute_pick_y()
    var abs_cam:=absolute_camera_y()
    # Camera-only catchup for unusual but real bounces. Never move or award
    # the tool. Keep viewport and reachable tool region in the same window.
    if abs_y-abs_cam < -240 or abs_y-abs_cam > 1280:
        abs_cam=maxf(0,abs_y-568)
        camera_y=abs_cam-row_offset*CELL
        camera.position.y=painted_camera_y();camera.force_update_scroll()
    var low:=maxi(-1,RunLayout.chunk_index(floori(minf(abs_y,abs_cam)/CELL))-STREAM_MARGIN)
    var high:=maxi(low,RunLayout.chunk_index(floori(maxf(abs_y,abs_cam+1040)/CELL))+STREAM_MARGIN)
    var keep:Dictionary={}
    for index in range(low,high+1):keep[index]=true
    # Do not unload touching/pending cells or the full TNT neighbor ring.
    for c:Vector2i in pending:
        for y in [c.y-1,c.y,c.y+1]:keep[RunLayout.chunk_index(y)]=true
    for body in pick.get_colliding_bodies():
        if is_instance_valid(body) and body.has_meta(&"cell"):
            var c:Vector2i=body.get_meta(&"cell")
            if colliders.get(c)==body:
                for y in [c.y-1,c.y,c.y+1]:keep[RunLayout.chunk_index(y)]=true
    var changed:=false
    for index in loaded_chunks.keys():
        if not keep.has(index):_unload_chunk(index);changed=true
    var ordered:Array=keep.keys();ordered.sort()
    for index:int in ordered:
        if not loaded_chunks.has(index):_load_chunk(index);changed=true
    peak_chunks=maxi(peak_chunks,loaded_chunks.size())
    if changed:queue_redraw()

func _maybe_rebase()->bool:
    if not is_instance_valid(pick) or absf(pick.position.y)<REBASE_ROWS*CELL or not pending.is_empty():return false
    # Avoid moving the local origin during accepted tile contact. With 16
    # row aligned shifts, the absolute tile identity never changes.
    for body in pick.get_colliding_bodies():
        if is_instance_valid(body) and body.has_meta(&"cell"):return false
    var shift_rows:=floori(pick.position.y/(RunLayout.CHUNK_ROWS*CELL))*RunLayout.CHUNK_ROWS
    if shift_rows==0:return false
    var offset:=Vector2(0,shift_rows*CELL)
    var v:=pick.linear_velocity;var w:=pick.angular_velocity
    pick.position-=offset
    # Rigid bodies are server-authoritative. Commit the shifted transform
    # immediately or the following tick can restore the pre-rebase position,
    # erroneously doubling absolute depth. Preserve both velocities exactly.
    pick.force_update_transform()
    PhysicsServer2D.body_set_state(pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,pick.global_transform)
    PhysicsServer2D.body_set_state(pick.get_rid(),PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY,v)
    PhysicsServer2D.body_set_state(pick.get_rid(),PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY,w)
    pick.linear_velocity=v;pick.angular_velocity=w
    for body in colliders.values():
        body.position-=offset
        body.force_update_transform()
        PhysicsServer2D.body_set_state(body.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,body.global_transform)
    for chip in chips:chip.p-=offset
    tnt_vfx.rebase(offset)
    row_offset+=shift_rows
    if is_instance_valid(warp_vfx):warp_vfx.sync_anchors()
    camera_y-=offset.y
    camera.position.y=painted_camera_y();camera.force_update_scroll()
    rebases+=1;queue_redraw()
    return true

func terrain_texture(c: Vector2i) -> Texture2D:
    var k: int = tiles[c]
    var v := posmod(c.x*7+c.y*13+c.x*c.y*3+layout.variant_salt,VARIANT_COUNTS[k])
    return variants[k][v]

func active_decorations() -> Array[Dictionary]:
    var result:Array[Dictionary]=[]
    if active_world!="ordinary" or layout==null:return result
    for x in COLS:
        var y:int=layout.surface_heights[x]
        if tiles.get(Vector2i(x,y),-1)!=GRASS or posmod(x+layout.variant_salt,3)!=0:continue
        var d:Dictionary=DECORATIONS[posmod(x+layout.variant_salt,DECORATIONS.size())].duplicate()
        d.x=x;d.y=y;result.append(d)
    return result

func workshop_open()->bool:
    return is_instance_valid(workshop) and workshop.visible

func base_open()->bool:
    return is_instance_valid(front) and front.get("base_view")!=null and front.base_view.opened

func open_base()->bool:
    if update_modal_visible():return false
    if not menu_open or mode!=READY or progression.active() or progression.pending_save() or progression.profile_blocked() or not progression.base_unlocked():return false
    if base_open() or workshop_open() or settings_open() or front.collection.opened or mobile.inactive() or mobile.resume_required:return false
    if get_tree().paused:return false
    if not front.base_view.open(self):return false
    mobile.refresh_safe_area()
    mobile.gesture.invalidate_active()
    feedback.ui("open")
    front.queue_redraw()
    return true

func base_action(action:String)->bool:
    if not base_open() or not menu_open or mode!=READY or mobile.inactive() or mobile.resume_required:return false
    if not action.begins_with("base_"):return false
    # Back remains valid for a notice or failed save; all writes remain
    # fenced by the model. Invalidate the current cohort, including a held
    # finger when an Android Back request closes a layer of this view.
    mobile.gesture.invalidate_active()
    var changed:bool=front.base_view.action(self,action)
    if changed:mobile.refresh_safe_area()
    if changed:feedback.ui("tap" if base_open() else "close")
    front.queue_redraw()
    return changed

# Base follows the approved result → main menu → Base route, preserving
# the campaign preview and Back-to-menu behavior. Capture the precise result
# target before that preview reset; 40/40 still allows inspection/exchange.
func open_result_base()->bool:
    if not _result_overlay_allowed() or not progression.base_unlocked():return false
    var summary:=result_summary()
    if summary.get("world","")!="endless" or not summary.get("saved",false):return false
    var target:Dictionary=progression.result_guidance().get("base",{})
    if not open_main_menu(false) or not open_base():return false
    if not target.is_empty():front.base_view.selected=String(target.module)
    front.queue_redraw()
    return true

# Trials remain true read-only navigation over the settled result; opening
# the page cannot claim the reward or reset the attempt.
func open_result_trial()->bool:
    if not _result_overlay_allowed():return false
    var guide:Dictionary=progression.result_guidance()
    if guide.get("primary","")!="claim":return false
    var trial:Dictionary=guide.get("trial",{})
    if trial.is_empty():return false
    var index:int=progression.Challenges.GOALS.keys().find(trial.id)
    if index<0 or not front.collection.action(self,"main_collection"):return false
    front.collection.tab=3
    front.collection.trial_page=floori(index/3.0)
    front.collection.focus_trial=trial.id
    mobile.gesture.invalidate_active()
    feedback.ui("open")
    front.queue_redraw()
    return true

# General Collection shortcut is an overlay of the current settled result.
# No reset, re-open Workshop, settlement or reward operation.
func open_result_collection()->bool:
    if not _result_overlay_allowed() or update_modal_visible() or not front.result_action_rect("collection",mobile.safe_area).has_area():return false
    if not front.collection.action(self,"main_collection"):return false
    mobile.gesture.invalidate_active()
    mobile.refresh_safe_area()
    feedback.ui("open")
    front.queue_redraw()
    return true

func _result_overlay_allowed()->bool:
    return mode==ENDED and not menu_open and not progression.pending_save() and not progression.active() and not progression.profile_blocked() and not workshop_open() and not settings_open() and not base_open() and not front.collection.opened and not mobile.inactive() and not mobile.resume_required and not get_tree().paused

func settings_open()->bool:
    return is_instance_valid(settings) and settings.visible

func _apply_feedback_preferences()->void:
    var prefs:Dictionary=feedback_preferences.snapshot()
    var effects:float=feedback_preferences.gain_db("effects")
    sfx.effects_db=effects
    feedback.effects_db=effects
    mine_audio.set_mix(feedback_preferences.gain_db("music"),feedback_preferences.gain_db("ambience"),effects)
    sfx.set_enabled(bool(prefs.sound) and effects> -100.0)
    feedback.set_preferences(bool(prefs.sound),bool(prefs.vibration))

func open_settings()->bool:
    if update_modal_visible():return false
    if base_open() or end_confirm_open or (mode!=READY and not (mode==FALLING and manual_paused)) or workshop_open() or settings_open() or not is_instance_valid(settings) or mobile.inactive() or mobile.resume_required:return false
    var prefs:Dictionary=feedback_preferences.snapshot()
    settings.configure(bool(prefs.sound),bool(prefs.vibration),feedback_preferences.levels())
    settings.set_notice("")
    settings.set_safe_area(mobile.safe_area)
    settings.show()
    _sync_update_menu(false)
    run_start_error=""
    mobile.gesture.invalidate_active()
    feedback.ui("settings")
    front.queue_redraw()
    return true

func close_settings()->void:
    if not settings_open():return
    mobile.quarantine_dialog_contacts(settings.held_contacts())
    settings.hide()
    feedback.ui("close")
    front.queue_redraw()

func _change_volume(kind:String,level:int)->void:
    if not settings_open() or mobile.inactive() or mobile.resume_required:return
    var ok:bool=feedback_preferences.set_level(kind,level)
    if ok:_apply_feedback_preferences()
    var prefs:Dictionary=feedback_preferences.snapshot()
    settings.configure(bool(prefs.sound),bool(prefs.vibration),feedback_preferences.levels())
    settings.set_notice("" if ok else "Не удалось сохранить настройку")
    if ok:feedback.ui("tap")

func _change_feedback_preference(kind:String,enabled:bool)->void:
    if not settings_open() or mobile.inactive() or mobile.resume_required:return
    var old:Dictionary=feedback_preferences.snapshot()
    var ok:bool=feedback_preferences.set_enabled(kind,enabled)
    if ok:_apply_feedback_preferences()
    var prefs:Dictionary=feedback_preferences.snapshot()
    settings.configure(bool(prefs.sound),bool(prefs.vibration),feedback_preferences.levels())
    settings.set_notice("" if ok else "Не удалось сохранить настройку")
    if ok and old!=prefs:feedback.ui("tap")

# Manual pause preserves the live run rather than resetting/freezing the
# pickaxe state individually. Tree pause stops physics, FX and game clocks.
func pause_run()->bool:
    if mode!=FALLING or menu_open or manual_paused or end_confirm_open or settings_open() or workshop_open() or mobile.inactive() or mobile.resume_required:return false
    return _enter_run_pause(true)

# OS interruptions and checkpoint restore share the same pause UI and frozen
# state, without playing a user-interface open sound/haptic in the background.
func _enter_run_pause(with_feedback:bool=false)->bool:
    if mode!=FALLING or manual_paused:return false
    manual_paused=true
    if _warp_ray_frame>=0:_warp_ray_resume_step=true
    if is_instance_valid(bonus_toast):bonus_toast.set_context(Rect2(),false)
    mobile.gesture.invalidate_active()
    sfx.stop_all()
    feedback.set_manual_paused(true)
    get_tree().paused=true
    _restore_clock()
    if with_feedback:feedback.ui("open")
    front.queue_redraw()
    return true

func resume_run()->bool:
    if not manual_paused or end_confirm_open or mode!=FALLING or settings_open() or mobile.inactive() or mobile.resume_required:return false
    mobile.gesture.invalidate_active()
    restored_pause=false
    manual_paused=false
    feedback.set_manual_paused(false)
    get_tree().paused=false
    sync_run_speed()
    feedback.ui("resume")
    front.queue_redraw()
    return true

# Main/confirmation transitions invalidate pointer-down semantics. A click
# which began on a prior screen must never mean "drop" or "finish" on release.
func menu_play()->bool:
    return _enter_mine("")

func menu_endless()->bool:
    if not progression.can_enter_endless():return false
    return _enter_mine("endless")

func _enter_mine(world_override:String)->bool:
    if update_modal_visible():return false
    if not menu_open or mode!=READY or progression.profile_blocked() or progression.active() or settings_open() or workshop_open() or mobile.inactive() or mobile.resume_required:return false
    if front.collection.opened or base_open():return false
    if _run_world_override!=world_override:
        _run_world_override=world_override
        reset_run()
    menu_open=false
    mobile.refresh_safe_area()
    mobile.gesture.invalidate_active()
    feedback.ui("mine")
    front.queue_redraw()
    return true

func open_main_menu(play_feedback:bool=true)->bool:
    if menu_open or mode==FALLING or manual_paused or end_confirm_open or progression.active() or progression.pending_save() or settings_open() or workshop_open() or base_open() or front.collection.opened or mobile.inactive() or mobile.resume_required:return false
    var was_endless:=not _run_world_override.is_empty()
    _run_world_override=""
    if mode==ENDED or was_endless:reset_run()
    if mode!=READY:return false
    menu_open=true
    mobile.refresh_safe_area()
    run_start_error=""
    mobile.gesture.invalidate_active()
    if play_feedback:feedback.ui("close")
    front.queue_redraw()
    return true

func request_end_run()->bool:
    if mode!=FALLING or not manual_paused or end_confirm_open or not progression.active() or progression.pending_save() or settings_open() or workshop_open() or mobile.inactive() or mobile.resume_required:return false
    end_confirm_open=true
    mobile.gesture.invalidate_active()
    feedback.ui("tap")
    front.queue_redraw()
    return true

func cancel_end_run()->bool:
    if not end_confirm_open or not manual_paused or mode!=FALLING or mobile.inactive():return false
    end_confirm_open=false
    mobile.gesture.invalidate_active()
    feedback.ui("close")
    front.queue_redraw()
    return true

func confirm_end_run()->bool:
    if not end_confirm_open or not manual_paused or mode!=FALLING or not progression.active() or progression.pending_save() or run_token!=progression.active_token() or settings_open() or workshop_open() or mobile.inactive() or mobile.resume_required:return false
    # Finish while physics is still paused: all measured contacts/tally are
    # fixed. Then unpause presentation only, with the pickaxe frozen; even
    # a failed save stays on results and cannot start another attempt.
    mobile.gesture.invalidate_active()
    end_confirm_open=false
    sfx.stop_all()
    feedback.cancel_gameplay()
    _finish(false,"manual")
    manual_paused=false
    feedback.set_manual_paused(false)
    get_tree().paused=mobile.inactive() or mobile.resume_required
    front.queue_redraw()
    return true

func retry_run_save()->bool:
    if mode!=ENDED or not progression.pending_save() or progression.profile_blocked() or not progression.active() or menu_open or manual_paused or settings_open() or workshop_open() or mobile.inactive() or mobile.resume_required:return false
    mobile.gesture.invalidate_active()
    # The model freezes the first terminal depth, loot, reason and duration;
    # the retry arguments cannot replace them.
    var ok:bool=progression.finish_run(0,false,progression.active_token())
    if ok:
        end_time=0
        feedback.ui("tap")
    front.queue_redraw()
    return ok

func result_summary()->Dictionary:
    return progression.result_summary()

func tap_target(point:Vector2)->String:
    if settings_open() or workshop_open() or not is_instance_valid(front):return "blocked"
    var safe:Rect2=mobile.safe_area if is_instance_valid(mobile) else Rect2(0,0,480,1040)
    var update:=update_modal_snapshot()
    if not update.is_empty():return front.update_dialog.target(safe,point,update)
    if base_open():
        var action:String=front.base_view.target(point,safe)
        return action if action.begins_with("base_") else "blocked"
    if front.collection.opened:return front.collection.target(point,safe)
    if menu_open:
        if front.has_method("menu_action_rect"):
            if progression.base_unlocked() and front.menu_action_rect("base",safe).has_point(point):return "main_base"
            if progression.can_enter_endless() and front.menu_action_rect("endless",safe).has_point(point):return "main_endless"
            for k in ["play","workshop","settings","collection"]:
                if front.menu_action_rect(k,safe).has_point(point):return "main_"+k
        return "blocked"
    if mode==FALLING:
        if manual_paused:
            if end_confirm_open:
                if front.has_method("confirm_action_rect"):
                    if front.confirm_action_rect("cancel",safe).has_point(point):return "confirm_cancel"
                    if front.confirm_action_rect("finish",safe).has_point(point):return "confirm_finish"
                return "blocked"
            if front.pause_action_rect("continue",safe).has_point(point):return "pause_continue"
            if front.pause_action_rect("settings",safe).has_point(point):return "pause_settings"
            if front.pause_action_rect("finish",safe).has_point(point):return "pause_finish"
            return "blocked"
        if is_instance_valid(mobile) and not mobile.resume_required and front.pause_rect(safe).has_point(point):return "pause"
        if speed_limit>0 and not mobile.resume_required and front.speed_rect(safe).has_point(point):return "speed"
        if front.has_method("ability_target"):
            var action:String=front.ability_target(point)
            if not action.is_empty():return action
        return "play"
    if mode==ENDED:
        # Read-only pages can inspect all held loot while a terminal write is
        # pending. Retry remains the sole write, and all navigation blocked.
        if front.loot_page_count()>1:
            if front.loot_page_button(-1,safe).has_point(point):return "loot_prev"
            if front.loot_page_button(1,safe).has_point(point):return "loot_next"
        if progression.pending_save():
            if front.result_action_rect("retry",safe).has_point(point):return "result_retry"
            return "blocked"
        if front.result_action_rect("workshop",safe).has_point(point):return "workshop"
        if front.result_action_rect("claim",safe).has_point(point):return "result_claim"
        if front.result_action_rect("collection",safe).has_point(point):return "result_collection"
        if front.result_action_rect("base",safe).has_point(point):return "result_base"
        if front.result_action_rect("restart",safe).has_point(point):return "result_restart"
        if front.result_action_rect("menu",safe).has_point(point):return "result_menu"
        return "blocked"
    if mode==READY:
        if front.has_method("ready_menu_rect") and front.ready_menu_rect(safe).has_point(point):return "ready_menu"
        if front.settings_rect(safe).has_point(point):return "settings"
        if front.workshop_rect(safe).has_point(point):return "workshop"
    return "play"

func open_workshop()->bool:
    if update_modal_visible():return false
    if base_open() or front.collection.opened or mode==FALLING or progression.active() or workshop_open() or settings_open() or not is_instance_valid(workshop) or (is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required)):return false
    var credited:Dictionary=progression.latest_loot.duplicate(true)
    for id in progression.latest_run.get("overflow",{}):
        credited[id]=maxi(0,int(credited.get(id,0))-int(progression.latest_run.overflow[id]))
    var destination:Dictionary=progression.result_guidance().get("workshop",{}) if mode==ENDED and not menu_open else {}
    workshop.configure(progression,credited,destination)
    if not progression.get_profile_notice().is_empty():workshop.set_notice(progression.get_profile_notice())
    workshop.set_presentation(mobile.safe_area,mobile.ui_expanded,mobile.min_hit)
    workshop.show()
    mobile.refresh_safe_area()
    run_start_error=""
    if destination.get("ready",false) and destination.get("tab","")=="upgrades":
        var button:Control=workshop.get_control("upgrade_"+String(destination.branch))
        if is_instance_valid(button):button.grab_focus()
    mobile.gesture.invalidate_active()
    feedback.ui("open")
    return true

# Hide, rather than close/reconfigure, the workshop: preserve selected page,
# tool, inventory and the original underlying menu/result/ready screen.
func open_workshop_collection()->bool:
    if not workshop_open() or _collection_from_workshop or update_modal_visible() or mode==FALLING or manual_paused or end_confirm_open or get_tree().paused or mobile.inactive() or mobile.resume_required or progression.pending_save() or progression.profile_blocked() or progression.active() or settings_open() or base_open() or front.collection.opened:return false
    if not front.collection.action(self,"main_collection"):return false
    _collection_from_workshop=true
    mobile.quarantine_dialog_contacts(workshop.held_contacts())
    workshop.hide()
    mobile.refresh_safe_area()
    front.queue_redraw()
    feedback.ui("open")
    return true

func restore_workshop_from_collection()->bool:
    if not _collection_from_workshop or front.collection.opened:return false
    _collection_from_workshop=false
    mobile.gesture.invalidate_active()
    # Claiming a reward may change visible quantities/dots; refresh only
    # the projection, never call configure() which resets view selection.
    workshop.refresh()
    workshop.show()
    mobile.refresh_safe_area()
    front.queue_redraw()
    return true

func close_workshop(with_feedback:bool=true)->void:
    if not workshop_open():return
    mobile.quarantine_dialog_contacts(workshop.held_contacts())
    workshop.hide()
    mobile.refresh_safe_area()
    if mode==READY:reset_run()
    front.queue_redraw()
    if with_feedback:feedback.ui("close")

func _workshop_play()->void:
    if not workshop_open():return
    close_workshop(false)
    if menu_open:menu_play();return
    if mode==ENDED:reset_run()
    if mode==READY:feedback.ui("mine")

func _workshop_view_feedback(kind:String)->void:
    if workshop_open() and not mobile.inactive() and not mobile.resume_required and kind in ["tap","tab"]:
        feedback.ui(kind)

func _workshop_action(action:String,payload:Dictionary)->void:
    if not workshop_open() or mode==FALLING or mobile.inactive() or mobile.resume_required:return
    if action=="open_collection":
        open_workshop_collection()
        return
    var id:String=String(payload.get("tool_id",""))
    var before:Dictionary=progression.snapshot()
    var ok:=false
    match action:
        "craft":ok=progression.craft(id)
        "upgrade":ok=progression.upgrade(id,String(payload.get("kind","")))
        "equip":ok=progression.equip(id)
        "select_world":
            ok=progression.select_world(String(payload.get("world_id","")))
            if ok:_run_world_override=""
        _:return
    workshop.refresh()
    workshop.set_notice("" if ok else progression.last_error)
    if ok and progression.snapshot()!=before:
        if action=="craft":workshop.celebrate_craft(id)
        feedback.ui("world" if action=="select_world" else action)

func press_action() -> void:
    if menu_open or workshop_open() or settings_open() or base_open() or front.collection.opened or manual_paused or end_confirm_open or progression.pending_save():return
    if mode == READY:
        drop()
    elif mode == ENDED:
        reset_run()
        if mode==READY:feedback.ui("restart")

func drop() -> void:
    if mode != READY or menu_open or workshop_open() or settings_open() or progression.pending_save() or (is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required or get_tree().paused)):
        return
    var preview:Dictionary=progression.preview_run() if _run_world_override.is_empty() else progression.preview_run(_run_world_override)
    if preview.is_empty():
        run_start_error=progression.get_profile_notice() if progression.profile_blocked() else "Не удалось подготовить новую шахту"
        front.queue_redraw()
        return
    if layout_seed!=preview.seed or active_world!=preview.world or active_tool!=progression.snapshot().selected_tool:reset_run()
    var run:Dictionary=progression.begin_run() if _run_world_override.is_empty() else progression.begin_run(_run_world_override)
    if run.is_empty():
        run_start_error=String(progression.last_error)
        if run_start_error.is_empty():run_start_error="Не удалось начать забег; повторите попытку"
        front.queue_redraw()
        return
    run_start_error=""
    assert(run.seed==layout_seed)
    progression._run.layout_version=layout_version
    # The READY preview is regenerated on workshop selection before drop.
    # Capture immutable run stats; no craft/selection changes mid-flight.
    _capture_base_run_levels()
    max_durability=_lifted_capacity(int(run.hp))
    durability=max_durability
    run_resistance=float(run.resistance);run_power=int(run.power)
    original_max_hp=max_durability;original_resistance=run_resistance;original_power=run_power
    original_durability_rank=int(run.durability_rank);original_efficiency_rank=int(run.efficiency_rank)
    run_token=int(run.token)
    ability.reset(active_tool,int(run.mastery_rank))
    var profile:Dictionary=progression.snapshot()
    run_best_m=int(profile.best_depth[run.world])
    _start_trial_notices(profile)
    speed_limit=2 if profile.tools.diamond.owned else (1 if profile.tools.iron.owned else 0)
    speed_index=mini(speed_index,speed_limit)
    record_crossed_at=-1.0
    active_run_seconds=0.0
    mode = FALLING
    sync_run_speed()
    demo_delay = -1
    pick.freeze = false
    pick.sleeping = false
    pick.linear_velocity = Vector2(-17,15)
    pick.angular_velocity = 2.1
    sfx.request("drop")
    feedback.queue_game("drop")
    front.queue_redraw()

func _on_contact(other: Node) -> void:
    if mode != FALLING or not other.has_meta(&"cell"):
        return
    var c: Vector2i = other.get_meta(&"cell")
    if tiles.has(c) and colliders.get(c)==other and not pending.has(c):
        pending.append(c)
        contact_entry_motion[c]=[contact_previous_velocity,pick.linear_velocity,sfx.contact_epoch]

func is_run_buff(k:int)->bool:return k==ANVIL or k==WORKBENCH or EnergyBuffs.is_energy(k)

func _health_units()->int:return maxi(0,durability*BlockDurability.WEAR_SCALE-wear_remainder)
func _set_health_units(units:int)->void:
    var safe:=clampi(units,0,max_durability*BlockDurability.WEAR_SCALE)
    durability=ceili(float(safe)/BlockDurability.WEAR_SCALE)
    wear_remainder=durability*BlockDurability.WEAR_SCALE-safe
    if units>safe:wear_percent_remainder=0
func _change_effective_tool(id:String,new_max:int,new_resistance:float,new_power:int)->void:
    # A workbench changes capacity, power, tool and resistance. Preserve the
    # exact absolute fixed-point health, not the percentage; only an anvil
    # repairs. At terminal reversion, clamp solely to the original capacity.
    var old_units:=_health_units()
    max_durability=new_max;run_resistance=new_resistance;run_power=new_power;effective_tool=id
    _set_health_units(old_units)
    pick_tex=_load_texture(progression.get_tool_defs()[id].texture)
    if is_instance_valid(pick_face):
        pick_face.texture=pick_tex;pick_face.queue_redraw()
    if is_instance_valid(front):front.queue_redraw()
func anvil_feedback_strength()->float:
    return smoothstep(0.0,1.0,clampf(_anvil_feedback_left/BUFF_FEEDBACK_SECONDS,0.0,1.0)) if mode==FALLING else 0.0

func bench_feedback_strength()->float:
    return smoothstep(0.0,1.0,clampf(_bench_feedback_left/BUFF_FEEDBACK_SECONDS,0.0,1.0)) if mode==FALLING else 0.0

func _clear_buff_feedback()->void:
    _anvil_feedback_left=0.0;_bench_feedback_left=0.0
    if is_instance_valid(pick_face):pick_face.set_buff_glow(0.0)

func _advance_buff_feedback(dt:float)->void:
    if mode!=FALLING or manual_paused or get_tree().paused:return
    if _anvil_feedback_left<=0.0 and _bench_feedback_left<=0.0:return
    var elapsed:float=maxf(0.0,dt)/float(RUN_SPEEDS[speed_index])
    _anvil_feedback_left=maxf(0.0,_anvil_feedback_left-elapsed)
    _bench_feedback_left=maxf(0.0,_bench_feedback_left-elapsed)
    if is_instance_valid(pick_face):pick_face.set_buff_glow(bench_feedback_strength())

# The body itself always has unit scale. Resize only its fitted capsule
# primitives and the painted source rectangle; interpolated transforms remain
# correct and there is no hidden square hitbox.
func _energy_pose_clear(at:Vector2,scale_factor:float)->bool:
    if not is_instance_valid(pick):return false
    var ratio:=scale_factor/_energy_size
    var space:=get_world_2d().direct_space_state
    for child in pick.get_children():
        if not child is CollisionShape2D:continue
        var capsule:=child.shape as CapsuleShape2D
        if capsule==null:return false
        var probe:=CapsuleShape2D.new()
        probe.height=capsule.height*ratio
        probe.radius=capsule.radius*ratio
        var q:=PhysicsShapeQueryParameters2D.new()
        q.shape=probe
        q.collision_mask=1
        q.exclude=[pick.get_rid()]
        q.margin=0.01
        q.transform=Transform2D(pick.rotation+child.rotation,at+(child.position*ratio).rotated(pick.rotation))
        if not space.intersect_shape(q,1).is_empty():return false
    return true

func _sync_energy_size()->bool:
    if not is_instance_valid(pick) or not is_instance_valid(pick_face):return false
    var desired:float=EnergyBuffs.SCALE if energy.growth_ticks>0 else 1.0
    if is_equal_approx(desired,_energy_size):return true
    if desired>_energy_size and mode==FALLING:
        # Never enlarge a capsule through solid geometry: try a very small
        # local clearance correction and otherwise retry next physics tick.
        var found:=false
        for offset:Vector2 in [Vector2.ZERO,Vector2(0,-6),Vector2(-6,0),Vector2(6,0),Vector2(0,6),Vector2(0,-12),Vector2(-12,0),Vector2(12,0),Vector2(-12,-12),Vector2(12,-12),Vector2(0,12)]:
            if _energy_pose_clear(pick.position+offset,desired):
                if offset!=Vector2.ZERO:
                    _commit_energy_pose(pick.position+offset,pick.linear_velocity)
                    pending.clear();contact_entry_motion.clear()
                    next_strike_tick=maxi(next_strike_tick,mining_tick+2)
                found=true
                break
        if not found:return false
    var ratio:=desired/_energy_size
    for child in pick.get_children():
        if not child is CollisionShape2D:continue
        var capsule:=child.shape as CapsuleShape2D
        capsule.radius*=ratio
        capsule.height*=ratio
        child.position*=ratio
    _energy_size=desired
    pick_face.set_energy_scale(desired)
    return true

func _advance_energy()->void:
    if mode!=FALLING or manual_paused or get_tree().paused:return
    _energy_warp_flash_left=maxi(0,_energy_warp_flash_left-1)
    _energy_warp_failed_left=maxi(0,_energy_warp_failed_left-1)
    if energy.growth_ticks>0:
        energy.step()
        _sync_energy_size()
    elif _energy_size>1.0:
        _sync_energy_size()

# A shape-CCD sweep immediately following an instantaneous portal jump can
# produce a pathological native separation displacement even with a certified
# clear exit and normal velocity. Keep continuous ray CCD for this one real
# solver step, then return to the normal shape CCD.
# The certified destination and collision masks are untouched.
func _begin_warp_ray_step()->void:
    if _warp_ray_frame<0 and pick.continuous_cd!=RigidBody2D.CCD_MODE_CAST_SHAPE:return
    pick.continuous_cd=RigidBody2D.CCD_MODE_CAST_RAY
    _warp_ray_frame=Engine.get_physics_frames()
    _warp_ray_resume_step=false

func _restore_warp_shape_ccd()->void:
    if _warp_ray_frame>=0 and is_instance_valid(pick):pick.continuous_cd=RigidBody2D.CCD_MODE_CAST_SHAPE
    _warp_ray_frame=-1;_warp_ray_resume_step=false

func _advance_warp_ray_step()->void:
    if _warp_ray_frame<0 or mode!=FALLING or manual_paused or get_tree().paused:return
    if _warp_ray_resume_step:
        # A pause can happen before the first solver step. Rearm that one
        # step on the first *active* physics tick instead of wall time.
        _warp_ray_frame=Engine.get_physics_frames()
        _warp_ray_resume_step=false
    elif Engine.get_physics_frames()>_warp_ray_frame:
        _restore_warp_shape_ccd()

func _commit_energy_pose(target:Vector2,velocity:Vector2)->void:
    var spin:=pick.angular_velocity
    pick.position=target
    pick.force_update_transform()
    PhysicsServer2D.body_set_state(pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,pick.global_transform)
    PhysicsServer2D.body_set_state(pick.get_rid(),PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY,velocity)
    PhysicsServer2D.body_set_state(pick.get_rid(),PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY,spin)
    pick.linear_velocity=velocity
    pick.angular_velocity=spin
    pick.reset_physics_interpolation()
    pick_face.clear_pose()
func _prepare_legacy_warp(cell:Vector2i)->Vector2:
    var top_left:Vector2i=layout.warp_target(cell)
    if top_left.x<0:return Vector2.INF
    # The generated 2x2 shaft pocket is always clear in the base layout;
    # enforce bounds and actual body shape again, after streaming.
    for y in 2:
        for x in 2:
            var c:=top_left+Vector2i(x,y)
            _load_chunk(RunLayout.chunk_index(c.y))
            if tiles.has(c):return Vector2.INF
    var center:=cell_to_local(top_left)+Vector2.ONE*CELL
    # Intersect the actual admissible landing interval with the pocket's
    # middle region. Most contacts pass the centre test immediately. For
    # side approaches, sample only the remaining legal portion.
    var lo:=Vector2(maxf(center.x-CELL*0.5,pick.position.x-CELL),maxf(center.y-CELL*0.5,pick.position.y+2*CELL))
    var hi:=Vector2(minf(center.x+CELL*0.5,pick.position.x+CELL),minf(center.y+CELL*0.5,pick.position.y+4*CELL))
    if lo.x>hi.x or lo.y>hi.y:return Vector2.INF
    var best:=center.clamp(lo,hi)
    if _energy_pose_clear(best,_energy_size):return best
    var candidates:Array[Vector2]=[]
    var nx:=maxi(1,ceili((hi.x-lo.x)/5.0))
    var ny:=maxi(1,ceili((hi.y-lo.y)/5.0))
    for ix in nx+1:
        for iy in ny+1:candidates.append(Vector2(lerpf(lo.x,hi.x,float(ix)/nx),lerpf(lo.y,hi.y,float(iy)/ny)))
    candidates.sort_custom(func(a:Vector2,b:Vector2)->bool:return a.distance_squared_to(center)<b.distance_squared_to(center))
    for candidate:Vector2 in candidates:
        if _energy_pose_clear(candidate,_energy_size):return candidate
    return Vector2.INF

func _prepare_energy_warp(cell:Vector2i)->Vector2:
    _warp_cells.clear()
    if layout_version<3:
        var old:=_prepare_legacy_warp(cell)
        if old!=Vector2.INF:return old
        # The old air pocket cannot be changed in a resumed .37 run.
        # Its centre accommodates every fitted rotation (including Growth).
        var legacy:Vector2i=layout.warp_target(cell)
        if legacy.x<0:return Vector2.INF
        var center:=cell_to_local(legacy)+Vector2.ONE*CELL
        var delta:=center-pick.position
        if absf(delta.x)<=150.0 and delta.y>0.0 and delta.y<=360.0 and _energy_pose_clear(center,_energy_size):return center
        return Vector2.INF
    var top_left:Vector2i=layout.warp_target(cell)
    if top_left.x<0:return Vector2.INF
    var reserve:Array[Vector2i]=layout.warp_landing_cells(cell)
    for c in reserve:
        _load_chunk(RunLayout.chunk_index(c.y))
        if tiles.has(c) and not int(tiles[c]) in layout.replacement_materials():return Vector2.INF
    var snapped:=WarpLanding.unpack_position(WarpLanding.pack_position(pick.position))
    var local_start:=top_left-Vector2i(0,row_offset)
    var start:=Vector2(local_start)*CELL
    var fit:=WarpLanding.FIT
    # Snap to integer 1/1000px, and retain a little exact-distance margin.
    var lo:=Vector2(maxf(start.x+fit,snapped.x-2*CELL+.01),maxf(start.y+fit,snapped.y+2*CELL+.01))
    var hi:=Vector2(minf(start.x+2*CELL-fit,snapped.x+2*CELL-.01),minf(start.y+3*CELL-fit,snapped.y+4*CELL-.01))
    if lo.x>hi.x or lo.y>hi.y:return Vector2.INF # delayed, physically invalid contact: do not consume
    var mid:=start+Vector2(CELL,1.5*CELL)
    var grown:=_energy_size>1.
    var rotation:=WarpLanding.unpack_angle(WarpLanding.pack_angle(pick.rotation))
    var best:=Vector2.INF;var score:=INF
    # The 2x3 fitted rectangle gives a continuous certified interval.
    # Within it prefer the minimum number of actually occupied cells.
    var nx:=maxi(1,ceili((hi.x-lo.x)/3.0))
    var ny:=maxi(1,ceili((hi.y-lo.y)/3.0))
    var candidates:Array[Vector2]=[mid.clamp(lo,hi)]
    for ix in nx+1:
        for iy in ny+1:candidates.append(Vector2(lerpf(lo.x,hi.x,float(ix)/nx),lerpf(lo.y,hi.y,float(iy)/ny)))
    for candidate in candidates:
        var q:=WarpLanding.unpack_position(WarpLanding.pack_position(candidate))
        if not WarpLanding.within_fit(q,local_start,3):continue
        var footprint:=WarpLanding.footprint(q,rotation,grown,local_start,3)
        var used:Array[Vector2i]=[]
        for c in footprint:
            var absolute:=c+Vector2i(0,row_offset)
            if tiles.has(absolute):used.append(absolute)
        var s:=used.size()*100000.+q.distance_squared_to(mid)
        if s<score and _warp_candidate_clear(q,used):
            best=q;score=s;_warp_cells.assign(used)
    return best

func _warp_candidate_clear(at:Vector2,cleared:Array[Vector2i])->bool:
    var excluded:Array[RID]=[pick.get_rid()]
    for c in cleared:
        var body:StaticBody2D=colliders.get(c)
        if not is_instance_valid(body):return false
        excluded.append(body.get_rid())
    var space:=get_world_2d().direct_space_state
    for child in pick.get_children():
        if not child is CollisionShape2D:continue
        var q:=PhysicsShapeQueryParameters2D.new()
        q.shape=child.shape;q.collision_mask=1;q.exclude=excluded;q.margin=.01
        q.transform=Transform2D(pick.rotation+child.rotation,at+child.position.rotated(pick.rotation))
        if not space.intersect_shape(q,1).is_empty():return false
    return true


func _record_prepared_warp(cell:Vector2i,target:Vector2)->bool:
    # Validate all destinations before erasing the source or any host cell.
    if target==Vector2.INF:return false
    var metres:=(float(target.y)-float(pick.position.y))/CELL
    if layout_version==2 and (absf(target.x-pick.position.x)<=CELL and metres>=2.0 and metres<=4.0):
        # Preserve .37's receipt bytes for legal historical warps.
        return progression.record_warp_bonus(cell,layout.warp_reward_resource(cell),EnergyBuffs.warp_reward(metres),run_token,metres)
    return progression.record_warp_landing(cell,pick.position,target,pick.rotation,_energy_size>1.,_warp_cells,run_token,row_offset)

func _clear_warp_hosts()->void:
    # The ledger is already validated against this exact physical plan.
    # These are actual normal host blocks only; no direct hit/artifact/
    # charge/Gold/trial count, and no skipped intermediate rows are touched.
    for c in _warp_cells:
        var tex:=terrain_texture(c)
        journal.mark_warp_host(c)
        tiles.erase(c);block_damage.erase(c);_remove_tile_body(c)
        _spawn_chips(c,tex,3)


func _try_energy_warp(cell:Vector2i,target:Vector2=Vector2.INF)->bool:
    if target==Vector2.INF:target=_prepare_energy_warp(cell)
    if target==Vector2.INF:return false
    warp_vfx.remember_before_warp()
    var delta:=target-pick.position
    _begin_warp_ray_step()
    _commit_energy_pose(target,Vector2(0,clampf(pick.linear_velocity.y,90,450)))
    pending.clear();contact_entry_motion.clear()
    contact_previous_velocity=pick.linear_velocity
    previous_speed=pick.linear_velocity.length()
    deepest_y=maxf(deepest_y,absolute_pick_y())
    camera_y+=delta.y;render_camera_abs+=delta.y
    render_camera_v=0.0;render_camera_a=0.0
    camera.position.y=painted_camera_y();camera.force_update_scroll()
    _energy_warped=true;_energy_warp_flash_left=18
    _sync_window()
    queue_redraw()
    return true

func _activate_buff(kind:int,cell:Vector2i=ToolAbility.NO_CELL,warp_target:Vector2=Vector2.INF)->bool:
    if EnergyBuffs.is_energy(kind):
        if kind==EnergyBuffs.WARP:
            _last_warp_award=0
            if warp_target==Vector2.INF:
                _energy_warp_failed_left=48
                return false
            var entry_position:=Vector2(pick.position.x,absolute_pick_y())
            var proof:Dictionary=progression._warp_awards.get(progression._warp_key(cell),{})
            if proof.is_empty():return false
            _clear_warp_hosts()
            if not _try_energy_warp(cell,warp_target):return false
            _last_warp_award=int(proof.amount)+_warp_cells.size()
            # The typed source was counted by the accepted primary erasure.
            # Only the already recorded real reward and completed physical move
            # prove a successful Warp goal; hosts never enter normal tally.
            goals.warp_success()
            warp_landed.emit(entry_position,Vector2(pick.position.x,absolute_pick_y()),_warp_cells.duplicate(),_last_warp_award)
            _warp_cells.clear()
            return true
        energy.collect(kind)
        if kind==EnergyBuffs.GROWTH:goals.energy_begin(0);_sync_energy_size()
        elif kind==EnergyBuffs.RAGE:goals.energy_begin(1)
        elif kind==EnergyBuffs.SHIELD:goals.energy_begin(2)
        return true
    var benefited:=false
    var show_feedback:bool=mode==FALLING and progression.active() and run_token==progression.active_token() and not manual_paused and not get_tree().paused
    if kind==ANVIL and anvil_count<3:
        anvil_count+=1
        var rank:=int(_base_run_levels.repair)
        # 15% + one half percentage point per rank. Keep the legacy arithmetic
        # byte-for-byte on the zero-rank branch.
        var restored:=floori(float(max_durability*BlockDurability.WEAR_SCALE)*15.0/100.0)
        if rank>0:restored=max_durability*BlockDurability.WEAR_SCALE*(30+rank)/200
        var before:=_health_units()
        _set_health_units(before+restored)
        # A full-HP anvil is still consumed according to the original rules;
        # it must not pretend to have repaired health.
        benefited=_health_units()>before
        if show_feedback and benefited:
            _anvil_feedback_left=BUFF_FEEDBACK_SECONDS
    elif kind==WORKBENCH and bench_count<3:
        bench_count+=1
        var boosted:=false
        if effective_tool in ["void","legendary"]:
            var before:=void_overcharge
            void_overcharge=mini(3,void_overcharge+1)
            boosted=void_overcharge>before
        else:
            var next:String=NEXT_TIER[effective_tool]
            var stats:=Progression.ranked_stats(next,original_durability_rank,original_efficiency_rank)
            var hp:=maxi(max_durability,_lifted_capacity(int(stats.hp)))
            var resistance:=maxf(run_resistance,stats.resistance)
            var power:=maxi(run_power,stats.power)
            _change_effective_tool(next,hp,resistance,power)
            boosted=true
        benefited=boosted
        if show_feedback and boosted:
            _bench_feedback_left=BUFF_FEEDBACK_SECONDS
            if is_instance_valid(pick_face):pick_face.set_buff_glow(1.0)
    return benefited

# The active slot is run-local and never follows a temporary workbench upgrade.
const ABILITY_OFFSETS:=[Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]
const ABILITY_RARE:=[GOLD,LAPIS,EMERALD,DIAMOND,AMETHYST,FIRE_ORE,VOID_CRYSTAL,47,49]

func _ability_context()->bool:
    return mode==FALLING and not menu_open and not manual_paused and not restored_pause and not end_confirm_open and not get_tree().paused and not workshop_open() and not settings_open() and not base_open() and not front.collection.opened and is_instance_valid(mobile) and not mobile.inactive() and not mobile.resume_required and progression.active() and run_token==progression.active_token() and not progression.pending_save() and ability.tool==active_tool and _health_units()>0

func _ability_pick_cell()->Vector2i:
    return Vector2i(floori(pick.position.x/CELL),floori(pick.position.y/CELL)+row_offset)

func _ability_ordinary(cell:Vector2i)->bool:
    if not tiles.has(cell) or journal.destroyed(cell):return false
    var k:int=tiles[cell]
    # The collectible temple rune has its own area effect; it is never an
    # area target itself. Ordinary direct contact with it still works.
    if k==RunLayout.RUNE or k==TNT or is_run_buff(k):return false
    var body:StaticBody2D=colliders.get(cell) as StaticBody2D
    return is_instance_valid(body) and not body.is_queued_for_deletion() and body.get_parent()==collider_root and body.get_meta(&"cell",ToolAbility.NO_CELL)==cell and Progression.Defs.is_collectible(TERRAIN_ART[k])

func _weak_ability_cell(c:Vector2i)->bool:
    return _ability_ordinary(c) and block_hp_remaining(c)<=6

func _ability_fire_available()->bool:
    var origin:=_ability_pick_cell()
    for off:Vector2i in ABILITY_OFFSETS:
        if _weak_ability_cell(origin+off):return true
    return false

func _ability_ore()->Vector2i:
    var base:=_ability_pick_cell()
    var best:=ToolAbility.NO_CELL
    var best_distance:=float(9*CELL*CELL)+0.01
    var safe:Rect2=mobile.safe_area
    # At most 7 columns by 4 rows; no global sort, no walk over loaded chunks.
    for row in range(base.y,base.y+4):
        for x in range(maxi(0,base.x-3),mini(COLS,base.x+4)):
            var c:=Vector2i(x,row)
            if int(tiles.get(c,-1)) not in ABILITY_RARE or not _ability_ordinary(c):continue
            var center:=cell_to_local(c)+Vector2.ONE*(CELL*0.5)
            var relative:Vector2=center-pick.position
            if relative.y<=0.0 or not safe.has_point(Vector2(center.x,center.y-visual_camera_y())):continue
            var d:=relative.length_squared()
            if d<=9*CELL*CELL and d<best_distance:
                best_distance=d;best=c
    return best

func _ability_condition()->bool:
    match ability.tool:
        "wood":return _health_units()<max_durability*BlockDurability.WEAR_SCALE
        "fire":return _ability_fire_available()
        "void":return _ability_ore()!=ToolAbility.NO_CELL
    return true

func ability_status()->Dictionary:
    var ready:=ability.ready()
    return {"tool":ability.tool,"charge":ability.charge,"required":ability.required(),"ready":ready,
        "active":ability.active(),"usable":ready and _ability_context() and _ability_condition()}

func ability_detail()->String:
    if ability.tool=="iron":return "Износ −30%% · %d"%ability.hits
    if ability.tool=="gold":return "Осталось: %d/6"%ability.hits
    if ability.tool=="diamond":return "Усилений: %d"%ability.hits
    if ability.tool=="netherite":return "Сила +2 · %d"%ability.hits
    if ability.phase==ToolAbility.ARMED:return "До удара"
    if ability.tool=="legendary":return "Повтор удара"
    return ToolAbility.INFO[ability.tool][0]

func _announce_charge()->void:
    if _announced_charge or not ability.ready() or not _ability_context() or not _ability_condition():return
    _announced_charge=true
    ability_ready_at=active_run_seconds
    mine_audio.play_event("charged")

func _goal_energy_mask()->int:
    return int(energy.growth_ticks>0 and _energy_size>1.0) | (int(energy.rage_hits>0)<<1) | (int(energy.shield_hits>0)<<2)

func activate_ability()->bool:
    if not ability.ready() or not _ability_context():return false
    var target:=ToolAbility.NO_CELL
    if ability.tool=="void":
        target=_ability_ore()
        if target==ToolAbility.NO_CELL:return false
    elif not _ability_condition():return false
    if not ability.begin(target):return false
    goals.ability_begin(target)
    var old_health:=_health_units()
    var goal_mask:=_goal_energy_mask()
    _announced_charge=false
    ability_ready_at=-1.0
    var before_hp:=durability
    var before_blocks:=destroyed_count
    match ability.tool:
        "wood":_set_health_units(_health_units()+max_durability*BlockDurability.WEAR_SCALE*8/100)
        "fire":
            var center:=_ability_pick_cell()
            var left:=3
            for off:Vector2i in ABILITY_OFFSETS:
                var c:=center+off
                if _weak_ability_cell(c) and _ability_damage(c,block_hp_remaining(c)):
                    left-=1
                    if left==0:break
    if ability.tool=="wood":goals.wood_repair(old_health,_health_units(),max_durability*BlockDurability.WEAR_SCALE,depth_m(),goal_mask)
    elif ability.tool=="fire":goals.fire(destroyed_count-before_blocks,goal_mask)
    ability_message=ToolAbility.INFO[ability.tool][2]
    if ability.tool=="wood":ability_message="+%d прочности"%(durability-before_hp)
    if ability.tool=="fire":ability_message="Разрушено блоков: %d"%(destroyed_count-before_blocks)
    mine_audio.play_event(ability.tool)
    front.queue_redraw()
    return true

func _ability_damage(cell:Vector2i,amount:int)->bool:
    if not _ability_ordinary(cell) or amount<1:return false
    var material:int=tiles[cell]
    # Share actual HP, first-hit budget and paid history. Effect attribution
    # pays no additional tool wear; later physical hits pay their own damage.
    var result:Dictionary=block_damage.collateral_strike(cell,material,amount,_strike_budget(material,14))
    if result.is_empty():return false
    if result.broken:
        break_cluster(cell,false,false,false)
    else:
        journal.save_damage(cell,block_damage.damaged[cell])
        _spawn_chips(cell,terrain_texture(cell),1)
        queue_redraw()
    return true

func _ability_wave(cell:Vector2i,limit:int)->Array[Vector2i]:
    var hit:Array[Vector2i]=[]
    for off:Vector2i in ABILITY_OFFSETS:
        var target:=cell+off
        if _ability_damage(target,2):
            hit.append(target)
            limit-=1
            if limit==0:break
    return hit

func _step_ability()->void:
    if ability.phase!=ToolAbility.TIMED or not _ability_context():return
    if ability.tool=="void":
        var target:=ability.anchor
        if not _ability_ordinary(target) or int(tiles[target]) not in ABILITY_RARE:
            ability.clear_effect();return
        var center:=cell_to_local(target)+Vector2.ONE*(CELL*0.5)
        if center.y<=pick.position.y:ability.clear_effect();return
        var dx:=center.x-pick.position.x
        var before:=pick.linear_velocity.x
        # Never change y, rotation or contact impulses. If the solver already
        # exceeds the cap, don't hard-clamp it (that would exceed this budget).
        var allowed:=maxf(0.0,193.0-signf(dx)*before)
        var next:=before+signf(dx)*minf(minf(absf(dx),ToolAbility.PULL_STEP),allowed)
        if absf(next)<=193.0 and next!=before:pick.linear_velocity.x=next
    ability.ticks-=1
    if ability.ticks>0:return
    var cell:=ability.anchor
    var p:=ability.power
    var echo:=ability.tool=="legendary"
    ability.clear_effect()
    if echo:
        # Original cell may have broken/moved out of the window. Never recreate
        # it. Neighbours are resolved independently against the live journal.
        var primary:=_ability_damage(cell,maxi(1,p/2))
        var neighbors:=_ability_wave(cell,4)
        goals.echo(primary,neighbors.size(),_goal_energy_mask())

func _on_primary_collected(id:String,goal_mask:int=-1)->void:
    if ability.phase==ToolAbility.ARMED and ability.tool=="gold":
        var credited:bool=progression.record_ability_bonus(id,run_token)
        ability.use_hit()
        if credited:
            goals.gold(id,_goal_energy_mask() if goal_mask<0 else goal_mask)
            ability_message="Бонус за забег +%d"%progression.run_bonus_count()
            front.show_ability_use("gold",false)
    else:ability.earn_block()

# All values come from the already committed strike transaction, never from
# the nominal bonus recipe. Restore calls _activate_buff directly and does not
# enter this path; neither TNT chains nor duplicate contacts can announce.
func _pickup_health_text(before:int)->String:
    if _health_units()<=before:return "Прочность уже полная"
    # Both the HUD and this announcement use the same display ceiling. Keep
    # every fractional wear/repair unit authoritative in the actual ledger.
    var old_display:int=(before+BlockDurability.WEAR_SCALE-1)/BlockDurability.WEAR_SCALE
    var visible_gain:=maxi(0,durability-old_display)
    return "+%d прочности"%visible_gain if visible_gain>0 else "Прочность восстановлена"

func _show_pickup_toast(kind:int,before:Dictionary,benefited:bool)->void:
    if not is_instance_valid(bonus_toast) or mode!=FALLING:return
    var title:=""
    var detail:=""
    var warp_metres:=0.0
    var warp_reward:=0
    var repair_gain:=0
    match kind:
        EnergyBuffs.GROWTH:
            title="Рост"
            detail="Размер +20% · +1 цель · 5 сек" if _energy_size>1.0 else "Ожидает свободного места"
        EnergyBuffs.RAGE:
            title="Ярость"
            detail="Урон +3 · 6 ударов"
        EnergyBuffs.SHIELD:
            title="Щит"
            detail="6 ударов без износа"
        EnergyBuffs.WARP:
            title="Разлом"
            if benefited:
                var metres:=(absolute_pick_y()-float(before.y))/CELL
                warp_metres=metres;warp_reward=_last_warp_award
                detail="Вперёд "+("%.1f"%metres).replace(".",",")+" м"
                if _last_warp_award>0:detail+=" · +"+str(_last_warp_award)+" ресурсов"
            else:detail="Не сработал"
        ANVIL:
            title="Наковальня"
            detail=_pickup_health_text(int(before.health))
            var old_display:int=(int(before.health)+BlockDurability.WEAR_SCALE-1)/BlockDurability.WEAR_SCALE
            repair_gain=maxi(0,durability-old_display)
        WORKBENCH:
            title="Верстак"
            if effective_tool!=String(before.tool):
                detail=String(progression.get_tool_defs()[effective_tool].name)+" · на забег"
            elif void_overcharge>int(before.overcharge):detail="Сила +1 · на забег"
            else:detail="Сила уже максимальная"
    if not title.is_empty():
        if warp_vfx.blocks_immediate_notice():
            warp_vfx.defer_notice(art[kind],title,detail,kind,warp_metres,warp_reward,repair_gain)
        else:
            bonus_toast.show_pickup(art[kind],title,detail)

func break_cluster(cell: Vector2i,activate_buff:bool=false,direct:bool=false,allow_chain:bool=true,strength:int=-1,goal_mask:int=-1) -> int:
    if not tiles.has(cell):return 0
    if goal_mask<0:goal_mask=_goal_energy_mask()
    var kind:int=tiles[cell]
    var warp_target:=Vector2.INF
    var pickup_before:Dictionary={}
    if is_run_buff(kind):
        if EnergyBuffs.is_energy(kind) and not direct:return 0
        if not activate_buff or mode!=FALLING or manual_paused or get_tree().paused or not progression.active() or progression.pending_save() or run_token!=progression.active_token():return 0
        if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return 0
        if (kind==ANVIL and anvil_count>=3) or (kind==WORKBENCH and bench_count>=3):return 0
        if kind==EnergyBuffs.WARP:
            warp_target=_prepare_energy_warp(cell)
            if warp_target==Vector2.INF or not _record_prepared_warp(cell,warp_target):return 0
        pickup_before={"health":_health_units(),"capacity":max_durability*BlockDurability.WEAR_SCALE,"depth":depth_m(),"tool":effective_tool,"overcharge":void_overcharge,"y":absolute_pick_y()}
    var initial := destroyed_count
    var primary: int = tiles[cell]
    var exploded:=false
    var buff_applied:=false
    var burst_types:={}
    var blast_ores:={}
    var rune_neighbors:=0
    var removed_faces:Array[Dictionary]=[]
    # A tiny bounded radius per arcade TNT block; visited cells are erased once.
    var stack: Array[Vector2i] = [cell]
    while not stack.is_empty():
        var p: Vector2i = stack.pop_back()
        if not tiles.has(p):
            continue
        var k: int = tiles[p]
        # Only a real accepted primary contact may consume a buff. An
        # adjacent TNT chain leaves the intact anvil/workbench untouched.
        if is_run_buff(k) and (p!=cell or not activate_buff):continue
        # Cache the actual selected cell variant before erasing the cell.
        var face:=terrain_texture(p)
        removed_faces.append({"cell":p,"tex":face})
        journal.mark_destroyed(p)
        tiles.erase(p)
        block_damage.erase(p)
        _remove_tile_body(p)
        destroyed_count += 1
        if is_run_buff(k) or k==TNT:
            special_removed+=1
            if k==TNT:tnt_count+=1
            elif p==cell:
                match k:
                    ANVIL:goals.pickup("anvil")
                    WORKBENCH:goals.pickup("bench")
                    EnergyBuffs.GROWTH:goals.pickup("growth")
                    EnergyBuffs.RAGE:goals.pickup("rage")
                    EnergyBuffs.SHIELD:goals.pickup("shield")
                    EnergyBuffs.WARP:goals.pickup("warp")
                buff_applied=_activate_buff(k,p,warp_target)
        else:
            if exploded:burst_types[k]=true
            var credited:bool=progression.record_block(TERRAIN_ART[k],run_token,p.y-RunLayout.SURFACE_ROW)
            if credited:
                goals.credit_resource(TERRAIN_ART[k],p,direct and p==cell,depth_m(),goal_mask)
                if exploded and TERRAIN_ART[k] in AdvancedGoals.ORES:blast_ores[k]=true
                if primary==RunLayout.RUNE and direct and allow_chain and k!=RunLayout.RUNE and abs(p.x-cell.x)+abs(p.y-cell.y)==1:rune_neighbors+=1
            if direct and p==cell and credited:_on_primary_collected(TERRAIN_ART[k],goal_mask)
        _advance_legacy_rng_for_cell(k)
        scores += REWARD[k]
        if allow_chain and k==RunLayout.RUNE and p==cell:
            for offset in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
                var adjacent:Vector2i=p+offset
                if tiles.has(adjacent) and tiles[adjacent]!=TNT:stack.append(adjacent)
        if k==TNT:
            if mode==FALLING and not manual_paused and not get_tree().paused:
                tnt_vfx.emit_at(cell_to_local(p)+Vector2.ONE*(CELL*.5))
            exploded=true
            for oy in range(-1,2):
                for ox in range(-1,2):
                    if (ox!=0 or oy!=0):
                        stack.append(p+Vector2i(ox,oy))
    if exploded:
        trial_burst=maxi(trial_burst,burst_types.size())
        goals.tnt(blast_ores.size())
    if active_world=="temple" and rune_neighbors>0:goals.rune(rune_neighbors)
    if not pickup_before.is_empty():
        if buff_applied and primary==ANVIL:goals.anvil(int(pickup_before.health),_health_units(),int(pickup_before.capacity),int(pickup_before.depth))
        elif buff_applied and primary==WORKBENCH:goals.bench()
        _show_pickup_toast(primary,pickup_before,buff_applied)
    # A compact burst reuses the actual textures of erased cells. The TNT
    # budget is shared across the whole cluster, not multiplied by neighbours.
    var pieces:=fx_rng.randi_range(8,12) if exploded else fx_rng.randi_range(4,6)
    for i in pieces:
        var erased:Dictionary=removed_faces[i%removed_faces.size()]
        _spawn_chips(erased.cell,erased.tex,1)
    # One sound for this uniquely erased cluster, even if TNT destroys
    # several neighbouring cells. No sound for a previously erased cell.
    if exploded:sfx.request_break("tnt")
    elif buff_applied and not EnergyBuffs.is_energy(primary):sfx.request_buff("anvil" if primary==ANVIL else "workbench",strength)
    else:sfx.request_break(_impact_kind(primary),14 if is_run_buff(primary) else strength,direct or activate_buff)
    # The same uniquely erased cluster emits only one candidate pulse.
    # FeedbackDirector merges all clusters in this actual physics step.
    feedback.queue_game("tnt" if exploded else ("hard" if _impact_kind(primary)=="hard" else "soft"))
    queue_redraw()
    return destroyed_count-initial

func _impact_kind(k:int)->String:
    if k==RunLayout.RUNE or k==49 or EnergyBuffs.is_energy(k):return "amethyst"
    if k==TNT:return "tnt"
    if k==ANVIL:return "hard"
    if k==WORKBENCH:return "stone"
    if k in [DIRT,GRASS,SOUL_SAND,SOUL_SOIL,CRIMSON_NYLIUM,WARPED_NYLIUM,CHORUS_PLANT,CHORUS_FLOWER]:return "dirt"
    if k==GRAVEL:return "gravel"
    if k in [AMETHYST,MAGENTA_GLASS]:return "amethyst"
    if k in [OBSIDIAN,DARK,BASALT,BLACKSTONE,END_STONE,PURPUR,NETHER_BRICKS,RED_NETHER_BRICKS,END_STONE_BRICKS,PURPUR_PILLAR,CRYING_OBSIDIAN,BEDROCK,END_PORTAL_FRAME]:return "hard"
    if REWARD[k]>0:return "ore"
    return "stone"

func _advance_legacy_rng_for_cell(k:int)->void:
    # v0.3.0 consumed seven gameplay RNG samples per each of 5/10 chips.
    # Preserve that exact legacy recoil sequence as a fixed cell-break budget,
    # independent of presentation count, quality, visibility or audio.
    for i in (10 if k==TNT else 5)*7:
        rng.randf()

func _spawn_chips(cell:Vector2i,tex:Texture2D,count:int)->void:
    # Preserve the source colours and pixels: no separate sprite/tint/glint.
    # All fragments are 4–8 logical pixel squares cropped from the existing
    # canonical 64-unit source coordinates; actual PNG dimensions are applied
    # only at draw time, preserving this exact deterministic RNG sequence.
    var where:Vector2=cell_to_local(cell)+Vector2.ONE*(CELL*0.5)
    for i in count:
        if chips.size()>=MAX_CHIPS:chips.pop_front()
        var age:=fx_rng.randf_range(0.30,0.45)
        var span:=fx_rng.randi_range(5,9)
        var src:=Rect2(fx_rng.randi_range(0,64-span),fx_rng.randi_range(0,64-span),span,span)
        chips.append({
            "cell":cell,"tex":tex,"src":src,
            "p":where+Vector2(fx_rng.randf_range(-18,18),fx_rng.randf_range(-18,8)),
            "v":Vector2(fx_rng.randf_range(-105,105),fx_rng.randf_range(-140,-28)),
            "size":float(fx_rng.randi_range(4,8)),"t":age,"life":age
        })

# Public read-only diagnostics and renderer share the exact same damage state.
func block_hp_remaining(cell:Vector2i)->int:
    return block_damage.remaining(cell,int(tiles[cell])) if tiles.has(cell) else 0

func block_crack_stage(cell:Vector2i)->int:
    if not tiles.has(cell):return -1
    return BlockDurability.crack_stage(BLOCK_HP[tiles[cell]],block_hp_remaining(cell))

func block_crack_texture(cell:Vector2i)->Texture2D:
    var stage:=block_crack_stage(cell)
    if stage<0 or stage>=crack_art.size():return null
    return preload("res://scripts/block_crack_art.gd").texture_for(int(tiles[cell]),stage,crack_art[stage])

# Only the accepted actual-contact path calls this. The focused test drives
# the same transaction in isolation to prove exact fixed-point wear and loot.
func _strike_power(strong:bool)->int:
    # Six is the standard contact cap. A terminal-tier bench can add up to three
    # temporary charge levels without repairing or changing permanent gear.
    var extra:=void_overcharge if effective_tool in ["void","legendary"] else 0
    return mini(9,mini(6,run_power+(1 if strong else 0))+extra)

func _strike_budget(material:int,impact:int)->float:
    return float(clampi(1+HARDNESS[material]+roundi(float(impact)*0.045),2,13))

# Keep the raw block journal tool-independent. Carry hundredths of a wear
# unit across strikes so many small hits cost the same as a single hit.
func _net_wear(raw:int,guarded:bool=false)->int:
    if active_world=="endless":
        # Multiply raw wear by resistance and pressure together, then round
        # only once. The residue survives threshold crossings and tool buffs.
        var pressure:=100+6*_endless_pressure_band()
        var forge_rank:=int(_base_run_levels.forge)
        if forge_rank>0:
            # Combine the preexisting two percentage factors and a permille
            # reduction before any rounding. Carry the exact residual for
            # this rank-captured run, even across depth/resistance transitions.
            var basis:=raw*(100-clampi(int(run_resistance),0,100))*pressure*(1000-6*forge_rank)
            var numerator:=ability.scale_guarded_numerator(basis,guarded)+wear_percent_remainder
            wear_percent_remainder=numerator%10000000
            return numerator/10000000
        var basis_points:=ability.scale_guarded_numerator(raw*(100-clampi(int(run_resistance),0,100))*pressure,guarded)+wear_percent_remainder
        wear_percent_remainder=basis_points%10000
        return basis_points/10000
    var scaled:=ability.scale_guarded_numerator(raw*(100-clampi(int(run_resistance),0,100)),guarded)+wear_percent_remainder
    wear_percent_remainder=scaled%100
    return floori(float(scaled)/100.0)

# Snapshot both genuinely touching shapes from the same authoritative
# contact list. Pending-only contacts never create a free second strike.
func _growth_contact_candidates(primary:Vector2i)->Array[Vector2i]:
    var live:Dictionary={}
    for body in pick.get_colliding_bodies():
        if not is_instance_valid(body) or not body.has_meta(&"cell"):continue
        var c:Vector2i=body.get_meta(&"cell")
        if colliders.get(c)==body and _ability_ordinary(c):live[c]=true
    var candidates:Array[Vector2i]=[]
    if not live.has(primary):return candidates
    live.erase(primary)
    for c:Vector2i in live:candidates.append(c)
    candidates.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
        if a.y!=b.y:return a.y>b.y
        var da:=absf((a.x+0.5)*CELL-pick.position.x)
        var db:=absf((b.x+0.5)*CELL-pick.position.x)
        if not is_equal_approx(da,db):return da<db
        return a.x<b.x)
    return candidates

# Only one real neighbouring ordinary host receives the unused fixed +3.
# Cracked targets first, then lowest remaining HP, stable down/left/right.
func _rage_transfer_target(primary:Vector2i,excluded:Array[Vector2i])->Vector2i:
    var best:=ToolAbility.NO_CELL
    var best_score:=1000
    var common:Array[int]=layout.replacement_materials()
    for off:Vector2i in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
        var c:=primary+off
        if c in excluded or not _ability_ordinary(c) or int(tiles[c]) not in common:continue
        var score:=block_hp_remaining(c)+(0 if block_damage.damaged.has(c) else 100)
        if score<best_score:best_score=score;best=c
    return best

func _apply_block_strike(cell:Vector2i,power:int,budget:float,strength:int=-1)->bool:
    if mode!=FALLING or manual_paused or get_tree().paused or not progression.active() or progression.pending_save() or not tiles.has(cell) or run_token!=progression.active_token():return false
    if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return false
    if power not in [_strike_power(false),_strike_power(true)] or not BlockDurability.valid_budget(budget):return false
    var material:int=tiles[cell]
    # Bonus blocks are instantaneous interactions, never charge old wear.
    if is_run_buff(material):return break_cluster(cell,true,EnergyBuffs.is_energy(material),true,strength)>0
    var ordinary:bool=material!=TNT and Progression.Defs.is_collectible(TERRAIN_ART[material])
    var qualifies:=ordinary and material!=RunLayout.RUNE
    var armed:=ordinary and ability.phase==ToolAbility.ARMED
    var full:int=BLOCK_HP[material]
    var before_hp:=block_hp_remaining(cell)
    var ability_power:=ability.strike_power(power,full) if armed else power
    var cracked:=ordinary and block_damage.damaged.has(cell)
    var goal_mask:=_goal_energy_mask()
    var actual:=energy.strike_power(power,ability_power,qualifies)
    var spill:=EnergyBuffs.rage_spill(ability_power,actual,before_hp,full,cracked) if qualifies and energy.rage_hits>0 else 0
    var growth_candidates:Array[Vector2i]=[]
    if qualifies and _energy_size>1.0:growth_candidates=_growth_contact_candidates(cell)
    var result:Dictionary=block_damage.strike(cell,material,actual,budget)
    if result.is_empty():return false
    var wear_hit:=int(result.wear)>0
    var shielded:=energy.shield_hits>0 and wear_hit
    if last_hit_cell==cell and last_hit_tick==mining_tick:last_hit_power=actual
    # Attribute a positive primary contribution only when it changes the
    # actual accepted outcome with EVERY other effect retained. Max-stacked
    # Rage can mask a manual boost, and the chip/remaining-HP cap can mask
    # either one. Never count nominal strength or a consumed slot alone.
    var actual_damage:=before_hp-int(result.remaining)
    var without_ability_power:=energy.strike_power(power,power,qualifies)
    var without_ability_damage:=AdvancedGoals.damage_at(without_ability_power,full,before_hp)
    var without_rage_damage:=AdvancedGoals.damage_at(ability_power,full,before_hp)
    var ability_effect:=actual_damage>without_ability_damage
    var rage_effect:bool=qualifies and actual_damage>without_rage_damage
    if rage_effect:goals.rage()
    if shielded and run_resistance<100.0:goals.shield()
    if armed:
        match ability.tool:
            "stone":
                if ability_effect:goals.stone(cracked,goal_mask)
            "diamond":
                if full>=12 and ability_effect:goals.diamond(cell,goal_mask)
            "iron":
                if not shielded and wear_hit and run_resistance<100.0:goals.iron(goal_mask)
            "netherite":goals.nether(cell,ability_effect,goal_mask)
    var accumulated:int=wear_remainder
    if not shielded:accumulated+=_net_wear(int(result.wear),armed and ability.tool=="iron")
    energy.consume_hit(qualifies,wear_hit)
    durability=maxi(0,durability-floori(float(accumulated)/BlockDurability.WEAR_SCALE))
    wear_remainder=accumulated%BlockDurability.WEAR_SCALE if durability>0 else 0
    var broken:bool=result.broken
    if broken:
        # Even if this last strike exhausts the tool, credit the actual
        # destroyed cell/old TNT cluster once before terminal save.
        break_cluster(cell,false,ordinary,true,strength,goal_mask)
    else:
        journal.save_damage(cell,block_damage.damaged[cell])
        _spawn_chips(cell,terrain_texture(cell),1)
        var group:=_impact_kind(material)
        sfx.request_hit(group,strength,true)
        feedback.queue_game("hard" if group=="hard" else "soft")
        queue_redraw()
    var used:Array[Vector2i]=[]
    if armed:
        if ability.tool=="copper":
            used=_ability_wave(cell,2)
            goals.copper(used.size(),goal_mask)
        if not (shielded and ability.tool=="iron"):ability.accept_damage(BLOCK_HP[material],cell,actual)
    if durability<=0:
        _finish(false)
        return broken
    # Neither secondary strike re-enters direct mining, grants primary
    # charge/gold, spends durability, or activates a chained special.
    for target:Vector2i in growth_candidates:
        if target not in used and _ability_damage(target,power):
            used.append(target)
            goals.growth(target)
            break
    if spill>0:
        var target:=_rage_transfer_target(cell,used)
        if target!=ToolAbility.NO_CELL and _ability_damage(target,spill) and not rage_effect:goals.rage()
    return broken

func _resolve_contacts() -> void:
    if mode!=FALLING:return
    var lane_now:=clampi(floori(pick.position.x/CELL),-1,COLS)
    if lane_now!=edge_lane:edge_lane_from=mining_tick;edge_lane=lane_now
    mining_tick+=1
    # Each entered contact came from the actual body signal in the last
    # physics step. Long contact is also eligible; no ghost contact timer.
    var entered:=pending.duplicate()
    pending.clear()
    var motion:Dictionary=contact_entry_motion;contact_entry_motion={}
    if mining_tick<next_strike_tick:
        _cue_cooldown_contact(entered,motion)
        return
    var candidates:Dictionary={}
    for c:Vector2i in entered:
        if tiles.has(c):candidates[c]=true
    for body in pick.get_colliding_bodies():
        if is_instance_valid(body) and body.has_meta(&"cell"):
            var c:Vector2i=body.get_meta(&"cell")
            if tiles.has(c) and colliders.get(c)==body and not candidates.has(c):candidates[c]=false
    if candidates.is_empty():return
    # Prefer the lower real touching face, then the closer column and
    # stable coordinate order. Multiple capsule contacts are one cell.
    var cells:Array=candidates.keys()
    cells.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
        if a.y!=b.y:return a.y>b.y
        var da:=absf((a.x+0.5)*CELL-pick.position.x)
        var db:=absf((b.x+0.5)*CELL-pick.position.x)
        if not is_equal_approx(da,db):return da<db
        return a.x<b.x)
    var c:Vector2i=cells[0]
    var material:int=tiles[c]
    var vel_x:=pick.linear_velocity.x
    var impact:=clampi(roundi(previous_speed*0.11+absf(pick.angular_velocity)*2),14,99)
    var power:=_strike_power(bool(candidates[c]) and impact>=STRONG_IMPACT)
    var budget:=_strike_budget(material,impact)
    next_strike_tick=mining_tick+STRIKE_TICKS
    last_hit_cell=c
    last_hit_tick=mining_tick
    last_hit_power=power
    contact_count+=1
    var old_destroyed:=destroyed_count
    var before_cell_hp:=block_hp_remaining(c)
    var rebound_contact:=_live_rebound_contact(c)
    _energy_warped=false
    var broke:=_apply_block_strike(c,power,budget,impact)
    if mode!=FALLING or _energy_warped:return
    if not broke:
        # A rejected transaction must not rebound a previously cracked cell.
        if block_damage.damaged.has(c) and block_hp_remaining(c)<before_cell_hp:_partial_rebound(c,rebound_contact)
        return
    var n:=destroyed_count-old_destroyed
    # Existing off-centre recoil follows actual removal only.
    var side:=signf(pick.position.x-(c.x+0.5)*CELL)
    if side==0:side=1 if contact_count%2 else -1
    var kick:=38.0 if material!=TNT else 105.0
    var recoil_x:=side*kick
    var carry:=0.75
    var recoil_velocity:=Vector2(vel_x,pick.linear_velocity.y)
    var recoil_spin:=pick.angular_velocity
    # The body still supplied a live matching normal and contact point before
    # destruction. TNT and missing-contact fallbacks retain original recoil.
    if material!=TNT and not rebound_contact.is_empty():
        var normal:Vector2=rebound_contact.normal
        var tangent_kick:Vector2=_contact_tangent_kick(rebound_contact,c,true)
        var physical_x:=normal.x*BREAK_NORMAL_X+tangent_kick.x
        if absf(physical_x)>12.0:
            recoil_x=physical_x
            carry=BREAK_CARRY
            side=signf(recoil_x)
            recoil_velocity=rebound_contact.velocity
            recoil_spin=rebound_contact.spin
    pick.linear_velocity=Vector2(clampf(recoil_velocity.x*carry+recoil_x,-193.0,193.0),minf(recoil_velocity.y,-40.0 if n<4 else -137.0))
    pick.angular_velocity=clampf(recoil_spin*0.53+side*2.7+rng.randf_range(-1,1),-8.5,8.5)
    _edge_ricochet(c,material,rebound_contact)

# Stronger style-9 edge ricochet: only after a live, accepted primary break.
# A stalled lane can redirect into a genuinely open neighbouring entrance.
# Ordinary rebound and all mining/ability/loot transactions are unchanged.
func _edge_ricochet(cell:Vector2i,material:int,contact:Dictionary)->bool:
    if mode!=FALLING or _energy_warped or material==TNT or is_run_buff(material) or tiles.has(cell):return false
    if contact.is_empty() or contact.get("cell")!=cell or contact.get("tick")!=mining_tick or contact.get("contact")!=contact_count:return false
    if contact.normal.y>=-.70 or mining_tick-edge_lane_from<(174 if active_tool=="wood" else 115) or mining_tick<edge_next_tick:return false
    var preferred:=signi(roundi(pick.linear_velocity.x))
    if preferred==0:preferred=1 if contact.arm.x<0 else -1
    var best_dir:=0;var best_score:=-INF;var best_sink:=0;var open_neighbour:=false;var best_width:=0
    for sd:int in [preferred,-preferred]:
        var adjacent:=cell+Vector2i(sd,0)
        if adjacent.x<0 or adjacent.x>=COLS or tiles.has(adjacent+Vector2i.UP):continue
        var width:=1
        var far:=cell+Vector2i(sd*2,0)
        if far.x>=0 and far.x<COLS and not tiles.has(far+Vector2i.UP):width=2
        var sink:=0
        while sink<3 and not tiles.has(adjacent+Vector2i(0,sink)):sink+=1
        var landing:=adjacent+Vector2i(0,sink)
        var was_cracked:=block_damage.damaged.has(landing)
        var strength_here:=0.0 if not tiles.has(landing) else float(block_hp_remaining(landing))
        var score:float=3.0*float(sink)+9.0*float(was_cracked)+4.0*float(width)+float(sd==preferred)*1.5-clampf(strength_here*.12,0,2)
        if score>best_score:best_score=score;best_dir=sd;best_sink=sink;open_neighbour=was_cracked;best_width=width
    var near_crack:=false
    for delta:Vector2i in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
        var other:=cell+delta
        if block_damage.damaged.has(other) and block_hp_remaining(other)<=run_power and other.x!=cell.x+best_dir:near_crack=true
    if best_dir==0 or (near_crack and not open_neighbour):return false
    var previous_x:=pick.linear_velocity.x
    var magnitude:=clampf(165.0+absf(previous_x)*.28+20.0*best_width,185.0,230.0)
    var to_x:=previous_x*.12+best_dir*magnitude
    var lift:=clampf(228.0+absf(contact.arm.x)*.50-18.0*best_sink,171.0,244.0)
    if active_tool=="wood":
        var proposed:=Vector2(to_x,-lift).limit_length(218.0 if best_width==2 else 185.0)
        to_x=proposed.x;lift=-proposed.y
    pick.linear_velocity=Vector2(clampf(to_x,-235.0,235.0),minf(pick.linear_velocity.y,-lift))
    edge_next_tick=mining_tick+(225 if active_tool=="wood" else 188)
    edge_lane_from=mining_tick
    return true

func _cue_cooldown_contact(entered:Array,motion:Dictionary)->void:
    # Approved E: one quiet short stone chip for a meaningful NEW physical
    # entry that is already rejected by mining cooldown. No delayed queue.
    var remaining:=next_strike_tick-mining_tick
    if entered.is_empty() or mode!=FALLING or manual_paused or not progression.active() or progression.pending_save() or run_token!=progression.active_token():return
    if is_instance_valid(mobile) and (mobile.inactive() or mobile.resume_required):return
    if mining_tick-last_contact_candidate_tick<8 or not sfx.can_request_contact(remaining):return
    var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
    if ds==null:return
    var chosen:=Vector2i(-1,-1);var best_in:float=-INF;var best_dv:float=-INF;var group:=""
    for c:Vector2i in entered:
        if not motion.has(c) or not tiles.has(c) or not colliders.has(c) or int(tiles[c])==TNT or is_run_buff(int(tiles[c])):continue
        var entry:Array=motion[c]
        if int(entry[2])!=sfx.contact_epoch:continue
        var normal:=Vector2.ZERO
        for i in ds.get_contact_count():
            if ds.get_contact_collider_object(i)==colliders[c]:normal=ds.get_contact_local_normal(i)
        if not normal.is_finite() or normal.length_squared()<.9:continue
        var pre:Vector2=entry[0];var post:Vector2=entry[1]
        if not pre.is_finite() or not post.is_finite():continue
        var incoming:float=-pre.dot(normal);var dv:float=(post-pre).length()
        if incoming<80.0 or dv<50.0:continue
        if incoming>best_in or (incoming==best_in and (dv>best_dv or (dv==best_dv and (c.y<chosen.y or (c.y==chosen.y and c.x<chosen.x))))):
            chosen=c;best_in=incoming;best_dv=dv;group=_impact_kind(int(tiles[c]))
    # Strongest newly entered surface gets at most one quiet material tap.
    # Resting contact, sliding and secondary block damage make no such cue.
    if not group.is_empty() and sfx.request_contact(group,remaining):
        last_contact_candidate_tick=mining_tick

# Stable total ordering of actual matching contact candidates. Compare the
# impact first, then the physical lever, then geometry. No engine contact
# enumeration order or frame/render state is used to break equal scores.
func _rebound_contact_key(velocity:Vector2,normal:Vector2,arm:Vector2)->Array[float]:
    return [-velocity.dot(normal),absf(arm.cross(normal)),normal.x,normal.y,arm.x,arm.y]

func _prefer_rebound_key(candidate:Array[float],current:Array[float])->bool:
    if current.is_empty():return true
    for i in candidate.size():
        if candidate[i]!=current[i]:return candidate[i]>current[i]
    return false

func _live_rebound_contact(c:Vector2i)->Dictionary:
    # Capture once, immediately before the accepted block transaction. A
    # fatal strike removes the body; a partial strike must use this same
    # immutable physical snapshot, never re-read an altered manifold.
    var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
    if ds==null:return {}
    var v:Vector2=ds.linear_velocity
    var origin:Vector2=ds.transform.origin
    var spin:float=ds.angular_velocity
    if not v.is_finite() or not origin.is_finite() or not is_finite(spin):return {}
    var chosen:Dictionary={}
    var best_key:Array[float]=[]
    for i in ds.get_contact_count():
        if ds.get_contact_collider_object(i)!=colliders.get(c):continue
        var normal:Vector2=ds.get_contact_local_normal(i)
        var point:Vector2=ds.get_contact_local_position(i)
        if normal.length_squared()<.9 or not normal.is_finite() or not point.is_finite():continue
        normal=normal.normalized()
        var arm:=point-origin
        var key:=_rebound_contact_key(v,normal,arm)
        if _prefer_rebound_key(key,best_key):
            best_key=key
            chosen={"normal":normal,"point":point,"arm":arm,"velocity":v,"spin":spin,"origin":origin,"speed":previous_speed,"cell":c,"contact":contact_count,"tick":mining_tick}
    return chosen

# Variant B: a real-contact lateral recoil. Fixed tick, physical normal/lever,
# bounded velocity and a reproducible variation derived without extra RNG.
const BREAK_NORMAL_X:=91.0
const BREAK_CARRY:=0.88
const REBOUND_CAP:=145.0
const REBOUND_MAX_X:=193.0

func _contact_tangent_kick(contact:Dictionary,c:Vector2i,broken:bool)->Vector2:
    var normal:Vector2=contact.normal
    var tangent:=Vector2(-normal.y,normal.x)
    var r:Vector2=contact.arm
    var lever:=r.dot(tangent)
    # Near-vertical normals create horizontal tangential deflection; for a
    # wall normal the normal impulse already performs the sideways bounce.
    var floor_factor:=clampf((absf(normal.y)-0.45)/0.55,0.0,1.0)
    if floor_factor<=0:return Vector2.ZERO
    var direction:float=-signf(lever)
    var cap:=132.0 if broken else 104.0
    var strength:float=clampf((96.0 if broken else 51.0)+absf(lever)*2.1+float(contact.speed)*.025,0.0,cap)
    # Pure function of the selected real contact/layout. It neither consumes
    # simulation RNG nor introduces impulses away from contacts.
    var digest:=("%s|%d|%d|%d"%[layout_seed,c.x,c.y,int(contact.contact)]).sha256_text()
    var phase:=float(digest.substr(0,4).hex_to_int())/65535.0
    strength=minf(cap,strength*lerpf(.88,1.12,phase))
    var spin:float=contact.spin
    if absf(lever)<4.0:
        direction=signf(spin) if absf(spin)>.25 else (-1.0 if phase<.5 else 1.0)
    return tangent*(direction*strength*floor_factor)

func _partial_rebound(c:Vector2i,contact:Dictionary={})->void:
    # Only an accepted partial mining transaction can consume its matching
    # current snapshot. Never apply a stale, fabricated or free-air impulse.
    if contact.is_empty() or contact.get("cell")!=c or contact.get("tick")!=mining_tick or contact.get("contact")!=contact_count:
        partial_missing_normals+=1
        return
    var best_n:Vector2=contact.normal
    var arm:Vector2=contact.arm
    var v:Vector2=contact.velocity
    var target:float=clampf(float(contact.speed)*.18+65.0,65.0,105.0)
    var needed:float=clampf(target-v.dot(best_n),0.0,125.0)
    if needed>0:
        var lateral:=_contact_tangent_kick(contact,c,false)
        # Preserve the approved normal component and limit the total impulse.
        lateral=lateral.limit_length(sqrt(maxf(0.0,REBOUND_CAP*REBOUND_CAP-needed*needed)))
        var dv:=best_n*needed+lateral
        # Native collision resolution may briefly exceed the requested
        # lateral limit; never add further speed in that direction.
        var cap:=maxf(REBOUND_MAX_X,absf(v.x))
        dv.x=clampf(v.x+dv.x,-cap,cap)-v.x
        pick.apply_impulse(dv*pick.mass,arm*.35)
        # Read only the resulting angular state to enforce the existing spin
        # limit. Do not query or choose another contact after the transaction.
        var after=PhysicsServer2D.body_get_direct_state(pick.get_rid())
        var spin:float=after.angular_velocity if after!=null else pick.angular_velocity
        if absf(spin)>8.5:pick.angular_velocity=clampf(spin,-8.5,8.5)
        partial_rebounds+=1

func _finish(_floor_reached:bool=false,reason:String="natural") -> void:
    if mode==ENDED:return
    if durability<=0 and reason=="natural":
        # No fabricated tool debris or flash; the existing snap and final
        # screen are sufficient feedback when the pickaxe is depleted.
        sfx.request("break")
        feedback.queue_game("snap")
    ended_at_floor=false
    mode = ENDED
    _restore_warp_shape_ccd()
    if is_instance_valid(warp_vfx):warp_vfx.cancel()
    if is_instance_valid(bonus_toast):bonus_toast.clear()
    ability.reset(active_tool,ability.mastery_rank)
    energy.reset();_sync_energy_size();_energy_warped=false;_energy_warp_flash_left=0;_energy_warp_failed_left=0;_last_warp_award=0
    _clear_buff_feedback()
    _clear_pressure_notice()
    _clear_trial_notices()
    tnt_vfx.clear()
    _restore_clock()
    front.loot_page=0
    pending.clear()
    contact_entry_motion.clear()
    pick.freeze = true
    pick_face.clear_pose()
    end_time = 0
    deepest_y=maxf(deepest_y,absolute_pick_y())
    var depth:int=depth_m()
    # Retain exact terminal measurements for diagnostics only. Remove the
    # temporary appearance/stats/overcharge even on a pending save retry.
    terminal_effective={"tool":effective_tool,"hp":durability,"max_hp":max_durability,"wear":wear_remainder,"overcharge":void_overcharge,"power":run_power}
    if effective_tool!=active_tool or max_durability!=original_max_hp or run_resistance!=original_resistance or run_power!=original_power:
        _change_effective_tool(active_tool,original_max_hp,original_resistance,original_power)
    void_overcharge=0
    progression.finish_run(depth,false,run_token,reason,active_run_seconds,destroyed_count,tnt_count,trial_burst,trial_healthy,goals.snapshot())

func _update_fx(dt: float) -> void:
    _advance_buff_feedback(dt)
    tnt_vfx.advance(dt)
    for i in range(chips.size()-1,-1,-1):
        var f := chips[i]
        f.t -= dt
        if f.t <= 0:
            chips.remove_at(i)
        else:
            f.v.y += 570*dt
            f.p += f.v*dt

func _physics_process(dt: float) -> void:
    if not is_instance_valid(pick):
        return
    _advance_warp_ray_step()
    # Audio leases and tactile budgets are measured in foreground wall time.
    # Capture the multiplier now: a terminal hit can restore the clock below.
    var real_dt:=dt/maxf(1.0,Engine.time_scale)
    if not menu_open and not manual_paused and not get_tree().paused and mode!=ENDED:
        _energy_shimmer_seconds=fmod(_energy_shimmer_seconds+real_dt,1.8)
        _energy_shimmer.set_shader_parameter("phase_seconds",_energy_shimmer_seconds)
    contact_previous_velocity=pick.linear_velocity
    if mode==READY and demo_delay >= 0:
        demo_delay -= dt
        if demo_delay <= 0:
            drop()
    if mode==FALLING:
        active_run_seconds+=dt/RUN_SPEEDS[speed_index]
        if is_instance_valid(bonus_toast) and not manual_paused and not get_tree().paused:bonus_toast.advance(real_dt)
        deepest_y=maxf(deepest_y,absolute_pick_y())
        if 4*_health_units()>=max_durability*BlockDurability.WEAR_SCALE:
            trial_healthy=maxi(trial_healthy,depth_m())
        _sync_window()
        _advance_energy()
        if ability.phase==ToolAbility.TIMED:_step_ability()
        _resolve_contacts()
        previous_speed=pick.linear_velocity.length()
        if pick.linear_velocity.y>1050:pick.linear_velocity.y=1050
        deepest_y=maxf(deepest_y,absolute_pick_y())
        _advance_pressure_notice(dt)
        _advance_trial_notices(real_dt)
        _announce_charge()
        if record_crossed_at<0.0 and run_best_m>0 and depth_m()>run_best_m:
            record_crossed_at=active_run_seconds
        var target:=maxf(0,absolute_pick_y()-568)-row_offset*CELL
        var old:=camera_y
        camera_y=lerpf(camera_y,target,1.0-exp(-8.0*dt))
        camera.position.y=painted_camera_y();camera.force_update_scroll()
        if floori(old/CELL)!=floori(camera_y/CELL):queue_redraw()
        _maybe_rebase()
        if mode==FALLING and not progression._path.is_empty() and active_run_seconds-_checkpoint_at>=30.0:
            _checkpoint_at=active_run_seconds
            save_checkpoint()
    elif mode==ENDED:
        end_time += dt
    _update_fx(dt)
    sfx.advance(real_dt)
    feedback.advance(real_dt)
    # Main-menu art and controls are static. Menu actions, safe area and
    # focus/visibility changes already invalidate the retained CanvasItem.
    # Do not rebuild its native command list on every physics tick.
    if not menu_open:front.queue_redraw()
    if mode==FALLING:
        back.update_depth()
        back.queue_redraw()

# Author source regions in canonical 64×64 texture units, independent of
# the actual lossless face resolution. Destination geometry never changes.
func scaled_terrain_region(region:Rect2, texture_size:Vector2)->Rect2:
    var factor:=texture_size/64.0
    return Rect2(region.position*factor,region.size*factor)

func _draw() -> void:
    if variants.size()!=TERRAIN_ART.size():
        return
    var low:=maxi(0,floori((painted_camera_y()+row_offset*CELL)/CELL)-2)
    var high:=maxi(low,ceili((painted_camera_y()+row_offset*CELL+1040)/CELL)+3)
    # Match the approved preview: textured 4px exposed edge strips. Use the
    # variant's actual texture; background and hidden sides are never painted.
    const DEPTH := 4
    for y in range(low,high):
        for x in COLS:
            var c := Vector2i(x,y)
            if not tiles.has(c):
                continue
            var a := cell_to_local(c)
            var tex := terrain_texture(c)
            # J art already contains its complete face; never paint extra
            # protruding faux strips outside either approved special sprite.
            if is_run_buff(int(tiles[c])):continue
            if not tiles.has(c+Vector2i.UP):
                for i in DEPTH:
                    draw_texture_rect_region(tex,Rect2(a+Vector2(DEPTH-i,-DEPTH+i),Vector2(CELL,1)),scaled_terrain_region(Rect2(0,i*3.5,64,3.5),tex.get_size()),Color(1.16,1.16,1.16))
            if not tiles.has(c+Vector2i.RIGHT):
                for i in DEPTH:
                    draw_texture_rect_region(tex,Rect2(a+Vector2(CELL+i,-i),Vector2(1,CELL)),scaled_terrain_region(Rect2(50+i*3.5,0,3.5,64),tex.get_size()),Color(.74,.74,.74))
    # Thin bottom/right seams are derived from source pixels, identical to
    # the authored reference's material-specific rather than uniform outline.
    var unit := 64.0/CELL
    for y in range(low,high):
        for x in COLS:
            var c := Vector2i(x,y)
            if not tiles.has(c):
                continue
            var a := cell_to_local(c)
            var tex := terrain_texture(c)
            draw_texture_rect(tex,Rect2(a,Vector2(CELL,CELL)),false)
            if is_run_buff(int(tiles[c])):continue
            draw_texture_rect_region(tex,Rect2(a+Vector2(0,CELL-1),Vector2(CELL,1)),scaled_terrain_region(Rect2(0,64-unit,64,unit),tex.get_size()),Color(.76,.76,.76))
            draw_texture_rect_region(tex,Rect2(a+Vector2(CELL-1,0),Vector2(1,CELL)),scaled_terrain_region(Rect2(64-unit,0,unit,64),tex.get_size()),Color(.79,.79,.79))
            draw_texture_rect_region(tex,Rect2(a+Vector2(CELL-1,CELL-1),Vector2.ONE),scaled_terrain_region(Rect2(64-unit,64-unit,unit,unit),tex.get_size()),Color(.6004,.6004,.6004))
            # Original approved progressive fracture on this cell's exact
            # front only; exposed extrusion and following decorations stay intact.
            var crack:=block_crack_texture(c)
            if crack:draw_texture_rect(crack,Rect2(a,Vector2(CELL,CELL)),false)
    # Decorative tufts are drawn only on their supporting unbroken block,
    # after front faces, with no physics bodies.
    for d in active_decorations():
        var a := cell_to_local(Vector2i(d.x,d.y))+Vector2(floori((CELL-d.width)*0.5)+2,-d.height)
        draw_texture_rect_region(decor_art[d.name],Rect2(a,Vector2(d.width,d.height)),d.crop)
