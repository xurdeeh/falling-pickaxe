extends Control
## Native workshop (Stage 5). All durable state and prices are provided by
## Progression. This Control only owns view selection and emits intent signals.
signal action_requested(action: String, payload: Dictionary)
signal close_requested
signal play_requested
signal ui_feedback(kind: String)

const LOGICAL := Rect2(0,0,480,1040)
const MobileLayout:=preload("res://scripts/mobile_layout.gd")
const REFERENCE_CRAFT := Rect2(0,0,880,1787)
const R20_SCENE := "res://assets/workshop_r20/craft_iron_backdrop.png"
const R21_HERO_RECT:=Rect2i(300,255,307,210)
const R21_HERO_MASK:="res://assets/workshop_r21/hero_material_mask.png"
const R21_HERO_SPECIAL_MASK:="res://assets/workshop_r21/hero_special_mask.png"
const R21_WORLDS_SCENE := "res://assets/workshop_r21/worlds_backdrop.png"
const FONT := preload("res://assets/DejaVuSans-Bold.ttf")
const Progression:=preload("res://scripts/progression.gd")
const Artifacts:=preload("res://scripts/artifacts.gd")
const TOOL_IDS := ["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]
const WORLD_IDS := ["ordinary","fire","void","temple"]
const TAB_IDS := ["craft","upgrades","worlds"]
const NAV_IDS := ["craft","upgrades","worlds","collection"]
const CREAM := Color("#fbe8c1")
const MUTED := Color("#b0b4a7")
const GREEN := Color("#b4db8b")
const RED := Color("#e8a08f")
const RECIPE_ENOUGH := Color("#a6e85c")
const RECIPE_SHORTAGE := Color("#f07878")
const QUANTITY_WHITE := Color("#fbe8c1")
const EQUIPPED_BADGE := Color("#a3e45c")
const CRAFTABLE_BADGE := Color("#d0ef83")
const EDGE := Color("#777064")
const PAGE_SIZE := 14
const TOOL_PAGE_SIZE := 5
const WorkshopMaterial:=preload("res://scripts/workshop_material.gd")

var model: RefCounted
var latest_loot: Dictionary = {}
var active_tab := "craft"
var highlighted_tool := "wood"
var page := 0
var _state: Dictionary = {}
var _tool_defs: Dictionary = {}
var _resource_defs: Dictionary = {}
var _world_defs: Dictionary = {}
var _controls: Dictionary = {}
var _textures: Dictionary = {}
var _collection_book:AtlasTexture
var _tabletop_materials:=WorkshopMaterial.new(WorkshopMaterial.PATCH_RECT,"res://assets/workshop_prebaked/legacy","res://assets/workshop_scenes/iron.png")
var _reference_materials:=WorkshopMaterial.new(R21_HERO_RECT,"res://assets/workshop_prebaked/reference",R20_SCENE)
var _reference_patch:Texture2D
var _frame_cache:Dictionary={}
var _stone_image:Image
var _display_title_font:FontVariation
var _canvas: Control
var _page:Control
var _clip:Control
var _building_page:=false
var _outgoing:Control
var _slide:Tween
var _reveal:CraftReveal
var animate_tabs:=DisplayServer.get_name()!="headless"
var _safe_area := LOGICAL
var _reference_compact:=false
var _presentation_expanded:=false
var _presentation_min_hit:=72.0
var _notice := ""
var _max_upgrade_guard_until:=0
var _max_upgrade_guard_tool:=""
var _down_id := -1
var _held: Dictionary = {}
var _down_pos := Vector2.ZERO
var _down_button: Button
var _down_time := 0
var _touch_invalid := false
var _app_paused:=false
var _focus_lost:=false
var _active := true

# UI-only voxel projection of the SAME approved material texture. Three
# affine faces, independently lit, read as the little blocks in E1.
class CraftReveal extends Node2D:
    var icon:TextureRect
    var origin:Vector2
    var initial_color:Color
    var time:=0.0

    func start(target:TextureRect)->void:
        icon=target
        origin=icon.position
        initial_color=icon.modulate
        icon.pivot_offset=icon.size*.5
        position=origin+icon.pivot_offset
        scale=Vector2.ONE*icon.size.x/96.0
        _process(0.0)

    func finish()->void:
        set_process(false)
        if is_instance_valid(icon):
            icon.position=origin
            icon.scale=Vector2.ONE
            icon.rotation=0
            icon.modulate=initial_color
        hide()
        queue_free()

    func _process(delta:float)->void:
        time+=delta
        if time>=.95:
            finish()
            return
        var pop:=sin(PI*clampf(time/.42,0,1))
        icon.scale=Vector2.ONE*(1-.58*pow(1-minf(time/.16,1),3)+.36*pop)
        icon.position=origin+Vector2(0,-14*pop*scale.x)
        icon.rotation=-.18*pop
        icon.modulate=initial_color*(1+maxf(0,1-time/.32)*.85)
        queue_redraw()
    func _draw():
        var flash:=maxf(0,1-time/.42)
        for i in 12:
            draw_circle(Vector2.ZERO,10+7*i,Color(1,.63,.1,.065*flash))
        if time<.3:
            draw_arc(Vector2.ZERO,22+72*(1-pow(1-time/.3,2)),0,TAU,32,Color(1,.86,.27,flash),4)
        for j in 22:
            var age:=time-.025*(j%5)
            var duration:=.48+.064*(j%6)
            if age<0 or age>duration:continue
            var dir:=Vector2.from_angle(j*2.39996)
            var v:=dir*(168+float((j*47)%144))+Vector2(0,-85)
            var point:Vector2=(dir*35+v*age+Vector2(0,235*age*age)).round()
            var a:=1-smoothstep(duration*.45,duration,age)
            var col:=Color("#fff4a8") if j%3==0 else Color("#ffb325")
            col.a=a
            var r:=roundf((3+j%3)*a)
            draw_rect(Rect2(point-Vector2.ONE*r,Vector2.ONE*r*2),col)
            if j%4==0:
                draw_rect(Rect2(point-Vector2(r*2,r*.45),Vector2(r*4,r*.9)),col)
                draw_rect(Rect2(point-Vector2(r*.45,r*2),Vector2(r*.9,r*4)),col)

class MaterialCube extends Control:
    var tex:Texture2D
    var display_texture:Texture2D
    func _face(corners:PackedVector2Array,tint:Color)->void:
        var uv:=PackedVector2Array([Vector2.ZERO,Vector2(1,0),Vector2.ONE,Vector2(0,1)])
        draw_polygon(corners,PackedColorArray([tint,tint,tint,tint]),uv,tex)
    func _draw()->void:
        if display_texture:
            var native_size:=display_texture.get_size()
            var fitted:=native_size*minf(size.x/native_size.x,size.y/native_size.y)
            draw_texture_rect(display_texture,Rect2((size-fitted)*.5,fitted),false)
            return
        if not tex:return
        var w:=size.x
        var h:=size.y
        var a:=Vector2(w*.5,h*.03)
        var b:=Vector2(w*.96,h*.27)
        var c:=Vector2(w*.5,h*.50)
        var d:=Vector2(w*.04,h*.27)
        var e:=Vector2(w*.96,h*.75)
        var f:=Vector2(w*.5,h*.98)
        var g:=Vector2(w*.04,h*.75)
        _face(PackedVector2Array([d,c,f,g]),Color(.87,.86,.84))
        _face(PackedVector2Array([c,b,e,f]),Color(.61,.60,.59))
        _face(PackedVector2Array([a,b,c,d]),Color(1.0,1.0,1.0))
        draw_polyline(PackedVector2Array([d,a,b,e,f,g,d]),Color(0,0,0,.40),1.0,false)
        draw_line(c,f,Color(0,0,0,.30),1.0,false)

# Read-only metadata node for the actual equipped tabletop prop. Visible
# rendering is exactly one shared E1 scene plus at most one local material
# patch. No sprite duplicate, no procedural fallback or gameplay changes.
class TabletopHero extends Control:
    var tool_id:String
    var source_texture:Texture2D
    var tabletop_scene_texture:Texture2D
    var material_texture:Texture2D
    var material_rect:=Rect2()

# Small native filled toolbar status mark, never a click target.
class ToolBadge extends Control:
    var kind:String
    var fill:Color
    func _draw()->void:
        var center:=size*.5
        if kind=="equipped":
            var points:=PackedVector2Array([center+Vector2(-5,-1),center+Vector2(-1,3),center+Vector2(5,-5)])
            draw_polyline(points,Color("#101b07"),4.0,true)
            draw_polyline(points,fill,2.7,true)
        elif kind=="craftable":
            for w in [4.5,2.7]:
                var c:=Color("#132106") if w>3 else fill
                draw_line(center+Vector2(-5,0),center+Vector2(5,0),c,w,true)
                draw_line(center+Vector2(0,-5),center+Vector2(0,5),c,w,true)

class RecipeLock extends Control:
    func _draw()->void:
        var col:=Color("#d6c7ad")
        draw_arc(Vector2(16,14),10,PI,TAU,20,col,4,true)
        draw_line(Vector2(6,14),Vector2(6,18),col,4,true)
        draw_line(Vector2(26,14),Vector2(26,18),col,4,true)
        draw_rect(Rect2(1,16,30,19),col)
        draw_circle(Vector2(16,23),2.6,Color("#3a3530"),true)
        draw_rect(Rect2(14.8,24,2.4,5),Color("#3a3530"))

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color("#151a1b"))

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_default_cursor_shape = Control.CURSOR_ARROW
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    visibility_changed.connect(func():
        # Closing the workshop abandons its physical contact sequence.
        if not is_visible_in_tree():
            _finish_motion()
            _clear_touch()
        else:
            _invalidate_touch()
    )
    resized.connect(func(): _invalidate_touch();_refresh_reference_layout();queue_redraw())
    # Window physical dimensions may change without changing logical
    # Control.size under CANVAS_ITEMS. Refresh the dp breakpoint too.
    get_window().size_changed.connect(_on_window_size_changed)
    _build()

func configure(next_model: RefCounted, loot: Dictionary = {}, destination:Dictionary={}) -> void:
    _max_upgrade_guard_until=0;_max_upgrade_guard_tool=""
    model = next_model
    latest_loot = loot.duplicate(true)
    page = 0
    active_tab = "craft"
    _notice = ""
    if is_instance_valid(model):
        highlighted_tool = String(model.snapshot().get("selected_tool", "wood"))
        var tab:String=String(destination.get("tab",""))
        var tool:String=String(destination.get("tool",""))
        if tab in TAB_IDS:active_tab=tab
        if tool in model.get_tool_defs():highlighted_tool=tool
    refresh()

func refresh() -> void:
    _invalidate_touch()
    if is_instance_valid(model):
        _state = model.snapshot()
        _tool_defs = model.get_tool_defs()
        _resource_defs = model.get_resource_defs()
        _world_defs = model.get_world_defs()
        if not _tool_defs.has(highlighted_tool):
            highlighted_tool = String(_state.get("selected_tool", "wood"))
    if is_inside_tree():
        _build()

func _profile_blocked() -> bool:
    return is_instance_valid(model) and model.has_method("profile_blocked") and model.profile_blocked()

func _persistent_warning() -> String:
    if _profile_blocked():
        var detail:=String(model.last_error)
        return detail if not detail.is_empty() else "Несовместимая версия сохранения. Только просмотр."
    return ""

func set_notice(message: String) -> void:
    var geometry_changed:=_notice.is_empty()!=message.is_empty()
    _notice = message
    var notice: Label = _controls.get("notice")
    var banner: Control = _controls.get("notice_banner")
    var persistent:=_persistent_warning()
    var text_:=persistent if not persistent.is_empty() else message
    if is_instance_valid(notice):
        notice.text = text_
        notice.visible = not text_.is_empty()
    if is_instance_valid(banner):
        banner.visible = not text_.is_empty()
    if geometry_changed and _presentation_expanded:
        _invalidate_touch()
        _apply_layout()

func _on_window_size_changed()->void:
    _invalidate_touch()
    # Window and logical viewport updates can be delivered separately.
    # Recompute after the current resize notification settles.
    _refresh_reference_layout.call_deferred()

# Production controller supplies its already-clipped safe rectangle, including
# any UI-only horizontal expansion. Avoid intersecting against a stale native
# viewport during the Window aspect change; resize invalidation still holds.
func set_presentation(area:Rect2,expanded:bool,min_hit:float)->void:
    var next:=area if area.has_area() else LOGICAL
    var changed:=next!=_safe_area or expanded!=_presentation_expanded or not is_equal_approx(min_hit,_presentation_min_hit)
    if not changed:return
    _safe_area=next;_presentation_expanded=expanded;_presentation_min_hit=min_hit
    _invalidate_touch()
    _refresh_reference_layout()

func set_safe_area(area: Rect2) -> void:
    var bounds:=Rect2(Vector2.ZERO,get_viewport_rect().size)
    if not bounds.has_area():bounds=LOGICAL
    var fitted := area.intersection(bounds)
    if not fitted.has_area():
        fitted = bounds
    if fitted != _safe_area:
        _safe_area = fitted
        _invalidate_touch()
        _refresh_reference_layout()
    elif is_instance_valid(_canvas) and _canvas.size==REFERENCE_CRAFT.size and _reference_compact!=_needs_compact_reference():
        # Same logical safe area can have a different physical/dp size.
        # A rebuild quarantines existing held IDs; ordinary identical
        # safe-area updates must not cancel an in-progress touch.
        _refresh_reference_layout()

# Android reports logical screen density in dpi (160dpi = 1dp/px).
# Native desktop proofs keep exact pixel coordinates.
func _display_density()->float:
    if OS.get_name()=="Android":return maxf(1.0,float(DisplayServer.screen_get_dpi())/160.0)
    return 1.0

func _needs_compact_reference()->bool:
    var viewport_size:=get_viewport_rect().size
    if viewport_size.x<=0 or viewport_size.y<=0:return false
    var fit:=minf(_safe_area.size.x/REFERENCE_CRAFT.size.x,_safe_area.size.y/REFERENCE_CRAFT.size.y)
    var window_size:=Vector2(get_window().size)
    var pixel_ratio:=minf(window_size.x/viewport_size.x,window_size.y/viewport_size.y)
    return fit*pixel_ratio*107.0/maxf(_display_density(),.001)<48.0

func _refresh_reference_layout()->void:
    if is_instance_valid(_canvas) and _canvas.size==REFERENCE_CRAFT.size and _reference_compact!=_needs_compact_reference():
        _build()
    else:_apply_layout()

# System Back can close while contacts remain physically held. Hand off a
# copy to the core gesture quarantine before hide() clears our own cohort.
func held_contacts()->Dictionary:
    return {"fingers":_held.duplicate(),"mouse_down":Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)}

func get_control(key: String) -> Control:
    return _controls.get(key)

func layout_inside_safe_area() -> bool:
    if not is_instance_valid(_canvas):
        return false
    for node in _controls.values():
        if node is Button and node.is_visible_in_tree() and not _safe_area.grow(0.5).encloses(node.get_global_rect()):
            return false
    return true

