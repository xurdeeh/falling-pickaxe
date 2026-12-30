extends SceneTree
const Game=preload("res://scripts/game.gd")
const Mobile=preload("res://scripts/mobile_controller.gd")
const Layout=preload("res://scripts/mobile_layout.gd")
const FontFace=preload("res://assets/DejaVuSans-Bold.ttf")
class FixtureMobile extends Mobile:
    var pixels:=Vector2(640,1136)
    var inset:=Vector2(0,66)
    var density:=2.0
    func _physical_metrics()->Dictionary:
        return {"window":Rect2(Vector2.ZERO,pixels),"safe":Rect2(inset,pixels-inset),"density":density}
var g
var mobile:FixtureMobile
var total:=0
var good:=0
var output:String
func ck(ok:bool,msg:String)->void:
    total+=1
    if ok:good+=1
    else:print("FAIL ",msg)
func frames(n:int=3)->void:
    for i in n:await process_frame
func tap(p:Vector2)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new();e.position=p;e.pressed=down;e.index=0
        root.push_input(e,true)
func physical_tap(logical:Vector2)->void:
    # Viewport-local physical coordinates go through the actual Window canvas transform.
    var pos:Vector2=root.get_final_transform()*logical
    for down in [true,false]:
        var e:=InputEventScreenTouch.new();e.position=pos;e.pressed=down;e.index=0
        root.push_input(e,false)
func shot(label:String)->void:
    if output.is_empty() or DisplayServer.get_name()=="headless":return
    await RenderingServer.frame_post_draw;var i:=root.get_texture().get_image();assert(i.save_png(output.path_join(label+".png"))==OK)
    print("NATIVE ",label," ",i.get_size()," ",FileAccess.get_sha256(output.path_join(label+".png")))
func metrics(width:float,height:float,density:float,inset:Vector2=Vector2.ZERO)->void:
    mobile.pixels=Vector2(width,height);mobile.density=density;mobile.inset=inset
    root.size=Vector2i(width,height);mobile.refresh_safe_area();await frames();mobile.refresh_safe_area();await frames()
