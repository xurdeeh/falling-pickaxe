extends SceneTree
# Independent acceptance: real scene + actual InputEventScreenTouch, actual
# physics/loot, native Android notification, isolated persisted profile. The
# many-key results stress and forced save failure are explicit test fixtures.
const Model=preload("res://scripts/progression.gd")
const Preferences=preload("res://scripts/feedback_preferences.gd")
const Layout=preload("res://scripts/mobile_layout.gd")
const R2_FIXTURE_SHA="f878de4ba5c102ccd05e1e65bd52c5b9b4945cb57e2f6612ae80a1c1cb57e7b3"
class Metrics extends "res://scripts/mobile_controller.gd":
    var inset_area:Rect2
    func _physical_metrics()->Dictionary:
        return {"window":Rect2(0,0,480,1040),"safe":inset_area,"density":1.0}

var checks:=0
var failures:Array[String]=[]
var samples:Array=[]
var tag:=""
var scale:=1.0
var safe:=Rect2(0,0,480,1040)
func check(ok:bool,label:String)->bool:
    checks+=1
    if not ok:failures.append(tag+" "+label);print("FAIL: ",tag," ",label)
    return ok
func _initialize()->void:main.call_deferred()
func has_prop(o:Object,n:String)->bool:
    for p in o.get_property_list():
        if p.name==n:return true
    return false
func contact(pos:Vector2,index:int,pressed:bool)->void:
    var event:=InputEventScreenTouch.new();event.position=root.get_final_transform()*pos;event.index=index;event.pressed=pressed;root.push_input(event,false)
func tap(pos:Vector2,index:int=0)->void:
    contact(pos,index,true);contact(pos,index,false);await process_frame
func tap_rect(rect:Rect2)->void:
    if check(rect.has_area(),"native action has nonzero hit box"):await tap(rect.get_center())
func back(g)->void:
    g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);await process_frame
func action_group(rects:Array,label:String,min_target:=true)->void:
    for i in range(rects.size()):
        var r:Rect2=rects[i]
        check(r.has_area() and safe.encloses(r),label+" safe hit bounds "+str(i))
        if min_target:check(r.size.x*scale>=47.9 and r.size.y*scale>=47.9,label+" ≥48px physical hit at tested screen "+str(i)+" "+str(r.size*scale))
        for j in range(i):check(not r.intersects(rects[j]),label+" mutually exclusive hit rects "+str(i)+" / "+str(j))
func pause_snapshot(g)->Dictionary:
    return {"pos":g.pick.position,"velocity":g.pick.linear_velocity,"rotation":g.pick.rotation,"angular":g.pick.angular_velocity,"hp":g.durability,"wear":g.wear_remainder,"depth":g.depth_m(),"deepest":g.deepest_y,"camera":g.camera_y,"render_camera":g.render_camera_abs,"removed":g.destroyed_count,"special":g.special_removed,"benches":g.bench_count,"anvils":g.anvil_count,"tnt":g.tnt_count,"contact_count":g.contact_count,"pending":g.pending.duplicate(),"chips":g.chips.duplicate(true),"profile":g.progression.snapshot(),"tally":g.progression.get_run_loot(),"token":g.run_token,"seed":g.layout_seed,"rng":g.rng.state,"fx_rng":g.fx_rng.state,"clock":g.feedback.clock,"ticks":g.mining_tick,"seconds":g.active_run_seconds}
func expected_terminal_depth(g)->int:
    # Terminal accounting uses the actual absolute rigid-body location as
    # well as deepest observed physics tick, not presentation camera or text.
    return maxi(0,floori((maxf(g.deepest_y,g.absolute_pick_y())-g.RunLayout.SURFACE_ROW*g.CELL)/g.CELL))
func eternal_fields(a:Dictionary,b:Dictionary)->bool:
    for k in ["tools","worlds","selected_tool","selected_world","grandfathered","gate_depths","world_completed","seed_salt"]:
        if a[k]!=b[k]:return false
    return true
func exact_debits(before:Dictionary,after:Dictionary,loot:Dictionary)->void:
    for mat in before.resources:check(int(after.resources[mat])==mini(Model.LIMIT,int(before.resources[mat])+int(loot.get(mat,0))),"exact terminal resource ledger "+mat)