func _apply_layout() -> void:
    if not is_instance_valid(_canvas):
        return
    _finish_slide()
    var room := _safe_area
    # The art's aspect ratio stays unchanged. Shrink the logical controls
    # uniformly into the OS-provided safe rectangle, rather than clipping.
    var authored:=_canvas.size
    var fit := minf(room.size.x / authored.x, room.size.y / authored.y)
    var bottom_anchor:=false
    # Widen Craft/Upgrades uniformly, not by stretching. Only the decorative
    # ceiling may run above the UI safe area. No action or warning is cropped.
    if _presentation_expanded and authored==REFERENCE_CRAFT.size and active_tab!="worlds" and _notice.is_empty() and _persistent_warning().is_empty():
        var width_fit:=room.size.x/authored.x
        var ceiling_crop:=225.0
        var height_fit:=maxf(room.size.y,room.end.y)/(authored.y-ceiling_crop)
        var candidate:=minf(width_fit,height_fit)
        if candidate>fit:
            fit=candidate;bottom_anchor=true
    _canvas.scale = Vector2(fit, fit)
    _canvas.position = Vector2(room.get_center().x-authored.x*fit*.5,room.end.y-authored.y*fit) if bottom_anchor else room.position + (room.size - authored * fit) * 0.5

func _put(node: Control, rect: Rect2, parent: Control = null) -> Control:
    if not is_instance_valid(parent):parent=_page if _building_page else _canvas
    parent.add_child(node)
    node.position = rect.position
    node.size = rect.size
    return node

func _legacy_frame_texture(bg:Color,edge:Color,width:int,shadow:int,recessed:bool=false)->Texture2D:
    var key:="legacy"+str(bg)+str(edge)+str(width)+str(shadow)+str(recessed)
    if _frame_cache.has(key):return _frame_cache[key]
    if not _stone_image:
        var stone:=_texture("res://assets/dark_stone.png")
        if stone:_stone_image=stone.get_image()
    var n:=48
    var image:=Image.create(n,n,false,Image.FORMAT_RGBA8)
    image.fill(Color(0,0,0,0))
    var rim:=clampi(width+2,4,8)
    var cut:=8 if not recessed else 5
    for yy in range(n):
        for xx in range(n):
            var dx:=mini(xx,n-1-xx)
            var dy:=mini(yy,n-1-yy)
            var diag:=dx+dy
            if diag<cut:
                if shadow>0 and yy>n/2 and diag>=cut-3:
                    image.set_pixel(xx,yy,Color(0,0,0,.35))
                continue
            var depth:=minf(minf(dx,dy),float(diag-cut)*0.72)
            var noise:=0.0
            if _stone_image and not _stone_image.is_empty():
                var patch:=_stone_image.get_pixel((xx/2*2)%_stone_image.get_width(),(yy/2*2)%_stone_image.get_height())
                noise=(patch.r*.30+patch.g*.45+patch.b*.25-.40)
            var col:=bg
            var upper:=yy<=xx and yy<n-xx
            var left:=xx<=yy and xx<n-yy
            var light_side:=upper or left
            if depth<1.5:
                col=Color(.09,.08,.08,.98)
            elif depth<rim:
                col=edge.lerp(Color("#282829"),.35)
                col=col.lightened(.18 if light_side else .02)
                if depth<3.0:
                    col=col.lightened(.23 if light_side else .01)
                if recessed:
                    col=col.darkened(.13 if light_side else .0)
            elif depth<rim+2:
                col=bg.darkened(.48 if light_side else .19)
            else:
                col=bg
            var grain:=noise*(.33 if depth<rim+2 else .06)
            col=Color(clampf(col.r+grain,0,1),clampf(col.g+grain,0,1),clampf(col.b+grain,0,1),col.a)
            image.set_pixel(xx,yy,col)
    var tex:=ImageTexture.create_from_image(image)
    _frame_cache[key]=tex
    return tex

# R18 reusable blank reference-art skins. All text, states, items and
# resource quantities remain native/dynamic. Only the exact accepted world
# panorama uses the previous isolated style.
const SKIN_MARGINS:Dictionary={
    "panel":15,"slot":13,"slot_selected":11,"create":15,"disabled":14,
    "nav_inactive":14,"nav_active":14,"inventory_header":11,"pager":11,
    "mine":16,"title":13,
}
func _skin_style(id:String)->StyleBoxTexture:
    var s:=StyleBoxTexture.new()
    s.texture=_texture("res://assets/workshop_ui_skins/"+id+".png")
    if s.texture==null:push_error("Missing required workshop skin: "+id)
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        s.set_texture_margin(side,int(SKIN_MARGINS[id]))
        s.set_content_margin(side,5)
    s.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    s.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    return s

func _legacy_style(bg:Color,edge:Color,width:int,shadow:int,recessed:bool)->StyleBoxTexture:
    var s:=StyleBoxTexture.new()
    s.texture=_legacy_frame_texture(bg,edge,width,shadow,recessed)
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        s.set_texture_margin(side,13)
        s.set_content_margin(side,5)
    s.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_TILE
    s.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_TILE
    return s

func _panel(rect:Rect2,bg:Color=Color("#2f2b2ded"),edge:Color=Color("#71665e"),border:int=4,shadow:int=4,parent:Control=null,recessed:bool=false,legacy:bool=false,skin:String="")->Panel:
    var p:=Panel.new()
    p.mouse_filter=Control.MOUSE_FILTER_IGNORE
    p.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST if legacy else CanvasItem.TEXTURE_FILTER_LINEAR
    var style_id:=skin if not skin.is_empty() else ("slot" if recessed else "panel")
    p.add_theme_stylebox_override("panel",_legacy_style(bg,edge,border,shadow,recessed) if legacy else _skin_style(style_id))
    _put(p,rect,parent)
    return p

func _label(text: String, rect: Rect2, wanted: int = 20, color: Color = CREAM, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, parent: Control = null, wrap: bool = false) -> Label:
    var l := Label.new()
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.text = text
    l.add_theme_font_override("font", FONT)
    var fs := wanted
    if not wrap and not text.is_empty():
        fs = maxi(10,mini(wanted,floori(wanted * maxf(1,rect.size.x-5) / maxf(1,FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,wanted).x))))
    l.add_theme_font_size_override("font_size",fs)
    l.add_theme_color_override("font_color",color)
    l.add_theme_color_override("font_shadow_color",Color(0,0,0,.52))
    l.add_theme_constant_override("shadow_offset_x",1)
    l.add_theme_constant_override("shadow_offset_y",2)
    l.horizontal_alignment = align
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    l.clip_text = true
    if wrap:
        l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _put(l,rect,parent)
    return l

func _texture(path: String) -> Texture2D:
    if path.is_empty():
        return null
    if not path.begins_with("res://"):
        path = "res://" + path
    if _textures.has(path):
        return _textures[path]
    var t: Texture2D = null
    if ResourceLoader.exists(path):
        t = load(path) as Texture2D
    # Do not cache misses: asset import can occur during isolated UI preview.
    if t:
        _textures[path] = t
    return t

func _image(path: String, rect: Rect2, parent: Control = null, filtered: bool = false, aspect: bool = true) -> TextureRect:
    var t := TextureRect.new()
    t.mouse_filter = Control.MOUSE_FILTER_IGNORE
    t.texture = _texture(path)
    t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if aspect else TextureRect.STRETCH_KEEP_ASPECT_COVERED
    t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if filtered else CanvasItem.TEXTURE_FILTER_NEAREST
    _put(t,rect,parent)
    return t

# One material identity and HD raster for recipe, upgrades and inventory,
# including compact/legacy layouts. Original terrain metadata stays attached.
func _material_icon(path:String,rect:Rect2,parent:Control=null,role:String="inventory")->MaterialCube:
    var icon:=MaterialCube.new()
    icon.tex=_texture(path)
    var id:=path.get_file().get_basename()
    var display_path:="res://assets/collection_glyphs/small/"+id+".png"
    # Direct ResourceLoader references are kept only by the currently built
    # page's controls, not accumulated in the Workshop art cache forever.
    icon.display_texture=load(display_path) as Texture2D
    icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
    icon.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR if icon.display_texture else CanvasItem.TEXTURE_FILTER_NEAREST
    var fitted:=rect
    if role=="inventory" and not icon.display_texture and rect.size==Vector2(34,32):
        fitted=Rect2(rect.position+Vector2(1,0),Vector2(32,32))
    _put(icon,fitted,parent)
    return icon
func _unknown_tool_icon(rect:Rect2,parent:Control)->TextureRect:
    # Do not resolve the approved resource or expose source texture metadata
    # while the slot is concealed.
    var icon:=TextureRect.new()
    icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
    icon.set_meta("secret",true)
    _put(icon,rect,parent)
    _label("?",Rect2(Vector2.ZERO,rect.size),maxi(17,floori(rect.size.y*.82)),Color("#c6beab"),HORIZONTAL_ALIGNMENT_CENTER,icon)
    return icon

func _tool_icon(id:String,rect:Rect2,parent:Control,recipe:bool=false)->TextureRect:
    if _secret_locked(id):return _unknown_tool_icon(rect,parent)
    var original:=_texture(_tool_path(id))
    var ref_id:="gold_result" if recipe and id=="gold" else id
    var decorative:=_texture("res://assets/workshop_tool_glyphs/"+ref_id+".png")
    var fitted:=rect
    if decorative:
        var box:=Vector2(54,54) if recipe else Vector2(40,40)
        fitted=Rect2(rect.get_center()-box*.5,box)
    var icon:=_image(_tool_path(id),fitted,parent,decorative!=null and id!="legendary")
    icon.set_meta("source_texture",original)
    if decorative:
        icon.texture=decorative
        icon.set_meta("reference_display",true)
    return icon

func _title_font()->FontVariation:
    if not is_instance_valid(_display_title_font):
        _display_title_font=FontVariation.new()
        _display_title_font.base_font=FONT
        _display_title_font.variation_embolden=.30
    return _display_title_font


func _button(key: String, caption: String, rect: Rect2, callable: Callable, accent: bool = false, disabled_: bool = false, selected: bool = false, parent: Control = null, size_: int = 22) -> Button:
    var b := Button.new()
    b.name = key
    b.text = caption
    b.disabled = disabled_
    b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
    b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    b.focus_mode = Control.FOCUS_ALL
    b.clip_text = true
    b.add_theme_font_override("font",FONT)
    var fs := size_
    if not caption.is_empty():
        fs = maxi(11,mini(size_,floori(size_*maxf(1,rect.size.x-14)/maxf(1,FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size_).x))))
    b.add_theme_font_size_override("font_size",fs)
    b.add_theme_color_override("font_color",Color("#fdecbc") if key=="craft_action" else CREAM)
    b.add_theme_color_override("font_hover_color",Color("#fff5db"))
    b.add_theme_color_override("font_pressed_color",Color("#f5ffd8"))
    b.add_theme_color_override("font_disabled_color",Color("#90948b"))
    b.add_theme_color_override("font_outline_color",Color("#111012"))
    b.add_theme_constant_override("outline_size",1)
    var is_slot:=key.begins_with("tool_") and key!="tool_page"
    var is_tab:=key.begins_with("tab_")
    var skin:="panel"
    if is_slot:skin="slot_selected" if selected else "slot"
    elif is_tab:skin="nav_active" if selected else "nav_inactive"
    elif key=="tool_page":skin="slot"
    elif key=="craft_action" or key.begins_with("upgrade_"):skin="create"
    elif key=="play":skin="mine"
    elif key.begins_with("world_"):skin="slot_selected" if selected else "panel"
    var states:Dictionary={}
    for state in ["normal","hover","pressed","disabled"]:
        # Selected world is deliberately disabled because already equipped.
        # It must keep its actual selected frame, not indicate a locked world.
        var id: String="disabled" if state=="disabled" and not selected else skin
        states[state]=_skin_style(id)
    if key.begins_with("upgrade_"):
        for state in states:
            var pill:StyleBoxTexture=states[state]
            pill.set_expand_margin(SIDE_TOP,-9.0)
            pill.set_expand_margin(SIDE_BOTTOM,-9.0)
    if key=="craft_action":
        for state in states:
            var plaque:StyleBoxTexture=states[state]
            plaque.set_expand_margin(SIDE_TOP,-6.0)
            plaque.set_expand_margin(SIDE_BOTTOM,-1.0)
            plaque.set_content_margin(SIDE_TOP,10)
            plaque.set_content_margin(SIDE_BOTTOM,5)
    b.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    for state in states:
        var sb:StyleBox=states[state]
        if is_tab:
            sb.set_content_margin(SIDE_TOP,34)
            if sb is StyleBoxTexture:
                sb.set_expand_margin(SIDE_TOP,-2.0)
                sb.set_expand_margin(SIDE_BOTTOM,-2.0)
        b.add_theme_stylebox_override(state,sb)
    if key=="back":
        # Single shared stone header plate; no second visible border around back.
        b.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
        b.add_theme_stylebox_override("pressed",StyleBoxEmpty.new())
        b.add_theme_stylebox_override("hover",StyleBoxEmpty.new())
    var focus:=StyleBoxFlat.new()
    focus.bg_color=Color(0,0,0,0)
    focus.border_color=Color("#e4c88f")
    focus.set_border_width_all(2)
    focus.set_corner_radius_all(3)
    focus.draw_center=false
    b.add_theme_stylebox_override("focus",focus)
    b.pressed.connect(func():
        # A detached canvas remains alive through queue_free until the next
        # frame. Ignore its delayed signal rather than act on the new view.
        if is_instance_valid(b) and b.is_inside_tree() and _controls.get(key)==b and b.is_visible_in_tree() and not b.disabled and is_visible_in_tree() and _active and not get_tree().paused:
            # View-only feedback is emitted once after a real accepted
            # transition. Model actions and Play are owned by the core
            # dispatcher only after their actual outcome.
            var prior_tab:=active_tab
            var prior_tool:=highlighted_tool
            var prior_page:=page
            callable.call()
            if (key.begins_with("tab_") or key in ["max_upgrade_next","locked_upgrade_craft"]) and active_tab!=prior_tab:
                ui_feedback.emit("tab")
            elif key=="tool_page" and highlighted_tool!=prior_tool:
                ui_feedback.emit("tab")
            elif key.begins_with("tool_") and highlighted_tool!=prior_tool:
                ui_feedback.emit("tap")
            elif key in ["inventory_prev","inventory_next"] and page!=prior_page:
                ui_feedback.emit("tab")
    )
    _controls[key] = b
    _put(b,rect,parent)
    return b

func _owned(id: String) -> bool:
    return bool(_state.get("tools",{}).get(id,{}).get("owned",false))

# Unlock information only when both permanent Legendary access gates are met.
func _legendary_access(profile:Dictionary)->bool:
    if bool(profile.get("tools",{}).get("legendary",{}).get("owned",false)):return true
    var rank:Dictionary=profile.get("tools",{}).get("void",{})
    var artifacts:Dictionary=profile.get("collection",{}).get("artifacts",{})
    return bool(profile.get("worlds",{}).get("temple",false)) and Artifacts.complete(artifacts) and bool(rank.get("owned",false)) and int(rank.get("durability_rank",0))==Progression.MAX_RANK and int(rank.get("efficiency_rank",0))==Progression.MAX_RANK and int(rank.get("mastery_rank",0))==Progression.MAX_RANK

