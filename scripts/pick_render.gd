extends Node2D
var texture: Texture2D
# Bounds are fixed by the exact approved 128x128 PNG (validated by tests).
const SOURCE := Rect2(10,10,108,108)
const SPAN := 69.0
var energy_scale:=1.0
func set_energy_scale(value:float)->void:
    energy_scale=value
    queue_redraw()
# One transient silhouette layer; no shader, texture readback/upload or
# collider changes. In steady gameplay the original draw stays identical.
var buff_glow:=0.0

func set_buff_glow(value:float)->void:
    var next:=clampf(value,0.0,1.0)
    if buff_glow==next:return
    buff_glow=next
    queue_redraw()

# Only this painted child moves between authoritative ticks; never a collider.
# Store local mine coordinates and invalidate on an origin shift or skipped
# physics ticks, so an endless-shaft rebase cannot generate a full-screen trail.
var _sample_tick:=-1
var _sample_origin:=0
var _previous:=Transform2D.IDENTITY
var _current:=Transform2D.IDENTITY

func clear_pose()->void:
    if _sample_tick<0:return
    _sample_tick=-1
    transform=Transform2D.IDENTITY

func _notification(what:int)->void:
    # While paused the last displayed sprite/HUD stay completely frozen.
    if what==NOTIFICATION_UNPAUSED:clear_pose()

func present_pose(body_pose:Transform2D,origin_row:int,tick:int,fraction:float)->void:
    if _sample_tick<0 or origin_row!=_sample_origin or tick<_sample_tick or tick>_sample_tick+1 or (tick==_sample_tick and body_pose!=_current):
        _previous=body_pose
        _current=body_pose
    elif tick!=_sample_tick:
        _previous=_current
        _current=body_pose
    _sample_tick=tick
    _sample_origin=origin_row
    var t:=clampf(fraction,0.0,1.0)
    if t>=1.0 or _previous==_current:
        transform=Transform2D.IDENTITY
        return
    var angle:=_current.get_rotation()
    var shown_pos:=_previous.origin.lerp(_current.origin,t)
    var shown_angle:=lerp_angle(_previous.get_rotation(),angle,t)
    # The body has unit scale. Express the interpolated world-in-mine pose
    # relative to its live transform; the offset never reaches PhysicsServer.
    transform=Transform2D(angle_difference(angle,shown_angle),(shown_pos-_current.origin).rotated(-angle))

func _ready() -> void:
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func source_rect() -> Rect2:
    # Only the approved higher-resolution Legendary asset has a 2x native grid.
    if texture and texture.resource_path=="res://assets/tools/pickaxe_legendary.png" and texture.get_size()==Vector2(256,256):
        return Rect2(SOURCE.position*2.0,SOURCE.size*2.0)
    return SOURCE

func visible_rect() -> Rect2:
    var source:=source_rect()
    var s:=source.size*(SPAN*energy_scale/maxf(source.size.x,source.size.y))
    return Rect2(-s*0.5,s)

func _draw() -> void:
    if texture:
        if buff_glow>0.0:
            draw_texture_rect_region(texture,visible_rect().grow(2.0),source_rect(),Color(1.22,1.12,0.54,.21*buff_glow))
            draw_texture_rect_region(texture,visible_rect(),source_rect(),Color.WHITE.lerp(Color(1.20,1.12,1.0),buff_glow))
        else:
            draw_texture_rect_region(texture,visible_rect(),source_rect())
