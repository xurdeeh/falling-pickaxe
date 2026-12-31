extends SceneTree
# View-only fixtures; no save files or production test hooks.
const Menu:=preload("res://scripts/main_menu_ui.gd")
const Workshop:=preload("res://scripts/workshop.gd")
const Fixtures:=preload("res://tests/stage54b_legacy_fixtures.gd")
const AREAS:=[Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(5,130,470,800),Rect2(55,160,370,700)]
var checks:=0
var failures:=0
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:failures+=1;push_error(msg)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    var p=g.progression
    var f=g.front
    for safe:Rect2 in AREAS:
        var fresh:Dictionary=f.main_menu_layout(safe)
        check(fresh.hits==Menu.layout(safe).hits,"ordinary menu geometry untouched")
        check(not fresh.hits.has("endless") and not f.menu_action_rect("endless",safe).has_area(),"hidden/hitless before craft")
        check(f.menu_button_content("endless",safe).is_empty(),"no premature record/title")
    p._state.tools.legendary.owned=true
    p._state.worlds.endless=true
    p._state.best_depth.endless=638
    for safe:Rect2 in AREAS:
        var content:Dictionary=f.menu_button_content("endless",safe)
        var real_hit:Rect2=f.menu_action_rect("endless",safe)
        var items:Dictionary=f.main_menu_layout(safe).hits
        check(items.has("endless") and real_hit.has_area(),"post-craft mode entry")
        if not content.is_empty():
            check(content.caption=="Бездонная шахта" and content.record=="Рекорд: 638 м","approved title and real local record")
            check(safe.encloses(real_hit) and real_hit.size.y>=71.9 and real_hit==items.endless,"safe tappable hit")
            check(content.visual.encloses(content.icon) and content.visual.encloses(content.text_rect) and content.visual.encloses(content.record_rect),"all text and icon contained")
            check(not content.text_rect.intersects(content.record_rect) and not content.icon.intersects(content.text_rect) and not content.icon.intersects(content.record_rect),"mode text rows and icon disjoint")
            check(real_hit.end.y<items.play.position.y,"mode entry above regular play")
            check(not f.menu_notice_rect(safe).intersects(real_hit),"not on top of a potential profile message")
        for id:String in ["play","settings","workshop","collection"]:
            check(not real_hit.intersects(items[id]),"mode entry separate from "+id)
    check(Workshop.WORLD_IDS==["ordinary","fire","void","temple"],"dedicated menu mode never becomes a workshop world")
    p._state.best_depth.endless=p.MAX_DEPTH
    for tight in [Rect2(60,185,360,600),Rect2(70,260,340,520),Rect2(80,295,320,450)]:
        var ui:Dictionary=f.menu_button_content("endless",tight)
        check(ui.has("record") and ui.record=="Рекорд: 1 000 000 000 м" and p.MAX_DEPTH==1000000000,"uncropped maximum record text")
        if not ui.has("record"):continue
        check(ui.font_size>=15 and ui.record_size>=11,"title and secondary line stay readable even with deep insets")
        check(tight.encloses(ui.hit) and ui.visual.encloses(ui.record_rect) and ui.visual.encloses(ui.text_rect),"max record fits narrow screen")
        check(ui.hit.size.y>=72 and not ui.hit.intersects(f.menu_action_rect("play",tight)),"tight mode hit never crosses Play")
    g.active_world="endless"
    for safe:Rect2 in AREAS:
        var h:Dictionary=f.depth_layout(safe,104,638)
        check(h.get("mode_title","")=="БЕЗДОННАЯ" and h.depth==104 and h.best==638,"independent mode HUD")
        check(safe.encloses(h.card) and not f.pause_rect(safe).intersects(h.card),"HUD not over controls")
    # Base shortage fixture after the existing depth trial was already claimed.
    p._state.collection.challenges.claimed["depth"]=true
    p._state.collection.challenges.claimed["abyss"]=true
    p.latest_run={"saved":true,"world":"endless","depth":712,"previous_best_depth":638,"new_record":true,"finish_reason":"manual","earned":{"stone":4}}
    check(f.result_title()=="Бездонная шахта","mode result identified")
    check(f.result_goal_lines()==["База: Кузница","Ранг 0 → 1"] and f.results_layout(AREAS[0]).progress.is_empty(),"only a concrete base goal, not campaign progression")
    check(f.result_record_lines()==["Новый рекорд!","Предыдущий: 638 м"],"record against own previous")
    check(f._loot().get("stone")==4,"real loot is visible")
    for safe:Rect2 in AREAS:
        var restart:Rect2=f.result_action_rect("restart",safe)
        var menu:Rect2=f.result_action_rect("menu",safe)
        var base:Rect2=f.result_action_rect("base",safe)
        check(safe.encloses(menu) and safe.encloses(restart) and restart.size.x>250 and restart.end.y<=menu.position.y and restart.end.y<=base.position.y,"restart above secondary actions")
        var collector:Rect2=f.result_action_rect("collection",safe)
        check(base.has_area() and safe.encloses(base) and safe.encloses(collector) and base.end.x<=collector.position.x and base.size==collector.size and menu.position.y>collector.end.y and menu.size.x==restart.size.x,"separate base/collection row and full menu")
        var button:Dictionary=f.result_footer_content("base",safe)
        check(button.get("caption")=="На базу" and base.grow(.01).encloses(button.visual) and not button.icon.intersects(button.text_rect),"base label and icon fit")
        check(not f.result_action_rect("workshop",safe).has_area() and not f.result_action_rect("claim",safe).has_area() and f.result_footer_content("menu",safe).caption=="В меню","no campaign Workshop or invisible claim")
    check(ResourceLoader.exists("res://assets/background_endless.png"),"approved dedicated backdrop")
    if ResourceLoader.exists("res://assets/background_endless.png") and g.back.has_method("endless_source"):
        g.bg_tex=load("res://assets/background_endless.png")
        var tex:Vector2=g.bg_tex.get_size()
        check(tex==Vector2(887,1774),"approved native HD portrait; no UI or borders burned in")
        for camera_y in [-315.0,0.0,1000.0,15000.0,100000000.0]:
            var src:Rect2=g.back.endless_source(tex,camera_y)
            check(Rect2(Vector2.ZERO,tex).encloses(src) and is_equal_approx(src.size.aspect(),480.0/1040.0),"distortion-free bounded parallax")
        g.deepest_y=0;g.back.update_depth()
        var at_surface:Color=g.back.modulate
        g.deepest_y=(g.RunLayout.SURFACE_ROW+320)*g.CELL
        g.back.update_depth()
        check(g.back.modulate.v<at_surface.v and g.back.modulate.v>=.45 and g.self_modulate==Color.WHITE,"only background dims with depth")
        check(g.back.sheet==null,"don't accidentally load a campaign atlas")
        g.active_world="ordinary";g.back.update_depth()
        check(g.back.sheet!=null and g.back.modulate==Color.WHITE,"returning restores ordinary rendering")
    else:check(false,"native bottomless renderer")
    await _dispose(g)
    await _pending_run_flow()
    print("Bottomless UI: ",checks-failures,"/",checks)
    quit(1 if failures else 0)

