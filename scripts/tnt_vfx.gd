extends Node2D
## Approved B: local warm flash, voxel smoke and tiny sparks. The existing
## square material chips remain in FrontRenderer; this is only presentation.
## Build a nearest-filtered half-logical-resolution atlas once. A blast uses
## one draw command instead of hundreds of per-puff rectangles per tick.
const MAX_BURSTS:=12
const LIFETIME:=0.85
const FLASH_TIME:=0.32
const SPARK_TIME:=0.44
const FPS:=60
const FRAMES:=51
const HALF_SPAN:=168.0 # logical pixels, room for every bounded puff/spark
const FRAME_SIZE:=168 # physical pixels: each voxel step stays crisp at 2x
const ATLAS_COLUMNS:=8
const ATLAS_ROWS:=7
# Fixed authored centers/phase offsets from the approved visual study. No
# random generator participates in blast presentation or reward simulation.
const CLOUDS:=[
    Vector4(-.78,-.29,1.10,-4),Vector4(-.42,-.8,.90,10),Vector4(.1,-.88,1.20,7),
    Vector4(.64,-.57,.79,-8),Vector4(.95,.06,.92,6),Vector4(.6,.64,1.18,-10),
    Vector4(.0,.72,.92,4),Vector4(-.57,.47,1.08,-7),Vector4(-.28,-.15,1.21,4),
    Vector4(.28,.07,.87,-3),Vector4(.06,-.26,1.05,9)
]
const SPARKS:=[
    Vector3(.999645,-.026650,.882539),Vector3(.849247,.527995,.993802),
    Vector3(.418646,.908150,1.046389),Vector3(-.127505,.991838,.860382),
    Vector3(-.424728,.905321,.955366),Vector3(-.815426,.578861,.874066),
    Vector3(-.995590,-.093809,.839907),Vector3(-.896966,-.442099,1.110077),
    Vector3(-.402686,-.915338,1.145963),Vector3(.038387,-.999263,1.134178),
    Vector3(.389518,-.921019,.984228),Vector3(.850699,-.525653,.985409)
]
var bursts:Array[Dictionary]=[]
var _atlas:ImageTexture

func _ready()->void:
    z_index=1 # terrain is 0, real pick is 2, HUD is its own CanvasLayer
    texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    var image:=Image.create_empty(ATLAS_COLUMNS*FRAME_SIZE,ATLAS_ROWS*FRAME_SIZE,false,Image.FORMAT_RGBA8)
    image.fill(Color.TRANSPARENT)
    for i in FRAMES:
        var frame:=_render_frame(float(i)/FPS)
        image.blit_rect(frame,Rect2i(0,0,FRAME_SIZE,FRAME_SIZE),_frame_origin(i))
    _atlas=ImageTexture.create_from_image(image)

func emit_at(p:Vector2)->void:
    if not p.is_finite():return
    # The unique-removal traversal owns deduplication. Retain the newest
    # visible bursts if an extreme chain exceeds this tiny visual budget.
    if bursts.size()>=MAX_BURSTS:bursts.pop_front()
    bursts.append({"p":p,"age":0.0})
    queue_redraw()

func advance(dt:float)->void:
    if bursts.is_empty() or dt<=0 or not is_finite(dt):return
    for i in range(bursts.size()-1,-1,-1):
        bursts[i].age+=dt
        if bursts[i].age>=LIFETIME-0.000001:bursts.remove_at(i)
    queue_redraw()

func rebase(offset:Vector2)->void:
    if bursts.is_empty():return
    for burst in bursts:burst.p-=offset
    queue_redraw()

func clear()->void:
    if bursts.is_empty():return
    bursts.clear()
    queue_redraw()

static func _frame_origin(i:int)->Vector2i:
    return Vector2i(i%ATLAS_COLUMNS,floori(float(i)/ATLAS_COLUMNS))*FRAME_SIZE

