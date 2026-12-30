extends SceneTree
var total:=0
var failed:=0
func check(ok:bool,what:String)->void:
    total+=1
    if not ok: failed+=1;push_error(what)
func _initialize()->void:call_deferred("_main")
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(480,1040)
    var game=load("res://game.tscn").instantiate();game.start_in_menu=false
    game.progress_path=""
    root.add_child(game);await process_frame
    var f=game.front
    var safe:=Rect2(0,0,480,1040)
    check(f.has_method("settings_visual_rect") and f.has_method("workshop_visual_rect") and f.has_method("ready_hint_caption"),"approved native READY presentation API")
    if f.has_method("settings_visual_rect"):
        check(f.settings_visual_rect(safe)==Rect2(403,20,58,56) and f.settings_rect(safe)==Rect2(396,12,72,72),"exact B gear visible vs 72px hit")
        check(f.workshop_visual_rect(safe)==Rect2(150,843,180,53) and f.workshop_rect(safe)==Rect2(146,830,188,72),"exact B Workshop visual and expanded 72px hit")
        check(f.ready_hint_caption()=="Коснись экрана" and game.tap_target(Vector2(240,940))=="play","exact B noninteractive hint; tap anywhere remains")
        check(not f.profile_notice_rect(safe).intersects(f.settings_rect(safe)),"conditional profile notice never overlaps gear hit")
        check(game.tap_target(f.settings_rect(safe).get_center())=="settings" and game.tap_target(f.workshop_rect(safe).get_center())=="workshop","actual native Ready control destinations")
        check(game.open_settings(),"actual settings entry")
        var modal=game.settings
        check(modal.get_control("panel").get_global_rect()==Rect2(45,277,390,486),"exact current volume modal panel")
        check(modal.get_control("sound").get_global_rect()==Rect2(64,322,168,98) and modal.get_control("vibration").get_global_rect()==Rect2(248,322,168,98),"entire sound and vibration tiles are actual separate touch controls")
        check(modal.get_control("close").get_global_rect()==Rect2(100,682,280,72) and modal.get_control("close_visual").get_global_rect()==Rect2(100,689,280,58),"Done visual exact and minimum 72px logical hit")
        check(modal.get_control("sound_status").get_global_rect()==Rect2(80,366,136,42) and modal.get_control("vibration_status").get_global_rect()==Rect2(264,366,136,42),"actual independent state skins and positions")
        # The approved volume rows postdate R053. Pin their actual global
        # geometry too; each plus/minus pair must remain independently hit.
        for i in 3:
            var channel:String=["music","ambience","effects"][i]
            var y:=430.0+77.0*i
            var down:Rect2=modal.get_control(channel+"_down").get_global_rect()
            var up:Rect2=modal.get_control(channel+"_up").get_global_rect()
            check(down==Rect2(207,y,68,72) and up==Rect2(352,y,68,72),"exact independent volume targets "+channel)
            check(not down.intersects(up) and modal.get_control("panel").get_global_rect().encloses(down) and modal.get_control("panel").get_global_rect().encloses(up),"volume pair fits modal "+channel)
        game.close_settings()
        game.mode=game.ENDED
        var result_hit:Rect2=f.workshop_rect(safe);var visual:Rect2=f.workshop_visual_rect(safe)
        check(result_hit==f.result_action_rect("workshop",safe) and f.end_panel(safe).encloses(result_hit) and result_hit.encloses(visual) and result_hit.size.y>=72,"ENDED approved Workshop actual hit/visual inside compact result footer")
        check(game.tap_target(f.workshop_rect(safe).get_center())=="workshop" and game.tap_target(f.result_action_rect("restart",safe).get_center()) in ["result_restart","restart"],"ENDED distinct Workshop and New run")
        game.mode=game.READY
        root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
        root.content_scale_size=Vector2i(480,1040)
        root.size=Vector2i(320,694)
        await process_frame
        game.mobile.safe_area=Rect2(24,60,432,920)
        check(game.open_settings(),"actual compact settings entry")
        for key in ["sound","vibration","close"]:
            var r:Rect2=game.settings.get_control(key).get_global_rect()
            var px:Vector2=r.size*Vector2(root.size)/game.settings.get_viewport_rect().size
            check(px.x>=47.99 and px.y>=47.99 and game.mobile.safe_area.encloses(r),"320dp actual safe modal target "+key)
        game.close_settings()
    check(ProjectSettings.get_setting("application/config/version")=="0.5.35","release version 0.5.35")
    print("R053 approved designs %d/%d"%[total-failed,total])
    game.sfx.stop_all();game.feedback.set_active(false)
    game.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    quit(1 if failed>0 else 0)