func add_scene(path:String,prefs:String):
    var g=load("res://game.tscn").instantiate();g.progress_path=path;g.feedback_path=prefs
    root.add_child(g);await process_frame;await physics_frame
    var old:Node=g.mobile
    g.remove_child(old)
    old.queue_free()
    var controller:=Metrics.new()
    controller.inset_area=safe
    controller.game=g
    g.mobile=controller
    g.add_child(controller)
    controller.refresh_safe_area()
    check(g.mobile.safe_area==safe,"inset provider initialized")
    return g
func clean(g)->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(70);await process_frame
    check(not paused,"scene cleanup clears tree pause")
func resize(size:Vector2i,inset:bool)->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=size;await process_frame;await process_frame
    scale=minf(float(root.size.x)/480.0,float(root.size.y)/1040.0)
    safe=Rect2(24,60,432,920) if inset else Rect2(0,0,480,1040)
func api_or_red(g)->bool:
    var f=g.front;var ok:=true
    for p in ["menu_open","tutorial_visible","end_confirm_open","active_run_seconds"]:
        ok=check(has_prop(g,p),"missing stage55 lifecycle property "+p) and ok
    for m in ["menu_play","open_main_menu","request_end_run","cancel_end_run","confirm_end_run","retry_run_save","result_summary"]:
        ok=check(g.has_method(m),"missing stage55 lifecycle API "+m) and ok
    for m in ["menu_action_rect","confirm_action_rect","tutorial_action_rect","main_menu_layout","result_goal_lines","result_record_lines"]:
        ok=check(f.has_method(m),"missing stage55 native draw/hit API "+m) and ok
    check(f.LOOT_PAGE_SIZE==8,"compact result pages use exactly 8 real material slots")
    check(f.pause_action_rect("finish",safe).has_area(),"native pause exposes a distinct Finish action")
    if not ok:
        # Execute old behavior rather than fail on a missing member access.
        check(has_prop(g,"menu_open") and bool(g.get("menu_open")),"normal launch is actual main menu, not immediate shaft")
        g.drop();for i in range(10):await physics_frame
        await back(g)
        check(g.manual_paused and paused,"Android Back while falling opens manual pause (never exits active run)")
        if not g.manual_paused:g.pause_run()
    return ok
func result_actions(g)->Array:
    var f=g.front
    return [f.result_action_rect("restart",safe),f.result_action_rect("workshop",safe),f.result_action_rect("menu",safe)]
func result_assertions(g,previous:Dictionary,depth:int,loot:Dictionary,mode:String)->void:
    var f=g.front;var after:Dictionary=g.progression.snapshot();var summary:Dictionary=g.result_summary()
    check(g.mode==g.ENDED and not g.manual_paused and not paused and not g.progression.active() and not g.progression.pending_save(),"settled native result leaves run and pause exactly once")
    check(g.progression.latest_loot==loot and g.progression.latest_run.depth==depth and after.last_run_id==previous.last_run_id+1,"actual committed terminal tally/depth/id")
    check(after.completed_runs.ordinary==previous.completed_runs.ordinary+1 and after.attempt_serial==previous.attempt_serial+1,"one attempt and one completed run")
    check(after.best_depth.ordinary==maxi(previous.best_depth.ordinary,depth) and eternal_fields(previous,after),"monotonic ordinary record, unchanged permanent tiers/worlds/ranks/gates/currency schema")
    exact_debits(previous,after,loot)
    check(summary.get("saved",false) and summary.get("id",-1)==after.last_run_id and summary.get("depth",-1)==depth and summary.get("previous_best_depth",-1)==previous.best_depth.ordinary and summary.get("new_record",false)==(depth>previous.best_depth.ordinary),"record/previous depth reflect actual ended run")
    check(summary.get("finish_reason","")==mode and summary.get("earned",{})==loot and summary.get("world","")=="ordinary" and summary.get("tool","")=="wood", "result summary is actual earned tally and ran permanent tool/world, exact reason")
    var goal:Dictionary=summary.get("next_goal",{})
    check(goal.get("kind","")=="upgrade" and goal.get("tool","")=="wood" and goal.get("detail","")=="Прочность 0/6 · Эффективность 0/6 · Мастерство 0/6" and f.result_goal_lines()==[goal.text,goal.detail],"current Wood ranks and exact successor gate yield truthful next-goal text")
    var expected_record:Array=["Новый рекорд!","Предыдущий: %d м"%previous.best_depth.ordinary] if depth>previous.best_depth.ordinary else ["Рекорд: %d м"%maxi(depth,previous.best_depth.ordinary)]
    check(f.result_record_lines()==expected_record,"rendered record/previous depth text equals measured actual values")
    check(absf(float(summary.get("duration",-1.0))-g.active_run_seconds)<=0.0011,"settled duration is the physical active clock only, exact millisecond rounding")
    check(f.result_title()==("Забег завершён" if mode=="manual" else "Кирка сломалась") and f.result_depth_m()==depth,"result title distinguishes voluntary finish from depletion")
    action_group(result_actions(g),"settled result")
    check(not f.result_action_rect("retry",safe).has_area(),"retry appears only while pending")
