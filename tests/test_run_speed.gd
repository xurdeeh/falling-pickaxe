extends "res://tests/test_stage5_workshop_input.gd"

class TestGame extends "res://scripts/game.gd":
    func _create_progression()->RefCounted:
        var p:=Progression.new("")
        p._migration_salt="0123456789abcdef0123456789abcdef"
        p._state=p._defaults()
        return p

func new_game(tool:String,path:String=""):
    var g=TestGame.new()
    g.progress_path=path
    g.feedback_path=""
    g.start_in_menu=false
    root.add_child(g)
    await process_frame
    Fixtures.through(g.progression,tool)
    g.reset_run()
    g.drop()
    check(g.mode==g.FALLING,"start "+tool)
    return g

func run()->void:
    var g=await new_game("copper")
    var safe:Rect2=g.mobile.safe_area
    var button:Vector2=g.front.speed_visual_rect(safe).get_center()
    check(not g.front.speed_rect(safe).intersects(g.front.pause_rect(safe)),"separate taps")
    tap(button)
    check(g.speed_limit==0 and Engine.time_scale==1,"locked")
    g.free()
    var path:="user://speed-fixture-"+str(Time.get_ticks_usec())
    g=await new_game("iron",path)
    tap(button)
    check(g.speed_index==1 and Engine.time_scale==1.5 and Engine.physics_ticks_per_second==90,"iron")
    tap(button)
    check(g.speed_index==0 and Engine.time_scale==1,"iron wraps")
    tap(button)
    g.free()
    check(Engine.physics_ticks_per_second==60 and Engine.time_scale==1,"exit")
    g=await new_game("diamond",path)
    check(g.speed_index==1 and Engine.time_scale==1.5,"load")
    tap(button)
    check(g.speed_index==2 and Engine.time_scale==2 and Engine.physics_ticks_per_second==120,"diamond with wood equipped")
    tap(g.front.pause_rect(safe).get_center())
    tap(button)
    check(g.manual_paused and Engine.time_scale==1 and g.speed_index==2,"pause")
    check(g.resume_run() and Engine.time_scale==2,"resume")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(g.manual_paused and paused and not g.mobile.resume_required and Engine.time_scale==1,"background opens pause")
    tap(button)
    check(Engine.time_scale==1 and paused and g.speed_index==2,"speed target cannot resume")
    tap(g.front.pause_action_rect("continue",g.mobile.safe_area).get_center())
    check(Engine.time_scale==2 and not paused,"Continue resumes existing speed only")
    g._finish()
    check(Engine.time_scale==1 and Engine.physics_ticks_per_second==60,"result")
    g.free()
    g=await new_game("iron",path)
    check(g.speed_index==1,"clamp")
    g.free()
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".speed"))
    for level in 3:
        g=await new_game("diamond")
        for i in level:tap(button)
        for i in 601:await physics_frame
        var sample:={"hp":g.durability,"loot":g.progression.get_run_loot(),"depth":g.depth_m(),"blocks":g.destroyed_count,"pos":g.pick.position}
        print(level," ",sample," ",g.active_run_seconds)
        # Compare actual fixed-step physics in test_run_speed_parity.gd: fresh
        # processes avoid native solver manifold ordering after earlier full runs.
        check(sample.blocks>0,"natural sampled run has blocks "+str(level))
        check(absf(g.active_run_seconds-10.0/g.RUN_SPEEDS[level])<0.03,"elapsed "+str(level))
        check(Engine.physics_ticks_per_second==roundi(60*g.RUN_SPEEDS[level]),"fixed simulated step")
        var before:Dictionary=g.progression.snapshot().resources
        while g.mode==g.FALLING and g.active_run_seconds<500:await physics_frame
        var result:Dictionary=g.result_summary()
        check(g.mode==g.ENDED and g.durability==0 and result.get("saved",false),"natural completion")
        for id in before:
            check(g.progression.snapshot().resources[id]==before[id]+result.get("earned",{}).get(id,0),"exact credit "+id)
        print("Full run ",level," depth ",g.depth_m()," blocks ",g.destroyed_count)
        await process_frame
        g.free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    print("Run speed ",tests-failures,"/",tests)
    quit(int(failures>0))
