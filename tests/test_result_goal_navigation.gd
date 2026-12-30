extends SceneTree
## Exact 3e01cfe native game input and legal settled-run navigation.
## Synthetic bank/profile preparation is test-only; every result shown below
## comes from actual scene physics + manual settling, never a forged ENDED.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",msg)
func _initialize()->void:_main.call_deferred()
func capture(name:String)->void:
    if not "--capture" in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":return
    await process_frame;await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    var dir:=ProjectSettings.globalize_path("user://result-goal-captures")
    DirAccess.make_dir_recursive_absolute(dir)
    ck(image!=null and not image.is_empty() and image.save_png(dir+"/"+name+".png")==OK,"actual render screenshot "+name)

func tap(pos:Vector2,index:int=0)->void:
    for down in [true,false]:
        var e:=InputEventScreenTouch.new();e.position=pos;e.index=index;e.pressed=down;root.push_input(e,true)
func center(ui,key:String)->Vector2:
    var c:Control=ui.get_control(key)
    return c.get_global_transform_with_canvas()*(c.size*.5)
func gd(g)->Dictionary:
    return g.progression.result_guidance() if g.progression.has_method("result_guidance") else {}
func setup_game():
    var game=load("res://game.tscn").instantiate();game.progress_path="";game.feedback_path="";root.add_child(game)
    await process_frame;game.workshop.animate_tabs=false
    return game
func remove_game(g)->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(60);await process_frame
func settled(g,endless:=false)->bool:
    g.reset_run()
    var safe:Rect2=g.mobile.safe_area
    tap(g.front.menu_action_rect("endless" if endless else "play",safe).get_center());await process_frame
    if g.menu_open:return false
    var play:Vector2=g.front.tutorial_action_rect("ack",safe).get_center() if g.tutorial_visible else Vector2(240,600)
    tap(play);await physics_frame
    for n in 180:await physics_frame
    if g.mode!=g.FALLING:return false
    g.pause_run();g.request_end_run();g.confirm_end_run();await process_frame
    return g.mode==g.ENDED and g.result_summary().saved and not g.progression.active()
func hit(g,kind:String)->Rect2:return g.front.result_action_rect(kind,g.mobile.safe_area)
func layout_guard(g,expected:Array,primary:String,label:String)->void:
    expected=expected.duplicate();expected.append("collection")
    for safe in [Rect2(0,0,480,1040),Rect2(24,60,432,920),Rect2(9,110,462,820)]:
        var r:Dictionary=g.front.results_layout(safe);var hits:Array[Rect2]=[]
        for k in expected:
            var h:Rect2=g.front.result_action_rect(k,safe);var c:Dictionary=g.front.result_footer_content(k,safe)
            ck(h.has_area() and safe.grow(.5).encloses(h) and r.panel.grow(.5).encloses(h),label+" safe hit "+k)
            # Primary remains broad; all secondary controls have independent targets.
            if k==primary:ck(h.size.x>=r.panel.size.x*.85,label+" wide primary "+k)
            elif k=="menu":ck(h.size.x>=r.panel.size.x*.85,label+" distinct full width Menu")
            for previous in hits:ck(not h.intersects(previous),label+" disjoint "+k)
            hits.append(h)
            if safe==Rect2(24,60,432,920):
                var px:=h.size*Vector2(320,694)/Vector2(480,1040)
                ck(px.x>=47.99 and px.y>=47.99,label+" 320dp inset target "+k)
            if not c.is_empty():ck(c.visual.grow(.5).encloses(c.text_rect) and (not c.icon.has_area() or not c.icon.intersects(c.text_rect)),label+" visual content "+k)
        var menu:Rect2=g.front.result_action_rect("menu",safe)
        for k in expected:
            if k!="menu":ck(g.front.result_action_rect(k,safe).end.y<menu.position.y,label+" menu after "+k)
        for k in ["workshop","claim","restart","base","collection","menu","retry"]:
            if k not in expected:ck(not g.front.result_action_rect(k,safe).has_area(),label+" absent "+k)
func fund(p,cost:Dictionary)->void:
    for id in cost:p._state.resources[id]=cost[id]
