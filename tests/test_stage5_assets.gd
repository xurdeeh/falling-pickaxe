extends SceneTree
# This gate deliberately never permits test-only fallback textures.
var passed:=0
var checks:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if ok:passed+=1
    else:print("FAIL: ",label)
# Use the actual existing RigidBody2D capsules, never a new hitbox or a
# relaxed threshold. Unique approved special heads may have a different
# alpha outline, but still must align physically with the canonical hull.
func collision_coverage(body:RigidBody2D,image:Image)->Dictionary:
    var bbox:Rect2i=image.get_used_rect()
    var solid:=0;var covered:=0;var hull:=0;var outside:=0
    for iy in range(35):
        for ix in range(35):
            var p:=Vector2(ix*2-34,iy*2-34)
            var px:=Vector2i((p+Vector2(34.5,34.5))/69.0*Vector2(bbox.size))+bbox.position
            px=px.clamp(bbox.position,bbox.end-Vector2i.ONE)
            var opaque:bool=image.get_pixelv(px).a>0.5
            var inside:=false
            for child in body.get_children():
                if child is CollisionShape2D and child.shape is CapsuleShape2D:
                    var q:Vector2=child.transform.affine_inverse()*p
                    var cap:CapsuleShape2D=child.shape
                    var along:float=maxf(0.0,cap.height*0.5-cap.radius)
                    if q.distance_to(Vector2(0,clampf(q.y,-along,along)))<=cap.radius:inside=true;break
            if opaque:solid+=1;covered+=1 if inside else 0
            if inside:
                hull+=1
                if not opaque:
                    var close:=false
                    for oy in range(-5,6):
                        for ox in range(-5,6):
                            var z:=px+Vector2i(ox,oy)
                            if bbox.has_point(z) and image.get_pixelv(z).a>0.5 and Vector2(ox,oy).length()<=5.2:close=true
                    if not close:outside+=1
    return {"covered":float(covered)/maxi(1,solid),"outside":float(outside)/maxi(1,hull),"solid":solid,"hull":hull}

func _initialize()->void:run.call_deferred()
func run()->void:
    var s=load("res://game.tscn").instantiate();s.start_in_menu=false
    s.progress_path=""
    # Verify source files before instantiating the production render scene.
    var model=load("res://scripts/progression.gd").new("")
    var original:Image=load("res://assets/pickaxe.png").get_image()
    var hash_set:Dictionary={}
    var images:Dictionary={}
    var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/source/stage5-art/pickaxe-tier-manifest.json"))
    var hd:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/approved_hd_056_assets.json")).files
    var entries:Dictionary={}
    for entry in manifest.selected_derivatives:entries[entry.id]=entry
    check(entries.size()==9 and FileAccess.get_sha256("res://assets/pickaxe.png")==manifest.canonical_diamond.sha256,"selected manifest and preserved canonical diamond")
    for id in model.get_tool_defs():
        var path:String=model.get_tool_defs()[id].texture
        if not FileAccess.file_exists(path) or not ResourceLoader.exists(path):check(false,"approved pickaxe present "+id);continue
        var image:Image=load(path).get_image()
        var scale:int=2 if id=="legendary" else 1
        var mask_ok:bool=image!=null and image.get_size()==Vector2i(128,128)*scale and image.get_used_rect()==Rect2i(Vector2i(10,10)*scale,Vector2i(108,108)*scale)
        if mask_ok and scale==1:
            for y in range(128):
                for x in range(128):
                    if image.get_pixel(x,y).a!=original.get_pixel(x,y).a:mask_ok=false
        elif mask_ok:
            # A-HD uses the signed-off 128px A concept, not the older nine tools' silhouette.
            var concept_alpha:=PackedByteArray()
            for y in range(128):
                for x in range(128):
                    var value:int=image.get_pixel(x*2,y*2).a8
                    concept_alpha.append(value)
                    for dy in 2:
                        for dx in 2:
                            if image.get_pixel(x*2+dx,y*2+dy).a8!=value:mask_ok=false
            var digest:=HashingContext.new()
            digest.start(HashingContext.HASH_SHA256);digest.update(concept_alpha)
            if digest.finish().hex_encode()!="ad74d6db4734cb01a1950b63e13c7a30fa1655714cc0538f9a7fd6e4d495a039":mask_ok=false
        check(mask_ok,"canonical alpha silhouette / exact special crop "+id)
        if scale==2:
            # Collider remains at exactly the historical world size. Check its raster at the same sample scale.
            var footprint:Image=image.duplicate()
            footprint.resize(128,128,Image.INTERPOLATE_NEAREST)
            images[id]=footprint
        else:images[id]=image
        var sha:String=FileAccess.get_sha256(path)
        check(not hash_set.has(sha),"distinct selected texture "+id)
        if id=="legendary":check(path=="res://assets/tools/pickaxe_legendary.png" and sha=="3f1bd391a926d70b69923dc0ac24da38227996b2b089866da9ce859acab1a748","approved A-HD exact PNG")
        else:check(entries.has(id) and entries[id].sha256==hd[path.trim_prefix("res://")].prior_sha256 and hd[path.trim_prefix("res://")].sha256==sha and path=="res://"+String(entries[id].runtime_path),"selected manifest exact PNG "+id)
        hash_set[sha]=true
    for id in model.get_resource_defs():
        var path:String=model.get_resource_defs()[id].texture
        var tex:Texture2D=load(path) if ResourceLoader.exists(path) else null
        check(tex!=null and tex.get_size()==Vector2(128,128) and tex.resource_path==path,"real material resource "+id)
    for id in model.get_world_defs():
        var path:String=model.get_world_defs()[id].texture
        var tex:Texture2D=load(path) if ResourceLoader.exists(path) else null
        var expected_size:=Vector2(1024,916) if id=="temple" else Vector2(852,1846)
        if id=="endless":
            expected_size=Vector2(541,1102)
            check(FileAccess.get_sha256(path)=="f19cc3a610c0cfb3e9d567c967fdfcfb14afbb75f8cd45dc2a0f9dcf1317bcf1","approved clean 541x1102 background bytes")
        check(tex!=null and tex.get_size()==expected_size and tex.resource_path==path and (id!="temple" or FileAccess.get_sha256(path)=="afbf334957bdce1f450a9f85e20a21490a4f8d0966f1f31f583c4aca852e778e"),"real approved background "+id)
    var workshop:Texture2D=load("res://assets/workshop_background.png") if ResourceLoader.exists("res://assets/workshop_background.png") else null
    check(workshop!=null and workshop.get_size()==Vector2(480,1040),"approved workshop background")
    check(FileAccess.file_exists("res://assets/licenses/REFI-pickaxe-tiers.txt"),"tier derivative source credits")
    if passed==checks:
        root.add_child(s);await physics_frame
        check(s.pick_tex.resource_path==model.get_tool_defs().wood.texture and s.bg_tex.resource_path=="res://assets/background.png","production ready uses actual wooden texture, exact ordinary background")
        check(s.art.size()==53 and s.art.all(func(t):return t!=null and t.get_size()==Vector2(128,128)),"production art cache loaded all 53")
        for id in images:
            var c:Dictionary=collision_coverage(s.pick,images[id])
            print("Actual capsule fit ",id,": coverage=",snappedf(c.covered*100,0.01),"%, far outside=",snappedf(c.outside*100,0.01),"%")
            check(c.solid>0 and c.hull>0 and c.covered>=0.65 and c.outside<=0.10,"existing collider fits selected tool "+id)
        s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    else:s.free()
    print("Stage5 selected assets: %d / %d checks passed"%[passed,checks]);quit(0 if passed==checks else 1)
