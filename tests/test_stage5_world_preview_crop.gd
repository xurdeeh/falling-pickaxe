extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Actual native world controls, approved scene anchors, no disk profile.
var total:=0
var failed:=0
const BANNER_Y={"ordinary":125.0,"fire":150.0,"void":112.0}
const THUMB_Y={"ordinary":95.0,"fire":90.0,"void":60.0}
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func _initialize()->void:
    call_deferred("_main")
func crop(node:TextureRect,source_path:String,y:float,local_size:Vector2,tag:String)->void:
    check(is_instance_valid(node) and node.size==local_size and node.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_COVERED and node.mouse_filter==Control.MOUSE_FILTER_IGNORE,tag+" exact layout, art-only input")
    if not is_instance_valid(node):return
    var a:=node.texture as AtlasTexture
    check(a!=null,tag+" framed native crop, not centered full image")
    if not a:return
    var s:=a.atlas.get_size()
    check(a.atlas.resource_path==source_path and node.get_meta("source_texture",null)==a.atlas,tag+" exact actual source identity")
    check(a.filter_clip and a.margin==Rect2() and a.region.is_equal_approx(Rect2(0,s.y*y/1846.0,s.x,s.x*local_size.y/local_size.x)),tag+" full-width approved scenic region, aspect preserved")
    check(Rect2(Vector2.ZERO,s).encloses(a.region),tag+" crop fully inside source")
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    root.size=Vector2i(880,1787)
    var m=load("res://scripts/progression.gd").new("")
    m._state=Fixtures.historical_all(m,1)
    for id in m.get_resource_defs():m._state.resources[id]=20
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.configure(m)
    ui.get_control("tab_worlds").pressed.emit()
    var fixed_rects:Dictionary={}
    for key in ["world_panorama","world_panorama_texture","world_ordinary","world_fire","world_void","world_thumb_ordinary","world_thumb_fire","world_thumb_void","tab_craft","tab_worlds","play"]:
        fixed_rects[key]=ui.get_control(key).get_global_rect()
    var defs:Dictionary=m.get_world_defs()
    for id in ["ordinary","fire","void"]:
        check(m.select_world(id),"actual unlocked state selects "+id)
        var before:Dictionary=m.snapshot()
        ui.refresh()
        await process_frame
        crop(ui.get_control("world_panorama_texture"),defs[id].texture,BANNER_Y[id],Vector2(808,384),id+" panorama")
        for thumb_id in ["ordinary","fire","void"]:
            crop(ui.get_control("world_thumb_"+thumb_id),defs[thumb_id].texture,THUMB_Y[thumb_id],Vector2(236,181),thumb_id+" thumb / "+id)
            check(ui.get_control("world_"+thumb_id).disabled==(thumb_id==id),"actual selection and hit state "+thumb_id+" / "+id)
        for key in fixed_rects:
            check(ui.get_control(key).get_global_rect().is_equal_approx(fixed_rects[key]),"exact shared geometry unchanged "+key+" / "+id)
        check(ui.get_control("worlds_scene").texture.resource_path=="res://assets/workshop_r21/worlds_backdrop.png","same old cloth and scene "+id)
        check(m.snapshot()==before,"crop rendering has no model or save mutation "+id)
    root.size=Vector2i(320,694)
    await process_frame
    ui.set_safe_area(Rect2(0,10,320,674))
    ui.refresh()
    await process_frame
    crop(ui.get_control("world_panorama_texture"),defs.void.texture,BANNER_Y.void,Vector2(808,384),"compact panorama")
    for thumb_id in ["ordinary","fire","void"]:
        crop(ui.get_control("world_thumb_"+thumb_id),defs[thumb_id].texture,THUMB_Y[thumb_id],Vector2(236,181),"compact thumb "+thumb_id)
    check(ui.layout_inside_safe_area(),"compact layout unchanged")
    ui.queue_free();await process_frame
    print("R29 approved world preview crop: %d/%d"%[total-failed,total])
    quit(1 if failed>0 else 0)
