extends SceneTree
const G=preload("res://scripts/game.gd")
const P=preload("res://scripts/progression.gd")
class Mock extends Node:
    signal changed
    var calls:Array[bool]=[]
    var actions:Array[String]=[]
    var checks:=0
    var shown:=false
    var data:Dictionary={"state":"idle","version":"v0.9.9","notes":"- Проверка","size_bytes":1024,"received_bytes":0,"reason":""}
    func set_menu_visible(value:bool)->void:
        calls.append(value);shown=value
        if value and checks==0:checks+=1
    func snapshot()->Dictionary:return data.duplicate(true)
    func state(value:String)->void:
        data.state=value;changed.emit()
    func progress(value:int)->void:
        data.received_bytes=value;changed.emit()
    func request_download()->bool:
        actions.append("download");state("downloading");return true
    func cancel_download()->void:
        actions.append("cancel");state("idle")
    func request_install()->bool:
        actions.append("install");state("installing");return true
    func dismiss()->void:
        actions.append("dismiss");state("idle")
class TestGame extends "res://scripts/game.gd":
    func _create_updater()->Node:return Mock.new()
var checks:=0
var failures:=0
var time:=1000
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func game(file:String="",main:bool=true,mock:bool=true):
    var g=load("res://game.tscn").instantiate()
    if mock:g.set_script(TestGame)
    g.progress_path=file;g.feedback_path="";g.start_in_menu=main
    root.add_child(g);await process_frame;await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func event(g,p:Vector2,pressed:bool,index:int=0,mouse:bool=false)->void:
    var e:InputEvent
    if mouse:
        e=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT
    else:
        e=InputEventScreenTouch.new();e.index=index
    e.position=p;e.pressed=pressed;time+=10
    g.mobile.handle_event(e,time)
func tap(g,p:Vector2,mouse:bool=false)->void:
    event(g,p,true,0,mouse);event(g,p,false,0,mouse)
