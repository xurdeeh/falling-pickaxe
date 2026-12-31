extends Node
## A single lazy 3D display for a known collection detail; masonry and physics remain 2D.
var front:Node2D
var vp:SubViewport
var mesh:MeshInstance3D
var side_material:StandardMaterial3D
var top_material:StandardMaterial3D
var active_id:=""
var clock:=0.0
var ticker:=0.0
var frame_requests:=0
var _ready_texture:=false
var _generation:=0
const RATE:=24.0
const SPECIAL_TOP:=["grass","crimson_nylium","warped_nylium","end_portal_frame","tnt"]
func attach(host:Node2D)->void:
    front=host
    # The controller must see a pause to release its target even when gameplay is frozen.
    process_mode=Node.PROCESS_MODE_ALWAYS
func _mat()->StandardMaterial3D:
    var result:=StandardMaterial3D.new()
    result.roughness=1.0;result.metallic=0.0;result.metallic_specular=0.0
    result.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
    result.cull_mode=BaseMaterial3D.CULL_DISABLED
    return result
func _face(st:SurfaceTool,n:Vector3,right:Vector3,down:Vector3)->void:
    var pts:Array[Vector3]=[n*.5-right*.5-down*.5,n*.5+right*.5-down*.5,n*.5+right*.5+down*.5,n*.5-right*.5+down*.5]
    var uvs:Array[Vector2]=[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
    for i in [0,1,2,0,2,3]:st.set_normal(n);st.set_uv(uvs[i]);st.add_vertex(pts[i])
func _prepare()->void:
    vp=SubViewport.new();vp.name="CollectionLive3D";vp.transparent_bg=true;vp.own_world_3d=true;vp.handle_input_locally=false
    vp.size=Vector2i.ONE*128;vp.msaa_3d=Viewport.MSAA_2X;vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
    add_child(vp)
    var root3d:=Node3D.new();vp.add_child(root3d)
    var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color(0,0,0,0);env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color("#eae9ff");env.environment.ambient_light_energy=.55
    root3d.add_child(env)
    var camera:=Camera3D.new();root3d.add_child(camera);camera.position=Vector3(3.2,2.4,3.8);camera.look_at(Vector3.ZERO);camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=2.1;camera.near=.1;camera.far=20;camera.current=true
    var light:=DirectionalLight3D.new();root3d.add_child(light);light.position=Vector3(2.0,4.0,3.0);light.look_at(Vector3.ZERO);light.light_color=Color("#fff0dd");light.light_energy=1.05;light.shadow_enabled=false
    var fill:=DirectionalLight3D.new();root3d.add_child(fill);fill.position=Vector3(-3.0,1.1,-.8);fill.look_at(Vector3.ZERO);fill.light_color=Color("#b0c9ff");fill.light_energy=.24;fill.shadow_enabled=false
    side_material=_mat();top_material=_mat()
    var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    _face(surface,Vector3(0,0,1),Vector3.RIGHT,Vector3.DOWN)
    _face(surface,Vector3(0,0,-1),Vector3.LEFT,Vector3.DOWN)
    _face(surface,Vector3(1,0,0),Vector3(0,0,-1),Vector3.DOWN)
    _face(surface,Vector3(-1,0,0),Vector3(0,0,1),Vector3.DOWN)
    _face(surface,Vector3.DOWN,Vector3.RIGHT,Vector3(0,0,-1))
    surface.set_material(side_material)
    var cube:=surface.commit()
    surface=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES);_face(surface,Vector3.UP,Vector3.RIGHT,Vector3(0,0,1));surface.set_material(top_material);surface.commit(cube)
    mesh=MeshInstance3D.new();mesh.mesh=cube;mesh.scale=Vector3.ONE*1.12;root3d.add_child(mesh)
func _legacy_top(id:String)->Texture2D:
    # Approved special top from the current three-face render, unfolded to a square.
    var original:=load("res://assets/workshop_r202_resources/"+id+".png") as Texture2D
    var prior:=original.get_image() if original else null
    if prior==null or prior.is_empty():return null
    if prior.is_compressed() and prior.decompress()!=OK:return null
    var target:=Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in 128:
        for x in 128:
            var a:=.018+.964*x/127.0;var b:=.018+.964*y/127.0
            var sx:=clampi(roundi((58+57.5*(a-b))/115.0*(prior.get_width()-1)),0,prior.get_width()-1)
            var sy:=clampi(roundi((.5+28.75*(a+b))/115.0*(prior.get_height()-1)),0,prior.get_height()-1)
            target.set_pixel(x,y,prior.get_pixel(sx,sy))
    return ImageTexture.create_from_image(target)
func _activate(id:String)->bool:
    if not is_instance_valid(front):return false
    var index:int=front.game.TERRAIN_ART.find(id)
    var tex:Texture2D=front.game.art[index] if index>=0 else null
    if tex==null:return false
    if vp==null:_prepare()
    var target_side:=clampi(roundi(float(front.get_tree().root.size.x)*186.0/480.0),128,384)
    var resized:=vp.size.x!=target_side
    if active_id==id and not resized:return false
    if resized:vp.size=Vector2i.ONE*target_side
    if active_id!=id:
        active_id=id;clock=0;ticker=0;mesh.rotation.y=0.0
        side_material.albedo_texture=tex
        top_material.albedo_texture=_legacy_top(id) if id in SPECIAL_TOP else tex
        if top_material.albedo_texture==null:top_material.albedo_texture=tex
    _ready_texture=false;_generation+=1
    _request_frame()
    RenderingServer.frame_post_draw.connect(_publish_ready.bind(_generation),CONNECT_ONE_SHOT)
    front.queue_redraw()
    return true
func _publish_ready(generation:int)->void:
    # The static fallback remains painted until this generation has actually rendered.
    if generation!=_generation or vp==null or not is_instance_valid(front):return
    _ready_texture=true;front.queue_redraw()
func _request_frame()->void:
    if vp==null:return
    vp.render_target_update_mode=SubViewport.UPDATE_ONCE
    frame_requests+=1
func texture_for(id:String)->Texture2D:
    if not _ready_texture or vp==null or id!=active_id:return null
    return vp.get_texture()
func _release()->void:
    if vp==null:return
    # Do not keep render targets, materials or mesh references during gameplay,
    # other collection tabs, while the app is backgrounded or outside the detail.
    vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
    vp.queue_free();vp=null;mesh=null;side_material=null;top_material=null
    active_id="";_ready_texture=false;_generation+=1
    if is_instance_valid(front):front.queue_redraw()
func _process(delta:float)->void:
    if DisplayServer.get_name()=="headless" or not is_instance_valid(front):
        _release();return
    var c=front.collection
    var visible:=bool(c.opened and c.tab==0 and c.world>=0 and front.is_visible_in_tree() and is_instance_valid(front.game.mobile) and not front.game.mobile.inactive() and not front.game.mobile.resume_required and not get_tree().paused)
    var id:=""
    if visible and c.world<c.catalog.size() and c.selected>=0 and c.selected<c.catalog[c.world].size():
        id=c.catalog[c.world][c.selected]
        if not c.profile.collection.seen.has(id):id=""
    if id.is_empty():
        _release();return
    if _activate(id):return
    if vp==null:return
    clock+=delta;ticker+=delta
    if ticker>=1.0/RATE:
        ticker=fmod(ticker,1.0/RATE)
        mesh.rotation.y=sin(clock*.69)*deg_to_rad(28.0)
        _request_frame()