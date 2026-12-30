extends SceneTree
var total:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    total+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func tap(c:Node,p:Vector2,t:int)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new();e.index=0;e.pressed=down;e.position=p
        c.handle_event(e,t if down else t+80)
func run()->void:
    var s=load("res://game.tscn").instantiate();s.start_in_menu=false
    s.progress_path=""
    root.add_child(s);await physics_frame
    check(s.has_method("open_workshop"),"game workshop integration exists")
    if not s.has_method("open_workshop"):s.queue_free();await process_frame;quit(1);return
    check(not s.workshop_open() and s.mode==s.READY,"workshop closed on ready")
    var at:Vector2=s.front.workshop_rect(s.mobile.safe_area).get_center()
    tap(s.mobile,at,100)
    check(s.workshop_open() and s.mode==s.READY and s.pick.freeze,"workshop tap does not drop")
    tap(s.mobile,Vector2(240,480),300)
    check(s.mode==s.READY,"game input disabled while workshop visible")
    var before:Dictionary=s.progression.snapshot()
    s._workshop_action("craft",{"tool_id":"diamond"})
    check(s.progression.snapshot()==before,"stale/poor workshop action rejected at model")
    s.workshop.play_requested.emit()
    check(not s.workshop_open() and s.mode==s.READY,"workshop play returns ready, no incidental drop")
    tap(s.mobile,Vector2(240,480),600)
    check(s.mode==s.FALLING and not s.open_workshop(),"fresh drop and workshop unavailable in flight")
    for i in range(36000):
        if s.mode==s.ENDED:break
        await physics_frame
    check(s.mode==s.ENDED and not s.progression.latest_loot.is_empty(),"completed attempt actual loot")
    check(s.front.end_panel(s.mobile.safe_area).has_area(),"end resource panel safe")
    check(s.front.has_method("loot_page_count"),"end loot pagination exists")
    if s.front.has_method("loot_page_count"):
        var actual:Dictionary=s.progression.latest_loot.duplicate(true)
        var actual_earned:Dictionary=s.progression.latest_run.earned.duplicate(true)
        for id in s.progression.get_resource_defs().keys().slice(0,20):
            if id!="tnt":s.progression.latest_loot[id]=1;s.progression.latest_run.earned[id]=1
        check(s.front.loot_page_count()==ceili(float(s.front._loot_items().size())/8.0) and s.front.loot_page_count()>=3,"compact 8-item end pages preserve every material instead of clipping")
        tap(s.mobile,s.front.loot_page_button(1,s.mobile.safe_area).get_center(),750)
        check(s.front.loot_page==1 and s.mode==s.ENDED,"next loot page never restarts")
        tap(s.mobile,s.front.loot_page_button(-1,s.mobile.safe_area).get_center(),850)
        check(s.front.loot_page==0 and s.mode==s.ENDED,"previous page never restarts")
        s.progression.latest_loot=actual;s.progression.latest_run.earned=actual_earned
    check(s.open_workshop(),"completed run can open workshop")
    s.workshop.close_requested.emit()
    check(not s.workshop_open() and s.mode==s.ENDED,"close restores end state")
    tap(s.mobile,s.front.result_action_rect("restart",s.mobile.safe_area).get_center(),900)
    check(s.mode==s.READY and s.section==1,"explicit restart tap prepares next attempt")
    s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage5 integration: %d / %d checks passed"%[total-failures.size(),total]);quit(0 if failures.is_empty() else 1)