func button(g,action:String)->Vector2:
    for b in g.front.update_dialog.layout(g.mobile.safe_area,g.updater.snapshot()).buttons:
        if b.action==action:return b.hit.get_center()
    ck(false,"missing dialog button "+action)
    return Vector2.ZERO
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g=await game()
    ck(g.has_method("update_modal_visible") and g.has_method("_sync_update_menu"),"integration seam exists")
    if failures:g.free();quit(1);return
    var u=g.updater
    ck(u.calls==[true] and u.checks==1 and not g.update_modal_visible(),"one check on real idle main")
    var play:Vector2=g.front.menu_action_rect("play",g.mobile.safe_area).get_center()
    event(g,play,true);u.state("available");event(g,play,false)
    ck(g.menu_open and u.actions.is_empty() and g.update_modal_visible(),"held main tap cannot enter mine or start update")
    var initial_button:Vector2=button(g,"update_download")
    event(g,initial_button,true,0);event(g,initial_button,true,1)
    event(g,initial_button,false,0);event(g,initial_button,false,1)
    ck(u.actions.is_empty() and g.menu_open,"multitouch cannot start download")
    ck(g.tap_target(Vector2(-10,-10))=="update_blocked","entire modal consumes outside")
    ck(not g.menu_play() and not g.open_workshop() and not g.open_settings(),"modal blocks direct screen requests")
    tap(g,Vector2(12,12));ck(g.menu_open and u.actions.is_empty(),"outside never hits play")
    tap(g,button(g,"update_download"),true)
    ck(u.actions==["download"] and u.data.state=="downloading","explicit mouse download")
    var cancel:Vector2=button(g,"update_cancel")
    event(g,cancel,true);u.progress(100);event(g,cancel,false)
    ck(u.actions==["download","cancel"] and u.data.state=="idle","progress refresh does not cancel valid held button")
    u.state("available");var confirm:Vector2=button(g,"update_download")
    event(g,confirm,true);u.state("idle");event(g,confirm,false)
    ck(u.actions.size()==2 and g.menu_open,"modal disappearing while held cannot click through")
    u.state("ready")
    ck(u.actions.size()==2,"ready never installs automatically")
    tap(g,button(g,"update_install"));ck(u.actions.back()=="install" and u.data.state=="installing","explicit install")
    ck(g.mobile.handle_back_request(false) and u.actions.size()==3 and g.menu_open,"installing Back consumed")
    u.state("permission");ck(g.mobile.handle_back_request(false) and u.actions.back()=="dismiss","permission Back dismisses")
    u.state("available");event(g,button(g,"update_download"),true);ck(g.mobile.handle_back_request(false),"available Back")
    event(g,confirm,false);ck(u.actions.back()=="dismiss" and g.menu_open,"held modal tap after Back quarantined")
    u.state("checking");event(g,play,true);u.state("idle");event(g,play,false);ck(not g.menu_open and not u.shown and u.calls.back()==false,"hidden check completion keeps valid press and immediately hides backend on mine")
    u.state("available");ck(not g.update_modal_visible(),"async result in mine not shown")
    ck(g.open_main_menu(),"return to menu");await process_frame;await process_frame
    ck(g.update_modal_visible() and u.shown and u.checks==1,"same process returns to modal without repeated check")
    g.mobile.handle_back_request(false)
    ck(g.open_settings() and not u.shown,"settings immediately hides backend")
    u.state("available");ck(not g.update_modal_visible(),"settings owns its input")
    g.close_settings();await process_frame;await process_frame
    ck(u.shown and g.update_modal_visible(),"return from settings safely shows modal")
    g.mobile.handle_back_request(false)
    ck(g.open_workshop() and not u.shown,"workshop immediately hides backend")
    u.state("available");ck(not g.update_modal_visible(),"workshop owns its input")
    g.close_workshop();await process_frame;await process_frame;g.mobile.handle_back_request(false)
    var collect:Vector2=g.front.menu_action_rect("collection",g.mobile.safe_area).get_center()
    tap(g,collect);ck(g.front.collection.opened and not u.shown,"collection immediately hides backend")
    u.state("available");ck(not g.update_modal_visible(),"collection async modal deferred")
    g.mobile.handle_back_request(false);await process_frame;await process_frame
    ck(g.update_modal_visible(),"return from collection")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    ck(not u.shown and not g.update_modal_visible(),"focus loss immediate")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN);await process_frame;await process_frame
    ck(u.shown and g.update_modal_visible() and u.checks==1,"focus restore no duplicate check")
    g.free();await process_frame
    var basefile="user://updater-base-%d.json"%Time.get_ticks_usec()
    var seed=P.new(basefile)
    var unlocked:Dictionary=seed._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    ck(seed._commit(unlocked),"valid unlocked base fixture")
    g=await game(basefile);u=g.updater
    ck(g.open_base() and not u.shown,"base immediately hides backend")
    u.state("available");ck(not g.update_modal_visible(),"async result cannot interrupt base")
    ck(g.base_action("base_back"),"leave base")
    await process_frame;await process_frame
    ck(g.update_modal_visible() and u.checks==1,"base exit reuses check")
    g.free();await process_frame
    var file="user://updater-checkpoint-%d.json"%Time.get_ticks_usec()
    g=await game(file,false);u=g.updater
    ck(u.calls.is_empty(),"start outside main does not check")
    g.drop();g.save_checkpoint();g.free();await process_frame
    g=await game(file,true);u=g.updater
    ck(g.manual_paused and g.mode==g.FALLING and u.calls.is_empty() and not g.update_modal_visible(),"checkpoint restoration defers first check")
    ck(g.resume_run(),"resume restored run")
    g._finish(false,"manual");ck(g.open_main_menu(),"return to actual safe main after run")
    await process_frame;await process_frame
    ck(u.calls==[true] and u.checks==1,"first check after restored run exits")
    g.free();await process_frame
    g=await game("",true,false)
    ck(g.updater.snapshot().state=="idle" and not g.update_modal_visible(),"real desktop backend has no active update")
    ck(g.updater._bridge==null and g.updater._tried_bind,"desktop cannot bind Java or network")
    g.free();await process_frame
    print("Updater integration ",checks-failures,"/",checks)
    quit(1 if failures else 0)
