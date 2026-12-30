extends SceneTree
const Back=preload("res://scripts/back.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false
    g.progress_path=""
    g.feedback_path=""
    root.add_child(g)
    await physics_frame
    var p=g.progression
    var b=g.back
    var last:=0.0
    for i in range(3001):
        var value:=Back.layer_at(i*.1)
        check(value>=last and value-last<.02 and value<=6,"continuous blend")
        last=value
    for world in ["ordinary","fire","void"]:
        p._state=Fixtures.historical_all(p)
        p._state.selected_world=world
        g.reset_run()
        check(b.phase==0 and g.self_modulate==Color.WHITE and b.world==world,"surface")
        check(b.sheet.resource_path==Back.SHEETS[world] and b.sheet.get_width()>=960,"sheet")
        g.drop()
        var before:Dictionary=p.snapshot()
        var rng:int=g.rng.state
        var fx:int=g.fx_rng.state
        var tiles:Dictionary=g.tiles.duplicate()
        var hp:int=g._health_units()
        for i in 6:
            for offset in [-1,0,1]:
                g.deepest_y=(g.RunLayout.SURFACE_ROW+Back.CENTERS[i]+offset*Back.HALF_WIDTH[i])*g.CELL
                b.update_depth()
                check(is_equal_approx(b.phase,i+(offset+1)*.5),"transition")
                check(g.pick_face.modulate==Color.WHITE and g.front.modulate==Color.WHITE,"separate lighting")
        g.deepest_y=1000000000.0*g.CELL
        b.update_depth()
        check(b.phase==6,"deep cap")
        check(g.rng.state==rng and g.fx_rng.state==fx and g.tiles==tiles and g._health_units()==hp and p.get_run_loot().is_empty() and p.snapshot()==before,"visual isolation")
        g.reset_run()
        check(b.phase==0 and g.self_modulate==Color.WHITE,"reset")
    print("Depth scenes ",checks-failures,"/",checks)
    g.queue_free()
    await process_frame
    OS.delay_msec(150)
    await process_frame
    quit(1 if failures else 0)
