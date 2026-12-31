extends SceneTree
## Native 3D collection test: real graphical mode checks all 50 known heroes;
## headless intentionally confirms that the static fallback remains available.
var g
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL ",label)
func _initialize():go.call_deferred()
func frames(n:int=4):
    for i in n:
        await process_frame
        if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
func go():
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=Vector2i(938,2048)
    g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await frames()
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    g.mobile.focus_lost=false;g.mobile.app_paused=false;g.mobile.resume_required=false;paused=false
    var f=g.front;var r=f.resource_3d;var p=g.progression
    ck(r.vp==null and r.get_child_count()==0,"startup allocates no 3D target")
    for id in p.get_resource_defs():p._state.collection.seen[id]=true;p._state.resources[id]=37
    var before:Dictionary=p.snapshot()
    var c=f.collection;c._open(g);f.queue_redraw();await frames()
    ck(r.vp==null,"collection overview allocates no 3D")
    c.world=0;c.selected=c.catalog[0].find("amethyst_ore");c.page=floori(c.selected/float(c.PAGE_SIZE))
    c.profile.collection.seen.erase("amethyst_ore");f.queue_redraw();await frames()
    ck(r.vp==null and f.collection_hero_texture("amethyst_ore")==null and c._collection_large_id=="stone","unknown hero uses only dim stone fallback")
    c.profile.collection.seen.amethyst_ore=true;f.queue_redraw();await frames()
    if DisplayServer.get_name()=="headless":
        ck(r.vp==null and f.collection_hero_texture("amethyst_ore")==null and c._collection_large_id=="amethyst_ore","headless retains known static PNG fallback")
        ck(p.snapshot()==before,"visual inspection is read only")
        print("Collection 3D headless ",checks-bad,"/",checks)
        g.feedback.set_active(false);g.queue_free();await frames();quit(1 if bad else 0);return
    Engine.max_fps=144
    ck(r.vp!=null and r.texture_for("amethyst_ore")!=null and r.vp.size==Vector2i(363,363),"938 screen real viewport ready")
    ck(r.side_material.albedo_texture==g.art[g.TERRAIN_ART.find("amethyst_ore")],"true current terrain texture, not invented art")
    var initial_viewport:SubViewport=r.vp
    var initial_mesh:MeshInstance3D=r.mesh
    var verts:=0
    for surface in r.mesh.mesh.get_surface_count():verts+=r.mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size()
    ck(r.mesh.mesh.get_surface_count()==2 and verts==36,"six real faces, twelve triangles, two material surfaces")
    for width in [938,320]:
        root.size=Vector2i(width,ceili(width*1040.0/480.0));await frames(8)
        for world in c.catalog.size():
            c.world=world
            for i in c.catalog[world].size():
                c.selected=i;c.page=floori(i/float(c.PAGE_SIZE));f.queue_redraw();await frames()
                var id:String=c.catalog[world][i]
                ck(r.vp==initial_viewport and r.mesh==initial_mesh and r.get_child_count()==1,"reused single viewport for "+str(width)+" "+id)
                ck(r.texture_for(id)!=null and r.side_material.albedo_texture==g.art[g.TERRAIN_ART.find(id)],"exact material and 3D texture "+str(width)+" "+id)
                ck(r.texture_for("tnt")==null,"no mismatched hero texture "+id)
                if id in r.SPECIAL_TOP:ck(r.top_material.albedo_texture!=r.side_material.albedo_texture,"special top remains separate "+id)
                else:ck(r.top_material.albedo_texture==r.side_material.albedo_texture,"ordinary top uses actual material "+id)
        var expected:int=363 if width==938 else 128
        var capture_size:Vector2i=root.get_texture().get_image().get_size()
        print("SIZE ",width," root=",root.size," capture=",capture_size," viewport=",r.vp.size)
        ck(r.vp.size==Vector2i.ONE*expected and capture_size.x==width,"native effective viewport width "+str(width))
        var hit:Dictionary=c._hits()
        for key in hit:
            var rect:Rect2=hit[key]
            ck(Rect2(0,0,480,1040).encloses(rect),"safe unchanged hit "+str(width)+" "+key)
    var angle:float=r.mesh.rotation.y;var start:=Time.get_ticks_usec();var requests:int=r.frame_requests
    await frames(144)
    var sec:float=(Time.get_ticks_usec()-start)/1000000.0
    var count:int=r.frame_requests-requests
    ck(count>=1 and count<=ceili(sec*24.0)+2,"bounded 24Hz viewport requests: "+str(count)+" / "+str(sec))
    ck(not is_equal_approx(angle,r.mesh.rotation.y),"actual animated rotation")
    c.profile.collection.seen.erase(c.catalog[c.world][c.selected]);f.queue_redraw();await frames()
    ck(r.vp==null and not is_instance_valid(initial_viewport) and r.get_child_count()==0,"unknown selection releases all 3D nodes")
    c.profile.collection.seen[c.catalog[c.world][c.selected]]=true;f.queue_redraw();await frames()
    ck(r.vp!=null,"known selection recreates lazily")
    var paused_vp:SubViewport=r.vp;g.mobile.app_paused=true;paused=true;await frames()
    ck(r.vp==null and not is_instance_valid(paused_vp),"background inactive releases target")
    g.mobile.app_paused=false;paused=false;await frames()
    ck(r.vp!=null,"resume known detail recreates viewport")
    var leaving:SubViewport=r.vp;c.world=-1;f.queue_redraw();await frames()
    requests=r.frame_requests;await frames(30)
    ck(r.vp==null and not is_instance_valid(leaving) and r.get_child_count()==0 and requests==r.frame_requests,"overview and hidden detail zero submissions/allocations")
    c.opened=false;f.queue_redraw();await frames()
    ck(r.vp==null and p.snapshot()==before,"closing view never changes progression")
    print("Collection 3D native ",checks-bad,"/",checks," request rate=",count/sec)
    quit(1 if bad else 0)