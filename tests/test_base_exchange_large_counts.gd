extends SceneTree
# Integration P2: inspect actual text emitted by BaseView rendering paths.
# Font/text geometry stays in production; probe only records labels.
const P=preload("res://scripts/progression.gd")
class Labels extends RefCounted:
    func resource_glyph(_id:String)->Texture2D:return null
    var _result_green_style:=StyleBoxTexture.new()
    var _result_slot_style:=StyleBoxTexture.new()
    var _menu_disabled_style:=StyleBoxTexture.new()
    var emitted:Array[String]=[]
    func _paint_skin(_style,_r:Rect2)->void:pass
    func _result_text(msg:String,_center:Vector2,_fs:int,_width:float,_tint:Color)->void:emitted.append(msg)
var checks:=0
var bad:=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func capture(g:Node,name:String)->void:
    if DisplayServer.get_name()=="headless" or not "--capture" in OS.get_cmdline_user_args():return
    g.front.queue_redraw()
    for i in 3:
        await process_frame;await RenderingServer.frame_post_draw
    var folder:=OS.get_environment("EXCHANGE_CAPTURE")
    if folder.is_empty():folder=ProjectSettings.globalize_path("user://exchange-large-captures")
    ck(DirAccess.make_dir_recursive_absolute(folder)==OK,"native capture folder")
    ck(root.get_texture().get_image().save_png(folder.path_join(name+".png"))==OK,"native "+name)
func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040)
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression
    var data:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    data.base_levels.storage=2
    for id in data.resources:data.resources[id]=220
    data.resources.stone=1000000000;data.resources.dark_stone=999999800
    p._state=data;g.reset_run();g.menu_open=true
    assert(g.open_base() and g.base_action("base_storage") and g.base_action("base_exchange"))
    var v=g.front.base_view
    var probe:=Labels.new()
    var cell:Dictionary=v.exchange_grid(g)[0]
    for row in [[0,"0"],[1000,"1000"],[9999,"9999"],[10000,"10 000"],[1234567,"1 234 567"],[1000000000,"1 000 000 000"]]:
        probe.emitted.clear()
        v._exchange_grid_slot(probe,cell,row[0])
        ck(v._exchange_amount(row[0])==row[1],"exact selected bank "+str(row[0]))
        var short:Dictionary={10000:"10 тыс.",1234567:"1 млн",1000000000:"1 млрд"}
        ck(probe.emitted==[short.get(row[0],row[1])],"compact grid balance "+str(row[0]))
    var before:Dictionary=p.snapshot()
    ck(g.base_action("base_qty_100"),"existing exact 100 selection")
    await capture(g,"08-large-grid")
    ck(g.base_action("base_exchange_review") and v.confirmation.debit==767,"real review unchanged")
    probe.emitted.clear()
    v._draw_confirmation(probe,g)
    var outgoing:=false
    var incoming:=false
    for message in probe.emitted:
        if message.ends_with("999 999 233"):outgoing=true
        if message.ends_with("999 999 900"):incoming=true
    ck(outgoing and incoming,"exact grouped After values without rounding")
    await capture(g,"09-large-review")
    ck(g.base_action("base_exchange_cancel") and p.snapshot()==before,"review is read only")
    g.sfx.stop_all();g.queue_free();await process_frame
    print("Exchange large counts ",checks-bad,"/",checks)
    quit(1 if bad>0 else 0)