func flow(size:Vector2i,inset:bool,force_pending:bool,run_natural:bool)->void:
    tag="screen-%dx%d"%[size.x,size.y];await resize(size,inset)
    var path:="user://flow-%dx%d.json"%[size.x,size.y];var pref_path:="user://settings-%dx%d.json"%[size.x,size.y]
    var g=await add_scene(path,pref_path);var f=g.front
    if not await api_or_red(g):await clean(g);return
    var original:Dictionary=g.progression.snapshot()
    check(g.menu_open and not g.progression.active() and not g.settings_open() and not g.workshop_open() and original.attempt_serial==0,"ordinary production launch in main menu, no attempt reserved")
    var buttons:Array=[f.menu_action_rect("play",safe),f.menu_action_rect("workshop",safe),f.menu_action_rect("settings",safe)]
    action_group(buttons,"main menu")
    await tap(safe.position+Vector2(12,120));check(g.menu_open and not g.progression.active() and g.progression.snapshot()==original,"menu background tap does not drop")
    await tap_rect(buttons[2]);check(g.settings_open() and g.menu_open and g.progression.snapshot()==original,"native Settings opens from menu, no hidden progress mutation")
    if g.settings_open():
        var preferences:Dictionary=g.feedback_preferences.snapshot()
        await tap_rect(g.settings.get_control("sound").get_global_rect())
        var now:Dictionary=g.feedback_preferences.snapshot()
        check(now.sound!=preferences.sound and now.vibration==preferences.vibration and Preferences.new(pref_path).snapshot()==now,"menu sound preference persists separately from profile")
        await back(g);check(not g.settings_open() and g.menu_open,"Android Back settings to same menu")
    await tap_rect(buttons[1]);check(g.workshop_open() and g.menu_open and not g.progression.active(),"native Workshop opens from main menu")
    if g.workshop_open():await back(g)
    check(not g.workshop_open() and g.menu_open and g.progression.snapshot()==original,"Back from workshop preserves origin menu and exact profile")
    await tap_rect(buttons[0]);check(not g.menu_open and g.mode==g.READY and g.tutorial_visible and not g.progression.active() and g.progression.snapshot()==original,"first Play enters real READY; first-run tip appears before drop")
    await tap_rect(f.tutorial_action_rect("ack",safe));check(g.mode==g.FALLING and g.progression.active() and not g.tutorial_visible,"actual first tap starts run and consumes tip")
    if g.mode!=g.FALLING:await clean(g);return
    for i in range(12):await physics_frame
    await back(g);check(g.manual_paused and paused and g.mode==g.FALLING,"Android Back from active fall pauses instead of exiting")
    if not g.manual_paused:g.pause_run()
    var before_pause:=pause_snapshot(g)
    var pause_rects:Array=[f.pause_action_rect("continue",safe),f.pause_action_rect("settings",safe),f.pause_action_rect("finish",safe)]
    action_group(pause_rects,"pause")
    for i in range(12):await physics_frame
    check(pause_snapshot(g)==before_pause,"pause freezes exact physics, camera, contact, RNG, clock, duration and ledger")
    await tap_rect(pause_rects[1]);check(g.settings_open() and g.manual_paused and paused,"settings from pause keeps same run frozen")
    if g.settings_open():await back(g)
    check(g.manual_paused and not g.settings_open() and pause_snapshot(g)==before_pause,"Back settings returns exact paused state")
    await tap_rect(pause_rects[0]);check(not g.manual_paused and not paused and g.mode==g.FALLING and g.run_token==before_pause.token,"explicit Continue resumes identical active run")
    # Genuine physics; no fixture grant for these runs. Stop once useful loot
    # exists and depth is positive, while HP remains >0.
    for i in range(6000):
        if g.mode!=g.FALLING or (g.depth_m()>=3 and g.progression.get_run_loot().values().reduce(func(a,b):return a+b,0)>=4):break
        await physics_frame
    if not check(g.mode==g.FALLING and g.durability>0 and g.depth_m()>0 and not g.progression.get_run_loot().is_empty(),"nonempty actual physical earned tally before voluntary end"):await clean(g);return
    await tap_rect(f.pause_rect(safe));check(paused and g.manual_paused,"native HUD pause click")
    var terminal:=pause_snapshot(g);var earned:Dictionary=terminal.tally;var depth:int=expected_terminal_depth(g);var token:int=terminal.token;var recorded:Dictionary=g.progression.snapshot()
    check(earned.values().reduce(func(a,b):return a+b,0)+g.special_removed==g.destroyed_count and not earned.has("tnt") and not earned.has("anvil") and not earned.has("workbench"),"physical removals reconcile with collectible ledger plus buffs")
    # Back while a finger is held cannot retarget the second contact to the
    # confirmation or resume action until the whole original cohort ended.
    var finish:Rect2=pause_rects[2]
    contact(finish.get_center(),0,true);await back(g);await tap(finish.get_center(),1);contact(finish.get_center(),0,false);await process_frame
    check(g.manual_paused and not g.end_confirm_open and pause_snapshot(g)==terminal,"held-cohort Back + multitouch cannot open/settle modal")
    await tap_rect(finish);check(g.end_confirm_open and paused and pause_snapshot(g)==terminal,"Finish opens confirmation without committing loot")
    if not g.end_confirm_open:await clean(g);return
    var canc:Rect2=f.confirm_action_rect("cancel",safe);var yes:Rect2=f.confirm_action_rect("finish",safe)
    action_group([canc,yes],"finish confirmation")
    await back(g);check(not g.end_confirm_open and g.manual_paused and pause_snapshot(g)==terminal,"Android Back cancels confirm, preserves pause/loot/health")
    await tap_rect(finish);await tap_rect(canc)
    check(not g.end_confirm_open and g.manual_paused and pause_snapshot(g)==terminal,"explicit Cancel returns to exact paused run; no phantom finish")
    await tap_rect(finish)
    if force_pending:g.progression._path="user://absent-stage55-test-dir/progress.json"
    await tap_rect(yes)
    if force_pending:
        check(g.mode==g.ENDED and g.progression.pending_save() and g.progression.active() and g.progression.snapshot()==recorded and g.progression.get_run_loot()==earned and f._loot()==earned,"actual failed persistence leaves terminal pending and uncredited exact tally")
        var pending_run:Dictionary=g.result_summary()
        check(not pending_run.get("saved",true) and pending_run.get("earned",{}).is_empty() and f._loot()==earned,"pending result separates actual uncommitted tally from saved earnings")
        for r in result_actions(g):check(not r.has_area(),"pending hides restart/workshop/menu hitbox")
        var retry:Rect2=f.result_action_rect("retry",safe);action_group([retry],"pending retry")
        await back(g);await tap(safe.position+Vector2(10,110))
        check(g.mode==g.ENDED and not g.menu_open and g.progression.pending_save() and g.progression.snapshot()==recorded and not g.open_workshop(),"Back, scrim, Workshop cannot escape pending save")
        await tap_rect(retry);check(g.progression.pending_save() and g.progression.snapshot()==recorded and g.progression.get_run_loot()==earned,"retry while storage unavailable cannot double-credit or reset")
        g.progression._path=path;await tap_rect(retry)
    result_assertions(g,original,depth,earned,"manual")
    check(int(g.terminal_effective.get("hp",-1))==terminal.hp and terminal.hp>0 and g.pick.freeze,"voluntary finish retains measured positive terminal HP and freezes body")
    var after:Dictionary=g.progression.snapshot()
    check(not g.progression.finish_run(depth+100,false,token) and not g.confirm_end_run() and not g.progression.record_block("stone",token) and g.progression.snapshot()==after,"stale/duplicate confirm, finish and record token cannot double-settle")
    var stable:Dictionary=g.progression.snapshot()
    await tap(safe.position+Vector2(10,110));check(g.mode==g.ENDED and g.progression.snapshot()==stable,"results scrim tap cannot accidentally restart")
    var actions:=result_actions(g)
    await tap_rect(actions[1]);check(g.workshop_open() and not g.progression.active(),"native result Workshop action")
    if g.workshop_open():await back(g)
    check(not g.workshop_open() and g.mode==g.ENDED and not g.menu_open and g.progression.snapshot()==stable,"result Workshop Back preserves result origin and committed ledger")
    # Test real next attempt; new seed at true surface, no new id until settled.
    await tap_rect(actions[0]);check(g.mode==g.READY and not g.menu_open and not g.tutorial_visible and not g.progression.active() and g.progression.snapshot()==stable,"Ещё раз prepares new shaft without reserve or first-run tip")
    check(g.layout_seed!=terminal.seed and g.depth_m()==0 and g.durability==g.max_durability,"next real attempt new seed at actual surface and fresh stamina")
    if run_natural:
        await tap(Vector2(240,480))
        var ticks:=0
        for i in range(36000):
            if g.mode==g.ENDED:break
            ticks=i+1;await physics_frame
        if check(g.mode==g.ENDED and g.durability==0,"next active throw actually depletes, no synthetic termination"):
            var natural_loot:Dictionary=g.progression.latest_loot
            result_assertions(g,stable,g.progression.latest_run.depth,natural_loot,"natural")
            check(natural_loot.values().reduce(func(a,b):return a+b,0)+g.special_removed==g.destroyed_count,"natural terminal exact actual ledger")
            await tap_rect(f.result_action_rect("menu",safe));check(g.menu_open and not g.progression.active(),"Menu button returns from result without losing progress")
        samples.append({"screen":str(size),"natural_ticks":ticks,"manual_depth":depth,"manual_loot":earned,"forced_pending":force_pending})
    else:
        await back(g);check(g.menu_open and not g.progression.active(),"Android Back from READY returns main menu")
        samples.append({"screen":str(size),"manual_depth":depth,"manual_loot":earned,"forced_pending":force_pending})
    check(Model.new(path).snapshot()==g.progression.snapshot(),"actual primary profile reloads exact settled ledger; no backup rollback")
    await clean(g)
