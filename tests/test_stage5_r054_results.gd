extends SceneTree
var total:=0
var failed:=0
func check(ok:bool,what:String)->void:
    total+=1
    if not ok:failed+=1;push_error(what)
func _initialize()->void:call_deferred("_main")
func footer_spacing(f:Node,safe:Rect2,tag:String)->void:
    for kind in ["workshop","restart","collection","menu"]:
        var hit:Rect2=f.result_action_rect(kind,safe)
        if not hit.has_area():check(false,"approved footer action present "+kind+tag);continue
        var content:Dictionary={}
        if f.has_method("result_footer_content"):
            content=f.result_footer_content(kind,safe)
        else:
            # Measure the actual old draw formula to reproduce the overlap.
            var fit:=minf(hit.size.x/190.0,hit.size.y/72.0)
            var visual:=Rect2(hit.get_center()-Vector2(94,27)*fit,Vector2(188,54)*fit)
            var label:="Верстак" if kind=="workshop" else "Новый бросок"
            var font:Font=load("res://assets/DejaVuSans-Bold.ttf")
            var fs:int=f._fitting_size(font,label,maxi(1,floori((22 if kind=="workshop" else 16)*fit)),visual.size.x-54.0*fit)
            var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
            content={"visual":visual,"icon":Rect2(visual.position+Vector2(14,11)*fit,Vector2(30,30)*fit),"text_rect":Rect2(Vector2(visual.get_center().x+14*fit-width*.5,visual.position.y),Vector2(width,54*fit))}
        var icon:Rect2=content.icon;var text:Rect2=content.text_rect;var visual:Rect2=content.visual
        check(hit.encloses(visual) and visual.encloses(text) and visual.end.x-text.end.x>=8,"actual footer label stays within visual and right inset≥8 "+kind+tag)
        if icon.has_area():
            check(visual.encloses(icon) and text.position.x-icon.end.x>=4 and not text.intersects(icon),"actual footer icon/text gap≥4 "+kind+tag)
            check(absf(icon.merge(text).get_center().x-visual.get_center().x)<=1,"actual footer icon and text group centered "+kind+tag)
        else:check(false,"all approved buttons have native icons "+kind+tag)
