extends SceneTree
var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func _initialize()->void:call_deferred("_main")
func touch(ui:Control,point:Vector2,index:int,pressed:bool)->void:
    var event:=InputEventScreenTouch.new()
    event.position=point;event.index=index;event.pressed=pressed
    ui._input(event)
func tap(ui:Control,key:String)->void:
    var button:Control=ui.get_control(key)
    var point:=button.get_global_rect().get_center()
    touch(ui,point,0,true); touch(ui,point,0,false)
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(880,1787)
    var model=load("res://scripts/progression.gd").new("")
    for id in model.get_resource_defs(): model._state.resources[id]=50
    model._state.resources.stone=700
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui); await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787));ui.configure(model)
    for id in ["craft","upgrades","worlds"]:
        ui.get_control("tab_"+id).pressed.emit()
        check(not is_instance_valid(ui.get_control("header_panel")) and not is_instance_valid(ui.get_control("back")) and not is_instance_valid(ui.get_control("r20_arrow_header_back")),"no visible header or back "+id)
        check(ui._button_at(Vector2(70,80))==null,"header touch zone no longer interactive "+id)
    ui.get_control("tab_craft").pressed.emit()
    check(ui.has_signal("ui_feedback"),"one explicit validated view feedback signal")
    if ui.has_signal("ui_feedback"):
        var events:Array[String]=[]
        ui.connect("ui_feedback",func(kind):events.append(kind))
        var before:Dictionary=model.snapshot()
        check(ui.has_method("held_contacts"),"Workshop transfers held native contact cohort on system Back")
        if ui.has_method("held_contacts"):
            var p:Vector2=ui.get_control("tool_stone").get_global_rect().get_center()
            touch(ui,p,3,true)
            var held:Dictionary=ui.held_contacts()
            check(held.fingers.has(3) and held.mouse_down is bool,"Workshop exposes physical touch IDs")
            held.fingers.clear()
            check(ui.held_contacts().fingers.has(3),"Workshop snapshot isolated from live contact state")
            touch(ui,p,3,false)
            ui.configure(model)
            events.clear()
        tap(ui,"tool_stone");check(events==["tap"],"one tool preview feedback")
        var old:Button=ui.get_control("tool_stone")
        tap(ui,"tab_upgrades");check(events==["tap","tab"],"one tab feedback")
        old.pressed.emit();check(events.size()==2,"stale button no feedback")
        tap(ui,"tab_craft");check(events.size()==3,"one new tab feedback")
        tap(ui,"craft_action");check(events.size()==3,"model action feedback owned by actual game commit")
        tap(ui,"inventory_next");check(events.size()==4 and events[-1]=="tab","one page feedback")
        var p:Vector2=ui.get_control("tab_worlds").get_global_rect().get_center()
        touch(ui,p,0,true);touch(ui,p,1,true);touch(ui,p,1,false);touch(ui,p,0,false)
        check(events.size()==4,"multitouch canceled feedback")
        ui.refresh();check(events.size()==4 and model.snapshot()==before,"redraw no feedback or mutation")
    ui.queue_free();await process_frame
    check(ResourceLoader.exists("res://scripts/feedback_settings.gd"),"native settings component present")
    if ResourceLoader.exists("res://scripts/feedback_settings.gd"):
        root.size=Vector2i(480,1040)
        await process_frame
        var settings=load("res://scripts/feedback_settings.gd").new()
        root.add_child(settings);await process_frame
        check(not settings.visible,"settings hidden by default")
        settings.set_safe_area(Rect2(12,40,456,950));settings.configure(true,true);settings.show()
        var prefs:Array=[];var closes:Array=[]
        settings.preference_changed.connect(func(k,v):prefs.append([k,v]))
        settings.close_requested.connect(func():closes.append(true))
        check(settings.get_control("sound").text=="Вкл" and settings.get_control("vibration").text=="Вкл","both actual defaults ON")
        check(settings.has_method("held_contacts"),"Settings transfers held native contact cohort")
        if settings.has_method("held_contacts"):
            var p:Vector2=settings.get_control("sound").get_global_rect().get_center()
            touch(settings,p,4,true)
            var held:Dictionary=settings.held_contacts()
            check(held.fingers.has(4) and not held.mouse_down,"Settings exposes touch cohort")
            held.fingers.clear()
            check(settings.held_contacts().fingers.has(4),"Settings snapshot isolated from live contact state")
            touch(settings,p,4,false)
            prefs.clear()
            var mouse:=InputEventMouseButton.new()
            mouse.button_index=MOUSE_BUTTON_LEFT;mouse.position=p;mouse.pressed=true
            settings._input(mouse)
            check(settings.held_contacts().mouse_down,"Settings exposes held physical mouse press")
            mouse.pressed=false;settings._input(mouse)
            prefs.clear()
        tap(settings,"sound");check(prefs==[["sound",false]],"one sound preference intent")
        check(settings.get_control("sound").text=="Вкл","presentation updates only from persisted actual preference")
        settings.configure(false,true)
        check(settings.get_control("sound").text=="Выкл" and settings.get_control("vibration").text=="Вкл","sound independently toggled")
        tap(settings,"vibration");check(prefs==[["sound",false],["vibration",false]],"one vibration preference intent")
        settings.configure(false,false)
        var p:Vector2=settings.get_control("sound").get_global_rect().get_center()
        touch(settings,p,0,true);settings.set_safe_area(Rect2(14,44,452,944));touch(settings,p,1,true);touch(settings,p,1,false);touch(settings,p,0,false)
        check(prefs.size()==2,"inset and multitouch cancel preference")
        p=settings.get_control("sound").get_global_rect().get_center()
        touch(settings,p,0,true);settings.configure(true,false);touch(settings,p,0,false)
        check(prefs.size()==2,"external real preference change cancels pending choice")
        settings._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
        tap(settings,"sound")
        check(prefs.size()==2,"inactive settings cannot change preferences")
        settings._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
        root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
        root.content_scale_size=Vector2i(480,1040)
        root.size=Vector2i(320,694)
        await process_frame
        settings.set_safe_area(Rect2(24,60,432,920))
        for key in ["sound","vibration","close"]:
            var r:Rect2=settings.get_control(key).get_global_rect()
            var pixels:Vector2=r.size*Vector2(root.size)/settings.get_viewport_rect().size
            check(pixels.x>=48 and pixels.y>=48 and Rect2(24,60,432,920).encloses(r),"320px accessible insets "+key)
        settings.set_notice("Не удалось сохранить")
        check(settings.get_control("notice").visible and settings.get_control("notice").text=="Не удалось сохранить","save error shown truthfully")
        tap(settings,"close");check(closes.size()==1,"one explicit modal close")
        settings.hide();tap(settings,"sound");check(prefs.size()==2,"hidden modal rejects touches")
        settings.queue_free();await process_frame
    print("R26 workshop/settings UI: %d/%d"%[total-failed,total]);quit(1 if failed>0 else 0)
