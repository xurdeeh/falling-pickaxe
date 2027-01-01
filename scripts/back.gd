extends Node2D
var game
# Temple has a dedicated native HD portrait; its shared world panorama stays original.
# Each additional sheet is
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

# New HD layers are independent imports, never a giant six-image atlas.
# Keep the current layer and one ahead; an old in-flight request may occupy
# a third slot until drained.  The legacy atlas is always the exact fallback.
const HD_ROOT:="res://assets/depth_hd"
const HD_MAX_RESIDENT_OR_PENDING:=3
var _hd_loaded:Dictionary={}
var _hd_pending:Dictionary={} # resource path -> [world, layer]
var _hd_missing:Dictionary={}
var _hd_wanted:Array[int]=[]
var _hd_world:=""
var _hd_base:=-1
# A scene can be torn down while a background request is in flight.
# ResourceLoader has no cancellation API; retain only pending path metadata
# so a subsequent BackRenderer can drain that result without blocking or
# starting a duplicate. Normally the same renderer lives for the whole game.
static var _hd_orphans:Dictionary={}
static var _hd_orphan_cleanup_armed:=false

static func hd_asset_path(id:String,index:int)->String:
    if not SHEETS.has(id) or index<1 or index>6:return ""
    return "%s/%s/%d.png"%[HD_ROOT,id,index]

func _hd_file(id:String,index:int)->String:
    return hd_asset_path(id,index)

static func hd_source(texture_size:Vector2)->Rect2:
    # Preserve the old portrait crop aspect (480:1040) and center.
    # Standalone artwork needs no atlas-neighbour inset.
    const SCREEN:=Vector2(480,1040)
    if texture_size.x<=0 or texture_size.y<=0:return Rect2()
    var fit:=minf(texture_size.x/SCREEN.x,texture_size.y/SCREEN.y)
    var size:=SCREEN*fit
    return Rect2((texture_size-size)*.5,size)

func hd_cache_state()->Dictionary:
    var resident:Array=_hd_loaded.keys();resident.sort()
    var pending:Array=_hd_pending.keys()+_hd_orphans.keys();pending.sort()
    var missing:Array=_hd_missing.keys();missing.sort()
    return {"world":_hd_world,"wanted":_hd_wanted.duplicate(),"loaded":resident,"pending":pending,"missing":missing}

func _mine_visible()->bool:
    if game==null or bool(game.get("menu_open")):return false
    # These three opaque screens replace the mine. Pause/results/settings do
    # not: their translucent panels still need the exact background beneath.
    if game.has_method("workshop_open") and game.workshop_open():return false
    if game.has_method("base_open") and game.base_open():return false
    var front=game.get("front")
    if front!=null and bool(front.collection.opened):return false
    return true

func _sync_hd_targets()->bool:
    var id:=world if _mine_visible() and SHEETS.has(world) else ""
    var base:=clampi(floori(phase),0,6) if not id.is_empty() else -1
    if id==_hd_world and base==_hd_base:return false
    if id!=_hd_world:
        _hd_loaded.clear()
        _hd_missing.clear()
    _hd_world=id;_hd_base=base
    _hd_wanted.clear()
    if base>=1:_hd_wanted.append(base)
    if base>=0 and base<6:_hd_wanted.append(base+1)
    for index in _hd_loaded.keys():
        if not _hd_wanted.has(index):_hd_loaded.erase(index)
    queue_redraw()
    return true

func _request_hd()->void:
    for index in _hd_wanted:
        if _hd_loaded.has(index) or _hd_missing.has(index):continue
        if _hd_loaded.size()+_hd_pending.size()+_hd_orphans.size()>=HD_MAX_RESIDENT_OR_PENDING:return
        var path:=_hd_file(_hd_world,index)
        if path.is_empty() or not ResourceLoader.exists(path,"Texture2D"):
            _hd_missing[index]=true
            continue
        if _hd_pending.has(path) or _hd_orphans.has(path):continue
        # The request is asynchronous, and IGNORE prevents the global loader
        # cache from keeping a released HD texture alive for later worlds.
        var err:=ResourceLoader.load_threaded_request(path,"Texture2D",false,ResourceLoader.CACHE_MODE_IGNORE)
        if err==OK:_hd_pending[path]=[_hd_world,index]
        else:_hd_missing[index]=true

