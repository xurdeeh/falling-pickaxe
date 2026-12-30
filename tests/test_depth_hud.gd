extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
var failures:=0
var checks:=0
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL: ",what)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false
    g.progress_path=""
    g.feedback_path=""
    root.add_child(g)
    await physics_frame
    var p=g.progression
    var f=g.front
    for safe in [Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(5,130,470,800),Rect2(55,160,370,700)]:
        for d in [0,1,79,80,81,120,190,999999999]:
            var h:Dictionary=f.depth_layout(safe,d,110)
            check(safe.encloses(h.card),"safe area")
            check(not h.card.intersects(f.pause_rect(safe)),"pause access")
            check(not h.has("rail") and not h.has("best_y"),"no side scale")
            check(h.depth==d and h.best==110,"exact depth and record on card")
    g.drop()
    check(g.mode==g.FALLING and g.run_best_m==0 and g.record_crossed_at<0,"empty profile")
    g.reset_run()
    p._state=Fixtures.historical_all(p)
    var records:={"ordinary":51,"fire":63,"void":75}
    for world in records:p._state.best_depth[world]=records[world]
    for world in records:
        p._state.selected_world=world
        g.reset_run()
        g.drop()
        check(g.mode==g.FALLING and g.run_best_m==records[world] and g.record_crossed_at<0,"world record "+world)
        g.deepest_y=(g.RunLayout.SURFACE_ROW+records[world])*g.CELL
        await physics_frame
        check(g.record_crossed_at<0,"tie")
        g.deepest_y+=g.CELL
        await physics_frame
        var t:float=g.record_crossed_at
        check(t>=0 and g.run_best_m==records[world],"record crossed")
        check(g.pause_run(),"pause")
        var frozen:float=g.active_run_seconds
        for i in 4:await process_frame
        check(frozen==g.active_run_seconds,"animation frozen")
        g.resume_run()
        g.deepest_y+=g.CELL
        await physics_frame
        check(g.record_crossed_at==t and g.depth_m()==records[world]+2,"single trigger")
        g.reset_run()
    print("Depth HUD ",checks-failures,"/",checks)
    g.queue_free()
    await process_frame
    OS.delay_msec(150)
    await process_frame
    quit(1 if failures else 0)