func _pending_run_flow()->void:
    # Real mode/settlement with a valid synthetic endgame starting profile.
    # Trigger a storage failure AFTER the run starts. No persistent user data.
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    # These are rendering/settlement assertions, not foley tests. Do not
    # queue a one-shot tap voice just before the standalone process exits.
    g.sfx.set_enabled(false)
    g.feedback.set_preferences(false,false)
    var p=g.progression
    var state:Dictionary=Fixtures.historical_all(p)
    for id in p.Artifacts.ITEMS:
        var item:Dictionary=p.Artifacts.ITEMS[id]
        state.collection.seen[item.block]=true
        state.collection.artifacts[id]={"attempts":1,"depth":item.min}
    state.collection.blocks=100
    state.worlds.temple=true
    state.tools.void.durability_rank=6;state.tools.void.efficiency_rank=6;state.tools.void.mastery_rank=6
    for id in p.Defs.TOOLS.legendary.recipe:state.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
    p._state=state
    check(p.craft("legendary") and p.equip("legendary") and g.menu_endless(),"legitimate unlock can enter mode")
    g.drop()
    if g.mode!=g.FALLING:
        check(false,"real mixed run starts");await _dispose(g);return
    for i in 150:await physics_frame
    check(g.pause_run(),"pause actual mixed run")
    var frozen:=[g.pick.position,g.pick.rotation,g._health_units(),g.depth_m(),g.run_best_m,g.active_run_seconds,g.back.modulate]
    for i in 5:await process_frame
    check(frozen==[g.pick.position,g.pick.rotation,g._health_units(),g.depth_m(),g.run_best_m,g.active_run_seconds,g.back.modulate],"world, HUD, HP and lighting freeze together")
    check(g.request_end_run(),"manual finish confirmation")
    var before:Dictionary=p.snapshot()
    p._path="user://missing-bottomless-test-folder/progress.json"
    check(g.confirm_end_run() and g.mode==g.ENDED and p.pending_save(),"failure holds terminal mode")
    var summary:Dictionary=g.result_summary()
    check(not summary.saved and summary.world=="endless" and g.front.result_title()=="Бездонная шахта","pending result belongs to this mode")
    check(g.front.result_record_lines().is_empty() and g.front.result_goal_lines().is_empty() and p.snapshot()==before,"no uncommitted record/rewards advertised")
    for area:Rect2 in AREAS:
        var retry:Dictionary=g.front.result_footer_content("retry",area)
        check(not retry.is_empty() and retry.caption=="Повторить сохранение" and area.encloses(retry.visual),"only retry is actionable on pending result")
        for id:String in ["restart","workshop","menu","base","claim"]:
            check(not g.front.result_action_rect(id,area).has_area(),"pending forbids "+id)
    check(not g.open_result_base() and not g.open_main_menu() and not g.menu_endless(),"pending cannot escape to fresh run")
    p._path=""
    check(g.retry_run_save() and not p.pending_save() and g.result_summary().saved and g.result_summary().world=="endless","retry settles actual run once")
    check(p.snapshot().best_depth.ordinary==before.best_depth.ordinary and p.snapshot().last_run_id==before.last_run_id+1,"record remains separate after retry")
    await _dispose(g)

func _dispose(g:Node)->void:
    g.sfx.stop_all()
    g.feedback.set_active(false)
    g.queue_free()
    await process_frame
    # A --fixed-fps headless engine may outrun the audio mix thread. Use the
    # same short drain as the existing scene-level suites.
    OS.delay_msec(150)
    await process_frame