func bank(g:Node,count:int,overflow:bool=false,pending:bool=false)->void:
    var m=g.progression
    m.abort_run()
    if overflow and count>0:m._state.resources[g.TERRAIN_ART[0]]=m.LIMIT
    var run:Dictionary=m.begin_run()
    var collectible:Array=m.snapshot().resources.keys()
    collectible.erase("tnt")
    for i in range(count):
        for n in range(1 if count>17 else i+1):m.record_block(collectible[i],run.token)
    var old_path:String=m._path
    if pending:m._path="user://nonexistent-r054-fixture-directory/profile.json"
    var ok:bool=m.finish_run(24,false,run.token)
    m._path=old_path
    check(ok!=pending,"actual fixture persistence state")
    g.mode=g.ENDED;g.deepest_y=(g.RunLayout.SURFACE_ROW+24)*g.CELL;g.front.loot_page=0
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(480,1040)
    var game=load("res://game.tscn").instantiate();game.start_in_menu=false
    game.progress_path=""
    root.add_child(game);await process_frame
    var f=game.front
    var safe:=Rect2(0,0,480,1040)
    game.progression._state.resources.tnt=31
    bank(game,12)
    check(f.result_title()=="Кирка сломалась" and f.result_depth_m()==24,"endless results use actual shared depth datum without bottom title")
    check(f.has_method("results_layout") and f.has_method("result_slot_rect") and f.has_method("result_action_rect"),"approved native B layout API")
    if f.has_method("results_layout"):
        var r:Dictionary=f.results_layout(safe)
        check(safe.encloses(r.panel) and r.rows==2 and r.pager and r.footer_hit_y>r.grid_y,"compact design uses two actual rows and pager for 12 keys")
        check(f.loot_page_count()==2 and f._loot_items().size()==12 and f._loot().size()==12,"actual 12 keys preserved on two 8-key pages")
        for i in range(8):
            var rect:Rect2=f.result_slot_rect(i,safe)
            check(r.panel.encloses(rect) and rect.size.x>0 and rect.size.y>0 and rect.end.y<=r.footer_hit_y,"actual compact slot fully inside grid above footer "+str(i))
            for j in range(i):check(not rect.intersects(f.result_slot_rect(j,safe)),"compact slots do not overlap")
        var work:Rect2=f.workshop_rect(safe);var new_run:Rect2=f.result_action_rect("restart",safe)
        var menu:Rect2=f.result_action_rect("menu",safe)
        var collection_hit:Rect2=f.result_action_rect("collection",safe)
        check(collection_hit.has_area() and collection_hit.size.x==work.size.x and collection_hit.position.y==work.position.y and menu.size.x==new_run.size.x and menu.position.y>collection_hit.end.y,"approved B: Workshop/Collection row, Menu on separate full row")
        for rect in [work,new_run,collection_hit,menu]:check(rect.size.y>=72 and r.panel.encloses(rect),"distinct action target fully inside panel")
        check(not work.intersects(new_run) and not work.intersects(menu) and not new_run.intersects(menu),"all three result action targets distinct")
        footer_spacing(f,safe," normal")
        footer_spacing(f,Rect2(24,60,432,920)," 320dp inset logical")
        check(game.tap_target(work.get_center())=="workshop" and game.tap_target(new_run.get_center()) in ["result_restart","restart"],"actual Workshop/New throw routing unchanged")
        check(game.tap_target(Vector2(240,100))=="blocked","result background never acts as Restart")
        var state:Dictionary=game.progression.snapshot();var loot:Dictionary=game.progression.latest_loot.duplicate(true)
        check(game.open_workshop(),"real result can enter Workshop")
        game.mobile.handle_back_request(false)
        check(not game.workshop_open() and game.mode==game.ENDED and game.progression.snapshot()==state and game.progression.latest_loot==loot,"Back preserves exact completed data")
        bank(game,16)
        r=f.results_layout(safe)
        check(r.rows==2 and r.pager and f.loot_page_count()==2,"16 keys exactly two pages, two rows")
        bank(game,17,true)
        r=f.results_layout(safe)
        check(safe.encloses(r.panel) and r.rows==2 and r.footer_hit_y>r.grid_y and r.pager and r.overflow and f.loot_page_count()==ceili(float(f._loot_items().size())/8.0),"compact stress layout accommodates true overflow and all actually credited pages")
        var prior:Dictionary=game.progression.snapshot();var banked:Dictionary=game.progression.latest_loot.duplicate(true)
        for id in banked:
            var actual_credit:int=int(banked[id])-int(game.progression.latest_run.overflow.get(id,0))
            check(int(f._loot().get(id,0))==actual_credit and f._loot_items().has(id)==(actual_credit>0),"results show actual credited quantity, not saturated discarded loot "+id)
        var page_rect:Rect2=f.loot_page_button(1,safe)
        check(game.tap_target(page_rect.get_center())=="loot_next" and page_rect.size.y>=72,"actual next page touch target distinct")
        f.change_loot_page(1)
        check(f.loot_page==1 and f.results_layout(safe)==r and game.progression.snapshot()==prior and game.progression.latest_loot==banked,"stable layout final short page, state unchanged")
        f.change_loot_page(-1)
        check(f.loot_page==0,"actual previous page")
        # Release only the synthetic cap fixture for independent full-material UI stress.
        game.progression._state.resources[game.TERRAIN_ART[0]]=0
        bank(game,42)
        var all_ids:Array=game.progression.snapshot().resources.keys()
        all_ids.erase("tnt")
        check(f._loot_items()==all_ids.slice(0,42) and f.loot_page_count()==6 and not f._loot_items().has("tnt"),"42 results visible in canonical order on six pages")
        check(game.progression.snapshot().resources.size()==51 and all_ids.slice(42)==["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"] and game.progression.snapshot().resources.tnt==31,"result banking preserves raw legacy TNT count")
        var full_r:Dictionary=f.results_layout(safe)
        var full_state:Dictionary=game.progression.snapshot()
        for i in range(7):f.change_loot_page(1)
        check(f.loot_page==5 and f.results_layout(safe)==full_r and game.progression.snapshot()==full_state,"42-resource final two-item page clamps, stable geometry and state")
        bank(game,50)
        check(f._loot_items()==all_ids and f.loot_page_count()==7 and not all_ids.has("tnt"),"all 50 collectibles, including exact eight Temple materials, on seven pages")
        var all_geometry:Dictionary=f.results_layout(safe)
        var all_state:Dictionary=game.progression.snapshot()
        for i in range(8):f.change_loot_page(1)
        check(f.loot_page==6 and f.results_layout(safe)==all_geometry and game.progression.snapshot()==all_state and all_state.resources.tnt==31,"full 50 two-item final page, stable geometry and hidden TNT")
        bank(game,0)
        check(f.results_layout(safe).rows==1 and f._loot_items().is_empty(),"empty results exactly one reserved row, no fake loot")
        # A legacy/synthetic tally containing specials may exist in a diagnostic
        # fixture; it must never draw any noncollectible result cell.
        game.progression.latest_loot={"tnt":9,"anvil":2,"workbench":1};game.progression.latest_run.earned=game.progression.latest_loot.duplicate(true)
        check(f._loot_items().is_empty() and not f.results_layout(safe).pager,"noncollectible result entries never display")
        game.progression.latest_loot={};game.progression.latest_run.earned={}
        bank(game,17,false,true)
        r=f.results_layout(safe)
        check(r.pending and r.pager and not r.overflow and f._loot().size()==17,"actual failed save shows unsaved tally and pending state")
        var retry:Rect2=f.result_action_rect("retry",safe)
        check(retry.size.y>=72 and not f.result_action_rect("restart",safe).has_area() and not f.result_action_rect("menu",safe).has_area() and not f.result_action_rect("collection",safe).has_area() and game.tap_target(retry.get_center()) in ["result_retry","retry"],"pending exclusive retry, no restart target")
        check(game.tap_target(f.workshop_rect(safe).get_center())!="workshop","pending denies Workshop")
        var held_profile:Dictionary=game.progression.snapshot();var held_loot:Dictionary=game.progression.get_run_loot()
        var pending_next:Rect2=f.loot_page_button(1,safe)
        check(game.tap_target(pending_next.get_center())=="loot_next","pending tally page is explicitly read-only navigable")
        var touch_time:=2000
        for down in [true,false]:
            var event:=InputEventScreenTouch.new();event.position=pending_next.get_center();event.index=0;event.pressed=down
            game.mobile.handle_event(event,touch_time);touch_time+=70
        check(f.loot_page==1 and game.progression.pending_save() and game.progression.snapshot()==held_profile and game.progression.get_run_loot()==held_loot,"pending pager changes only visible page, never retries/credits/discards")
        root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
        root.content_scale_size=Vector2i(480,1040)
        root.size=Vector2i(320,694)
        await process_frame
        safe=Rect2(24,60,432,920);game.mobile.safe_area=safe
        for rect in [f.loot_page_button(-1,safe),f.loot_page_button(1,safe),f.result_action_rect("retry",safe)]:
            var px:Vector2=rect.size*Vector2(root.size)/f.get_viewport_rect().size
            check(px.x>=47.99 and px.y>=47.99 and safe.encloses(rect),"320dp inset actual safe results control")
    check(ProjectSettings.get_setting("application/config/version")=="0.5.29","new patch version")
    print("R054 results: %d/%d"%[total-failed,total]);game.sfx.stop_all();game.feedback.set_active(false);game.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit(1 if failed>0 else 0)
