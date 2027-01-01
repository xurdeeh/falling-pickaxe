extends SceneTree
# State-machine edge cases; the physical contact/receipt integration has its
# own native fixtures. Rearming a guard must never change gameplay state.
var n:=0
var bad:=0
func ck(value:bool,label:String)->void:
    n+=1
    if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    g.drop()
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE and g._warp_ray_frame<0,"ordinary mode")
    var loot:Dictionary=g.progression.get_run_loot()
    var warps:Dictionary=g.progression.get_run_warp_bonus()
    var evidence:Dictionary=g.goals.snapshot()
    g._begin_warp_ray_step();var armed:int=g._warp_ray_frame
    g._begin_warp_ray_step()
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_RAY and g._warp_ray_frame==armed,"second same-tick guard stays armed")
    ck(g.progression.get_run_loot()==loot and g.progression.get_run_warp_bonus()==warps and g.goals.snapshot()==evidence,"guard alone has no credit")
    await physics_frame
    # A second consecutive arrival resets the marker BEFORE normal tick work,
    # even if the previous solver step had not yet restored shape CCD.
    g._begin_warp_ray_step()
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_RAY and g._warp_ray_frame>armed,"consecutive guard gets its own step")
    await physics_frame;await physics_frame
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE and g._warp_ray_frame<0,"not left on ray")
    g._begin_warp_ray_step();g._finish(false,"manual")
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE and g._warp_ray_frame<0,"terminal mode cleanup")
    g.reset_run()
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE and g._warp_ray_frame<0,"next run clean")
    g.drop();g._begin_warp_ray_step();g.reset_run()
    ck(g.mode==g.READY and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE and g._warp_ray_frame<0,"reset pending guard creates ordinary body")
    g.queue_free();await process_frame
    var next=load("res://game.tscn").instantiate()
    next.progress_path="";next.feedback_path="";next.start_in_menu=false
    root.add_child(next);await process_frame
    ck(next.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE and next._warp_ray_frame<0,"no state leak on scene exit")
    next.queue_free();await process_frame
    print("WARP RAY GUARD ",n-bad,"/",n)
    quit(1 if bad else 0)
