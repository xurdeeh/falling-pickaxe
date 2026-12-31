extends RefCounted
## Registered 2x HD reference A cavern and independent physical stages.
## Four tiny original wrench badges remain independent; each module has
## 11 image-derived ruin/restoration patch frames from the registered HD art,
## so the actual selected profile levels compose one continuous mine.
const ORDER:=["forge","lift","storage","repair"]
const PATCH_SCALE:=2.0
const PATCH_GUTTER:=2.0
const SCENE_SIZE:=Vector2(470,514)
const PATCHES:={
    "forge":Rect2(7,78,237,143),
    "lift":Rect2(309,29,150,265),
    "storage":Rect2(32,298,188,115),
    "repair":Rect2(307,332,163,144)
}
# The entire structure, and particularly its native wrench badge, is
# tappable. No long namebars, rectangular grid cards or invisible overlaps.
const HITS:={
    "forge":Rect2(0,40,251,188),
    "lift":Rect2(295,22,175,276),
    "storage":Rect2(18,263,220,157),
    "repair":Rect2(288,322,182,190)
}
const SYMBOLS:=[
    ["...#######.","##########.","..#######..","....###....","....###....","...#####...","..#######.."],
    [".....#.....","....###....","...#####...","..###.###..",".###...###.",".....#.....","....###....","...#####...","..###.###..",".###...###."],
    [".#########.","###########","##.......##","###########","....###....","##..###..##","##.......##","###########"],
    ["......##...",".....###..#",".....##..##",".....######","....######.","...#####...","..###......",".###.......","###........","#.#........","##........."]
]
const MARKERS:={
    "forge":Rect2(101,46,57,75),
    "lift":Rect2(341,97,53,71),
    "storage":Rect2(96,269,57,75),
    "repair":Rect2(366,328,56,75)
}
const THUMB_SIZE:=Vector2(166,202)
const THUMB_COLUMNS:=8
var _cavern:Texture2D
var _markers:Texture2D
var _thumbnails:Texture2D
var _completion_glow:Texture2D
var _modules:Dictionary={}

func prepare()->void:
    if _cavern!=null:return
    _cavern=load("res://assets/base_restore/cavern.png")
    _markers=load("res://assets/base_restore/markers.png")
    _thumbnails=load("res://assets/base_restore/thumbnails.png")
    _completion_glow=load("res://assets/base_restore/celebration_glow.png")
    for id:String in ORDER:_modules[id]=load("res://assets/base_restore/%s.png"%id)

func release()->void:
    _cavern=null
    _markers=null
    _thumbnails=null
    _completion_glow=null
    _modules.clear()

static func cell_size(id:String)->Vector2:
    return (PATCHES[id] as Rect2).size*PATCH_SCALE+Vector2.ONE*(PATCH_GUTTER*2.0)

static func atlas_size(id:String)->Vector2:
    return cell_size(id)*Vector2(4,3)

static func sprite_source(id:String,rank:int)->Rect2:
    var n:=clampi(rank,0,10)
    var cell:=cell_size(id)
    return Rect2(Vector2(n%4,floori(float(n)/4))*cell,cell)

static func patch_source(id:String,rank:int)->Rect2:
    var cell:=sprite_source(id,rank)
    return Rect2(cell.position+Vector2.ONE*PATCH_GUTTER,(PATCHES[id] as Rect2).size*PATCH_SCALE)

static func cavern_patch_source(id:String)->Rect2:
    var r:Rect2=PATCHES[id]
    return Rect2(r.position*PATCH_SCALE,r.size*PATCH_SCALE)

static func _map(r:Rect2,scene_rect:Rect2)->Rect2:
    # Preserve the approved source aspect ratio, never stretch a separate
    # axis. The BaseView ART rectangle itself uses exactly 470:514.
    var fit:=minf(scene_rect.size.x/SCENE_SIZE.x,scene_rect.size.y/SCENE_SIZE.y)
    var origin:=scene_rect.get_center()-SCENE_SIZE*fit*.5
    return Rect2(origin+r.position*fit,r.size*fit)

static func module_rect(id:String,scene_rect:Rect2)->Rect2:
    return _map(HITS[id],scene_rect) if HITS.has(id) else Rect2()

static func marker_rect(id:String,scene_rect:Rect2)->Rect2:
    return _map(MARKERS[id],scene_rect) if MARKERS.has(id) else Rect2()