func _poll_hd_requests()->bool:
    var changed:=false
    for path in _hd_pending.keys():
        var status:=ResourceLoader.load_threaded_get_status(path)
        if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
        var target:Array=_hd_pending[path]
        var tex:Texture2D
        if status==ResourceLoader.THREAD_LOAD_LOADED or status==ResourceLoader.THREAD_LOAD_FAILED:
            # get() cannot block here; only collect terminal tasks.
            tex=ResourceLoader.load_threaded_get(path) as Texture2D
        _hd_pending.erase(path);changed=true
        if target[0]!=_hd_world or not _hd_wanted.has(target[1]):continue
        if tex and tex.get_width()>0 and tex.get_height()>0:
            _hd_loaded[target[1]]=tex
            queue_redraw()
        else:_hd_missing[target[1]]=true
    return changed

static func _drain_orphans()->bool:
    var changed:=false
    for path in _hd_orphans.keys():
        var status:=ResourceLoader.load_threaded_get_status(path)
        if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
        if status==ResourceLoader.THREAD_LOAD_LOADED or status==ResourceLoader.THREAD_LOAD_FAILED:
            ResourceLoader.load_threaded_get(path)
        _hd_orphans.erase(path);changed=true
    return changed

static func _schedule_orphan_cleanup(tree:SceneTree)->void:
    # A removed renderer does not get another _process. Drain completed
    # tasks from a one-shot scene-tree callback until none remain; no wait.
    if _hd_orphans.is_empty() or _hd_orphan_cleanup_armed or tree==null:return
    _hd_orphan_cleanup_armed=true
    tree.process_frame.connect(func():
        _hd_orphan_cleanup_armed=false
        _drain_orphans()
        if is_instance_valid(tree):_schedule_orphan_cleanup(tree)
    ,Object.CONNECT_ONE_SHOT)

func _process(_delta:float)->void:
    # Handles READY/menu entry and async completion without changing gameplay
    # or requiring a physics tick.  Idle frames perform no file/loader query.
    var changed:=_sync_hd_targets()
    var completed:=_poll_hd_requests() if not _hd_pending.is_empty() else false
    var drained:=_drain_orphans() if not _hd_orphans.is_empty() else false
    if changed or completed or drained:_request_hd()

func _exit_tree()->void:
    _hd_loaded.clear()
    for path in _hd_pending:_hd_orphans[path]=true
    _hd_pending.clear()
    _drain_orphans()
    _schedule_orphan_cleanup(get_tree())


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
        if _sync_hd_targets():_request_hd()
        return
    phase=layer_at(depth,TEMPLE_CENTERS if world=="temple" else CENTERS)
    game.self_modulate=_color(ROCK,Color.WHITE)
    if _sync_hd_targets():_request_hd()

static func endless_source(texture_size:Vector2,camera_y:float)->Rect2:
    # Aspect-cover of the approved standalone portrait; slight overscan
    # leaves room for parallax, without scaling individual axes or tiling.
    const SCREEN:=Vector2(480,1040)
    var window:=SCREEN*minf(texture_size.x/SCREEN.x,texture_size.y/SCREEN.y)/1.035
    var margin:=texture_size-window
    return Rect2(Vector2(margin.x*.5,margin.y*smoothstep(-315.0,10000.0,camera_y)),window)

func _layer(index:int,opacity:float)->void:
    if opacity<=0:return
    var camera:float=game.painted_camera_y()+game.row_offset*game.CELL
    if world=="endless":
        draw_texture_rect_region(game.bg_tex,Rect2(0,0,480,1040),endless_source(game.bg_tex.get_size(),camera))
        return
    if index==0:
        var scroll:=clampf(camera*.026,0,72)
        draw_texture_rect(game.bg_tex,Rect2(0,-scroll,480,1040+scroll),false)
        return
    var tile:=index-1
    var hd:Texture2D=_hd_loaded.get(index)
    var source:Rect2
    var tex:Texture2D=hd if hd else sheet
    if hd:
        source=hd_source(hd.get_size())
    else:
        # Preserve every byte of the original atlas crop calculation.
        var size:=sheet.get_size()/Vector2(3,2)
        source=Rect2(Vector2(tile%3,floori(tile/3.0))*size,size).grow(-4)
        var width:=source.size.y*480.0/1040.0
        source.position.x+=(source.size.x-width)*.5
        source.size.x=width
    # Slow parallax across the lifetime of this layer, including its fades.
    var centers:=TEMPLE_CENTERS if world=="temple" else CENTERS
    var start:float=centers[tile]-HALF_WIDTH[tile]
    var end:float=centers[tile+1]+HALF_WIDTH[tile+1] if tile<5 else 360.0
    var drift:=smoothstep(start,end,camera/game.CELL+4.0)
    var viewport:=Rect2(-14,-60*drift,508,1100)
    draw_texture_rect_region(tex,viewport,source,Color(1,1,1,opacity))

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
