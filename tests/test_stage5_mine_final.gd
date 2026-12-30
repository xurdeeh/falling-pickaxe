extends SceneTree
# Independent last-scope R23 Mine acceptance: actual native control and taps,
# all three tabs, source aspect and two responsive layouts. No user save.
const APPROVED_SHA="667f2c40ee6f19c31c1a65dfe7d2f613b9e8effc4db12856253685fd1aec5d69"
var tests:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    tests+=1
    if not ok:failed+=1;printerr("FAIL: ",msg)
func _initialize()->void:run.call_deferred()
func raw(ui:Control,node:Control)->Rect2:
    var canvas:Control=ui.get_node("SafeCanvas")
    return canvas.get_global_transform_with_canvas().affine_inverse()*(node.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,node.size))
func near(a:Rect2,b:Rect2)->bool:
    return a.position.distance_to(b.position)<.02 and a.size.distance_to(b.size)<.02
func center(n:Control)->Vector2:return n.get_global_transform_with_canvas()*(n.size*.5)
func tap(n:Control)->void:
    var p:=center(n)
    var down:=InputEventScreenTouch.new()
    down.index=0;down.position=p;down.pressed=true;root.push_input(down,true)
    var up:=InputEventScreenTouch.new()
    up.index=0;up.position=p;up.pressed=false;root.push_input(up,true)
func check_tab(ui:Control,physical:Vector2i,tag:String)->void:
    var play:Button=ui.get_control("play")
    var pair:TextureRect=ui.get_control("mine_icon_pair")
    var label:Label=ui.get_control("mine_label")
    check(is_instance_valid(play) and is_instance_valid(pair) and is_instance_valid(label),"all actual CTA nodes "+tag)
    if not is_instance_valid(play) or not is_instance_valid(pair) or not is_instance_valid(label):return
    check(near(raw(ui,play),Rect2(79,1586,720,161)) and not play.disabled,"approved unchanged native Mine hit area "+tag)
    check(near(raw(ui,pair),Rect2(176,1628,99,75)),"approved new icon exact source placement "+tag)
    check(absf(raw(ui,label).get_center().x-524.5)<.02 and label.text=="В шахту","approved centered text x−6, actual CTA caption "+tag)
    check(pair.texture!=null and pair.texture.resource_path=="res://assets/workshop_ui_glyphs/mine.png","exact selected UI-only icon resource "+tag)
    if pair.texture:
        check(pair.texture.get_size()==Vector2(198,150),"approved HD source dimensions, no scale creep "+tag)
        check(FileAccess.get_sha256("res://assets/workshop_ui_glyphs/mine.png")==APPROVED_SHA,"exact user-approved final icon SHA "+tag)
    var font:Font=label.get_theme_font("font");var fs:=label.get_theme_font_size("font_size")
    check(font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x<=label.size.x+1 and font.get_height(fs)<=label.size.y+1,"full caption fit "+tag)
    var fr:=raw(ui,play);var ir:=raw(ui,pair);var lr:=raw(ui,label)
    check(fr.grow(-6).encloses(ir) and fr.grow(-6).encloses(lr) and not ir.intersects(lr),"decorative icon/text within same CTA, no content overlap "+tag)
    check(pair.mouse_filter==Control.MOUSE_FILTER_IGNORE and label.mouse_filter==Control.MOUSE_FILTER_IGNORE and ui._button_at(center(pair))==play and ui._button_at(center(label))==play,"decoration never creates separate action/hit target "+tag)
    var viewport:Vector2=root.get_visible_rect().size
    var factor:=minf(float(physical.x)/viewport.x,float(physical.y)/viewport.y)
    check(play.get_global_rect().size.x*factor>=47.5 and play.get_global_rect().size.y*factor>=47.5 and ui.layout_inside_safe_area(),"same physical tap target safe "+tag)
func case_(dim:Vector2i,safe:Rect2,literal:bool)->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED if literal else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.content_scale_size=dim if literal else Vector2i(480,1040)
    root.size=dim
    await process_frame
    var g:Node=load("res://game.tscn").instantiate();g.start_in_menu=false
    g.progress_path="";root.add_child(g);await process_frame
    check(g.open_workshop(),"actual game opens Workshop "+str(dim))
    var ui:Control=g.workshop
    ui.set_safe_area(safe);await process_frame
    var model_before:Dictionary=g.progression.snapshot()
    for tab in ["craft","upgrades","worlds"]:
        tap(ui.get_control("tab_"+tab));await process_frame
        check(ui.active_tab==tab,"actual tab switches "+tab+" "+str(dim))
        check_tab(ui,dim,str(dim)+" "+tab)
        check(g.progression.snapshot()==model_before,"tab/decoration do not mutate progress "+tab)
    tap(ui.get_control("mine_icon_pair"));await process_frame
    check(not g.workshop_open() and g.mode==g.READY and g.progression.snapshot()==model_before,"actual icon-area tap invokes one valid Mine action, without dropping or spending "+str(dim))
    g.sfx.stop_all();g.queue_free();await process_frame
func run()->void:
    await case_(Vector2i(880,1787),Rect2(0,0,880,1787),true)
    await case_(Vector2i(320,694),Rect2(0,0,480,1040),false)
    await case_(Vector2i(720,1600),Rect2(24,60,432,920),false)
    print("R23 final Mine actual viewport: %d / %d checks passed"%[tests-failed,tests])
    # The newly audible UI voice has been stopped/freed; allow the audio
    # mix thread to release its final playback reference before test exit.
    OS.delay_msec(100);await process_frame
    quit(1 if failed>0 else 0)