func draw(canvas,scene_rect:Rect2,levels:Dictionary,selected:String,pulse:float=0.0)->void:
    prepare()
    var total:=0
    for id:String in ORDER:total+=int(levels.get(id,0))
    var warm:=clampf(total/40.0,0,1)
    # Stage zero is cooler/dimmer; maximum restoration returns the literal
    # colors of the reference. No new ring, decorative panel or flash.
    var tint:=Color(.78,.82,.89).lerp(Color.WHITE,warm)
    canvas.draw_texture_rect(_cavern,_map(Rect2(Vector2.ZERO,SCENE_SIZE),scene_rect),false,tint)
    for id:String in ORDER:
        var n:=clampi(int(levels.get(id,0)),0,10)
        var glow:=clampf(pulse,0.0,1.0) if id==selected else 0.0
        var local_tint:=tint*Color.WHITE.lerp(Color(1.13,1.10,1.04),glow)
        if n<10:
            canvas.draw_texture_rect_region(_modules[id],_map(PATCHES[id],scene_rect),patch_source(id,n),local_tint)
        elif glow>0.0:
            # Rank10 is already in the exact reference cavern. Draw just its
            # own patch with the same bounded tint; all other pixels stay put.
            canvas.draw_texture_rect_region(_cavern,_map(PATCHES[id],scene_rect),cavern_patch_source(id),local_tint)
    for index in ORDER.size():
        var id:String=ORDER[index]
        var marker:Rect2=MARKERS[id]
        var source:=Rect2(Vector2(index*72,0),marker.size)
        # Keep the original frame and pointer. The repair sprite has an offset inset.
        var color:=Color(1.09,1.08,1.02) if selected==id else Color.WHITE
        if selected==id:color*=Color.WHITE.lerp(Color(1.16,1.12,1.04),clampf(pulse,0.0,1.0))
        var r:=marker_rect(id,scene_rect)
        canvas.draw_texture_rect_region(_markers,r,source,color)
        var center:=r.position+Vector2(r.size.x*.5,r.size.y*.36)
        if id=="repair":
            center=r.position+Vector2(27.5,26.5)*r.size/marker.size
        var radius:=r.size.x*.333
        var inner:=PackedVector2Array()
        for v in [Vector2(-.52,-1),Vector2(.52,-1),Vector2(1,-.52),Vector2(1,.52),Vector2(.52,1),Vector2(-.52,1),Vector2(-1,.52),Vector2(-1,-.52)]:
            inner.append(center+v*radius)
        canvas.draw_colored_polygon(inner,Color("#1a1b12"))
        var symbol:Array=SYMBOLS[index]
        var pitch:=2.08 if id=="repair" else 2.22
        var ink:=Color("#ffcc4c") if selected==id else Color("#ffedc5")
        for j in symbol.size():
            for i in 11:
                if symbol[j][i]=="#":
                    canvas.draw_rect(Rect2(center+Vector2(i-5.5,j-symbol.size()*.5)*pitch,Vector2(2.28,2.28)),ink)

func _clipped_glow(canvas,scene_rect:Rect2,center:Vector2,side:float,alpha:float)->void:
    if not _completion_glow:return
    var dest:=Rect2(center-Vector2.ONE*side*.5,Vector2.ONE*side)
    var clip:=dest.intersection(scene_rect)
    if not clip.has_area():return
    # Approved radial texture baked offline. Crop its source proportionately
    # at art edges, never tint the UI outside the existing cavern.
    var size:=_completion_glow.get_size()
    var source:=Rect2((clip.position-dest.position)/side*size,clip.size/side*size)
    canvas.draw_texture_rect_region(_completion_glow,clip,source,Color(1,1,1,alpha))

func draw_completion_art(canvas,scene_rect:Rect2,phase:float)->void:
    if phase<=0.0 or phase>=1.0:return
    var amp:=smoothstep(0.0,.12,phase)*(1.0-smoothstep(.35,1.0,phase))
    # Approved native V3: broad warmth, four lamp glows, 48 deterministic
    # embers. No nodes, random stream, or per-frame image creation.
    canvas.draw_rect(scene_rect,Color(1,.72,.28,.16*amp))
    var centers:=[Vector2(112,275),Vector2(339,295),Vector2(119,453),Vector2(340,525)]
    var scales:=[208.0,192.0,208.0,180.0]
    for j:int in range(4):
        _clipped_glow(canvas,scene_rect,centers[j],scales[j],amp*.87)
    for i:int in range(48):
        var local:=clampf((phase-float(i%6)*.024)/(1.0-float(i%6)*.024),0,1)
        if local<=0.0 or local>=1.0:continue
        var center:Vector2=centers[i/12]
        var a:float=TAU*float(i%12)/12.0+float(i/12)*.17
        var travel:=24.0+float((i*37)%57)
        var ease:=1.0-pow(1.0-local,2.0)
        var p:=center+Vector2(cos(a)*travel*ease,sin(a)*travel*.66*ease-68.0*local)
        var sz:=1.45+float(i%4)*.68
        if not scene_rect.grow(-maxf(8.0,sz*2.7+1.0)).has_point(p):continue
        var blink:=.76+.24*sin(local*11.0+float(i)*1.7)
        var opacity:=smoothstep(0.0,.10,local)*(1.0-smoothstep(.42,.93,local))*blink
        canvas.draw_circle(p,sz*2.7,Color(1,.57,.11,.16*opacity))
        canvas.draw_line(p+Vector2(0,sz+4),p+Vector2(0,sz),Color(1,.67,.23,.55*opacity),1.2,true)
        var point:=PackedVector2Array([p+Vector2(0,-sz*1.6),p+Vector2(sz,0),p+Vector2(0,sz*1.6),p+Vector2(-sz,0)])
        canvas.draw_colored_polygon(point,Color(1,.82,.39,.98*opacity))
        canvas.draw_circle(p,.85,Color(1,.97,.77,opacity))

static func thumbnail_aspect(_id:String,_rank:int)->float:
    return THUMB_SIZE.aspect()

static func thumbnail_source(id:String,rank:int)->Rect2:
    var i:=ORDER.find(id)*11+clampi(rank,0,10)
    if i<0:return Rect2()
    return Rect2(Vector2(i%THUMB_COLUMNS,floori(float(i)/THUMB_COLUMNS))*THUMB_SIZE,THUMB_SIZE)

func draw_thumbnail(canvas,id:String,rank:int,dest:Rect2,pulse:float=0.0)->void:
    prepare()
    # Dedicated clean detail frame for EVERY physical rank, including 6–9;
    # neither the masked wrench area nor a static completed icon is scaled.
    var source:=thumbnail_source(id,rank)
    if not source.has_area():return
    var fit:=minf(dest.size.x/source.size.x,dest.size.y/source.size.y)
    var r:=Rect2(dest.get_center()-source.size*fit*.5,source.size*fit)
    canvas.draw_texture_rect_region(_thumbnails,r,source,Color.WHITE.lerp(Color(1.13,1.10,1.04),clampf(pulse,0.0,1.0)))
