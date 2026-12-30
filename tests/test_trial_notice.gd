extends SceneTree
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)

func _initialize()->void:_run.call_deferred()

func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=""
    g.start_in_menu=true
    root.add_child(g)
    await physics_frame
    g.sfx.set_enabled(false)
    g.feedback.set_preferences(false,false)
    g.menu_play()
    g.drop()
    var p=g.progression
    var before=p.snapshot()
    for i in 3:
        var cell:=Vector2i(3,10+i*3)
        for x in range(-1,2):
            for y in range(-1,2):g.tiles[cell+Vector2i(x,y)]=0
        g.tiles[cell]=g.TNT
        g.break_cluster(cell)
        g._advance_trial_notices(0.01)
        ck(g.trial_notice()==("blast" if i==2 else ""),"threshold "+str(i))
    ck(p.snapshot()==before and not p.claim_challenge("blast"),"no early settlement")
    g.deepest_y=(g.RunLayout.SURFACE_ROW+50)*g.CELL
    g._advance_trial_notices(0.5)
    ck(g._trial_queue==["blast","depth"],"two events in order")
    g.pause_run()
    g._advance_trial_notices(4.0)
    ck(g.trial_notice()=="" and g._trial_left==1.5,"hidden and frozen")
    g.resume_run()
    g._advance_trial_notices(1.49)
    ck(g.trial_notice()=="blast","still shown")
    g._advance_trial_notices(0.01)
    ck(g.trial_notice()=="depth","next at two seconds")
    g._advance_trial_notices(2.0)
    g.deepest_y+=g.CELL
    g._advance_trial_notices(0.1)
    ck(g.trial_notice()=="","no repeat")
    g._start_trial_notices(p.snapshot())
    g.deepest_y+=g.CELL
    g._advance_trial_notices(0.1)
    ck(g.trial_notice()=="","restored thresholds suppressed")
    for safe in [Rect2(0,0,480,1040),Rect2(14,62,440,860)]:
        var card:Rect2=g.front.depth_layout(safe,50,45).card
        var controls:Rect2=g.front.pause_visual_rect(safe).merge(g.front.speed_visual_rect(safe))
        var hp:=Rect2(150,440,180,35)
        g.record_crossed_at=g.active_run_seconds
        var r:Rect2=g.front.trial_notice_rect(safe,card,controls,hp,Vector2(240,535))
        ck(r.has_area() and safe.encloses(r) and not r.intersects(card) and not r.intersects(controls) and not r.intersects(hp) and r.position.y>=card.end.y+28,"safe layout")
    g._finish(false,"manual")
    ck(g.trial_notice()=="" and p.Challenges.available(p.snapshot(),"blast"),"reward after finish")
    ck(p.claim_challenge("blast") and not p.claim_challenge("blast"),"manual once")
    g.reset_run()
    g.drop()
    g.tnt_count=3
    g.destroyed_count=3
    g.deepest_y=(g.RunLayout.SURFACE_ROW+55)*g.CELL
    g._advance_trial_notices(0.1)
    ck(g.mode==g.FALLING and g.trial_notice()=="","claimed and unclaimed prior goals suppressed")
    g._finish(false,"manual")
    g.reset_run()
    g.drop()
    g.speed_limit=2
    g.speed_index=2
    g.sync_run_speed()
    g.destroyed_count=150
    await physics_frame
    ck(g.trial_notice()=="breaker","physics detects new goal")
    for tick in 239:await physics_frame
    ck(g.trial_notice()=="breaker" and g.mode==g.FALLING,"still falling at 239 ticks on double speed")
    await physics_frame
    ck(g.trial_notice()=="","two seconds at double speed")
    g._finish(false,"manual")
    g.sfx.stop_all()
    g.feedback.set_active(false)
    g.queue_free()
    await physics_frame
    await process_frame
    print("Trial notices ",checks-failures,"/",checks)
    quit(int(failures>0))