func wide_ledger_and_migration()->void:
    tag="v3-migration-and-50-key-results";await resize(Vector2i(320,694),true)
    var fixture:="res://tests/stage55-r2-earned-v3.json";var path:="user://migration-v3.json";var bytes:=FileAccess.get_file_as_bytes(fixture)
    if not check(bytes.size()>0 and FileAccess.get_sha256(fixture)==R2_FIXTURE_SHA,"actual frozen R2-earned v3 fixture matches pinned SHA"):return
    var file:=FileAccess.open(path,FileAccess.WRITE);file.store_buffer(bytes);file.close()
    var expected:Dictionary=JSON.parse_string(bytes.get_string_from_utf8())
    # Exact expected numeric values from old raw JSON, not candidate migration.
    for field in ["version","last_run_id","attempt_serial"]:expected[field]=int(expected[field])
    for key in expected.resources:expected.resources[key]=int(expected.resources[key])
    for key in expected.tools:
        for rank in ["durability_rank","efficiency_rank"]:expected.tools[key][rank]=int(expected.tools[key][rank])
    for k in ["best_depth","completed_runs","gate_depths"]:
        for w in expected[k]:expected[k][w]=int(expected[k][w])
    var g=await add_scene(path,"user://migrated-feedback.json");var f=g.front
    if not await api_or_red(g):await clean(g);return
    check(expected.version==3,"source fixture v3")
    expected.version=17
    expected.unread_achievements={}
    expected.endless_last_attempt=0
    expected.base_levels={"forge":0,"storage":0,"lift":0,"repair":0}
    expected.tools.legendary={"owned":false,"durability_rank":0,"efficiency_rank":0}
    preload("res://tests/stage54b_legacy_fixtures.gd").expect_migrated_mastery(expected)
    expected.tool_records={}
    for id in expected.tools:expected.tool_records[id]=0
    expected.grandfathered.tools.legendary=false
    for field in ["worlds","world_completed"]:expected[field].temple=false
    expected.grandfathered.worlds.temple=false
    for field in ["gate_depths","completed_runs","best_depth"]:expected[field].temple=0
    expected.recent_layouts.temple=[]
    for field in ["worlds","world_completed"]:expected[field].endless=false
    expected.grandfathered.worlds.endless=false
    for field in ["gate_depths","completed_runs","best_depth"]:expected[field].endless=0
    expected.recent_layouts.endless=[]
    for mat in Model.Defs.TEMPLE_IDS:expected.resources[mat]=0
    expected.collection={"artifacts":{},"challenges":{"blocks":0,"tnt":0,"gold_ore":0,"diamond_ore":0,"claimed":{},"records":{"burst":0,"variety":0,"runes":0,"crystals":0,"legacy_blocks":0,"healthy":0}},"depth":0,"blocks":0,"tnt":0,"legacy_runs":expected.last_run_id,"seen":{}}
    for id in expected.resources:
        if id!="tnt" and expected.resources[id]>0:expected.collection.seen[id]=true
    check(expected.version==17 and expected.last_run_id>0 and expected.worlds.void and expected.selected_tool=="fire" and g.progression.snapshot()==expected and FileAccess.get_file_as_bytes(path)==bytes and g.progression.get_profile_notice().is_empty(),"launch loads prior actual v3 save byte-preservingly, retains owned tools/worlds/ranks/history/resources, no recovery")
    check(g.menu_open and not g.progression.active(),"existing players also open main menu without run reservation")
    await tap_rect(f.menu_action_rect("play",safe));check(g.mode==g.READY and not g.tutorial_visible and not g.progression.active(),"existing 0.5.13 players never see first-run tutorial")
    await tap(Vector2(240,480))
    if not check(g.mode==g.FALLING and g.progression.active(),"real next attempt begins on migrated profile"):await clean(g);return
    # Deliberate UI stress fixture only: ledger receives every collectible via
    # real public record_block transaction, not fake latest_loot assignment.
    var ids:Array=expected.resources.keys();ids.erase("tnt")
    for id in ids:check(g.progression.record_block(id,g.run_token),"50-key paging stress through real public model ledger "+id)
    await tap_rect(f.pause_rect(safe));await tap_rect(f.pause_action_rect("finish",safe));await tap_rect(f.confirm_action_rect("finish",safe))
    check(g.mode==g.ENDED and not g.progression.pending_save() and f._loot_items()==g.progression.get_resource_defs().keys().filter(func(k):return k!="tnt") and not f._loot_items().has("tnt") and f.loot_page_count()==7,"50 unique collectible materials, canonical compact seven-page rendering")
    var state:Dictionary=g.progression.snapshot();var loot:Dictionary=g.progression.latest_loot;var r:Dictionary=f.results_layout(safe)
    var summary:Dictionary=g.result_summary();var old_record:int=expected.best_depth.void
    check(summary.get("previous_best_depth",-1)==old_record and int(summary.get("depth",-1))<old_record and not summary.get("new_record",true) and f.result_record_lines()==["Рекорд: %d м"%old_record],"migrated earlier 79m record retained and not falsely announced as new record")
    var next:Dictionary=summary.get("next_goal",{})
    check(next.get("kind","")=="upgrade" and next.get("tool","")=="iron" and next.get("detail","")=="Прочность 0/6 · Эффективность 0/6 · Мастерство 0/6" and f.result_goal_lines()==[next.text,next.detail],"migrated missing mandatory Gold uses actual Iron upgrade prerequisite")
    if check(f.loot_page_count()==7,"actual full seven pages to exercise"):
        action_group([f.loot_page_button(-1,safe),f.loot_page_button(1,safe)],"results pager")
        for i in range(1,7):
            await tap_rect(f.loot_page_button(1,safe))
            check(f.loot_page==i and f.results_layout(safe)==r and g.progression.snapshot()==state and g.progression.latest_loot==loot,"page "+str(i+1)+" exact ledger, stable panel, no clipping after last short page")
        await tap_rect(f.loot_page_button(1,safe));check(f.loot_page==6,"next clamps on page seven")
        for i in range(5,-1,-1):
            await tap_rect(f.loot_page_button(-1,safe));check(f.loot_page==i,"native previous pager reaches page "+str(i+1))
        await tap_rect(f.loot_page_button(-1,safe));check(f.loot_page==0,"previous clamps on page one")
    # Fire running in Void is non-qualifying for Void's permanent goal.
    check(state.tools==expected.tools and state.worlds==expected.worlds and state.gate_depths==expected.gate_depths and state.grandfathered==expected.grandfathered and state.selected_tool==expected.selected_tool and state.selected_world==expected.selected_world and state.last_run_id==expected.last_run_id+1,"manual result on migrated nonqualifying tool cannot change permanent tier/world/gate history")
    exact_debits(expected,state,loot)
    check(Model.new(path).snapshot()==state,"migrated updated v3 profile persists faithfully after native manual finish")
    await clean(g)