static func _puff(dst:Image,p:Vector2,radius:float,rgb:Vector3,alpha:float,step:int)->void:
    if radius<2.0 or alpha<1.0:return
    var n:=maxi(1,floori(radius/step))
    var center:Vector2=(p/step).round()*step+Vector2.ONE*HALF_SPAN
    for y in range(-n,n+1):
        var extent:=maxi(1,floori(sqrt(maxf(0,pow(n+.25,2)-y*y))))
        var shade:=1.08 if float(y)<-n*.23 else (.78 if float(y)>n*.32 else 1.0)
        var left:=roundi((center.x-extent*step)/2.0)
        var right:=roundi((center.x+(extent+1)*step)/2.0)
        var top:=roundi((center.y+y*step)/2.0)
        var bottom:=roundi((center.y+(y+1)*step)/2.0)
        var bounds:=Rect2i(left,top,right-left,bottom-top).intersection(Rect2i(0,0,FRAME_SIZE,FRAME_SIZE))
        if not bounds.has_area():continue
        var color:=Color8(clampi(roundi(rgb.x*shade),0,255),clampi(roundi(rgb.y*shade),0,255),clampi(roundi(rgb.z*shade),0,255),clampi(roundi(alpha),0,255))
        dst.fill_rect(bounds,color)

static func _render_frame(age:float)->Image:
    var frame:=Image.create_empty(FRAME_SIZE,FRAME_SIZE,false,Image.FORMAT_RGBA8)
    frame.fill(Color.TRANSPARENT)
    if age<0.0 or age>=LIFETIME:return frame
    # Expanding warm-grey smoke with layered shadow and lit pixel rows.
    # The final, naturally rising wisps disperse by 0.85 simulated seconds.
    var grow:=smoothstep(0.0,.19,age)
    var fade:=1.0-smoothstep(.15,.85,age)
    for l:Vector4 in CLOUDS:
        var distance:float=(13+75*smoothstep(0.0,.57,age))*l.z
        var p:=Vector2(l.x,l.y)*distance+Vector2(0,-25*age)
        var r:float=(16+24*sin(PI*minf(1,age/LIFETIME)))*(.55+.45*grow)*l.z
        _puff(frame,p,r,Vector3(73,63,61),198*fade,5)
        _puff(frame,p-Vector2(4,5),r*.84,Vector3(128+l.w,112+l.w,99+l.w),186*fade,5)
    if age<FLASH_TIME:
        # Composite the fading flash OVER the pre-existing smoke, so fading
        # whites never erase/reintroduce the smoke or cover the full screen.
        var flash:=Image.create_empty(FRAME_SIZE,FRAME_SIZE,false,Image.FORMAT_RGBA8)
        flash.fill(Color.TRANSPARENT)
        var intensity:=1.0-smoothstep(.085,FLASH_TIME,age)
        var radius:=19+56*smoothstep(0.0,.105,age)
        _puff(flash,Vector2.ZERO,radius,Vector3(236,116,43),232*intensity,6)
        _puff(flash,Vector2(-3,-2),radius*.76,Vector3(255,184,80),248*intensity,6)
        _puff(flash,Vector2(-4,-4),radius*.48,Vector3(255,247,195),253*intensity,5)
        frame.blend_rect(flash,Rect2i(0,0,FRAME_SIZE,FRAME_SIZE),Vector2i.ZERO)
    if age<SPARK_TIME:
        var intensity:=1.0-smoothstep(0.0,SPARK_TIME,age)
        for l:Vector3 in SPARKS:
            var distance:float=(28+230*age)*l.z
            var p:=Vector2(l.x,l.y)*distance+Vector2(0,90*age*age)
            _puff(frame,p,2+2*l.z,Vector3(255,207,101),220*intensity,2)
    return frame

func _draw()->void:
    if _atlas==null:return
    for burst:Dictionary in bursts:
        var i:=clampi(floori(float(burst.age)*FPS+.00001),0,FRAMES-1)
        var source:=Rect2(Vector2(_frame_origin(i)),Vector2.ONE*FRAME_SIZE)
        var dest:=Rect2(Vector2(burst.p)-Vector2.ONE*HALF_SPAN,Vector2.ONE*HALF_SPAN*2)
        draw_texture_rect_region(_atlas,dest,source)
