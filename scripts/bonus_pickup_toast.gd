extends Node2D
## Presentation-only feedback for a successful direct pickup. No input, save,
## gameplay decisions, RNG or timers tied to mine speed. The live game owns
## the actual effect text and supplies active screen geometry.
const FACE:=preload("res://assets/DejaVuSans-Bold.ttf")
const PANEL:=preload("res://assets/workshop_r20/skins/tool_0.png")
const CREAM:=Color("#fbe8c1")
const SIZE:=Vector2(300,70)
const DURATION:=2.0
const FADE_IN:=0.12
const FADE_OUT:=0.28
const TOOL_RADIUS:=64.0 # Includes rotated 69 px tool, 1.2 scale and glow.
const GAP:=6.0
var _panel_style:StyleBoxTexture
var _thumbnail:Texture2D
var _title:=""
var _detail:=""
var _remaining:=0.0
var _context_active:=false
var _rect:=Rect2()
var _safe:=Rect2()
var _pick_pos:=Vector2.INF
var _hp_rect:=Rect2()
var _reserved:Array=[]
var _accent:=CREAM

func _ready()->void:
    _panel_style=StyleBoxTexture.new()
    _panel_style.texture=PANEL
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        _panel_style.set_texture_margin(side,23.0)
    texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    set_process_input(false)
    set_process_unhandled_input(false)
    set_process_unhandled_key_input(false)
    _refresh()

# Always choose the closest free slot to the approved 41% center anchor,
# retaining the horizontal center. Respect cutout/safe area, live HP row,
# largest painted tool and explicit HUD blockers. If no slot fits, hide.
static func placement(safe:Rect2,pick_pos:Vector2,hp_rect:Rect2,reserved:Array=[])->Rect2:
    if not safe.has_area() or safe.size.y<300.0:return Rect2()
    var fit:=minf(1.0,(safe.size.x-16.0)/SIZE.x)
    if fit<0.7:return Rect2()
    var size:=SIZE*fit
    var top:=safe.position.y+minf(178.0,safe.size.y*.18)
    var bottom:=safe.end.y-size.y-minf(110.0,safe.size.y*.14)
    if bottom<top:return Rect2()
    var ideal:=clampf(safe.position.y+safe.size.y*.41-size.y*.5,top,bottom)
    var x:=safe.get_center().x-size.x*.5
    var blocks:Array[Rect2]=[]
    if hp_rect.has_area():
        # Energy badges may live immediately to either side of the HP ink.
        # Reserve that complete row, avoiding a coincident transient badge.
        blocks.append(Rect2(Vector2(safe.position.x,hp_rect.position.y-GAP),Vector2(safe.size.x,hp_rect.size.y+2.0*GAP)))
    if pick_pos.is_finite():
        var extent:=Vector2.ONE*TOOL_RADIUS
        blocks.append(Rect2(pick_pos-extent,extent*2.0).grow(GAP))
    for value in reserved:
        if value is Rect2 and value.has_area():blocks.append(value.grow(GAP))
    var candidates:Array[float]=[ideal,top,bottom]
    for block:Rect2 in blocks:
        candidates.append(clampf(block.position.y-size.y,top,bottom))
        candidates.append(clampf(block.end.y,top,bottom))
    var best:=Rect2()
    var best_dist:=INF
    for y:float in candidates:
        var card:=Rect2(Vector2(x,y),size)
        if not safe.encloses(card):continue
        var valid:=true
        for block:Rect2 in blocks:
            if card.intersects(block):
                valid=false;break
        var dist:=absf(y-ideal)
        if valid and dist<best_dist:
            best=card;best_dist=dist
    return best

func show_pickup(texture:Texture2D,title:String,detail:String)->void:
    if texture==null or title.strip_edges().is_empty() or detail.strip_edges().is_empty():return
    _thumbnail=texture
    _title=title
    _detail=detail
    _accent=_title_color(texture)
    _remaining=DURATION
    if _context_active:_update_rect()
    # A new direct pickup replaces the previous toast, not an overlapping
    # queue or a stale popup emitted long after the pickup has happened.
    queue_redraw()
    _refresh()

func set_context(safe:Rect2,pick_pos:Vector2,hp_rect:Rect2,active:bool,reserved:Array=[])->void:
    _context_active=active
    if active:
        _safe=safe;_pick_pos=pick_pos;_hp_rect=hp_rect;_reserved=reserved
        # Core gameplay has no new placement work when no toast is active.
        if _remaining>0:_update_rect()
    _refresh()

func _update_rect()->void:
    var next:=placement(_safe,_pick_pos,_hp_rect,_reserved)
    if next!=_rect:
        _rect=next
        queue_redraw()

func advance(real_delta:float)->void:
    if not _context_active or _remaining<=0 or not is_finite(real_delta) or real_delta<=0:return
    _remaining=maxf(0.0,_remaining-real_delta)
    if _remaining<=0:
        clear()
    else:_refresh()

func clear()->void:
    _thumbnail=null
    _title=""
    _detail=""
    _remaining=0.0
    _rect=Rect2()
    queue_redraw()
    _refresh()

func _opacity()->float:
    if not _context_active or _remaining<=0 or _thumbnail==null or not _rect.has_area():return 0.0
    return minf(smoothstep(0.0,FADE_IN,DURATION-_remaining),smoothstep(0.0,FADE_OUT,_remaining))

func _refresh()->void:
    var next_visible:=_context_active and _remaining>0 and _thumbnail!=null and _rect.has_area()
    if visible!=next_visible:visible=next_visible
    var alpha:=_opacity()
    if not is_equal_approx(self_modulate.a,alpha):
        self_modulate=Color(1,1,1,alpha)

# Narrow read-only diagnostic contract for native UI regression tests.
func snapshot()->Dictionary:
    return {"title":_title,"detail":_detail,"remaining":_remaining,
        "visible":visible,"rect":_rect if _remaining>0 else Rect2(),"opacity":_opacity()}

static func _title_color(texture:Texture2D)->Color:
    match texture.resource_path.get_file():
        "buff_size.png":return Color("#c8eaa6")
        "buff_damage.png":return Color("#ffc18c")
        "buff_teleport.png":return Color("#cdb7ed")
        "buff_shield.png":return Color("#b8dcf4")
        "workbench.png":return Color("#ffce64")
        "anvil.png":return Color("#c6e7a5")
    return CREAM

func _centered_label(label:String,at:Vector2,width:float,wanted:int,color:Color)->void:
    var w:=FACE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,wanted).x
    if w>width:wanted=maxi(1,floori(wanted*width/w))
    var baseline:=at.y+(FACE.get_ascent(wanted)-FACE.get_descent(wanted))*.5
    draw_string(FACE,Vector2(at.x-width*.5,baseline),label,HORIZONTAL_ALIGNMENT_CENTER,width,wanted,color)

func _draw()->void:
    if _thumbnail==null or _remaining<=0 or not _rect.has_area() or _panel_style==null:return
    var scale_v:=Vector2.ONE*(_rect.size.x/SIZE.x)
    draw_set_transform(_rect.position,0,scale_v*.5)
    draw_style_box(_panel_style,Rect2(Vector2.ZERO,SIZE*2.0))
    draw_set_transform(_rect.position,0,scale_v)
    draw_texture_rect(_thumbnail,Rect2(13,11,48,48),false)
    _centered_label(_title,Vector2(177,21),215,24,_accent)
    _centered_label(_detail,Vector2(177,48),215,16,CREAM)
    draw_set_transform(Vector2.ZERO)
