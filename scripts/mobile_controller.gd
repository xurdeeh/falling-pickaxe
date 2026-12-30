extends Node
const Gesture := preload("res://scripts/tap_gesture.gd")
const Layout := preload("res://scripts/mobile_layout.gd")
var game
var gesture:=Gesture.new()
var app_paused:=false
var focus_lost:=false
## Pending OS foreground transition from an interrupted live run; never a
## tap-anywhere resume. Once foreground is complete the ordinary pause remains.
var resume_required:=false
var safe_area:Rect2=Layout.LOGICAL
var presentation_bounds:Rect2=Layout.LOGICAL
var min_hit:=72.0
var ui_expanded:=false
var safe_check_elapsed:=0.0
var down_mode:=-1
var down_resuming:=false
var down_manual_paused:=false
var down_menu_open:=false
var down_base_open:=false
var down_end_confirm_open:=false
var down_target: String="play"

func _ready() -> void:
    # Input and lifecycle hooks must continue to work while the physics tree is paused.
    process_mode = Node.PROCESS_MODE_ALWAYS
    get_tree().root.size_changed.connect(_on_window_size_changed)
    refresh_safe_area()
    if inactive():
        get_tree().paused=true
        if is_instance_valid(game.feedback):game.feedback.set_active(false)

func quarantine_dialog_contacts(held:Dictionary)->void:
    var fingers:Dictionary=held.get("fingers",{})
    for id in fingers:gesture.fingers[id]=true
    if bool(held.get("mouse_down",false)):gesture.mouse_down=true
    gesture.invalidate_active()

func handle_back_request(quit_if_unhandled:bool=true)->bool:
    if not is_instance_valid(game) or inactive():return false
    if game.has_method("update_modal_back") and game.update_modal_back():return true
    if game.settings_open():
        game.close_settings()
        return true
    if game.workshop_open():
        game.close_workshop()
        return true
    if game.end_confirm_open:
        game.cancel_end_run()
        return true
    if game.manual_paused or resume_required:
        # Only explicit Continue resumes a manual pause; confirm Back only
        # cancels the confirmation and preserves the exact running state.
        gesture.invalidate_active()
        return true
    if game.mode==game.FALLING:
        game.pause_run()
        return true
    if game.base_open():
        game.base_action("base_back")
        return true
    if game.front.collection.opened:
        _collection_action("back")
        return true
    if not game.menu_open:
        if not game.progression.pending_save():game.open_main_menu()
        return true
    # Android Back on the actual main menu may leave the app, never a run.
    if quit_if_unhandled and OS.get_name()=="Android":get_tree().quit()
    return false

func _notification(what:int) -> void:
    if what==NOTIFICATION_WM_GO_BACK_REQUEST:
        if is_node_ready():handle_back_request()
        return
    var was_inactive:=inactive()
    match what:
        NOTIFICATION_APPLICATION_PAUSED:
            app_paused=true
        NOTIFICATION_APPLICATION_RESUMED:
            app_paused=false
        NOTIFICATION_APPLICATION_FOCUS_OUT:
            focus_lost=true
        NOTIFICATION_APPLICATION_FOCUS_IN:
            focus_lost=false
        _:
            return
    if not is_node_ready() or not is_instance_valid(game) or not is_instance_valid(game.pick):
        return
    # OS background/focus loss abandons native contact sequences. A duplicate
    # active notification only invalidates a gesture; keep the held ids.
    if was_inactive or inactive():
        gesture.cancel()
    else:
        gesture.invalidate_active()
    if inactive() and not was_inactive and game.mode==game.FALLING and game.has_method("save_checkpoint"):
        game.save_checkpoint()
    if inactive() and game.mode==game.FALLING and not game.manual_paused:
        resume_required=true
        game._enter_run_pause(false)
    elif inactive() and is_instance_valid(game.sfx):
        game.sfx.stop_all()
    if not inactive():resume_required=false
    get_tree().paused=inactive() or resume_required or game.manual_paused
    game.sync_run_speed()
    if is_instance_valid(game.feedback):game.feedback.set_active(not inactive() and not resume_required)
    refresh_safe_area()
    game.front.queue_redraw()