func _secret_locked(id:String)->bool:
    return id=="legendary" and not _legendary_access(_state)

func _shown_equipped_id()->String:
    var equipped:=String(_state.get("selected_tool",""))
    # Defensive UI-only protection if an invalid intermediate state reaches
    # a redraw: a valid profile cannot select Legendary before access.
    if _secret_locked(equipped):return "void" if _owned("void") else "wood"
    return equipped

func _tool_name(id: String) -> String:
    if _secret_locked(id):return "Неизвестная кирка"
    var name_:=String(_tool_defs.get(id,{}).get("name",id))
    return name_ if id=="legendary" or "кирка" in name_.to_lower() else name_+" кирка"

func _tool_path(id: String) -> String:
    return String(_tool_defs.get(id,{}).get("texture",""))

func _resource_name(id: String) -> String:
    return String(_resource_defs.get(id,{}).get("name",id))

func _resource_path(id: String) -> String:
    return String(_resource_defs.get(id,{}).get("texture","res://assets/"+id+".png"))

func _have(id: String) -> int:
    return int(_state.get("resources",{}).get(id,0))

func _select_tool(id: String) -> void:
    if _tool_defs.has(id):
        highlighted_tool = id
        _notice = ""
        _build()

func _select_tab(tab: String) -> void:
    if tab==active_tab:return
    var direction:=signi(TAB_IDS.find(tab)-TAB_IDS.find(active_tab))
    _finish_motion()
    var previous:Control
    if animate_tabs and is_visible_in_tree() and is_instance_valid(_page):
        previous=_page
        _clip.remove_child(previous)
        previous.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
    active_tab = tab
    _notice = ""
    _build()
    if previous:
        _outgoing=previous
        _clip.add_child(previous)
        _page.position.x=direction*_page.size.x
        _slide=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
        _slide.tween_property(_page,"position:x",0.0,0.27)
        _slide.tween_property(previous,"position:x",-direction*_page.size.x,0.27)
        _slide.finished.connect(_finish_slide)

func _finish_slide()->void:
    if _slide and _slide.is_valid():_slide.kill()
    _slide=null
    if is_instance_valid(_outgoing):
        _outgoing.hide()
        _outgoing.queue_free()
        _outgoing=null
    if is_instance_valid(_page):_page.position.x=0

func _finish_motion()->void:
    _finish_slide()
    if is_instance_valid(_reveal):
        _reveal.finish()
        _reveal=null

func celebrate_craft(id:String)->void:
    if not is_visible_in_tree() or active_tab!="craft" or highlighted_tool!=id or not _owned(id):return
    var icon:=get_control("recipe_result_icon") as TextureRect
    if not icon:return
    _finish_motion()
    _reveal=CraftReveal.new()
    icon.get_parent().add_child(_reveal)
    _reveal.start(icon)

# The upper area moves independently of the fixed navigation and Mine button.
func _begin_page(path:String,rect:Rect2,bottom:float)->void:
    var footer:=Control.new()
    footer.mouse_filter=Control.MOUSE_FILTER_IGNORE
    footer.clip_contents=true
    _put(footer,Rect2(0,bottom,rect.size.x,rect.size.y-bottom))
    var bg:=_image(path,Rect2(Vector2(0,-bottom),rect.size),footer,true,false)
    if rect==REFERENCE_CRAFT:bg.stretch_mode=TextureRect.STRETCH_SCALE
    _clip=Control.new()
    _clip.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _clip.clip_contents=true
    _put(_clip,Rect2(0,0,rect.size.x,bottom))
    _page=Control.new()
    _page.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(_page,rect,_clip)
    _building_page=true

func _emit_intent(action: String, payload: Dictionary) -> void:
    # Re-check authoritative model at dispatch time, even if a stale
    # button somehow remains enabled between model transaction and redraw.
    if not is_instance_valid(model): return
    var id := String(payload.get("tool_id",""))
    # The craft button overlaps both upgrade-card navigation targets. Ignore
    # only a quick repeat tap on this newly shown recipe, never normal craft.
    if action=="craft" and id==_max_upgrade_guard_tool and Time.get_ticks_msec()<_max_upgrade_guard_until:return
    if id=="legendary" and not _legendary_access(model.snapshot()):
        refresh()
        return
    var ok := false
    match action:
        "craft": ok = model.can_craft(id)
        "equip": ok = model.can_equip(id)
        "upgrade": ok = model.can_upgrade(id,String(payload.get("kind","")))
        "select_world": ok = model.can_select_world(String(payload.get("world_id","")))
    if ok:
        action_requested.emit(action,payload)
    else:
        refresh()

func _build() -> void:
    _finish_motion()
    _building_page=false
    _invalidate_touch()
    _controls.clear()
    if is_instance_valid(_canvas):
        remove_child(_canvas)
        _canvas.queue_free()
    _canvas = Control.new()
    _canvas.name = "SafeCanvas"
    _canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
    # R22 shared reference art follows the actual equipped tool, never the
    # highlighted recipe. If data/art is invalid, keep truthful legacy view.
    var equipped_id:=_shown_equipped_id()
    var reference_scene:=_texture(R20_SCENE)
    _reference_patch=null
    if equipped_id in TOOL_IDS and equipped_id!="iron" and active_tab!="worlds":
        _reference_patch=_reference_materials.texture_for(equipped_id,reference_scene,null,null)
    var exact_reference:=reference_scene!=null and equipped_id in TOOL_IDS and (equipped_id=="iron" or _reference_patch!=null)
    if active_tab=="worlds":exact_reference=equipped_id in TOOL_IDS and _texture(R21_WORLDS_SCENE)!=null
    _reference_compact=exact_reference and _needs_compact_reference()
    _canvas.size = REFERENCE_CRAFT.size if exact_reference else LOGICAL.size
    add_child(_canvas)
    _apply_layout()
    if exact_reference:
        _build_reference_craft()
        return
    var bg_path := "res://assets/workshop_background.png"
    if not _texture(bg_path):
        bg_path = "res://assets/background.png"
    var equipped:=_shown_equipped_id()
    var scene_path:="res://assets/workshop_scenes/iron.png"
    var material_patch:Texture2D
    # The exact common scene belongs to the actual equipped tool, never a
    # highlighted recipe. Iron is raw reference identity. Each other tool's
    # material patch is imported losslessly and cached once on first use,
    # not generated at runtime or drawn as a second hero.
    if active_tab!="worlds" and not _state.is_empty() and equipped in TOOL_IDS:
        var scene:=_texture(scene_path)
        if scene:
            if equipped!="iron":
                material_patch=_tabletop_materials.texture_for(equipped,scene,null,null)
            if equipped=="iron" or material_patch:
                bg_path=scene_path
            else:
                # Missing/corrupt art must not depict the wrong equipped tool.
                push_warning("Workshop material unavailable: "+equipped)
    _begin_page(bg_path,LOGICAL,832)
    var background:=_image(bg_path,LOGICAL,null,true,false)
    if bg_path==scene_path:
        _controls["hero_scene"]=background
        if material_patch:
            var overlay:=TextureRect.new()
            overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
            overlay.texture=material_patch
            overlay.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
            overlay.stretch_mode=TextureRect.STRETCH_SCALE
            overlay.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
            _put(overlay,Rect2(WorkshopMaterial.PATCH_RECT))
            _controls["hero_material"]=overlay
    else:
        var wash := ColorRect.new()
        wash.color = Color(0.015,0.025,0.025,0.17)
        wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _put(wash,LOGICAL)
    if _state.is_empty():
        _label("Нет данных",Rect2(20,440,440,100),25)
        return
    if active_tab == "worlds":
        _build_worlds()
    else:
        _build_hero()
        _ability_card(false)
        _build_tool_grid()
        if active_tab=="craft":
            _build_craft()
        else:
            _build_upgrades()
        _build_inventory()
    _building_page=false
    _build_nav()
    # Dedicated transient/persistent notice; one label on every tab. Kept
    # above the illustration, not over any interactive recipe control.
    var banner:=_panel(Rect2(15,90,450,59),Color("#302824f2"),Color("#be9381"),2,3)
    _controls["notice_banner"]=banner
    _controls["notice"]=_label("",Rect2(8,3,434,53),17,CREAM,HORIZONTAL_ALIGNMENT_CENTER,banner,true)
    set_notice(_notice)

# R20 Craft visual proof at literal source coordinates. Reusable blank
# component textures are the authored design fragments; all labels, states,
# recipe amounts, item identities and actions are built live from the model.
const R20_MARGIN:Dictionary={"title":24,"panel":28,"tool_0":23,"tool_1":23,"tool_2":23,"tool_3":23,"tool_selected":23,"tool_pager":23,"recipe_stone":24,"recipe_gold":24,"recipe_output":24,"create":27,"inventory_body":10,"inventory_header":21,"pager":20,"nav_active":26,"nav_inactive":26,"nav_worlds":26,"mine":30,"inventory_00":16,"inventory_01":16,"inventory_02":16,"inventory_03":16,"inventory_04":16,"inventory_05":16,"inventory_06":16,"inventory_07":16,"inventory_08":16,"inventory_09":16,"inventory_10":16,"inventory_11":16,"inventory_12":16,"inventory_13":16}
const R20_TOOL_RECTS:Dictionary={"wood":Rect2(34,32,73,72),"stone":Rect2(33,31,73,72),"copper":Rect2(35,32,72,72),"iron":Rect2(33,31,74,73),"gold":Rect2(34,32,73,72)}

func _r20_style(id:String)->StyleBoxTexture:
    var sb:=StyleBoxTexture.new()
    var r21:=id in ["upgrade_enabled","upgrade_disabled","world_selected","world_inactive"]
    sb.texture=_texture(("res://assets/workshop_r21/" if r21 else "res://assets/workshop_r20/skins/")+id+".png")
    if not sb.texture:
        # Only the negative/disabled state has no approved source Craft
        # counterpart; retain the already approved neutral, nonactive skin.
        sb.texture=_texture("res://assets/workshop_ui_skins/disabled.png")
    var margin:=int(R20_MARGIN.get(id,28 if id.begins_with("world_") else (24 if id.begins_with("upgrade_") else 14)))
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        sb.set_texture_margin(side,margin)
        sb.set_content_margin(side,0)
    sb.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    sb.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    return sb

func _r20_panel(skin:String,rect:Rect2,parent:Control=null)->Panel:
    var p:=Panel.new()
    p.mouse_filter=Control.MOUSE_FILTER_IGNORE
    p.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    p.add_theme_stylebox_override("panel",_r20_style(skin))
    _put(p,rect,parent)
    return p

func _r20_button(key:String,text_:String,hit:Rect2,visual:Rect2,skin:String,action:Callable,disabled_:bool=false,font_size:int=42,text_center:Vector2=Vector2.ZERO,selected:bool=false,disabled_skin:String="")->Button:
    var b:=_button(key,text_,hit,action,false,disabled_,selected,null,font_size)
    # Native hit area can be safely larger than the visual plate. Preserve
    # actual source artwork rectangle through the StyleBox expand margins.
    for state in ["normal","hover","pressed","disabled"]:
        var skin_id:=(disabled_skin if not disabled_skin.is_empty() else "disabled") if state=="disabled" and disabled_ and not selected else skin
        var sb:=_r20_style(skin_id)
        sb.set_expand_margin(SIDE_LEFT,hit.position.x-visual.position.x)
        sb.set_expand_margin(SIDE_TOP,hit.position.y-visual.position.y)
        sb.set_expand_margin(SIDE_RIGHT,visual.end.x-hit.end.x)
        sb.set_expand_margin(SIDE_BOTTOM,visual.end.y-hit.end.y)
        if text_center!=Vector2.ZERO:
            var delta:=text_center-hit.get_center()
            sb.set_content_margin(SIDE_LEFT,maxf(0,delta.x*2.0))
            sb.set_content_margin(SIDE_RIGHT,maxf(0,-delta.x*2.0))
            sb.set_content_margin(SIDE_TOP,maxf(0,delta.y*2.0))
            sb.set_content_margin(SIDE_BOTTOM,maxf(0,-delta.y*2.0))
        b.add_theme_stylebox_override(state,sb)
    b.add_theme_color_override("font_color",Color("#fdecbc") if key=="craft_action" else Color("#fbe8c1"))
    b.add_theme_color_override("font_outline_color",Color("#151311"))
    b.add_theme_constant_override("outline_size",2)
    b.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    return b

func _r20_text(text_:String,cx:float,ink_y:float,width:float,fs:int,color:Color=CREAM,align:HorizontalAlignment=HORIZONTAL_ALIGNMENT_CENTER,parent:Control=null)->Label:
    # A native font line is taller than its painted ink. Align its baseline
    # to the measured reference ink, not to an arbitrary control height.
    var height:=ceilf(FONT.get_height(fs))
    var top:=ink_y-FONT.get_ascent(fs)+float(fs)*.74
    var l:=_label(text_,Rect2(cx-width*.5,top,width,height),fs,color,align,parent)
    l.add_theme_color_override("font_shadow_color",Color(0,0,0,.68))
    l.add_theme_constant_override("shadow_offset_x",2)
    l.add_theme_constant_override("shadow_offset_y",3)
    return l

func _r20_tool_texture(id:String,rect:Rect2,parent:Control,recipe:bool=false)->TextureRect:
    if _secret_locked(id):return _unknown_tool_icon(rect,parent)
    var original:=_texture(_tool_path(id))
    var display:=_texture("res://assets/workshop_tool_glyphs/"+("gold_result" if recipe and id=="gold" else id)+".png")
    var t:=_image(_tool_path(id),rect,parent,display!=null and id!="legendary")
    t.set_meta("source_texture",original)
    if display:
        t.texture=display
        t.set_meta("reference_display",true)
    return t

# Transparent exact source chevrons. They are decorative only: the
# existing native button hit targets and action/state guard are unchanged.
func _r20_arrow(id:String,rect:Rect2,enabled:bool=true,mirrored:bool=false)->TextureRect:
    var icon:=_image("res://assets/workshop_r20/glyphs/"+id+".png",rect,null,true)
    icon.modulate=Color.WHITE if enabled else Color(.45,.45,.45,1.0)
    icon.flip_h=mirrored
    _controls["r20_arrow_"+id]=icon
    return icon

const UPGRADE_LIFT:=110
const LEGACY_UPGRADE_LIFT:=107
const UPGRADE_KINDS:=["durability","efficiency","mastery"]

func _ability_card(wide:bool)->void:
    var id:=highlighted_tool
    var kit=preload("res://scripts/tool_ability.gd")
    if not kit.INFO.has(id):return
    var info:Array=kit.INFO[id]
    var box:=_r20_panel("inventory_header",Rect2(20,589-(UPGRADE_LIFT if active_tab=="upgrades" else 0),842,104)) if wide else _panel(Rect2(24,264-(LEGACY_UPGRADE_LIFT if active_tab=="upgrades" else 0),432,58))
    box.mouse_filter=Control.MOUSE_FILTER_IGNORE
    if _secret_locked(id):
        _label("Способность скрыта",Rect2(Vector2.ZERO,box.size),34 if wide else 19,CREAM,HORIZONTAL_ALIGNMENT_CENTER,box)
        return
    var k:=1.0 if wide else 0.56
    var line:="%s  ·  %s"%[info[0],_charge_blocks(model.get_ability_charge_required(id))]
    _controls["ability_name"]=_label(line,Rect2(Vector2(52 if wide else 15,9)*k,Vector2(738,40)*k),roundi(35*k),Color("#ffcf58"),HORIZONTAL_ALIGNMENT_CENTER,box)
    _controls["ability_description"]=_label(info[1],Rect2(Vector2(52 if wide else 15,49)*k,Vector2(738,40)*k),roundi(32*k),CREAM,HORIZONTAL_ALIGNMENT_CENTER,box)

