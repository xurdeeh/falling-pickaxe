extends SceneTree
# PNG identity and geometry checks for the accepted icon-only resolution pass.
# Geometry and behavior of controls are still covered by the native UI suites.
const GLYPHS:Dictionary={
    "header_back":["workshop_r20/glyphs/header_back.png","fca89fa7b9668efb06042b451eaf0d92d54fb7cf1961cf6f5a6b682076d4db40"],
    "inventory_prev":["workshop_r20/glyphs/inventory_prev.png","7e747cfe196af93da3d36b9c02eebb48ec2bac179403c7a5b530870a579d3e6b"],
    "inventory_next":["workshop_r20/glyphs/inventory_next.png","e6c845ca3d2900f0b4a27d73590c7c398e297b114d9693112db0073fa95558f4"],
    "settings_metal":["workshop_ui_glyphs/settings_metal.png","d8222249db1d71b34d1b2505692725df12c5ec09fc582f35a4d232262a932f2e"],
    "pause_metal":["workshop_ui_glyphs/pause_metal.png","272cca213128b768168613de13de075b8366c0d5b266cb637fa9241d6bf07d27"]
}
const APPROVED:Dictionary={
    "header_back":"a62190746c03cd0c992dbd02dd7dedbc1e3191a5f6d438130e8b303b8cdad3b4",
    "inventory_next":"320755b61a30cf7a41faf9c4973d2498473f5e393cdc17b9721a251ce82d5687",
    "inventory_prev":"27281c6057df49e50571b096452bd789046dd1dde1b61e544a639e772190b17b",
    "settings_metal":"974e4f1fbffc927afa687827ea395eb2d45e2d950546d7da8f042f9c9ef2819c",
    "settings_title":"974e4f1fbffc927afa687827ea395eb2d45e2d950546d7da8f042f9c9ef2819c",
    "tool_next":"d3d7899fe1033b9a857ff3c50b38a373d5a585c59d9c50c219ccfe8432b25d6f",
    "pause_metal":"f8ac018948c068a3a1d331ec44bf7eff9ea4a91c5af4b66af701c2c3a43b9847"
}
var fail:=0
var count:=0
func check(ok:bool,caption:String)->void:
    count+=1
    if not ok:fail+=1;push_error(caption)
func _initialize()->void:_main.call_deferred()
func _image(path:String)->Image:
    var tex:Texture2D=load(path)
    if tex==null:return null
    var im:=tex.get_image()
    if im.is_compressed():im.decompress()
    return im
func _approved_import(id:String,path:String,im:Image)->void:
    check(FileAccess.get_sha256(path)==APPROVED[id],"User-approved runtime PNG byte identity: "+id)
    var source:=Image.new()
    var decoded:=source.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK
    check(decoded and source.get_size()==im.get_size(),"Runtime image has original source resolution: "+id)
    if not decoded or source.get_size()!=im.get_size():return
    source.convert(Image.FORMAT_RGBA8)
    im.convert(Image.FORMAT_RGBA8)
    var a:=source.get_data()
    var b:=im.get_data()
    var alpha_equal:=true
    var opaque_equal:=true
    for i in range(0,a.size(),4):
        if a[i+3]!=b[i+3]:alpha_equal=false
        if a[i+3]==255 and (a[i]!=b[i] or a[i+1]!=b[i+1] or a[i+2]!=b[i+2]):opaque_equal=false
    # Import can fix RGB in transparent fringes but cannot modify coverage
    # or fully opaque source colors.
    check(alpha_equal,"Approved source alpha preserved: "+id)
    check(opaque_equal,"Approved source opaque colors preserved: "+id)

func _duplicate(id:String,path:String,approved_size:Vector2i)->void:
    var im:=_image(path)
    check(im!=null and im.get_size()==approved_size,"Consistent HD duplicate: "+id)
    if im==null:return
    _approved_import(id,path,im)
    check(im.get_pixel(0,0).a<.01 and im.get_pixel(im.get_width()-1,0).a<.01,"Transparent duplicate corners: "+id)
    if id=="settings_title":
        check(im.get_pixel(im.get_width()/2,im.get_height()/2).a<.01,"Gear title hole transparent")
        check(FileAccess.get_sha256(path)==APPROVED["settings_metal"],"Title and menu use identical approved gear design")