func inactive() -> bool:
    return app_paused or focus_lost

func _process(delta:float) -> void:
    # Enter the real menu only after all synchronous navigation has completed
    # (e.g. result -> Base). Leaving is synchronous in refresh_safe_area.
    if is_instance_valid(game) and game.has_method("_sync_update_menu"):game._sync_update_menu()
    if is_instance_valid(game) and game.manual_paused and not inactive() and not resume_required and get_tree().paused:
        game.feedback.advance_paused_ui(delta)
    # Android transient navigation bars/cutouts may change without size_changed.
    if OS.get_name()=="Android" and not inactive():
        safe_check_elapsed+=delta
        if safe_check_elapsed>=0.5:
            safe_check_elapsed=0
            refresh_safe_area()

func _on_window_size_changed()->void:
    # CANVAS_ITEMS may change the physical-to-logical pointer transform even
    # when the logical safe rect compares equal. Retain the held cohort.
    gesture.invalidate_active()
    refresh_safe_area()

func _physical_metrics()->Dictionary:
    if OS.get_name()!="Android":return {}
    var screen:=DisplayServer.window_get_current_screen()
    var window_pos:=DisplayServer.window_get_position()-DisplayServer.screen_get_position(screen)
    var window_size:=DisplayServer.window_get_size()
    return {"window":Rect2(window_pos,window_size),"safe":Rect2(DisplayServer.get_display_safe_area(screen)),"density":maxf(1.0,float(DisplayServer.screen_get_dpi(screen))/160.0)}

func _expand_static_ui()->bool:
    if not is_instance_valid(game) or not is_instance_valid(game.front):return false
    if game.mode==game.FALLING:return false
    if game.workshop_open():return true
    return game.menu_open and not game.base_open() and not game.front.collection.opened

func refresh_safe_area() -> void:
    if not is_inside_tree():return
    if is_instance_valid(game) and game.has_method("_sync_update_menu"):game._sync_update_menu(false)
    var metrics:=_physical_metrics()
    var chosen:=Layout.presentation(metrics.window,metrics.safe,float(metrics.density),_expand_static_ui()) if not metrics.is_empty() else {"bounds":Layout.LOGICAL,"safe":Layout.LOGICAL,"min_hit":72.0,"expanded":false}
    var changed:bool=chosen.safe!=safe_area or chosen.bounds!=presentation_bounds or not is_equal_approx(float(chosen.min_hit),min_hit) or bool(chosen.expanded)!=ui_expanded
    if not changed:return
    safe_area=chosen.safe;presentation_bounds=chosen.bounds;min_hit=float(chosen.min_hit);ui_expanded=bool(chosen.expanded)
    # Invalidate the whole held cohort before changing Window coordinates.
    gesture.invalidate_active()
    var root_window:=get_tree().root
    var aspect:=Window.CONTENT_SCALE_ASPECT_EXPAND if ui_expanded else Window.CONTENT_SCALE_ASPECT_KEEP
    if not metrics.is_empty() and root_window.content_scale_aspect!=aspect:root_window.content_scale_aspect=aspect
    if is_instance_valid(game) and is_instance_valid(game.front):game.front.queue_redraw()
    if is_instance_valid(game) and is_instance_valid(game.workshop):game.workshop.set_presentation(safe_area,ui_expanded,min_hit)
    if is_instance_valid(game) and is_instance_valid(game.settings):game.settings.set_safe_area(safe_area)

