extends Node2D
var game
# Surface art remains the original world texture. Each additional sheet is
# three columns by two rows, in reading order. Hold only the selected world.
const SHEETS:={
    "temple":"res://assets/depth_worlds/temple.png",
    "ordinary":"res://assets/depth_worlds/ordinary.png",
    "fire":"res://assets/depth_worlds/fire.png",
    "void":"res://assets/depth_worlds/void.png"
}
const CENTERS:=[9.0,25.0,50.0,100.0,150.0,250.0]
const TEMPLE_CENTERS:=[9.0,36.0,60.0,85.0,109.0,132.0]
const HALF_WIDTH:=[4.0,4.0,5.0,6.0,7.0,9.0]
# Low-intensity reflected light on terrain only; no modulation of HUD or tool.
const ROCK:={
    "temple":[0xfffcefff,0xf1ffedff,0xdafbffff,0xffefd7ff,0xc3ebffff,0xdcdffaff],
    "ordinary":[0xfff9eaff,0xd7f9ecff,0xffdbbaff,0xb5daffff,0xc0cedfff,0xffad86ff],
    "fire":[0xffd0baff,0xffe6c6ff,0xffa3bdff,0xffc7acff,0xa7fbf4ff,0xffb079ff],
    "void":[0xefe2ffff,0xdbbcffff,0xffdcefff,0xbad9ffff,0xf5abffff,0xb5aeffff]
}
const DUST:={
    "temple":[0xffdc77ff,0xffde8aff,0x98faffff,0xffdd66ff,0x81efffff,0xffce50ff],
    "ordinary":[0xffefacff,0xb9ffdfff,0xffc563ff,0x93f7ffff,0xdff4ffff,0xff992eff],
    "fire":[0xffb64cff,0xe5bc92ff,0xff6a86ff,0xffbc66ff,0x76fffaff,0xffdb4dff],
    "void":[0xffedffff,0xe4acffff,0xe9d9ffff,0x98ebffff,0xff9cfbff,0xc7c0ffff]
}
var world:=""
var sheet:Texture2D
var depth:=0.0
var phase:=0.0

func _ready()->void:
    texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

static func layer_at(meters:float,centers:Array=CENTERS)->float:
    for i in centers.size():
        if meters<centers[i]+HALF_WIDTH[i]:
            return i+smoothstep(centers[i]-HALF_WIDTH[i],centers[i]+HALF_WIDTH[i],meters)
    return float(centers.size())

func _color(palette:Dictionary,initial:Color)->Color:
    var i:=floori(phase)
    var base:=initial if i==0 else Color.hex(palette[world][i-1])
    if i==CENTERS.size():return base
    return base.lerp(Color.hex(palette[world][i]),phase-i)

func update_depth()->void:
    if world!=game.active_world:
        world=game.active_world
        sheet=null if world=="endless" else load(SHEETS[world]) as Texture2D
        modulate=Color(.68,.76,.78) if world=="temple" else Color.WHITE
    # Absolute peak height uses the same datum as the record. No local
    # camera coordinate, rebasing or bounce can roll back a transition.
    depth=maxf(0.0,game.deepest_y/game.CELL-game.RunLayout.SURFACE_ROW)
    if world=="endless":
        # A continuous backdrop, not a carousel of campaign environments.
        # Tint only this background canvas. Never obscure ore, HUD, or tool.
        phase=0.0
        modulate=Color.WHITE.lerp(Color(.57,.63,.70),smoothstep(0.0,320.0,depth))
        game.self_modulate=Color.WHITE
        return
    phase=layer_at(depth,TEMPLE_CENTERS if world=="temple" else CENTERS)
    game.self_modulate=_color(ROCK,Color.WHITE)

static func endless_source(texture_size:Vector2,camera_y:float)->Rect2:
    # Aspect-cover of the approved standalone portrait; slight overscan
    # leaves room for parallax, without scaling individual axes or tiling.
    const SCREEN:=Vector2(480,1040)
    var window:=SCREEN*minf(texture_size.x/SCREEN.x,texture_size.y/SCREEN.y)/1.035
    var margin:=texture_size-window
    return Rect2(Vector2(margin.x*.5,margin.y*smoothstep(-315.0,10000.0,camera_y)),window)

func _layer(index:int,opacity:float)->void:
    if opacity<=0:return
    var camera:float=game.visual_camera_y()+game.row_offset*game.CELL
    if world=="endless":
        draw_texture_rect_region(game.bg_tex,Rect2(0,0,480,1040),endless_source(game.bg_tex.get_size(),camera))
        return
    if index==0:
        var scroll:=clampf(camera*.026,0,72)
        if world=="temple":
            draw_texture_rect_region(game.bg_tex,Rect2(0,-scroll,480,1040+scroll),Rect2(293,0,438,915))
            return
        draw_texture_rect(game.bg_tex,Rect2(0,-scroll,480,1040+scroll),false)
        return
    var tile:=index-1
    var size:=sheet.get_size()/Vector2(3,2)
    var source:=Rect2(Vector2(tile%3,floori(tile/3.0))*size,size).grow(-4)
    var width:=source.size.y*480.0/1040.0
    source.position.x+=(source.size.x-width)*.5
    source.size.x=width
    # Slow parallax across the lifetime of this layer, including its fades.
    var centers:=TEMPLE_CENTERS if world=="temple" else CENTERS
    var start:float=centers[tile]-HALF_WIDTH[tile]
    var end:float=centers[tile+1]+HALF_WIDTH[tile+1] if tile<5 else 360.0
    var drift:=smoothstep(start,end,camera/game.CELL+4.0)
    var viewport:=Rect2(-14,-60*drift,508,1100)
    draw_texture_rect_region(sheet,viewport,source,Color(1,1,1,opacity))

func _draw()->void:
    if not game.bg_tex:return
    var index:=floori(phase)
    _layer(index,1.0)
    if phase<=0:return
    if phase>index:_layer(index+1,phase-index)
    # Particles are behind solid blocks. No gameplay RNG, saved state or
    # particle nodes. Active time naturally stops in pause and on results.
    var t:float=game.active_run_seconds
    var tint:=_color(DUST,Color.TRANSPARENT)
    var speed:float=-26 if world=="fire" else (-8 if world=="void" else 9)
    var heat:=smoothstep(5,6,phase) if world=="ordinary" else 0.0
    for i in 42:
        var x:=fposmod(73.0*i+13*sin(.55*t+i),480)
        var spark:=world=="ordinary" and i%2==0
        var drift:float=-29 if spark else speed
        var y:=fposmod(139.0*i+drift*(1.0+.12*(i%4))*t-depth*1.5,1040)
        var p:=Vector2(x,y).round()
        var alpha:=tint.a*(.45+.35*sin(t*1.7+i))
        if world=="ordinary":alpha*=heat if spark else 1.0-heat
        if alpha<=0:continue
        draw_rect(Rect2(p-Vector2(2,2),Vector2(7,7)),Color(tint,alpha*.15))
        draw_rect(Rect2(p,Vector2(3,3)),Color(tint,alpha))
        if world=="void" and i%3==0:
            draw_rect(Rect2(p-Vector2(2,0),Vector2(7,2)),Color(tint,alpha))
            draw_rect(Rect2(p-Vector2(0,2),Vector2(2,7)),Color(tint,alpha))