func zero_loot()->void:
    tag="manual-zero-loot";await resize(Vector2i(480,1040),false)
    var path:="user://zero-loot.json";var g=await add_scene(path,"user://zero-loot-feedback.json");var f=g.front
    if not await api_or_red(g):await clean(g);return
    var original:Dictionary=g.progression.snapshot()
    await tap_rect(f.menu_action_rect("play",safe))
    await tap_rect(f.tutorial_action_rect("ack",safe))
    await tap_rect(f.pause_rect(safe))
    check(g.manual_paused and g.progression.active() and g.progression.get_run_loot().is_empty() and g.durability>0,"immediate voluntary finish is real positive-HP zero-loot run")
    var depth:int=expected_terminal_depth(g);await tap_rect(f.pause_action_rect("finish",safe));await tap_rect(f.confirm_action_rect("finish",safe))
    result_assertions(g,original,depth,{},"manual")
    check(f._loot_items().is_empty() and f.loot_page_count()==1 and g.progression.snapshot().resources==original.resources,"empty result never fabricates resource cell or reward")
    var before:Dictionary=g.progression.snapshot();await tap_rect(f.result_action_rect("menu",safe));check(g.menu_open and g.progression.snapshot()==before,"zero-loot result Menu retains completed attempt")
    await tap_rect(f.menu_action_rect("play",safe));check(not g.tutorial_visible and g.mode==g.READY and g.progression.snapshot()==before,"no repeated tutorial after first settled throw, even zero loot")
    await clean(g)