func handle_event(event:InputEvent,now:int) -> void:
    if inactive() or game.workshop_open() or game.settings_open():
        gesture.cancel()
        return
    if event.device==InputEvent.DEVICE_ID_EMULATION:
        return
    if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_R:
        if game.manual_paused or game.end_confirm_open or game.menu_open or game.base_open() or game.front.collection.opened or game.mode==game.FALLING or game.progression.pending_save():return
        gesture.cancel()
        resume_required=false
        get_tree().paused=false
        game.feedback.set_active(true)
        game.reset_run()
        return
    # The action's meaning is determined at pointer-down. In particular,
    # touching while the tool is still falling must not restart a run whose
    # final score appeared while that finger was held.
    if gesture.idle() and ((event is InputEventScreenTouch and event.pressed and not event.canceled) or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT)):
        down_mode=game.mode
        down_resuming=resume_required
        down_manual_paused=game.manual_paused
        down_menu_open=game.menu_open
        down_base_open=game.base_open()
        down_end_confirm_open=game.end_confirm_open
        down_target=game.tap_target(event.position)
    if not gesture.feed(event,now,safe_area):
        return
    if down_mode!=game.mode or down_resuming!=resume_required or down_manual_paused!=game.manual_paused or down_menu_open!=game.menu_open or down_base_open!=game.base_open() or down_end_confirm_open!=game.end_confirm_open:
        return
    if down_target.begins_with("update_") or (game.has_method("update_modal_visible") and game.update_modal_visible()):
        if down_target==game.tap_target(event.position):game.update_modal_action(down_target)
        return
    # Pending foreground state never grants an action, even if a stale native
    # pointer survived the lifecycle interruption.
    if resume_required:return
    if game.manual_paused:
        if down_target!=game.tap_target(event.position):return
        match down_target:
            "pause_continue":game.resume_run()
            "pause_settings":game.open_settings()
            "pause_finish":game.request_end_run()
            "confirm_cancel":game.cancel_end_run()
            "confirm_finish":game.confirm_end_run()
            _:pass
    elif not get_tree().paused:
        if down_target!=game.tap_target(event.position):return
        if game.base_open():
            if down_target.begins_with("base_"):game.base_action(down_target)
            return
        if game.front.collection.opened or (game.menu_open and down_target=="main_collection"):
            _collection_action(down_target)
            return
        match down_target:
            "pause":game.pause_run()
            "speed":game.cycle_speed()
            "ability":
                # Both down and up resolved to the same usable target. The
                # simulation rechecks world/HP/state before spending anything.
                if game.activate_ability():
                    game.front.show_ability_use(game.ability_status().tool)
                    game.feedback.ui("tap",false)
            "workshop":game.open_workshop()
            "settings","main_settings":game.open_settings()
            "main_play":game.menu_play()
            "main_base":game.open_base()
            "main_endless":game.menu_endless()
            "main_workshop":game.open_workshop()
            "ready_menu","result_menu":game.open_main_menu()
            "result_restart":game.press_action()
            "result_claim":game.open_result_trial()
            "result_collection":game.open_result_collection()
            "result_base":game.open_result_base()
            "result_retry":game.retry_run_save()
            "loot_prev","loot_next":
                var old:int=game.front.loot_page
                game.front.change_loot_page(-1 if down_target=="loot_prev" else 1)
                if game.front.loot_page!=old:game.feedback.ui("tab")
            "blocked":pass
            _:game.press_action()

func _input(event:InputEvent)->void:
    # Android Back arrives by window-manager notification. Escape only closes
    # desktop dialogs, and does not change the default game/OS quit behavior.
    if OS.get_name()!="Android" and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
        if handle_back_request(false):get_viewport().set_input_as_handled()

func _unhandled_input(event:InputEvent) -> void:
    if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT) or (event is InputEventKey and event.keycode==KEY_R):
        handle_event(event,Time.get_ticks_msec())
        get_viewport().set_input_as_handled()

func _exit_tree() -> void:
    # The scene owns this pause state; never leave an exited game tree frozen.
    if get_tree().paused and (inactive() or resume_required or (is_instance_valid(game) and game.manual_paused)):
        get_tree().paused=false

func _collection_action(action:String)->void:
    gesture.invalidate_active()
    if game.front.collection.action(game,action):
        if not game.front.collection.opened:game.restore_workshop_from_collection()
        refresh_safe_area()
        game.front.queue_redraw()
        game.feedback.ui("tab")