func _initialize()->void:_run.call_deferred()
func _run()->void:
    output=OS.get_environment("FP_COMPACT_CAPTURE_DIR")
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=Vector2i(1080,2340)
    g=Game.new();g.progress_path="";g.feedback_path="";g.start_in_menu=true;root.add_child(g);await frames()
    var old:Node=g.mobile;g.remove_child(old);old.queue_free();await frames()
    mobile=FixtureMobile.new();mobile.game=g;g.mobile=mobile;g.add_child(mobile);await frames()
    await metrics(960,2080,2.0)
    await shot("normal-menu")
    ck(root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP,"approved normal KEEP")
    var normal=Rect2(0,0,480,1040)
    ck(g.front.menu_action_rect("play",mobile.safe_area)==g.front.menu_action_rect("play",normal),"approved menu geometry")
    ck(g.open_workshop(),"normal Workshop opens");await frames();await shot("normal-workshop");g.close_workshop();await frames()
    await metrics(640,1136,2.0,Vector2(0,66))
    var safe:Rect2=mobile.safe_area;var scale:=1136.0/1040.0/2.0
    ck(root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND,"short main menu uses UI-only EXPAND")
    ck(safe.size.x>580.0,"safe bounds use available actual width")
    var l:Dictionary=g.front.main_menu_layout(safe)
    for id in l.hits:
        var hit:Rect2=l.hits[id];ck(safe.encloses(hit),"safe hit "+id);ck(hit.size.y*scale>=47.99 and hit.size.x*scale>=47.99,"48dp menu hit "+id)
        for other in l.hits:
            if other!=id:ck(not hit.intersects(l.hits[other]),"nonoverlap "+id+"/"+other)
    await shot("compact-menu")
    physical_tap(g.front.menu_action_rect("play",safe).get_center());await frames()
    ck(not g.menu_open and g.mode==g.READY,"real menu tap enters READY")
    ck(root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP,"READY immediately restores gameplay KEEP")
    ck(mobile.safe_area.size.x<=480,"READY safe remains gameplay bounds")
    var cam:Vector2=g.camera.position
    ck(g.open_main_menu(),"return menu");await frames()
    ck(root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND,"menu reopens expanded")
    var vals:=[12345,9876543,1000000000,76543210,998877,12003456,305,998,25,88888,24009,999999999]
    var keys:Array=[];var i:=0
    for id in g.progression.get_resource_defs():
        if i>=vals.size():break
        g.progression._state.resources[id]=vals[i];keys.append(id);i+=1
    tap(g.front.menu_action_rect("workshop",mobile.safe_area).get_center());await frames()
    ck(g.workshop_open(),"real workshop tap opens");var w=g.workshop
    ck(w.get_control("inventory_slot_5")!=null and w.get_control("inventory_slot_6")==null,"wide exact six cells")
    var slots_seen:=[]
    for page_index in 2:
        for j in 6:
            var label=w.get_control("inventory_quantity_"+str(j))
            if not is_instance_valid(label):ck(false,"exact quantity label "+str(j));continue
            if page_index*6+j>=w._inventory_keys().size():ck(false,"missing fixture key");continue
            var raw:String=label.text.replace(" ","")
            ck(raw.is_valid_int() and int(raw)==int(g.progression._state.resources[w._inventory_keys()[page_index*6+j]]),"integer exact page "+str(page_index)+" slot "+str(j))
            ck(FontFace.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x<=label.size.x+1,"ink enclosed")
            if int(raw)>=10000:ck(label.text.contains(" "),"grouped thousands")
        if page_index==0:
            await shot("compact-workshop-large")
            var next=w.get_control("inventory_next")
            if is_instance_valid(next):tap(next.get_global_rect().get_center());await frames();ck(w.page==1,"native next page")
            else:ck(false,"pager next exists")
    var prev=w.get_control("inventory_prev")
    if is_instance_valid(prev):tap(prev.get_global_rect().get_center());await frames();ck(w.page==0,"native previous page")
    else:ck(false,"pager prev exists")
    var play=w.get_control("play");tap(play.get_global_rect().get_center());await frames()
    ck(not g.workshop_open() and not g.menu_open and g.mode==g.READY,"native workshop mine enters READY")
    ck(root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP and g.camera.position==cam,"gameplay aspect/camera unchanged")
    ck(g.open_main_menu(),"return to menu for stress")
    for dims in [Vector2(640,960),Vector2(720,1280),Vector2(1080,2340)]:
        await metrics(dims.x,dims.y,2.0,Vector2(12,66))
        var lay:Dictionary=g.front.main_menu_layout(mobile.safe_area)
        for id in lay.hits:ck(mobile.safe_area.encloses(lay.hits[id]),"stress menu safe "+str(dims)+" "+id)
        ck(g.open_workshop(),"stress workshop opens");await frames();ck(g.workshop.layout_inside_safe_area(),"stress workshop all actual buttons enclosed "+str(dims));g.close_workshop();await frames()
    # Actual late navigation must switch only presentation, never the active mine.
    await metrics(640,1136,2.0,Vector2(0,66))
    g.progression._state.tools.legendary.owned=true;g.progression._state.worlds.endless=true
    g.front.queue_redraw();await frames()
    var late:Dictionary=g.front.main_menu_layout(mobile.safe_area)
    ck(late.hits.has("base") and late.hits.has("endless"),"late mode entries in compact layout")
    for id in late.hits:
        ck(mobile.safe_area.encloses(late.hits[id]),"late safe "+id)
        ck(late.hits[id].size.y*scale>=47.99,"late 48dp target "+id)
        for other in late.hits:
            if other!=id:ck(not late.hits[id].intersects(late.hits[other]),"late disjoint "+id+"/"+other)
    await shot("compact-late-menu")
    physical_tap(g.front.menu_action_rect("base",mobile.safe_area).get_center());await frames()
    ck(g.base_open() and root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP,"base unchanged KEEP")
    g.mobile.handle_back_request(false);await frames()
    ck(not g.base_open() and root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND,"base Back restores compact menu")
    physical_tap(g.front.menu_action_rect("collection",mobile.safe_area).get_center());await frames()
    ck(g.front.collection.opened and root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP,"collection unchanged KEEP")
    g.mobile.handle_back_request(false);await frames()
    ck(not g.front.collection.opened and root.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND,"collection Back compact menu")
    physical_tap(g.front.menu_action_rect("settings",mobile.safe_area).get_center());await frames()
    ck(g.settings_open(),"compact settings physical tap")
    g.mobile.handle_back_request(false);await frames()
    ck(not g.settings_open() and g.menu_open,"settings Back stays menu")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await frames()
    OS.delay_msec(300);await frames()
    print("COMPACT PRESENTATION ",good,"/",total);quit(0 if good==total else 1)