extends "res://tests/test_stage5_workshop_input.gd"

func run()->void:
    var game=load("res://game.tscn").instantiate()
    game.progress_path=""
    game.feedback_path=""
    root.add_child(game)
    await process_frame
    var model=game.progression
    Fixtures.max_existing(model,"wood")
    var price:Dictionary=model.get_tool_defs().stone.recipe
    var run_data:Dictionary=model.begin_run()
    check(Fixtures.record_cost(model,run_data.token,price) and model.finish_run(20,false,run_data.token),"earn recipe")
    check(game.open_workshop(),"open workshop")
    var ui=game.workshop
    ui.animate_tabs=true
    var before:Dictionary=model.snapshot()
    var mine:=center(ui,"play")
    for tab in ["upgrades","worlds","upgrades","craft"]:
        tap(center(ui,"tab_"+tab))
        for i in 3:await process_frame
        check(ui.active_tab==tab and is_instance_valid(ui._outgoing),"live slide "+tab)
        check(center(ui,"play").is_equal_approx(mine),"fixed navigation")
        check(absf(ui._page.position.x)>0 and absf(ui._page.position.x)<ui._page.size.x,"intermediate frame")
    for i in 22:await process_frame
    check(ui._outgoing==null and ui._page.position.x==0 and model.snapshot()==before,"slides settle without mutations")
    tap(center(ui,"tool_stone"))
    var old:Button=ui.get_control("craft_action")
    tap(center(ui,"craft_action"))
    old.pressed.emit()
    check(model.snapshot().tools.stone.owned and model.snapshot().selected_tool=="wood","stale signal ignored")
    for key in price:check(model.snapshot().resources[key]==before.resources[key]-price[key],"single debit "+key)
    var icon:Control=ui.get_control("recipe_result_icon")
    for i in 12:await process_frame
    check(is_instance_valid(ui._reveal) and icon.scale.x>1,"craft pop")
    for i in 55:await process_frame
    check(not is_instance_valid(ui._reveal) and icon.scale==Vector2.ONE and icon.rotation==0,"reveal cleaned up")
    tap(center(ui,"craft_action"))
    check(model.snapshot().selected_tool=="stone" and not is_instance_valid(ui._reveal),"equip has no craft effect")
    tap(center(ui,"tab_worlds"))
    game.close_workshop()
    check(ui._slide==null and ui._outgoing==null,"close cancels slide")
    game.sfx.stop_all()
    game.feedback.set_active(false)
    game.queue_free()
    await process_frame
    OS.delay_msec(150)
    await process_frame
    print("Workshop motion ",tests-failures,"/",tests)
    quit(int(failures>0))