func echo_fixture(p)->bool:
    var d:Dictionary=F.historical_all(p);d.seed_salt="a751eeb978994af38399b38184b13294"
    for id in p.Artifacts.ITEMS:
        var a:Dictionary=p.Artifacts.ITEMS[id]
        d.collection.seen[a.block]=true;d.collection.artifacts[id]={"attempts":1,"depth":a.min}
    d.collection.blocks=100;d.worlds.temple=true;d.tools.void.durability_rank=6;d.tools.void.efficiency_rank=6;d.tools.void.mastery_rank=6
    for id in p.Defs.TOOLS.legendary.recipe:d.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
    p._state=d
    return p.craft("legendary") and p.equip("legendary")
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=Vector2i(480,1040);await process_frame
    # 1. No purchase/claim, fresh first real result remains replay first.
    var g=await setup_game();var p=g.progression
    ck(await settled(g),"actual fresh manually settled result")
    layout_guard(g,["restart","workshop","menu"],"restart","shortage");await capture("01-shortage-result")
    if hit(g,"workshop").has_area():
        var before:Dictionary=p.snapshot();tap(hit(g,"workshop").get_center());await process_frame
        ck(g.workshop_open() and g.workshop.active_tab=="upgrades" and g.workshop.highlighted_tool=="wood", "shortage secondary Workshop deep-links exact wood upgrades")
        g.mobile.handle_back_request(false);await process_frame
        ck(g.mode==g.ENDED and p.snapshot()==before,"Workshop Back preserves result and profile")
    await remove_game(g)
    # 2. Affordability: actual upgrade CTA primary, opens correct two-branch card with focus;
    # navigation by itself does not spend, explicit native tap spends precisely once.
    g=await setup_game();p=g.progression;fund(p,p.get_upgrade_cost("wood","durability"));ck(await settled(g),"actual funded upgrade result")
    ck(p.can_upgrade("wood","durability"),"fixture truly affordable")
    layout_guard(g,["workshop","restart","menu"],"workshop","upgrade");await capture("02-ready-upgrade-result")
    ck(g.front.result_footer_content("workshop",g.mobile.safe_area).get("caption","").begins_with("Улучшить"),"ready primary explicitly says improve")
    var before:Dictionary=p.snapshot();var cost:Dictionary=p.get_upgrade_cost("wood","durability")
    tap(hit(g,"workshop").get_center());await process_frame
    ck(g.workshop_open() and g.workshop.active_tab=="upgrades" and g.workshop.highlighted_tool=="wood" and p.snapshot()==before,"exact target opens without automatic spend");await capture("03-exact-upgrade-target")
    if is_instance_valid(g.workshop.get_control("upgrade_durability")):
        tap(center(g.workshop,"upgrade_durability"));await process_frame
        ck(p.snapshot().tools.wood.durability_rank==1,"one real explicit upgrade")
        for id in cost:ck(p.snapshot().resources[id]==before.resources[id]-cost[id],"exact debit "+id)
    g.mobile.handle_back_request(false);await process_frame;ck(g.mode==g.ENDED and not g.workshop_open(),"after purchase return to same settled result")
    await remove_game(g)
    # 3. Craft prerequisite satisfied; correct different highlighted tool (not equipped Wood).
    g=await setup_game();p=g.progression;F.max_existing(p,"wood");fund(p,p.get_tool_defs().stone.recipe);ck(await settled(g),"actual funded craft result")
    ck(p.can_craft("stone"),"fixture truly craftable")
    layout_guard(g,["workshop","restart","menu"],"workshop","craft");await capture("04-ready-craft-result")
    ck(g.front.result_footer_content("workshop",g.mobile.safe_area).get("caption","").begins_with("Создать"),"ready primary explicitly says craft")
    before=p.snapshot();tap(hit(g,"workshop").get_center());await process_frame
    ck(g.workshop_open() and g.workshop.active_tab=="craft" and g.workshop.highlighted_tool=="stone" and not p.snapshot().tools.stone.owned and p.snapshot()==before,"exact recipe target no autocraft or equip");await capture("05-exact-craft-target")
    if g.workshop.highlighted_tool=="stone" and is_instance_valid(g.workshop.get_control("craft_action")):
        tap(center(g.workshop,"craft_action"));await process_frame
        ck(p.snapshot().tools.stone.owned and p.snapshot().selected_tool=="wood","explicit craft still separate equip")
    await remove_game(g)
    # 4. Trial earned by a prior real model settlement; current real physics result
    # opens correct page and never claims merely by navigating. Back returns result.
    g=await setup_game();p=g.progression
    var run:Dictionary=p.begin_run();ck(p.record_block("stone",run.token) and p.finish_run(50,false,run.token),"real prior depth trial milestone with tiny breaker progress")
    ck(await settled(g),"actual subsequent fresh result")
    ck(p.Challenges.available(p.snapshot(),"depth") and not p.can_upgrade("wood","durability") and not p.can_upgrade("wood","efficiency"),"only claim ready")
    layout_guard(g,["claim","restart","workshop","menu"],"claim","trial");await capture("06-ready-trial-result")
    before=p.snapshot();var last:Dictionary=p.latest_run.duplicate(true)
    if hit(g,"claim").has_area():
        tap(hit(g,"claim").get_center());await process_frame
        var c=g.front.collection
        ck(c.opened and c.tab==3 and c._hits().has("claim_depth") and p.snapshot()==before and g.mode==g.ENDED,"direct exact trial page no auto-claim");await capture("07-exact-trial-page")
        if c.opened and c._hits().has("claim_depth"):
            tap(c.fit(g.mobile.safe_area)*c._hits().claim_depth.get_center());await process_frame
            ck(p.snapshot().collection.challenges.claimed.has("depth") and p.snapshot().resources.stone==before.resources.stone+15,"one explicit reward credit")
        g.mobile.handle_back_request(false);await process_frame
        ck(not c.opened and g.mode==g.ENDED and not g.menu_open and p.latest_run==last and not hit(g,"claim").has_area(),"Back same result no duplicate claim CTA")
    await remove_game(g)
    # 5. Endless base goal, exact module and every resource. Storage only affordable;
    # manually grant bank as fixture, but open and buy with actual viewport events.
    g=await setup_game();p=g.progression;ck(echo_fixture(p),"legal synthetic late fixture Echo")
    fund(p,p.base_next_cost("storage"));ck(await settled(g,true),"actual Endless settled result")
    ck(p.base_can_upgrade("storage"),"storage affordable")
    var guide:Dictionary=gd(g)
    ck(guide.get("base",{}).get("module","")=="storage", "deterministic affordable base target")
    layout_guard(g,["base","restart","menu"],"base","ready base");await capture("08-ready-base-result")
    before=p.snapshot();last=p.latest_run.duplicate(true)
    if hit(g,"base").has_area():
        tap(hit(g,"base").get_center());await process_frame
        ck(g.base_open() and g.front.base_view.selected=="storage" and p.snapshot()==before and g.mode==g.READY and g.menu_open,"direct selected Base module no auto-spend");await capture("09-exact-base-module")
        if g.base_open():
            tap(g.front.base_view.action_rect("base_upgrade",g.mobile.safe_area).get_center());await process_frame
            ck(p.base_levels().storage==1,"one explicit real module purchase")
            g.mobile.handle_back_request(false);await process_frame
            ck(not g.base_open() and g.mode==g.READY and g.menu_open and p.latest_run==last,"Base Back returns approved main menu, no duplicate settlement")
    await remove_game(g)
    # 6. Five-resource high rank base shortage: exact rows include actual credited
    # gain, authoritative bank/deficit; other max modules excluded, no schema writes.
    g=await setup_game();p=g.progression;ck(echo_fixture(p),"legal synthetic late fixture 5 chips")
    p._state.base_levels={"forge":6,"storage":10,"lift":10,"repair":10}
    ck(await settled(g,true),"actual high-rank Endless result")
    guide=gd(g);var base:Dictionary=guide.get("base",{})
    ck(base.get("module","")=="forge" and base.get("rows",[]).size()==5,"exact five-resource goal not capped/truncated")
    var bank:Dictionary=p.snapshot().resources;var price:Dictionary=p.base_next_cost("forge")
    for row in base.get("rows",[]):
        ck(row.need==price[row.id] and row.have==mini(bank[row.id],row.need) and row.missing==maxi(0,row.need-bank[row.id]) and row.earned==int(p.latest_run.earned.get(row.id,0)),"actual bank/need/credit/missing "+row.id)
    layout_guard(g,["restart","base","menu"],"restart","shortage base");await capture("10-base-five-materials-shortage")
    before=p.snapshot();if hit(g,"base").has_area():
        tap(hit(g,"base").get_center());await process_frame
        ck(g.base_open() and g.front.base_view.selected=="forge" and p.snapshot()==before,"shortage secondary base CTA exact module")
    await remove_game(g)
    # 7. Both a rank and a trial are ready: progression gets the main action,
    # and returning after an explicit rank purchase promotes the remaining trial.
    g=await setup_game();p=g.progression
    run=p.begin_run();ck(p.record_block("stone",run.token) and p.finish_run(50,false,run.token),"prior trial milestone")
    fund(p,p.get_upgrade_cost("wood","durability"));ck(await settled(g),"actual dual-ready result")
    ck(gd(g).get("primary","")=="workshop" and gd(g).get("trial",{}).get("id","")=="depth","next progression wins deterministic ready tie")
    tap(hit(g,"workshop").get_center());await process_frame
    if is_instance_valid(g.workshop.get_control("upgrade_durability")):
        tap(center(g.workshop,"upgrade_durability"));await process_frame
    g.mobile.handle_back_request(false);await process_frame
    ck(gd(g).get("primary","")=="claim" and hit(g,"claim").has_area() and not p.snapshot().collection.challenges.claimed.has("depth"),"next ready reward promoted after purchase without auto-claim")
    await remove_game(g)
    # 8. Completed base yields record-only result; no nonexistent upgrade CTA.
    g=await setup_game();p=g.progression;ck(echo_fixture(p),"legal synthetic max base")
    p._state.base_levels={"forge":10,"storage":10,"lift":10,"repair":10}
    ck(await settled(g,true),"actual max base Endless result")
    ck(gd(g).get("base",{}).is_empty() and hit(g,"base").has_area() and g.front.result_goal_lines().is_empty(),"completed base never invents next upgrade, still inspect/exchange at Base")
    layout_guard(g,["restart","base","menu"],"restart","max base")
    before=p.snapshot();tap(hit(g,"base").get_center());await process_frame
    ck(g.base_open() and g.menu_open and g.mode==g.READY and p.snapshot()==before,"max base approved direct button remains functional")
    await remove_game(g)
    print("Result goal navigation ",checks-bad,"/",checks);quit(1 if bad else 0)