func _build_reference_craft()->void:
    var worlds_tab:=active_tab=="worlds"
    _begin_page(R21_WORLDS_SCENE if worlds_tab else R20_SCENE,REFERENCE_CRAFT,1432)
    var scene:=_image(R21_WORLDS_SCENE if worlds_tab else R20_SCENE,REFERENCE_CRAFT,null,true,false)
    scene.stretch_mode=TextureRect.STRETCH_SCALE
    var lift:=(UPGRADE_LIFT if active_tab=="upgrades" else 0)+(0 if worlds_tab else 110)
    if lift:
        # Crop the ceiling, keeping the tabletop at native scale and the lower cave fixed.
        var lower:=_image(R20_SCENE,REFERENCE_CRAFT,null,true,false)
        lower.stretch_mode=TextureRect.STRETCH_SCALE
        var window:=Control.new()
        window.mouse_filter=Control.MOUSE_FILTER_IGNORE
        window.clip_contents=true
        _put(window,Rect2(0,0,880,700))
        scene.reparent(window,false)
        scene.position.y=-lift
    if worlds_tab:
        _controls["worlds_scene"]=scene
    else:
        _controls["hero_scene"]=scene
        var hero:=TabletopHero.new()
        hero.mouse_filter=Control.MOUSE_FILTER_IGNORE
        hero.tool_id=_shown_equipped_id()
        hero.source_texture=_texture(_tool_path(hero.tool_id))
        hero.tabletop_scene_texture=scene.texture
        if _reference_patch:
            var overlay:=TextureRect.new()
            overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
            overlay.texture=_reference_patch
            overlay.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
            overlay.stretch_mode=TextureRect.STRETCH_SCALE
            overlay.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
            _put(overlay,Rect2(R21_HERO_RECT),scene)
            _controls["hero_material"]=overlay
            hero.material_texture=_reference_patch
            hero.material_rect=Rect2(R21_HERO_RECT)
        _put(hero,Rect2(0,0,880,557-lift))
        _controls["hero"]=hero
    if worlds_tab:
        _build_r21_worlds()
    else:
        _ability_card(true)
        _build_r20_tools(lift)
        var keys:=_inventory_keys()
        var single_row:bool=active_tab=="craft" and highlighted_tool==_state.selected_tool and keys.size()<=7 and not _uses_wide_inventory(keys)
        if active_tab=="upgrades":_build_r21_upgrades()
        else:_build_r20_recipe(single_row)
        _build_r20_inventory(keys,single_row)
    _building_page=false
    _build_r20_nav()
    var banner:=_r20_panel("inventory_header",Rect2(20,145,840,95))
    _controls["notice_banner"]=banner
    _controls["notice"]=_label("",Rect2(15,9,810,75),30,CREAM,HORIZONTAL_ALIGNMENT_CENTER,banner,true)
    set_notice(_notice)

# Reuse the exact recipe lock art at toolbar scale, without changing input.
func _tool_lock(id:String,button:Control,position_:Vector2,scale_:float)->void:
    var lock:=RecipeLock.new()
    lock.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(lock,Rect2(position_,Vector2(32,36)),button)
    lock.scale=Vector2.ONE*scale_
    _controls["tool_lock_"+id]=lock

func _build_r20_tools(lift:int)->void:
    var ids:=_ordered_tool_ids()
    var count:=maxi(1,ceili(float(ids.size())/TOOL_PAGE_SIZE))
    var tool_page:=clampi(floori(float(maxi(0,ids.find(highlighted_tool)))/TOOL_PAGE_SIZE),0,count-1)
    var rects:=[Rect2(16,557-lift,137,131),Rect2(158,557-lift,137,131),Rect2(300,557-lift,138,131),Rect2(443,557-lift,138,131),Rect2(586,557-lift,140,132)]
    for i in range(TOOL_PAGE_SIZE):
        var visual:Rect2=rects[i]
        var index:=tool_page*TOOL_PAGE_SIZE+i
        if index>=ids.size():
            _r20_panel("tool_3" if i==4 else "tool_"+str(i),visual)
            continue
        var id:=ids[index]
        var is_selected:=highlighted_tool==id
        var skin:="tool_selected" if is_selected else ("tool_3" if i==4 else "tool_"+str(i))
        var hit:=Rect2(visual.position,Vector2(visual.size.x,132))
        var b:=_r20_button("tool_"+id,"",hit,visual,skin,func():_select_tool(id))
        b.tooltip_text=_tool_name(id)
        var icon_rect:Rect2=R20_TOOL_RECTS.get(id,Rect2((visual.size.x-90)*.5,21,90,90))
        _controls["tool_icon_"+id]=_r20_tool_texture(id,icon_rect,b)
        var badge_kind:="" if _secret_locked(id) else ("equipped" if _state.selected_tool==id else ("craftable" if model.can_craft(id) else ""))
        if not badge_kind.is_empty():
            var badge:=ToolBadge.new()
            badge.kind=badge_kind
            badge.fill=EQUIPPED_BADGE if badge_kind=="equipped" else CRAFTABLE_BADGE
            badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
            _put(badge,Rect2(visual.size.x-45,12,15,15),b)
            badge.scale=Vector2(2.1,2.1)
            _controls["tool_badge_"+id]=badge
        elif not _secret_locked(id) and not _owned(id):
            _tool_lock(id,b,Vector2(b.size.x-44,10),.86)
    if count>1:
        var visual:=Rect2(729,557-lift,139,131)
        var next_page:=(tool_page+1)%count
        var b:=_r20_button("tool_page","",Rect2(729,557-lift,139,132),visual,"tool_pager",func():_select_tool(ids[next_page*TOOL_PAGE_SIZE]))
        b.tooltip_text="Кирки %d/%d"%[tool_page+1,count]
        _r20_arrow("tool_next",Rect2(793,586-lift,21,33),true,tool_page>=count-1)
        _r20_text("%d/%d"%[tool_page+1,count],805.5,635-lift,100,34)

# The old source has a much darker, thinner lower edge than its upper
# edge. Reuse its actual upper bevel as a native mirrored bottom cap so
# the metallic silhouette survives downscaling. This does not alter the
# shared skin asset or any other workshop card.
class EquippedBottomFrame extends Control:
    var source:Texture2D
    const CAP:=28.0
    func _draw()->void:
        if source==null or size.x<=CAP*2.0:return
        var sw:=float(source.get_width())
        draw_set_transform(Vector2(0,size.y),0.0,Vector2(1,-1))
        draw_texture_rect_region(source,Rect2(0,0,CAP,size.y),Rect2(0,0,CAP,CAP))
        draw_texture_rect_region(source,Rect2(CAP,0,size.x-2.0*CAP,size.y),Rect2(CAP,0,sw-2.0*CAP,CAP))
        draw_texture_rect_region(source,Rect2(size.x-CAP,0,CAP,size.y),Rect2(sw-CAP,0,CAP,CAP))
        draw_set_transform(Vector2.ZERO)

func _equipped_bottom_frame(panel:Control)->void:
    var style:=panel.get_theme_stylebox("panel") as StyleBoxTexture
    if style==null or style.texture==null or style.texture.resource_path!="res://assets/workshop_r20/skins/panel.png":return
    var cap:=EquippedBottomFrame.new()
    cap.source=style.texture
    cap.mouse_filter=Control.MOUSE_FILTER_IGNORE
    cap.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    _put(cap,Rect2(0,panel.size.y-EquippedBottomFrame.CAP,panel.size.x,EquippedBottomFrame.CAP),panel)
    _controls["craft_bottom_trim"]=cap


# Both workshop layouts use the same local coordinates for equipped stats.
func _equipped_card(panel:Control,id:String,expanded:bool=false)->void:
    _equipped_bottom_frame(panel)
    var legendary:=id=="legendary"
    var heading_y:=18 if expanded else 8
    var power_y:=79 if expanded else 55
    var card:=Control.new()
    card.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(card,Rect2(0,0,842,502 if expanded else 392),panel)
    card.scale=panel.size/card.size
    _controls["equipped_stats"]=card
    var stats:Dictionary=model.get_tool_stats(id)
    var title:=_label(_tool_name(id),Rect2(34,heading_y,774,58),46,Color("#ffcf58") if legendary else CREAM,HORIZONTAL_ALIGNMENT_CENTER,card)
    _controls["craft_title"]=title
    if legendary:
        for cx in [195,647]:
            var gem:=_stat_rect(card,Rect2(cx-12,heading_y+19,24,24),Color("#e09a17"))
            gem.pivot_offset=Vector2(12,12)
            gem.rotation=PI/4
            _stat_rect(gem,Rect2(4,4,10,10),Color("#fff2ac"))
    var power:=str(stats.power)
    var word_width:=FONT.get_string_size("Сила",HORIZONTAL_ALIGNMENT_LEFT,-1,38).x
    var value_width:=FONT.get_string_size(power,HORIZONTAL_ALIGNMENT_LEFT,-1,38).x
    var x:=421-(word_width+value_width+18)*.5
    _label("Сила",Rect2(x-5,power_y,word_width+10,48),38,CREAM,HORIZONTAL_ALIGNMENT_CENTER,card)
    _controls["craft_power"]=_label(power,Rect2(x+word_width+13,power_y,value_width+10,48),38,Color("#ffc52c"),HORIZONTAL_ALIGNMENT_CENTER,card)
    _stat_rect(card,Rect2(52,139 if expanded else 110,738,4),Color("#58595b"))
    var row_h:=106.0 if expanded else 79.0
    var first_y:=147.0 if expanded else 118.0
    for i in UPGRADE_KINDS.size():
        var kind:String=UPGRADE_KINDS[i]
        var y:=first_y+i*row_h
        var mid:=y+row_h*.5
        var rank:=int(stats[kind+"_rank"])
        _controls["craft_"+kind]=_label(_upgrade_title(kind),Rect2(38,mid-27,374,54),40,CREAM,HORIZONTAL_ALIGNMENT_LEFT,card)
        _controls["craft_rank_"+kind]=_label("%d/6"%rank,Rect2(729,mid-21,61,42),34,CREAM,HORIZONTAL_ALIGNMENT_RIGHT,card)
        var gauge:=ForgeGauge.new()
        _controls["craft_gauge_"+kind]=gauge
        gauge.rank=rank
        gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _put(gauge,Rect2(419,mid-26,600,52),card)
        gauge.scale=Vector2(0.505,1.0)
        if i<UPGRADE_KINDS.size()-1:
            _stat_rect(card,Rect2(38,y+row_h-3,752,2),Color("#58595b"))

class ForgeGauge extends Control:
    var rank:int
    func filled(index:int)->bool:
        return index<rank
    func bevel(x:float,y:float,w:float,h:float,c:float,top:Color,base:Color,bottom:Color)->void:
        var p:=PackedVector2Array([Vector2(x+c,y),Vector2(x+w-c,y),Vector2(x+w,y+c),Vector2(x+w,y+h-c),Vector2(x+w-c,y+h),Vector2(x+c,y+h),Vector2(x,y+h-c),Vector2(x,y+c)])
        draw_colored_polygon(p,base)
        var b:=minf(4.0,c)
        draw_colored_polygon(PackedVector2Array([p[6],p[7],p[0],p[1],p[2],p[2]+Vector2(-b,0),p[1]+Vector2(-1,b),p[0]+Vector2(1,b),p[7]+Vector2(b,0),p[6]+Vector2(b,0)]),top)
        draw_colored_polygon(PackedVector2Array([p[2],p[3],p[4],p[5],p[6],p[6]+Vector2(b,0),p[5]+Vector2(1,-b),p[4]+Vector2(-1,-b),p[3]+Vector2(-b,0),p[2]+Vector2(-b,0)]),bottom)
    func _draw()->void:
        bevel(-2,0,604,52,13,Color("#090807"),Color("#070708"),Color("#070707"))
        bevel(0,1,600,48,11,Color("#c5bbad"),Color("#71675d"),Color("#50463e"))
        bevel(5,6,590,38,7,Color("#110e0d"),Color("#080909"),Color("#241f1c"))
        for i in 6:
            var x:=10+i*97
            if filled(i):
                bevel(x,10,93,30,5,Color("#d2eb49"),Color("#679704"),Color("#304a05"))
                draw_rect(Rect2(x+5,14,83,9),Color("#8cb90c"))
                draw_rect(Rect2(x+6,10,17,3),Color("#fff59c"))
            else:
                bevel(x,10,93,30,5,Color("#131416"),Color("#292a2b"),Color("#43403d"))

func _stat_rect(parent:Control,rect:Rect2,tint:Color)->ColorRect:
    var bar:=ColorRect.new()
    bar.color=tint
    bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(bar,rect,parent)
    return bar

# One neutral card serves both layout families and tabs without creating
# hidden recipe, result glyph, workshop stats, or upgrade cost nodes.
func _secret_card(panel:Control,upgrade_tab:bool,reference:bool)->void:
    var card:=Control.new()
    card.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var authored:=Vector2(842,392)
    var fit:=minf(panel.size.x/authored.x,panel.size.y/authored.y)
    _put(card,Rect2((panel.size-authored*fit)*.5,authored),panel)
    card.scale=Vector2.ONE*fit
    _controls["secret_card"]=card
    var title:=_label("Неизвестная кирка",Rect2(24,16,794,54),43,CREAM,HORIZONTAL_ALIGNMENT_CENTER,card)
    title.add_theme_font_override("font",_title_font())
    _controls["secret_title"]=title
    var crest:=_r20_panel("recipe_output",Rect2(30,93,164,154),card) if reference else _panel(Rect2(30,93,164,154),Color("#111113"),Color("#91847b"),3,2,card,true)
    _unknown_tool_icon(Rect2(21,15,122,122),crest)
    var artifacts:Dictionary=_state.get("collection",{}).get("artifacts",{})
    var found:=Artifacts.count(artifacts)
    var artifact_ready:=bool(_state.get("worlds",{}).get("temple",false)) and Artifacts.complete(artifacts)
    var void_rank:Dictionary=_state.get("tools",{}).get("void",{})
    var owned:=bool(void_rank.get("owned",false))
    var durability:=int(void_rank.get("durability_rank",0))
    var efficiency:=int(void_rank.get("efficiency_rank",0))
    var mastery:=int(void_rank.get("mastery_rank",0))
    var branch_ready:=owned and durability==Progression.MAX_RANK and efficiency==Progression.MAX_RANK and mastery==Progression.MAX_RANK
    _controls["secret_temple"]=_label("Затерянный храм",Rect2(223,91,582,37),35,GREEN if artifact_ready else CREAM,HORIZONTAL_ALIGNMENT_LEFT,card)
    _controls["secret_artifacts"]=_label("Артефакты: %d/%d"%[found,Artifacts.ITEMS.size()],Rect2(223,134,582,36),30,GREEN if artifact_ready else MUTED,HORIZONTAL_ALIGNMENT_LEFT,card)
    _controls["secret_void"]=_label("Пустотная кирка"+("" if owned else " · не создана"),Rect2(223,182,582,37),35,GREEN if branch_ready else CREAM,HORIZONTAL_ALIGNMENT_LEFT,card)
    _controls["secret_ranks"]=_label("Прочность %d/6 · Эфф. %d/6 · Мастерство %d/6"%[durability,efficiency,mastery],Rect2(223,227,582,37),28,GREEN if branch_ready else MUTED,HORIZONTAL_ALIGNMENT_LEFT,card)
    var key:="secret_action" if upgrade_tab else "craft_action"
    var btn:=_button(key,"Закрыто",Rect2(94,276,654,102),func():pass,true,true,false,card,46)
    if reference:
        btn.add_theme_stylebox_override("disabled",_r20_style("disabled"))
    btn.add_theme_color_override("font_disabled_color",Color("#d6c7ad"))
    var lock:=RecipeLock.new()
    lock.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(lock,Rect2(255,307,32,36),card)
    _controls["craft_lock"]=lock