func durable_retry_after_reopen()->void:
    tag="durable-settlement-reopen";await resize(Vector2i(480,1040),false)
    var path:="user://native-recovery.json";var prefs:="user://native-recovery-settings.json"
    var g=await add_scene(path,prefs);var f=g.front
    if not await api_or_red(g):await clean(g);return
    var original:Dictionary=g.progression.snapshot()
    await tap_rect(f.menu_action_rect("play",safe));await tap_rect(f.tutorial_action_rect("ack",safe))
    for i in range(6000):
        if g.mode!=g.FALLING or (g.depth_m()>=3 and g.progression.get_run_loot().values().reduce(func(a,b):return a+b,0)>=4):break
        await physics_frame
    if not check(g.mode==g.FALLING and g.durability>0 and not g.progression.get_run_loot().is_empty(),"actual contact loot before interrupted durable settlement"):await clean(g);return
    await tap_rect(f.pause_rect(safe));var paused_run:=pause_snapshot(g);var expected_depth:int=expected_terminal_depth(g)
    # Block only the primary staging file after actual begin_run reserved the
    # attempt. Receipt in same directory can still persist before profile save.
    var barrier:=ProjectSettings.globalize_path(path+".tmp")
    check(DirAccess.make_dir_absolute(barrier)==OK,"isolated fault injection blocks profile tmp file only")
    await tap_rect(f.pause_action_rect("finish",safe));await tap_rect(f.confirm_action_rect("finish",safe))
    var receipt_path:=path+".settlement"
    check(g.mode==g.ENDED and g.progression.pending_save() and FileAccess.file_exists(receipt_path) and g.progression.snapshot()==paused_run.profile,"real failed primary write creates durable receipt but banks nothing")
    var receipt_bytes:=FileAccess.get_file_as_bytes(receipt_path);var receipt_sha:String=FileAccess.get_sha256(receipt_path);var exact_loot:Dictionary=paused_run.tally;var exact_depth:int=expected_depth
    var receipt:Dictionary=JSON.parse_string(receipt_bytes.get_string_from_utf8()) if not receipt_bytes.is_empty() else {}
    var stored_tally:Dictionary=receipt.get("tally",{}).duplicate(true);var valid_integer=true
    for id in stored_tally:
        var quantity=stored_tally[id]
        if typeof(quantity) not in [TYPE_INT,TYPE_FLOAT] or quantity!=floor(quantity) or quantity<1:valid_integer=false;break
        stored_tally[id]=int(quantity)
    check(valid_integer and stored_tally==exact_loot and int(receipt.get("pending",{}).get("depth",-1))==exact_depth and receipt.get("pending",{}).get("finish_reason","")=="manual","durable receipt carries exact real earned tally/depth/manual reason")
    await clean(g)
    # Reopen while storage still fails: old receipt must restore pending native
    # result, never the main menu or a fresh playable shaft.
    g=await add_scene(path,prefs);f=g.front
    check(not g.menu_open and g.mode==g.ENDED and g.progression.pending_save() and g.progression.get_run_loot()==exact_loot and g.progression.snapshot()==paused_run.profile and FileAccess.get_file_as_bytes(receipt_path)==receipt_bytes,"process reopen restores exact pending native result; no bank/receipt rewrite")
    check(DirAccess.remove_absolute(barrier)==OK,"restore isolated primary staging write availability")
    await tap_rect(f.result_action_rect("retry",safe))
    var state:Dictionary=g.progression.snapshot();var summary:Dictionary=g.result_summary()
    check(not g.progression.pending_save() and summary.get("saved",false) and summary.get("earned",{})==exact_loot and summary.get("depth",-1)==exact_depth and summary.get("finish_reason","")=="manual" and state.last_run_id==original.last_run_id+1 and not FileAccess.file_exists(receipt_path),"recovered native retry credits exact original result once and clears receipt")
    exact_debits(original,state,exact_loot)
    await clean(g)
    # Fault injection models a crash immediately after the atomic profile
    # rename and before receipt deletion: replay the unchanged receipt bytes,
    # never manufacture a different receipt or modify the committed profile.
    var stale:=FileAccess.open(receipt_path,FileAccess.WRITE);stale.store_buffer(receipt_bytes);stale.close()
    g=await add_scene(path,prefs)
    var recovered_summary:Dictionary=g.result_summary()
    check(not g.menu_open and g.mode==g.ENDED and not g.progression.pending_save() and g.progression.snapshot()==state and recovered_summary.get("earned",{})==exact_loot and recovered_summary.get("finish_reason","")=="manual" and recovered_summary.get("depth",-1)==exact_depth and not FileAccess.file_exists(receipt_path),"already committed receipt recovered once to actual result screen, zero duplicate credit")
    await clean(g)
    g=await add_scene(path,prefs)
    check(g.menu_open and not g.progression.pending_save() and g.progression.snapshot()==state and not g.progression.active(),"subsequent full reopen has exact already credited state, no replay")
    samples.append({"durable_reopen_depth":exact_depth,"durable_reopen_loot":exact_loot,"settled_run_id":state.last_run_id,"receipt_sha256":receipt_sha,"receipt_tally":stored_tally,"receipt_depth":receipt.get("pending",{}).get("depth",-1)})
    await clean(g)
func main()->void:
    await flow(Vector2i(480,1040),false,false,true)
    await flow(Vector2i(320,694),true,true,false)
    await flow(Vector2i(600,1067),false,false,false)
    await wide_ledger_and_migration()
    await zero_loot()
    await durable_retry_after_reopen()
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage55-native-flow.json",{"version":ProjectSettings.get_setting("application/config/version"),"godot":Engine.get_version_info().string,"checks":checks,"failures":failures,"samples":samples,"fixture_sha256":FileAccess.get_sha256("res://tests/stage55-r2-earned-v3.json")}):check(false,"write native flow report")
    print("Stage55 native flow independent: %d / %d checks passed"%[checks-failures.size(),checks]);quit(0 if failures.is_empty() else 1)