func _shape(id:String)->void:
    var path:="res://assets/source/ui-quality-0533/"+id+".png"
    check(FileAccess.get_sha256(path)==GLYPHS[id][1],"Original approved glyph remains byte-exact: "+id)
    var old:=Image.load_from_file(path)
    var im:=_image("res://assets/"+GLYPHS[id][0])
    check(im!=null and not im.is_empty(),"Imported glyph exists: "+id)
    if im==null or im.is_empty():return
    _approved_import(id,"res://assets/"+GLYPHS[id][0],im)
    check(im.get_size()==old.get_size()*6,"True native 6x raster: "+id)
    if im.get_size()!=old.get_size()*6:return
    var both:=0
    var total:=0
    var avg0:=Vector3.ZERO
    var avg1:=Vector3.ZERO
    for y in old.get_height():
        for x in old.get_width():
            var first:=old.get_pixel(x,y)
            var a:=0.0
            var rgb:=Vector3.ZERO
            for yy in 6:
                for xx in 6:
                    var px:=im.get_pixel(x*6+xx,y*6+yy)
                    a+=px.a
                    rgb+=Vector3(px.r,px.g,px.b)*px.a
            var first_area:=first.a>100.0/255.0
            var next_area:=a/36.0>100.0/255.0
            if first_area or next_area:total+=1
            if first_area and next_area:
                both+=1
                avg0+=Vector3(first.r,first.g,first.b)
                avg1+=rgb/maxf(a,.0001)
    var iou:=float(both)/maxi(total,1)
    var color:Vector3=(avg1-avg0)/maxi(both,1)
    print(id," coverage IoU=",iou," avg color delta=",color)
    check(iou>=.78,"Visible shape retained to within original SD edges: "+id)
    check(maxf(absf(color.x),maxf(absf(color.y),absf(color.z)))<=.075,"Original color family retained: "+id)
    # The gear hole and arrow diagonal need to remain transparent; no black tile.
    check(im.get_pixel(0,0).a<.01 and im.get_pixel(im.get_width()-1,0).a<.01,"Transparent corners: "+id)
    if id=="settings_metal" or id=="pause_metal":
        check(im.get_pixel(im.get_width()/2,im.get_height()/2).a<.01,"Transparent interior/gap: "+id)
func _main()->void:
    for id:String in GLYPHS:_shape(id)
    _duplicate("tool_next","res://assets/workshop_r20/glyphs/tool_next.png",Vector2i(126,198))
    _duplicate("settings_title","res://assets/workshop_ui_glyphs/settings_title.png",Vector2i(150,150))
    var expected:Dictionary={"depth-icon":Vector2i(236,228),"record-icon":Vector2i(248,200)}
    for id:String in expected:
        var im:=_image("res://assets/depth_hud/"+id+".png")
        check(im!=null and im.get_size()==expected[id],"HUD original crop redrawn at 4x: "+id)
        if im!=null:
            check(im.get_pixel(0,0).a<.01 and im.get_pixel(im.get_width()-1,im.get_height()-1).a<.01,"HUD transparent background: "+id)
            check(im.get_used_rect().size.x>im.get_width()*.7 and im.get_used_rect().size.y>im.get_height()*.7,"HUD visible icon within native bounds: "+id)
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await process_frame
    check(g.front.DEPTH_ICON.resource_path=="res://assets/depth_hud/depth-icon.png","HUD uses new depth icon")
    check(g.front.RECORD_ICON.resource_path=="res://assets/depth_hud/record-icon.png","HUD uses new record icon")
    check(g.front.RESULT_ARROW.resource_path=="res://assets/workshop_r20/glyphs/header_back.png","Common navigation retains source routing")
    check(g.front.GEAR_ICON.resource_path=="res://assets/workshop_ui_glyphs/settings_metal.png" and g.front.PAUSE_ICON.resource_path=="res://assets/workshop_ui_glyphs/pause_metal.png","Gear/pause routing unchanged")
    var title:TextureRect=g.settings.get_control("title_gear")
    check(title!=null and title.texture.resource_path=="res://assets/workshop_ui_glyphs/settings_title.png" and title.mouse_filter==Control.MOUSE_FILTER_IGNORE,"Settings title retains decorative routing")
    if title!=null:check(title.size==Vector2(56,56),"Settings title retains original layout rectangle")
    g.sfx.stop_all()
    g.queue_free();await process_frame
    print("UI glyph quality: ",count-fail,"/",count)
    quit(1 if fail else 0)