func _build_r20_recipe(single_row:bool)->void:
    var id:=highlighted_tool
    var panel:=_r20_panel("panel",Rect2(20,699,842,502 if single_row else 392))
    _controls["craft_panel"]=panel
    if _secret_locked(id):
        _secret_card(panel,false,true)
        return
    if id==_state.selected_tool:
        _equipped_card(panel,id,single_row)
        return
    var recipe:Dictionary={} if _owned(id) else _tool_defs.get(id,{}).get("recipe",{})
    var n:=recipe.size()
    var title:Label
    if n==4:
        title=_label(_tool_name(id),Rect2(61,704,758,46),39,Color("#fbe7c2"))
        _controls["craft_durability"]=_label(_craft_stats(id),Rect2(85,761,710,30),25,Color("#f1e5c9"))
    else:
        title=_r20_text(_tool_name(id),440,713,758,39,Color("#fbe7c2"))
        _controls["craft_durability"]=_r20_text(_craft_stats(id),440,752,710,25,Color("#f1e5c9"))
    title.add_theme_font_override("font",_title_font())
    _controls["craft_title"]=title
    var frames:Array[Rect2]=[]
    var output_rect:=Rect2(359,785,162,149)
    if n==1:
        frames=[Rect2(245,785,157,149)]
        output_rect=Rect2(500,785,162,149)
    elif n==2:
        frames=[Rect2(142,785,157,149),Rect2(317,785,160,149)]
        output_rect=Rect2(585,785,162,149)
    elif n==4:
        # Keep all four worlds' chips inside the existing card. Compact
        # horizontal glyph/count pairs remain in two equal rows.
        for i in range(n):frames.append(Rect2(48+(i%2)*244,806+(i/2)*74,234,68))
        output_rect=Rect2(665,806,162,142)
    elif n==3:
        for i in range(n):frames.append(Rect2(45+i*169,785,150,149))
        output_rect=Rect2(665,785,162,149)
    var i:=0
    for key in recipe:
        var mat:=String(key)
        var r:=frames[i]
        var slot:=_r20_panel("recipe_stone" if i==0 else "recipe_gold",r)
        _controls["ingredient_"+mat]=slot
        slot.tooltip_text="%s: %d / %d"%[_resource_name(mat),_have(mat),int(recipe[key])]
        var image_rect:=Rect2((r.size.x-90)*.5,15,90,90)
        if id=="gold" and mat=="stone":image_rect=Rect2(34,15,90,90)
        if id=="gold" and mat=="gold_ore":image_rect=Rect2(35,15,90,90)
        if n==4:image_rect=Rect2(12,5,58,58)
        _material_icon(_resource_path(mat),image_rect,slot,"r20_recipe")
        var amount_text:=MobileLayout.group_integer(_have(mat))+"/"+MobileLayout.group_integer(int(recipe[key]))
        var quantity_color:=Color("#b0e65f") if _have(mat)>=int(recipe[key]) else RECIPE_SHORTAGE
        var quantity:Label
        if n==4:
            quantity=_label(amount_text,Rect2(80,5,r.size.x-94,58),28,quantity_color,HORIZONTAL_ALIGNMENT_CENTER,slot)
        else:
            quantity=_r20_text(amount_text,r.get_center().x,895,r.size.x-16,25,quantity_color)
        quantity.add_theme_color_override("font_outline_color",Color("#090908"))
        quantity.add_theme_constant_override("outline_size",2)
        _controls["ingredient_count_"+mat]=quantity
        i+=1
    if n>0:
        var last:=frames.back() as Rect2
        _r20_arrow("recipe_arrow",Rect2((last.end.x+output_rect.position.x)*.5-23,857 if n==4 else 838,54,38))
    var out:=_r20_panel("recipe_output",output_rect)
    _controls["recipe_result"]=out
    var glyph_rect:=Rect2(33,25.5,96,98)
    if id=="gold":glyph_rect=Rect2(37,25.5,96,98)
    _controls["recipe_result_icon"]=_r20_tool_texture(id,glyph_rect,out,true)
    var owned:=_owned(id)
    var allowed:bool=model.can_equip(id) if owned else model.can_craft(id)
    var caption:="Экипировать" if owned else "Создать"
    var status:="" if owned else _craft_lock_reason(id)
    var locked:=not status.is_empty()
    var visual:=Rect2(114,949,651,119)
    var hit:=Rect2(114,936,651,132)
    if n==4:
        visual=Rect2(114,960,651,110)
        hit=Rect2(114,953,651,127)
    var center:=visual.get_center()
    var fs:=71
    var lock_rect:=Rect2()
    if locked:
        caption=status
        fs=36
        var width:=0.0
        for line in caption.split("\n"):
            width=maxf(width,FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
        fs=maxi(21,mini(fs,floori(fs*534/maxf(1.0,width))))
        width=0.0
        for line in caption.split("\n"):
            width=maxf(width,FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
        var group_w:=width+46.0
        lock_rect=Rect2(visual.get_center().x-group_w*.5,visual.get_center().y-18,32,36)
        center.x+=23.0
    var btn:=_r20_button("craft_action",caption,hit,visual,"create",func():_emit_intent("equip" if owned else "craft",{"tool_id":id}),not allowed,fs,center)
    if locked:
        btn.add_theme_font_size_override("font_size",fs)
        btn.add_theme_color_override("font_disabled_color",Color("#d6c7ad"))
        var lock_icon:=RecipeLock.new()
        lock_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _put(lock_icon,lock_rect)
        _controls["craft_lock"]=lock_icon

func _efficiency_caption(resistance:float)->String:
    return "Экономия: %d%%"%int(resistance)

func _charge_blocks(n:int)->String:
    if n%100 in [11,12,13,14]:return "%d блоков"%n
    if n%10==1:return "%d блок"%n
    if n%10 in [2,3,4]:return "%d блока"%n
    return "%d блоков"%n

func _upgrade_title(kind:String)->String:
    return {"durability":"Прочность","efficiency":"Эффективность","mastery":"Мастерство"}[kind]

func _upgrade_value(id:String,kind:String,stats:Dictionary,owned:bool)->String:
    if kind=="durability":return "Запас: %d"%int(stats.hp)
    if kind=="efficiency":return _efficiency_caption(float(stats.resistance))
    var rank:=int(stats.mastery_rank)
    var current:int=model.get_ability_charge_required(id)
    var value:="Заряд: "+_charge_blocks(current)
    if owned and rank<Progression.MAX_RANK:
        value="Заряд: %d → %d"%[current,model.get_ability_charge_required(id,rank+1)]
    return value

# Three rows fit the approved common card. All component counts are read
# from the model; the view never computes progression prices or thresholds.
func _upgrade_row(panel:Control,id:String,kind:String,stats:Dictionary,y:float,h:float,reference:bool)->void:
    var rank:=int(stats[kind+"_rank"])
    var title:=_upgrade_title(kind)
    var k:=1.0 if reference else 0.53
    var x:=40.0 if reference else 21.0
    var title_font:=34 if reference else 19
    var title_width:=ceilf(FONT.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,title_font).x)+8*k
    var max_width:=480.0 if reference else 244.0
    if rank>=Progression.MAX_RANK:
        var status_y:=y+(h-67*k)*.5
        _controls["upgrade_title_"+kind]=_label(title,Rect2(x,status_y,title_width,38*k),title_font,CREAM,HORIZONTAL_ALIGNMENT_LEFT,panel)
        _controls["upgrade_rank_"+kind]=_label("%d/%d"%[rank,Progression.MAX_RANK],Rect2(x+title_width+12*k,status_y,88*k,38*k),title_font,CREAM,HORIZONTAL_ALIGNMENT_LEFT,panel)
        _controls["upgrade_stat_"+kind]=_label(_upgrade_value(id,kind,stats,true),Rect2(x,status_y+38*k,max_width,32*k),30 if reference else 17,Color("#b7b4af"),HORIZONTAL_ALIGNMENT_LEFT,panel)
        # Completed rows look like a status, not a second purchase action.
        # Keep the existing disabled Button contract for navigation/guards.
        var status_rect:=Rect2(panel.position+Vector2(526 if reference else 279,y),Vector2(284 if reference else 156,h))
        var complete:=_button("upgrade_"+kind,"Максимум",status_rect,func():pass,false,true,false,null,32 if reference else 18)
        complete.focus_mode=Control.FOCUS_NONE
        complete.mouse_filter=Control.MOUSE_FILTER_IGNORE
        for state in ["normal","hover","pressed","disabled","focus"]:
            var empty:=StyleBoxEmpty.new()
            empty.set_content_margin(SIDE_LEFT,28*k)
            complete.add_theme_stylebox_override(state,empty)
        complete.add_theme_color_override("font_disabled_color",GREEN)
        var checkmark:=_label("✓",Rect2(10*k,0,42*k,h),32 if reference else 18,GREEN,HORIZONTAL_ALIGNMENT_CENTER,complete)
        checkmark.mouse_filter=Control.MOUSE_FILTER_IGNORE

        return

    _controls["upgrade_title_"+kind]=_label(title,Rect2(x,y,title_width,38*k),title_font,CREAM,HORIZONTAL_ALIGNMENT_LEFT,panel)
    _controls["upgrade_rank_"+kind]=_label("%d/%d"%[rank,Progression.MAX_RANK],Rect2(x+title_width+12*k,y,88*k,38*k),title_font,CREAM,HORIZONTAL_ALIGNMENT_LEFT,panel)
    _controls["upgrade_stat_"+kind]=_label(_upgrade_value(id,kind,stats,true),Rect2(x,y+41*k,max_width,35*k),30 if reference else 17,Color("#b7b4af"),HORIZONTAL_ALIGNMENT_LEFT,panel)
    var cost:Dictionary=model.get_upgrade_cost(id,kind)
    var i:=0
    for key in cost:
        var mat:=String(key)
        var needed:=int(cost[key])
        var have:=_have(mat)
        var width:=238.0*k if reference else 118.0
        var group:=Control.new()
        group.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _put(group,Rect2(x+width*i,y+82*k,width-8*k,48*k),panel)
        _controls["upgrade_cost_chip_"+kind+"_"+mat]=group
        _controls["upgrade_glyph_"+kind+"_"+mat]=_material_icon(_resource_path(mat),Rect2(1*k,1*k,46*k,46*k),group,"r20_inventory")
        var count_rect:=Rect2(54*k,0,width-64*k,46*k)
        _controls["upgrade_cost_"+kind+"_"+mat]=_label(MobileLayout.group_integer(have)+"/"+MobileLayout.group_integer(needed),count_rect,32 if reference else 18,Color("#b0e65f") if have>=needed else RECIPE_SHORTAGE,HORIZONTAL_ALIGNMENT_LEFT,group)
        i+=1
    var enabled:bool=model.can_upgrade(id,kind)
    var caption:="Максимум" if rank>=Progression.MAX_RANK else "Улучшить"
    var bx:=526.0 if reference else 279.0
    var bw:=284.0 if reference else 156.0
    var vh:=76.0 if reference and h>=125 else (66.0 if reference else 58.0)
    var hit:=Rect2(panel.position+Vector2(bx,y+1),Vector2(bw,h-2))
    var visual:=Rect2(panel.position+Vector2(bx,y+(h-vh)*.5),Vector2(bw,vh))
    _r20_button("upgrade_"+kind,caption,hit,visual,"upgrade_enabled",func():_emit_intent("upgrade",{"tool_id":id,"kind":kind}),not enabled,34 if reference else 19,visual.get_center(),false,"upgrade_disabled")

# The completed appearance is view-only. A successor follows the actual
# recipe predecessor and world gates, not visual toolbar order or funds.
func _max_upgrade_route(id:String,profile:Dictionary)->Dictionary:
    var ranks:Dictionary=profile.get("tools",{}).get(id,{})
    if not bool(ranks.get("owned",false)) or int(ranks.get("durability_rank",0))!=Progression.MAX_RANK or int(ranks.get("efficiency_rank",0))!=Progression.MAX_RANK or int(ranks.get("mastery_rank",0))!=Progression.MAX_RANK:
        return {}
    for next in _ordered_tool_ids():
        if String(_tool_defs[next].get("requires",""))!=id:continue
        if next=="legendary" and not _legendary_access(profile):break
        if bool(profile.get("tools",{}).get(next,{}).get("owned",false)):
            return {"status":"Следующая кирка уже создана"}
        var gate:Dictionary=model.get_craft_requirements(next)
        if bool(gate.get("world_open",false)):
            return {"next":next}
        return {"status":"Откройте следующий мир"}
    return {"status":"Все улучшения завершены"}

func _max_upgrade_caption(next:String)->String:
    if next=="legendary":return "К крафту: "+_tool_name(next)
    var adjective:=String(_tool_defs[next].get("name","")).to_lower()
    if adjective.ends_with("ая"):return "К крафту "+adjective.trim_suffix("ая")+"ой кирки"
    return "К крафту следующей кирки"

func _navigate_max_upgrade(current:String,next:String)->void:
    if active_tab!="upgrades" or highlighted_tool!=current:return
    var latest:=_max_upgrade_route(current,model.snapshot())
    if String(latest.get("next",""))!=next:
        refresh()
        return
    # Change preview and tab atomically; the toolbar derives its page from
    # highlighted_tool. No craft, equip, purchase, or progression intent.
    highlighted_tool=next
    _select_tab("craft")
    _max_upgrade_guard_tool=next
    _max_upgrade_guard_until=Time.get_ticks_msec()+300

func _max_upgrade_card(panel:Control,id:String,stats:Dictionary,route:Dictionary,reference:bool=true)->void:
    var row_h:=96.0 if reference else 54.0
    for i in UPGRADE_KINDS.size():
        var y:=(76.0 if reference else 40.0)+i*row_h
        if i>0:_controls["upgrade_section_divider"]=_stat_rect(panel,Rect2(38 if reference else 18,y-4,766 if reference else 416,2),Color("#58595b"))
        _upgrade_row(panel,id,UPGRADE_KINDS[i],stats,y,row_h,reference)
    var next:=String(route.get("next",""))
    var visual:=Rect2(52,404,738,78) if reference else Rect2(24,250,404,54)
    var hit:=Rect2(52,368,738,134) if reference else Rect2(24,203,404,126)
    if next.is_empty():
        _controls["max_upgrade_status"]=_label(String(route.get("status","")),visual,36 if reference else 20,MUTED,HORIZONTAL_ALIGNMENT_CENTER,panel)
        return
    var absolute_hit:=Rect2(panel.position+hit.position,hit.size)
    var absolute_visual:=Rect2(panel.position+visual.position,visual.size)
    var caption:=_max_upgrade_caption(next)
    var cta:=_r20_button("max_upgrade_next","",absolute_hit,absolute_visual,"nav_inactive",func():_navigate_max_upgrade(id,next),false,36 if reference else 20,absolute_visual.get_center())
    cta.tooltip_text=caption
    _controls["max_upgrade_next_caption"]=_label(caption,Rect2(visual.position-hit.position,visual.size),36 if reference else 20,CREAM,HORIZONTAL_ALIGNMENT_CENTER,cta)

# An unowned, visible tool has base stats, not purchaseable upgrade rows.
# The same toolbar preview opens its real recipe without issuing model intent.
func _navigate_locked_upgrade(id:String)->void:
    if active_tab!="upgrades" or highlighted_tool!=id or not is_instance_valid(model):return
    var latest:Dictionary=model.snapshot()
    if not latest.get("tools",{}).has(id) or bool(latest.tools[id].get("owned",false)) or (id=="legendary" and not _legendary_access(latest)):
        refresh()
        return
    _select_tab("craft")
    _max_upgrade_guard_tool=id
    _max_upgrade_guard_until=Time.get_ticks_msec()+300

func _locked_upgrade_card(panel:Control,id:String,stats:Dictionary,reference:bool)->void:
    var muted:=Color("#b7b4af")
    for i in UPGRADE_KINDS.size():
        var kind:String=UPGRADE_KINDS[i]
        var y:=(84.0 if reference else 45.0)+i*(63.0 if reference else 39.0)
        _controls["upgrade_title_"+kind]=_label(_upgrade_title(kind),Rect2(40 if reference else 21,y,430 if reference else 236,54 if reference else 33),36 if reference else 21,CREAM,HORIZONTAL_ALIGNMENT_LEFT,panel)
        _controls["upgrade_stat_"+kind]=_label(_upgrade_value(id,kind,stats,false),Rect2(474 if reference else 255,y,326 if reference else 175,54 if reference else 33),32 if reference else 19,muted,HORIZONTAL_ALIGNMENT_RIGHT,panel)
    var rule_y:=278.0 if reference else 161.0
    _stat_rect(panel,Rect2(38 if reference else 18,rule_y,766 if reference else 416,3),Color("#58595b"))
    var lock:=RecipeLock.new();lock.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(lock,Rect2(204,rule_y+15,32,36) if reference else Rect2(108,rule_y+12,32,36),panel)
    lock.scale=Vector2.ONE*(1.0 if reference else .63)
    _controls["locked_upgrade_lock"]=lock
    _controls["locked_upgrade_status"]=_label("Кирка не создана",Rect2(249,rule_y+8,430,50) if reference else Rect2(135,rule_y+6,280,29),34 if reference else 19,muted,HORIZONTAL_ALIGNMENT_LEFT,panel)
    var visual:=Rect2(52,390,738,78) if reference else Rect2(24,250,404,54)
    var hit:=Rect2(52,368,738,134) if reference else Rect2(24,218,404,111)
    var absolute_hit:=Rect2(panel.position+hit.position,hit.size)
    var absolute_visual:=Rect2(panel.position+visual.position,visual.size)
    var cta:=_r20_button("locked_upgrade_craft","",absolute_hit,absolute_visual,"upgrade_enabled",func():_navigate_locked_upgrade(id),false,36 if reference else 20,absolute_visual.get_center())
    cta.tooltip_text="Перейти к крафту"
    _controls["locked_upgrade_caption"]=_label(cta.tooltip_text,Rect2(visual.position-hit.position,visual.size),36 if reference else 20,CREAM,HORIZONTAL_ALIGNMENT_CENTER,cta)

func _build_r21_upgrades()->void:
    var id:=highlighted_tool
    var top:=699-UPGRADE_LIFT
    var panel:=_r20_panel("panel",Rect2(20,top,842,392+UPGRADE_LIFT))
    _controls["upgrade_panel"]=panel
    if _secret_locked(id):
        _secret_card(panel,true,true)
        return
    _label(_tool_name(id),Rect2(34,12,774,48),42,CREAM,HORIZONTAL_ALIGNMENT_CENTER,panel)
    _stat_rect(panel,Rect2(38,69,766,3),Color("#58595b"))
    var stats:Dictionary=model.get_tool_stats(id)
    if not _owned(id):
        _locked_upgrade_card(panel,id,stats,true)
        return
    var route:=_max_upgrade_route(id,_state)
    if not route.is_empty():
        _max_upgrade_card(panel,id,stats,route)
        return
    var units:=0.0
    for kind in UPGRADE_KINDS:
        units+=0.65 if int(stats[kind+"_rank"])>=Progression.MAX_RANK else 1.0
    var row_y:=76.0
    for i in UPGRADE_KINDS.size():
        var kind:String=UPGRADE_KINDS[i]
        var row_h:=408.0*(0.65 if int(stats[kind+"_rank"])>=Progression.MAX_RANK else 1.0)/units
        if i>0:_controls["upgrade_section_divider"]=_stat_rect(panel,Rect2(38,row_y-4,766,2),Color("#58595b"))
        var shift:=0.0 if int(stats[kind+"_rank"])>=Progression.MAX_RANK else (row_h-136.0)*.5
        _upgrade_row(panel,id,kind,stats,row_y+shift,row_h-2.0*shift,true)
        row_y+=row_h

# Use the actual gameplay background; only its vertical viewport is anchored
# to the approved scenic upper region instead of the foggy image center.
const WORLD_BANNER_Y:Dictionary={"ordinary":125.0,"fire":150.0,"void":112.0}
const WORLD_THUMB_Y:Dictionary={"ordinary":95.0,"fire":90.0,"void":60.0}
func _world_preview(id:String,path:String,rect:Rect2,parent:Control,banner:bool)->TextureRect:
    var node:=_image(path,rect,parent,true,false)
    var source:=node.texture
    if source==null or not rect.has_area():return node
    node.set_meta("source_texture",source)
    var size:=source.get_size()
    var height:=size.x*rect.size.y/rect.size.x
    if height>size.y:return node
    var anchors:=WORLD_BANNER_Y if banner else WORLD_THUMB_Y
    var y:=clampf(size.y*float(anchors.get(id,95.0))/1846.0,0.0,size.y-height)
    var atlas:=AtlasTexture.new()
    atlas.atlas=source
    atlas.region=Rect2(0,y,size.x,height)
    if id=="temple":atlas.region=Rect2(0,157,1024,485) if banner else Rect2(149,120,730,560)
    atlas.filter_clip=true
    node.texture=atlas
    return node

func _build_r21_worlds()->void:
    var selected:=String(_state.get("selected_world","ordinary"))
    var chosen:Dictionary=_world_defs.get(selected,{})
    var panorama:=_r20_panel("panel",Rect2(20,66,840,416))
    _controls["world_panorama"]=panorama
    _controls["world_panorama_texture"]=_world_preview(selected,String(chosen.get("texture","")),Rect2(16,16,808,384),panorama,true)
    for i in range(WORLD_IDS.size()):
        var id:String=WORLD_IDS[i]
        if not _world_defs.has(id):continue
        var d:Dictionary=_world_defs[id]
        var r:=Rect2(20,501+i*230,840,213)
        var available:bool=model.can_select_world(id)
        var skin:="world_selected" if id==selected else "world_inactive"
        var b:=_r20_button("world_"+id,"",r,r,skin,func():_emit_intent("select_world",{"world_id":id}),not available or id==selected,42,Vector2.ZERO,id==selected,skin)
        _controls["world_thumb_"+id]=_world_preview(id,String(d.get("texture","")),Rect2(16,16,236,181),b,false)
        _controls["world_title_"+id]=_label(String(d.name),Rect2(277,13,543,56),47,CREAM,HORIZONTAL_ALIGNMENT_LEFT,b)
        if id==selected or bool(_state.get("worlds",{}).get(id,false)):
            _controls["world_record_"+id]=_label(_world_summary(id),Rect2(277,72,540,58),36,Color("#c8c5c1"),HORIZONTAL_ALIGNMENT_LEFT,b,true)
            _controls["world_status_"+id]=_label("Выбран" if id==selected else "Открыт",Rect2(277,137,536,52),39,GREEN,HORIZONTAL_ALIGNMENT_LEFT,b)
        else:
            var requirements:=_world_requirements(id)
            if requirements.size()==2:
                _controls["world_requirement_"+id+"_0"]=_label(requirements[0],Rect2(277,68,540,48),34,RED,HORIZONTAL_ALIGNMENT_LEFT,b)
                var tool:=requirements[1].replace(": ",":\n") if id=="void" else requirements[1]
                _controls["world_requirement_"+id+"_1"]=_label(tool,Rect2(277,121,540,80),30,CREAM,HORIZONTAL_ALIGNMENT_LEFT,b,true)

func _inventory_heading(rect:Rect2,parent:Control,fs:int)->void:
    var header:=Control.new()
    header.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(header,rect,parent)
    _controls["inventory_header"]=header
    var title:="Инвентарь"
    var half:=rect.size.x*.5
    var inset:=roundf(fs*.95)
    var length:=floorf(half-inset-FONT.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x*.5-fs*.55)
    if length>0:
        for x in [inset,rect.size.x-inset-length]:
            _stat_rect(header,Rect2(x,roundf(rect.size.y*.5),length,roundf(fs*.07)),Color("#797877"))
    _controls["inventory_title"]=_label(title,Rect2(8,0,rect.size.x-16,rect.size.y),fs,CREAM,HORIZONTAL_ALIGNMENT_CENTER,header)

func _empty_slot(rect:Rect2,parent:Control=null)->Panel:
    var slot:=Panel.new()
    slot.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var style:=StyleBoxFlat.new()
    style.bg_color=Color("#101113")
    style.border_color=Color("#515154")
    style.set_border_width_all(roundi(rect.size.x*.018))
    style.set_corner_radius_all(roundi(rect.size.x*.1))
    style.corner_detail=1
    style.set_expand_margin_all(-3)
    slot.add_theme_stylebox_override("panel",style)
    _put(slot,rect,parent)
    return slot

# Large bank quantities need a readable exact decimal instead of shrinking ten
# digits into the old seven-column cells. Preserve the old view for small banks.
func _uses_wide_inventory(keys:Array[String])->bool:
    for id in keys:
        if _have(id)>=10000:return true
    return false

func _build_wide_inventory(keys:Array[String])->void:
    const WIDE_PAGE:=6
    var body:=_r20_panel("panel",Rect2(23,1097,836,333))
    _controls["inventory_panel"]=body
    _controls["inventory_title"]=_label("Инвентарь",Rect2(24,10,430,68),46,CREAM,HORIZONTAL_ALIGNMENT_LEFT,body)
    var pages:=maxi(1,ceili(float(keys.size())/WIDE_PAGE))
    page=clampi(page,0,pages-1)
    if pages>1:
        var prev:=_button("inventory_prev","",Rect2(500,1068,132,132),func():page-=1;_build(),false,page<=0)
        var next:=_button("inventory_next","",Rect2(748,1068,132,132),func():page+=1;_build(),false,page>=pages-1)
        for b in [prev,next]:
            for state in ["normal","hover","pressed","disabled"]:b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
        prev.tooltip_text="Предыдущая страница"
        next.tooltip_text="Следующая страница"
        _r20_arrow("inventory_prev",Rect2(551,1114,31,45),not prev.disabled)
        _r20_arrow("inventory_next",Rect2(797,1114,31,45),not next.disabled)
        _controls["inventory_page_label"]=_r20_text("%d/%d"%[page+1,pages],690,1123,100,39)
    for i in WIDE_PAGE:
        var index:=page*WIDE_PAGE+i
        var r:=Rect2(16+410*(i%2),86+76*floori(i/2.0),398,70)
        var slot:=_r20_panel("inventory_00",r,body) if index<keys.size() else _empty_slot(r,body)
        _controls["inventory_slot_"+str(i)]=slot
        if index>=keys.size():continue
        var id:=keys[index]
        var quantity:=_have(id)
        slot.tooltip_text=_resource_name(id)+": "+MobileLayout.group_integer(quantity)
        _material_icon(_resource_path(id),Rect2(10,10,50,50),slot,"r20_inventory")
        var number:=_label(MobileLayout.group_integer(quantity),Rect2(66,4,320,62),38,CREAM,HORIZONTAL_ALIGNMENT_RIGHT,slot)
        number.add_theme_color_override("font_outline_color",Color("#080707"))
        number.add_theme_constant_override("outline_size",2)
        _controls["inventory_quantity_"+str(i)]=number

func _build_r20_inventory(keys:Array[String],single_row:bool)->void:
    if _uses_wide_inventory(keys):
        _build_wide_inventory(keys)
        return
    var top:=1207 if single_row else 1097
    var body:=_r20_panel("panel",Rect2(23,top,836,1430-top))
    _controls["inventory_panel"]=body
    var compact:=_reference_compact
    var pages:=maxi(1,ceili(float(keys.size())/PAGE_SIZE))
    page=clampi(page,0,pages-1)
    var header_width:=836 if pages==1 else (477 if compact else 565)
    var header_rect:=Rect2(23,top,header_width,79)
    _inventory_heading(header_rect,null,46)
    if pages>1:
        var pager:=Control.new()
        pager.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _put(pager,Rect2(503,1097,356,79) if compact else Rect2(591,1097,268,79))
        _controls["inventory_pager"]=pager
        # Literal reference pager: maximum nonoverlapping physical reach,
        # exact visual arrows stay independently rendered and count is inert.
        var prev:=_button("inventory_prev","",Rect2(500,1068,132,132) if compact else Rect2(588,1068,107,113),func():page-=1;_build(),false,page<=0)
        var next:=_button("inventory_next","",Rect2(748,1068,132,132) if compact else Rect2(765,1068,115,113),func():page+=1;_build(),false,page>=pages-1)
        for b in [prev,next]:
            for state in ["normal","hover","pressed","disabled"]:b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
        prev.tooltip_text="Предыдущая страница"
        next.tooltip_text="Следующая страница"
        _r20_arrow("inventory_prev",Rect2(551 if compact else 621,1114,31,45),not prev.disabled)
        _r20_arrow("inventory_next",Rect2(797 if compact else 801,1114,31,45),not next.disabled)
        _controls["inventory_page_label"]=_r20_text("%d/%d"%[page+1,pages],690 if compact else 730,1123,70,30)
    for i in range(7 if single_row else PAGE_SIZE):
        var x:=45+(i%7)*114
        var y:=(1200 if i<7 else 1307) if compact else (1181 if i<7 else 1292)
        if single_row:y=1297
        var index:=page*PAGE_SIZE+i
        var rect:=Rect2(x,y,109,103 if compact else 107)
        var slot:=_r20_panel("inventory_%02d"%i,rect) if index<keys.size() else _empty_slot(rect)
        _controls["inventory_slot_"+str(i)]=slot
        if index>=keys.size():continue
        var mat:=keys[index]
        var qty:=_have(mat)
        slot.tooltip_text=_resource_name(mat)+": "+str(qty)
        var glyph_size:=53.0 if compact else 57.0
        var icon_rect:=Rect2((slot.size.x-glyph_size)*.5,12,glyph_size,glyph_size)
        _material_icon(_resource_path(mat),icon_rect,slot,"r20_inventory")
        var number:=_r20_text(MobileLayout.group_integer(qty),slot.size.x-56,slot.size.y-36,84,33,Color("#fdebb9"),HORIZONTAL_ALIGNMENT_RIGHT,slot)
        number.add_theme_color_override("font_outline_color",Color("#080707"))
        number.add_theme_constant_override("outline_size",3)
        _controls["inventory_quantity_"+str(i)]=number
    if keys.is_empty():_r20_text("Пока пусто",440,1338 if single_row else 1281,700,34,MUTED)

# Collection leaves the workshop without changing the three local page IDs.
# The same native book crop is used on the main menu and collection view.
func _collection_allowed()->bool:
    return is_instance_valid(model) and not _profile_blocked() and not model.pending_save() and not model.active()

func _select_nav(id:String)->void:
    if id=="collection":
        if _collection_allowed():action_requested.emit("open_collection",{})
    elif id in TAB_IDS:_select_tab(id)

func _nav_icon(id:String,rect:Rect2,parent:Control=null)->TextureRect:
    var icon:=_image("res://assets/badges_extra.png" if id=="collection" else "res://assets/workshop_ui_glyphs/"+id+".png",rect,parent,true)
    if id=="collection":
        if _collection_book==null:
            var atlas:=AtlasTexture.new()
            atlas.atlas=icon.texture
            atlas.region=Rect2(4,330,322,275)
            atlas.filter_clip=true
            _collection_book=atlas
        icon.texture=_collection_book
    return icon

class NavNotificationDot extends Control:
    func _draw()->void:
        var radius:=size.x*.5-2.0
        var p:=size*.5
        draw_circle(p,radius+2.0,Color("#120e09"),true,-1,true)
        draw_circle(p,radius,Color("#ffce65"),true,-1,true)
        draw_circle(p+Vector2(-1.5,-1.7),radius*.35,Color("#fff0b5"),true,-1,true)

# Called only while rebuilding the nav, never polled every frame. Keep the
# upgrade action and its indicator on the same authoritative cost/ownership rules.
func _has_available_upgrade()->bool:
    if model.pending_save() or _profile_blocked():return false
    for id:String in _tool_defs:
        if _owned(id) and not _secret_locked(id):
            for kind in UPGRADE_KINDS:
                if model.can_upgrade(id,kind):return true
    return false

func _nav_dot(id:String,center:Vector2,radius:float)->void:
    if not is_instance_valid(model):return
    match id:
        "collection":
            var notices:Dictionary=model.collection_notifications()
            if notices.achievements.is_empty() and notices.trials.is_empty():return
        "upgrades":
            if not _has_available_upgrade():return
        _:return
    var dot:=NavNotificationDot.new()
    dot.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var half:=Vector2.ONE*(radius+2.0)
    _controls[id+"_notification_dot"]=_put(dot,Rect2(center-half,half*2.0))

func _build_r20_nav()->void:
    var labels:=["Крафт","Улучшения","Миры","Коллекция"]
    var dimensions:=[Vector2(58,58),Vector2(53,42),Vector2(53,55),Vector2(65,55)]
    var fonts:=[32,26,34,26]
    for i in NAV_IDS.size():
        var id:String=NAV_IDS[i]
        var r:=Rect2(39.0+i*201.75,1434,197.75,140)
        var skin:="nav_active" if id==active_tab else ("nav_worlds" if id=="worlds" else "nav_inactive")
        _r20_button("tab_"+id,labels[i],r,r,skin,func():_select_nav(id),id=="collection" and not _collection_allowed(),fonts[i],Vector2(r.get_center().x,1526))
        var d:Vector2=dimensions[i]
        var glyph_rect:=Rect2(Vector2(r.get_center().x-d.x*.5,1451.0+(58.0-d.y)*.5),d)
        _controls["nav_icon_"+id]=_nav_icon(id,glyph_rect)
        _nav_dot(id,Vector2(r.end.x-22,r.position.y+18),11.0)
    var blocked:bool=_profile_blocked() or not model.can_equip(String(_state.selected_tool))
    var play:=_r20_button("play","",Rect2(79,1586,720,161),Rect2(79,1586,720,161),"mine",func():play_requested.emit(),blocked)
    play.tooltip_text="В шахту"
    var pair:=_image("res://assets/workshop_ui_glyphs/mine.png",Rect2(176,1628,99,75),null,true)
    pair.modulate=Color.WHITE if not blocked else Color(.60,.60,.60,.90)
    _controls["mine_icon_pair"]=pair
    _controls["mine_label"]=_r20_text("В шахту",524.5,1636,420,74,Color("#fdebb9") if not blocked else MUTED)
    _controls["mine_label"].add_theme_font_override("font",_title_font())

func _build_hero()->void:
    var equipped:=_shown_equipped_id()
    var hero:=TabletopHero.new()
    hero.mouse_filter=Control.MOUSE_FILTER_IGNORE
    hero.tool_id=equipped
    hero.source_texture=_texture(_tool_path(equipped))
    if is_instance_valid(_controls.get("hero_scene")):
        hero.tabletop_scene_texture=_controls["hero_scene"].texture
    if is_instance_valid(_controls.get("hero_material")):
        hero.material_texture=_controls["hero_material"].texture
        hero.material_rect=Rect2(WorkshopMaterial.PATCH_RECT)
    _put(hero,Rect2(0,0,480,300-(LEGACY_UPGRADE_LIFT if active_tab=="upgrades" else 0)))
    _controls["hero"]=hero

func _ordered_tool_ids()->Array[String]:
    var ids:Array[String]=[]
    for known_id in TOOL_IDS:
        if _tool_defs.has(known_id):ids.append(known_id)
    return ids

func _build_tool_grid()->void:
    # Single E1-style strip. A deterministic pager exposes all 9 tools
    # while every real tap target stays 74×74 logical (49.3dp at 320).
    var ids:=_ordered_tool_ids()
    var count:=maxi(1,ceili(float(ids.size())/TOOL_PAGE_SIZE))
    var selected_index:=ids.find(highlighted_tool)
    var tool_page:=clampi(floori(float(maxi(0,selected_index))/TOOL_PAGE_SIZE),0,count-1)
    const W:=74.0
    const GAP:=4.0
    const X:=8.0
    var Y:=326.0-(LEGACY_UPGRADE_LIFT if active_tab=="upgrades" else 0)
    for i in range(TOOL_PAGE_SIZE):
        var index:=tool_page*TOOL_PAGE_SIZE+i
        var pos:=Vector2(X+i*(W+GAP),Y)
        if index>=ids.size():
            _panel(Rect2(pos,Vector2(W,W)),Color("#1c1b1b"),Color("#625b52"),3,2,null,true)
            continue
        var id:=ids[index]
        var b:=_button("tool_"+id,"",Rect2(pos,Vector2(W,W)),func():_select_tool(id),false,false,highlighted_tool==id)
        b.tooltip_text=_tool_name(id)
        var icon:=_tool_icon(id,Rect2(13,13,48,48),b)
        _controls["tool_icon_"+id]=icon
        # UI-only light compensation: preserve the entire source silhouette,
        # including the dark handle and transparent padding; no asset edits.
        icon.modulate=Color.WHITE if icon.has_meta("reference_display") or icon.has_meta("secret") else (Color(1.13,1.10,1.06,1.0) if _owned(id) or model.can_craft(id) else Color(.82,.82,.82,.96))
        var badge_kind:=""
        var badge_color:=MUTED
        if not _secret_locked(id) and String(_state.get("selected_tool",""))==id:
            badge_kind="equipped";badge_color=EQUIPPED_BADGE
        elif not _secret_locked(id) and model.can_craft(id):
            badge_kind="craftable";badge_color=CRAFTABLE_BADGE
        if not badge_kind.is_empty():
            var badge:=ToolBadge.new()
            badge.kind=badge_kind;badge.fill=badge_color
            badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
            _put(badge,Rect2(W-23,7,15,15),b)
            _controls["tool_badge_"+id]=badge
        elif not _secret_locked(id) and not _owned(id):
            _tool_lock(id,b,Vector2(W-23,6),.47)
    if count>1:
        var next_page:=(tool_page+1)%count
        var pager:=_button("tool_page","",Rect2(X+TOOL_PAGE_SIZE*(W+GAP),Y,W,W),func():
            # Preview first tool on the new page; no craft/equip request.
            _select_tool(ids[next_page*TOOL_PAGE_SIZE])
        ,false,false,false,null,24)
        pager.tooltip_text="Кирки %d/%d"%[tool_page+1,count]
        _label("›" if tool_page<count-1 else "‹",Rect2(4,4,66,42),38,CREAM,HORIZONTAL_ALIGNMENT_CENTER,pager)
        _label("%d/%d"%[tool_page+1,count],Rect2(5,45,64,23),18,CREAM,HORIZONTAL_ALIGNMENT_CENTER,pager)

func _ingredient_slot(id:String,needed:int,rect:Rect2,parent:Control=null,small:bool=false)->void:
    var have:=_have(id)
    var slot:=_panel(rect,Color("#111113"),Color("#91847b"),3,2,parent,true)
    _controls["ingredient_"+id]=slot
    slot.tooltip_text="%s: %d / %d"%[_resource_name(id),have,needed]
    var image_rect:=Rect2((rect.size.x-52)*.5,5,52,52)
    var count_rect:=Rect2(2,rect.size.y-28,rect.size.x-4,23)
    var count_fs:=20 if not small else 18
    if small:
        image_rect=Rect2(5,5,33,33)
        count_rect=Rect2(42,4,rect.size.x-45,35)
        count_fs=17
    _material_icon(_resource_path(id),image_rect,slot,"recipe")
    var count:=_label("%d/%d"%[have,needed],count_rect,count_fs,RECIPE_ENOUGH if have>=needed else RECIPE_SHORTAGE,HORIZONTAL_ALIGNMENT_CENTER,slot)
    count.add_theme_color_override("font_shadow_color",Color(0,0,0,.62))
    count.add_theme_constant_override("shadow_offset_x",1)
    count.add_theme_constant_override("shadow_offset_y",1)
    _controls["ingredient_count_"+id]=count

func _craft_stats(id:String)->String:
    var stats:Dictionary=model.get_tool_stats(id)
    return "Прочность: %d"%int(stats.hp)

func _craft_lock_reason(id:String)->String:
    if _owned(id):return ""
    var gate:Dictionary=model.get_craft_requirements(id)
    var predecessor:=String(gate.predecessor)
    var limit:=int(gate.max_rank)
    var durability:=int(gate.durability_rank)
    var efficiency:=int(gate.efficiency_rank)
    var mastery:=int(gate.mastery_rank)
    if not predecessor.is_empty() and (not bool(gate.owned) or durability<limit or efficiency<limit or mastery<limit):
        var name_:=_tool_name(predecessor).to_lower().trim_suffix(" кирка")
        var accusative:=name_.trim_suffix("ая")+"ую" if name_.ends_with("ая") else name_
        var headline:="Прокачайте "+accusative+" кирку" if bool(gate.owned) else "Нужна "+name_+" кирка"
        var missing:Array[String]=[]
        if durability<limit:missing.append("Прочность %d/%d"%[durability,limit])
        if efficiency<limit:missing.append(("Эфф." if durability<limit and mastery<limit else "Эффективность")+" %d/%d"%[efficiency,limit])
        if mastery<limit:missing.append("Мастерство %d/%d"%[mastery,limit])
        return headline if missing.is_empty() else headline+"\n"+" · ".join(missing)
    if not bool(gate.world_open):
        var world:=String(_tool_defs[id].world)
        return "Нужен мир: "+String(_world_defs[world].name)
    return ""

func _build_craft()->void:
    var tool_id:=highlighted_tool
    var panel:=_panel(Rect2(14,409,452,223),Color("#1d1d1f"),Color("#91847b"),4,4)
    _controls["craft_panel"]=panel
    if _secret_locked(tool_id):
        _secret_card(panel,false,false)
        return
    if tool_id==_state.selected_tool:
        _equipped_card(panel,tool_id)
        return
    _label(_tool_name(tool_id),Rect2(28,6,396,36),29,CREAM,HORIZONTAL_ALIGNMENT_LEFT,panel).add_theme_font_override("font",_title_font())
    var recipe:Dictionary={} if _owned(tool_id) else _tool_defs.get(tool_id,{}).get("recipe",{})
    var n:=recipe.size()
    var sz:=86.0
    var input_w:=n*sz+maxi(0,n-1)*10.0
    var arrow_w:=49.0
    var result_w:=84.0
    var group_w:=input_w+(arrow_w+result_w+12.0 if n>0 else result_w)
    var start:=(452.0-group_w)*.5+(2.5 if n==2 else 0.0)
    var i:=0
    for id in recipe:
        var chip_rect:=Rect2(start+i*(sz+10),43,sz,sz)
        if n==4:chip_rect=Rect2(27+(i%2)*124,42+(i/2)*43,116,41)
        _ingredient_slot(String(id),int(recipe[id]),chip_rect,panel,n==4)
        i+=1
    var result_x:=start+input_w+arrow_w+12.0 if n>0 else (452.0-result_w)*.5
    if n==4:result_x=337.0
    if n>0:
        var arrow:=Rect2(start+input_w+5,42,arrow_w,sz)
        if n==4:arrow=Rect2(282,42,49,86)
        _label("➜",arrow,34,CREAM,HORIZONTAL_ALIGNMENT_CENTER,panel)
    var result:=_panel(Rect2(result_x,46,result_w,result_w),Color("#111113"),Color("#91847b"),3,2,panel,true)
    _controls["recipe_result"]=result
    var result_icon:=_tool_icon(tool_id,Rect2(11,11,result_w-22,result_w-22),result,true)
    result_icon.modulate=Color.WHITE if result_icon.has_meta("reference_display") else Color(1.13,1.10,1.06,1.0)
    _controls["recipe_result_icon"]=result_icon
    var owned:=_owned(tool_id)
    var enabled:bool=model.can_equip(tool_id) if owned else model.can_craft(tool_id)
    var caption:="Экипировать" if owned else "Создать"
    var gate:="" if owned else _craft_lock_reason(tool_id)
    _controls["craft_durability"]=_label(_craft_stats(tool_id),Rect2(12,129,428,20),15,MUTED,HORIZONTAL_ALIGNMENT_CENTER,panel)
    var btn:=_button("craft_action",caption if gate.is_empty() else gate,Rect2(50,150,352,65),func():
        _emit_intent("equip" if owned else "craft",{"tool_id":tool_id})
    ,true,not enabled,false,panel,38 if gate.is_empty() else 15)
    if not gate.is_empty():
        var fs:=15
        var width:=0.0
        for line in gate.split("\n"):width=maxf(width,FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
        fs=maxi(11,mini(fs,floori(fs*315.0/maxf(1.0,width))))
        width=0.0
        for line in gate.split("\n"):width=maxf(width,FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
        btn.add_theme_font_size_override("font_size",fs)
        for state in ["normal","hover","pressed","disabled"]:
            var sb:=btn.get_theme_stylebox(state).duplicate() as StyleBoxTexture
            sb.set_content_margin(SIDE_LEFT,22)
            sb.set_content_margin(SIDE_RIGHT,0)
            btn.add_theme_stylebox_override(state,sb)
        var lock_icon:=RecipeLock.new()
        _put(lock_icon,Rect2(226.0-(width+22.0)*.5,174,32,36),panel)
        lock_icon.scale=Vector2(.5,.5)
        lock_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _controls["craft_lock"]=lock_icon

func _build_upgrades()->void:
    var id:=highlighted_tool
    var panel:=_panel(Rect2(14,409-LEGACY_UPGRADE_LIFT,452,223+LEGACY_UPGRADE_LIFT),Color("#1d1d1f"),Color("#91847b"),4,4)
    _controls["upgrade_panel"]=panel
    if _secret_locked(id):
        _secret_card(panel,true,false)
        return
    _label(_tool_name(id),Rect2(18,6,416,30),25,CREAM,HORIZONTAL_ALIGNMENT_CENTER,panel).add_theme_font_override("font",_title_font())
    _stat_rect(panel,Rect2(18,37,416,2),Color("#58595b"))
    var stats:Dictionary=model.get_tool_stats(id)
    if not _owned(id):
        _locked_upgrade_card(panel,id,stats,false)
        return
    var route:=_max_upgrade_route(id,_state)
    if not route.is_empty():
        _max_upgrade_card(panel,id,stats,route,false)
        return
    var units:=0.0
    for kind in UPGRADE_KINDS:
        units+=0.65 if int(stats[kind+"_rank"])>=Progression.MAX_RANK else 1.0
    var row_y:=40.0
    for i in UPGRADE_KINDS.size():
        var kind:String=UPGRADE_KINDS[i]
        var row_h:=288.0*(0.65 if int(stats[kind+"_rank"])>=Progression.MAX_RANK else 1.0)/units
        if i>0:_controls["upgrade_section_divider"]=_stat_rect(panel,Rect2(18,row_y-4,416,2),Color("#58595b"))
        var shift:=0.0 if int(stats[kind+"_rank"])>=Progression.MAX_RANK else (row_h-96.0)*.5
        _upgrade_row(panel,id,kind,stats,row_y+shift,row_h-2.0*shift,false)
        row_y+=row_h

func _world_summary(id:String)->String:
    if id=="temple" and _state.best_depth.temple==0:return "Артефакты: 9 / 9"
    return "Рекорд: %d м"%int(_state.best_depth[id])

func _world_requirements(id:String)->Array[String]:
    var requirements:Array[String]=[]
    if bool(_state.worlds[id]):return requirements
    if id=="temple":
        requirements.append("Артефакты: %d / 9"%preload("res://scripts/artifacts.gd").count(_state.collection.artifacts))
        requirements.append("Соберите все артефакты")
        return requirements
    var world:Dictionary=_world_defs[id]
    var previous:=String(world.requires_world)
    var tool:=String(world.requires_tool)
    if not previous.is_empty() and not tool.is_empty():
        # General records can come from another tool or a legacy profile.
        # Only the model's qualifying permanent-tool record belongs here.
        var target:=int(world.depth_required)
        var achieved:=mini(int(_state.gate_depths.get(previous,0)),target)
        requirements.append("%s · %d/%d м"%[String(_world_defs[previous].name),achieved,target])
        requirements.append("Кирка на старте: "+String(_tool_defs[tool].name).trim_suffix(" кирка"))
    return requirements

func _build_worlds() -> void:
    var selected:=String(_state.get("selected_world","ordinary"))
    var chosen:Dictionary=_world_defs.get(selected,{})
    var backdrop:=_panel(Rect2(20,97,440,230),Color("#151b1b"),EDGE,3,4,null,false,true)
    _world_preview(selected,String(chosen.get("texture","")),Rect2(4,4,432,222),backdrop,true)

    for i in range(WORLD_IDS.size()):
        var id:String=WORLD_IDS[i]
        if not _world_defs.has(id): continue
        var d:Dictionary=_world_defs[id]
        var y:=334+i*123
        var available:bool=model.can_select_world(id)
        var b:=_button("world_"+id,"",Rect2(20,y,440,118),func():
            _emit_intent("select_world",{"world_id":id})
        ,false,not available or id==selected,id==selected)
        _world_preview(id,String(d.get("texture","")),Rect2(6,6,136,106),b,false)
        _label(String(d.get("name",id)),Rect2(152,6,277,34),25,CREAM,HORIZONTAL_ALIGNMENT_LEFT,b)
        var requirements:=_world_requirements(id)
        var unlocked:=bool(_state.get("worlds",{}).get(id,false))
        if id==selected or unlocked:
            _controls["world_record_"+id]=_label(_world_summary(id),Rect2(152,39,277,36),17,MUTED,HORIZONTAL_ALIGNMENT_LEFT,b,true)
            _controls["world_status_"+id]=_label("Выбран" if id==selected else "Открыт",Rect2(152,74,277,36),17,GREEN,HORIZONTAL_ALIGNMENT_LEFT,b)
        else:
            for j in range(requirements.size()):
                _controls["world_requirement_"+id+"_"+str(j)]=_label(requirements[j],Rect2(152,38+j*35,277,35),18,RED,HORIZONTAL_ALIGNMENT_LEFT,b)

func _visible_inventory() -> Dictionary:
    return _state.get("resources",{})

func _inventory_keys() -> Array[String]:
    var out:Array[String]=[]
    var items:=_visible_inventory()
    # Canonical resource definition order keeps positions stable across runs.
    for id in _resource_defs:
        if int(items.get(id,0))>0:
            out.append(String(id))
    return out

func _inventory_cell(rect:Rect2,parent:Control)->Panel:
    return _panel(rect,Color("#111113"),Color("#91847b"),2,2,parent,true)

func _build_inventory()->void:
    # Single common inventory left, no last-run view. Page controls are
    # grouped visually on the right, with full separate native tap targets.
    var group:=Control.new()
    group.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _put(group,Rect2(14,638,452,190))
    var panel:=_panel(Rect2(0,0,452,190),Color("#1d1d1f"),Color("#91847b"),4,4,group)
    _controls["inventory_panel"]=panel
    var keys:=_inventory_keys()
    var pages:=maxi(1,ceili(float(keys.size())/PAGE_SIZE))
    page=clampi(page,0,pages-1)
    var show_pager:=pages>1
    var header_width:=270 if show_pager else 452
    _inventory_heading(Rect2(0,0,header_width,45),group,26)
    if show_pager:
        var pager:=Control.new()
        pager.mouse_filter=Control.MOUSE_FILTER_IGNORE
        _put(pager,Rect2(270,-18,182,72),group)
        _controls["inventory_pager"]=pager
        _panel(Rect2(6,18,176,45),Color.WHITE,Color.WHITE,3,2,pager,false,false,"pager")
        for x in [72,110]:
            var divider:=ColorRect.new()
            divider.color=Color("#101012")
            divider.mouse_filter=Control.MOUSE_FILTER_IGNORE
            _put(divider,Rect2(x-1,24,2,33),pager)
        var prev:=_button("inventory_prev","",Rect2(0,0,72,72),func():page-=1;_build(),false,page<=0,false,pager,29)
        var next:=_button("inventory_next","",Rect2(110,0,72,72),func():page+=1;_build(),false,page>=pages-1,false,pager,29)
        prev.tooltip_text="Предыдущая страница"
        next.tooltip_text="Следующая страница"
        for b in [prev,next]:
            for state in ["normal","hover","pressed","disabled"]:b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
        _label("‹",Rect2(0,18,72,45),31,MUTED.darkened(.40) if prev.disabled else CREAM,HORIZONTAL_ALIGNMENT_CENTER,pager)
        _label("›",Rect2(110,18,72,45),31,MUTED.darkened(.40) if next.disabled else CREAM,HORIZONTAL_ALIGNMENT_CENTER,pager)
        _controls["inventory_page_label"]=_label("%d/%d"%[page+1,pages],Rect2(72,18,38,45),19,CREAM,HORIZONTAL_ALIGNMENT_CENTER,pager)
    var items:=_visible_inventory()
    var cell:=58.0
    var gap:=4.0
    var gridw:=7*cell+6*gap
    var base_x:=(452.0-gridw)*.5
    var base_y:=54.0
    for i in range(PAGE_SIZE):
        var x:=base_x+(i%7)*(cell+gap)
        var y:=base_y+floori(i/7.0)*(cell+gap)
        var index:=page*PAGE_SIZE+i
        var rect:=Rect2(x,y,cell,cell)
        var slot:=_inventory_cell(rect,group) if index<keys.size() else _empty_slot(rect,group)
        _controls["inventory_slot_"+str(i)]=slot
        if index>=keys.size():continue
        var id:=keys[index]
        var q:=int(items.get(id,0))
        slot.tooltip_text=_resource_name(id)+": "+str(q)
        _material_icon(_resource_path(id),Rect2(14,10,30,30),slot)
        var quantity:=_label(MobileLayout.group_integer(q),Rect2(4,40,cell-8,16),15 if q<10000 else 12,QUANTITY_WHITE,HORIZONTAL_ALIGNMENT_RIGHT,slot)
        quantity.add_theme_color_override("font_shadow_color",Color(0,0,0,.75))
        quantity.add_theme_constant_override("shadow_offset_x",1)
        quantity.add_theme_constant_override("shadow_offset_y",1)
        quantity.add_theme_constant_override("outline_size",2)
        quantity.add_theme_color_override("font_outline_color",Color("#111113"))
        _controls["inventory_quantity_"+str(i)]=quantity
    if keys.is_empty():
        _label("Пока пусто",Rect2(9,base_y+cell/2,434,51),21,MUTED,HORIZONTAL_ALIGNMENT_CENTER,group)

func _build_nav()->void:
    var labels:=["Крафт","Улучшения","Миры","Коллекция"]
    var fonts:=[19,15,20,15]
    for i in NAV_IDS.size():
        var id:String=NAV_IDS[i]
        var active:=id==active_tab
        var r:=Rect2(22+i*110,835,106,80)
        var b:=_button("tab_"+id,labels[i],r,func():_select_nav(id),active,id=="collection" and not _collection_allowed(),active,null,fonts[i])
        var d:Vector2={"craft":Vector2(33,33),"upgrades":Vector2(31,31),"worlds":Vector2(32,32),"collection":Vector2(37,32)}[id]
        var glyph_rect:=Rect2(Vector2((b.size.x-d.x)*.5,9),d)
        var shadow:=_nav_icon(id,Rect2(glyph_rect.position+Vector2(0,1),glyph_rect.size),b)
        shadow.modulate=Color(0,0,0,.35)
        _controls["nav_icon_"+id]=_nav_icon(id,glyph_rect,b)
        _nav_dot(id,Vector2(r.end.x-11,r.position.y+10),6.0)
    var blocked:bool=_profile_blocked() or not model.can_equip(String(_state.get("selected_tool","")))
    var play:=_button("play","",Rect2(43,924,394,94),func():play_requested.emit(),true,blocked,false,null,30)
    play.tooltip_text="В шахту"
    # A single centered visual group, independent of equipped tier; use the
    # existing iron PNG for bright, recognizable crossed mining symbols.
    var content:=Control.new()
    content.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var text_w:=ceilf(_title_font().get_string_size("В шахту",HORIZONTAL_ALIGNMENT_LEFT,-1,42).x)+8.0
    var icon_w:=54.0
    var content_w:=icon_w+46.0+text_w
    _put(content,Rect2((play.size.x-content_w)*.5,(play.size.y-62.0)*.5,content_w,62),play)
    _controls["mine_content_group"]=content
    # Exact reference-derived transparent decoration, independent of tier;
    # dynamic native label remains separate, no baked text or gameplay art.
    var pair:=_image("res://assets/workshop_ui_glyphs/mine.png",Rect2(8,9,54,44),content,true)
    pair.modulate=Color.WHITE if not blocked else Color(.60,.60,.60,.90)
    _controls["mine_icon_pair"]=pair
    _controls["mine_label"]=_label("В шахту",Rect2(icon_w+46.0,0,text_w,62),42,Color("#fdebb9") if not blocked else Color("#90948b"),HORIZONTAL_ALIGNMENT_CENTER,content)
    _controls["mine_label"].add_theme_font_override("font",_title_font())

func _invalidate_touch() -> void:
    # Resize/rebuild destroys the tap target, not the physical fingers.
    # Preserve the held-ID set until every contact releases; otherwise a
    # second finger may start a fresh action while the first is still down.
    _down_id=-1
    _down_button=null
    _touch_invalid=not _held.is_empty()

func _clear_touch() -> void:
    # Only at the end of the contact sequence, OS inactive, or close.
    _held.clear()
    _invalidate_touch()

func _notification(what: int) -> void:
    match what:
        NOTIFICATION_APPLICATION_PAUSED:
            _app_paused=true
        NOTIFICATION_APPLICATION_RESUMED:
            _app_paused=false
        NOTIFICATION_APPLICATION_FOCUS_OUT:
            _focus_lost=true
        NOTIFICATION_APPLICATION_FOCUS_IN:
            _focus_lost=false
        _:return
    _active=not (_app_paused or _focus_lost)
    if _active:
        _invalidate_touch()
    else:
        _finish_motion()
        _clear_touch()

func _button_at(point: Vector2) -> Button:
    for key in _controls:
        var c:Control=_controls[key]
        if c is Button and c.is_visible_in_tree() and not c.disabled:
            # Convert screen-space event to the native button's local canvas.
            var local:=c.get_global_transform_with_canvas().affine_inverse()*point
            if Rect2(Vector2.ZERO,c.size).has_point(local):
                return c
    return null

func _input(event: InputEvent) -> void:
    if not is_visible_in_tree() or not _active or get_tree().paused:
        return
    if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
        return
    get_viewport().set_input_as_handled()
    if event.device==InputEvent.DEVICE_ID_EMULATION:
        return
    if event is InputEventScreenDrag:
        if event.index==_down_id and (_down_pos.distance_to(event.position)>20.0):
            _touch_invalid=true
        return
    if event.pressed and not event.canceled:
        if _held.is_empty():
            _down_id=event.index
            _down_button=_button_at(event.position)
            _down_pos=event.position
            _down_time=Time.get_ticks_msec()
            _touch_invalid=false
        else:
            _touch_invalid=true
        _held[event.index]=true
        return
    _held.erase(event.index)
    var target:=_down_button
    var fire:bool=event.index==_down_id and not event.canceled and not _touch_invalid and _held.is_empty() and is_instance_valid(target) and target==_button_at(event.position) and _down_pos.distance_to(event.position)<=20.0 and Time.get_ticks_msec()-_down_time<=650
    if _held.is_empty():
        _clear_touch()
    else:
        _touch_invalid=true
    if fire:
        target.pressed.emit()
