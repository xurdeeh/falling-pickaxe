extends SceneTree
# Stage 5.5 native view contract. Real scene + real in-memory progression.
# UI test sets only display fixtures and never writes an actual profile.
var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func _initialize()->void:
    call_deferred("_main")
func disjoint(rects:Array)->bool:
    for i in range(rects.size()):
        for j in range(i+1,rects.size()):
            if (rects[i] as Rect2).intersects(rects[j]):return false
    return true
func safe_and_tappable(rects:Array,safe:Rect2,min_side:float=72.0)->bool:
    for r:Rect2 in rects:
        if not r.has_area() or not safe.encloses(r) or minf(r.size.x,r.size.y)<min_side-.1:return false
    return disjoint(rects)
func _main()->void:
    var g:Node=load("res://game.tscn").instantiate()
    g.progress_path=""
    root.add_child(g)
    await process_frame
    var f=g.front
    var m=g.progression
    # Red against R2: these methods did not exist.
    var methods:=["main_menu_layout","menu_action_rect","menu_caption","confirm_panel","confirm_action_rect","result_goal_lines","result_record_lines","tutorial_action_rect","tutorial_lines","ready_menu_rect"]
    var available:=true
    for key in methods:
        check(f.has_method(key),"Stage 5.5 view API "+key)
        if not f.has_method(key):available=false
    if available:
        check(f.menu_caption("play")=="Играть" and f.menu_caption("workshop")=="Верстак" and f.menu_caption("settings")=="Настройки","Approved Russian captions")
        var safe_areas:=[Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(24,60,432,920),Rect2(5,130,470,800)]
        for safe:Rect2 in safe_areas:
            var l:Dictionary=f.main_menu_layout(safe)
            check(safe.encloses(l.title),"Title in safe area "+str(safe))
            var menu:=[f.menu_action_rect("play",safe),f.menu_action_rect("workshop",safe),f.menu_action_rect("settings",safe)]
            check(safe_and_tappable(menu,safe),"Menu targets are >=48dp at 320, contained, disjoint "+str(safe))
            check(not f.menu_action_rect("wrong",safe).has_area(),"Only three real menu targets")
            var pause:=[f.pause_action_rect("continue",safe),f.pause_action_rect("settings",safe),f.pause_action_rect("finish",safe)]
            check(safe_and_tappable(pause,safe) and f.pause_panel(safe).encloses(pause[2]),"Three pause targets, no overlap "+str(safe))
            var confirm:=[f.confirm_action_rect("cancel",safe),f.confirm_action_rect("finish",safe)]
            check(safe_and_tappable(confirm,safe) and f.confirm_panel(safe).encloses(confirm[1]),"Confirmation has two exclusive targets")
            check(safe.encloses(f.tutorial_action_rect("ack",safe)),"First-run prompt safe")
            check(safe_and_tappable([f.ready_menu_rect(safe),f.settings_rect(safe)],safe),"READY Menu and Settings safe and independent")
        check(f.tutorial_lines()==["Коснись экрана","Кирка падает сама.","Добывай блоки и улучшай кирку."],"Tutorial exact approved concise text")
        var summary:Dictionary={"saved":true,"depth":34,"previous_best_depth":28,"new_record":true,"finish_reason":"manual","duration":36.0,"next_goal":{"text":"Прокачайте деревянную кирку","detail":"Прочность 5/6 · Эффективность 6/6"}}
        check(f.result_record_lines(summary)==["Новый рекорд!","Предыдущий: 28 м"],"True improvement shows previous record")
        summary.new_record=false;summary.previous_best_depth=60
        check(f.result_record_lines(summary)==["Рекорд: 60 м"],"No invented new record")
        check(f.result_goal_lines(summary)==["Прокачайте деревянную кирку","Прочность 5/6 · Эффективность 6/6"],"View displays actual summary goal unchanged")
        summary.next_goal={"text":"Создайте каменную кирку","detail":"Материалов достаточно"}
        check(f.result_goal_lines(summary)==["Создайте каменную кирку","Материалов достаточно"],"View supports actual available craft")
        summary.saved=false
        check(f.result_goal_lines(summary).is_empty() and f.result_record_lines(summary).is_empty(),"No committed progress claims on pending save")
        var idx:=0
        for key in m.get_resource_defs():
            if idx<13:m.latest_loot[key]=idx+1
            idx+=1
        check(f.loot_page_count()==2,"13 positive materials require 2 pages of eight")
        for safe:Rect2 in safe_areas:
            var r:Dictionary=f.results_layout(safe)
            check(r.rows==2 and r.pager and safe.encloses(r.panel),"Compact two-row loot panel")
            var acts:=[f.result_action_rect("restart",safe),f.result_action_rect("workshop",safe),f.result_action_rect("menu",safe),f.loot_page_button(-1,safe),f.loot_page_button(1,safe)]
            check(safe_and_tappable(acts,safe),"Results footer and pager independent targets")
            check(not f.result_action_rect("retry",safe).has_area(),"Retry only when actually pending")
            for i in range(8):check(r.panel.encloses(f.result_slot_rect(i,safe)),"Loot slot "+str(i)+" stays inside")
        m._pending={"depth":34}
        for safe:Rect2 in safe_areas:
            check(f.result_action_rect("retry",safe).has_area(),"Pending save has retry")
            check(not f.result_action_rect("restart",safe).has_area() and not f.result_action_rect("menu",safe).has_area() and not f.result_action_rect("workshop",safe).has_area(),"Pending result cannot abandon settlement")
        m._pending.clear()
    check(f.has_method("menu_notice") and f.has_method("menu_notice_rect"),"Menu exposes the actual blocked-profile notice")
    if f.has_method("menu_notice") and f.has_method("menu_notice_rect"):
        m._profile_notice="Не удалось проверить сохранённый результат забега"
        m._version_blocked=true
        var safe:=Rect2(0,0,480,1040)
        check(f.menu_notice()==m._profile_notice and not f.menu_action_rect("play",safe).has_area(),"Preserve precise save error and block Play")
        var notice:Rect2=f.menu_notice_rect(safe)
        check(safe.encloses(notice) and not notice.intersects(f.main_menu_layout(safe).hits.play),"Save error does not overlap menu Play")
        m._version_blocked=false;m._profile_notice=""
    check(f.pause_action_rect("finish",Rect2(0,0,480,1040)).has_area(),"New end-run action visible")
    check(f.result_action_rect("menu",Rect2(0,0,480,1040)).has_area(),"New result return to menu")
    g.sfx.stop_all()
    g.queue_free()
    await process_frame
    print("Stage 5.5 UI geometry/data: %d/%d"%[total-failed,total])
    quit(1 if failed>0 else 0)
