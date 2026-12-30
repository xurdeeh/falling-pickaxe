extends SceneTree

# Real scene and normal removal path. No production injection or QA hooks.
var checks:=0
var bad:=0

func _initialize()->void:run.call_deferred()

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",label)

func find_cell(game,kind:int)->Vector2i:
    for c:Vector2i in game.tiles:
        if game.tiles[c]==kind:return c
    return Vector2i(-1,-1)

func run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g)
    g.sfx.stop_all();g.feedback_preferences.set_enabled("sound",false);g.feedback_preferences.set_enabled("vibration",false)
    g._apply_feedback_preferences()
    var fx=g.get("tnt_vfx")
    check(is_instance_valid(fx),"dedicated visual-only TNT renderer exists")
    if is_instance_valid(fx):
        check(fx.get_parent()==g and fx.z_index==1 and g.pick.z_index==2,"draws over terrain but below pick/HUD")
        check(fx.bursts.is_empty(),"initial preview clean")
        g.drop()
        var c:=find_cell(g,g.STONE)
        check(c.x>=0 and g.break_cluster(c)==1 and fx.bursts.is_empty(),"ordinary block does not emit TNT FX")
        # Distinct chain sources; preserve actual old chip texture budget.
        var tnt:=find_cell(g,g.TNT)
        if tnt.x>=g.COLS-1:tnt.x-=1
        var other:=tnt+Vector2i.RIGHT
        g.tiles[tnt]=g.TNT;g.tiles[other]=g.TNT
        # All other generated TNT within expanded ring converted to stone
        # for this controlled chain only, guaranteeing precisely two centers.
        for p:Vector2i in g.tiles.keys():
            if p not in [tnt,other] and abs(p.y-tnt.y)<=1 and (abs(p.x-tnt.x)<=1 or abs(p.x-other.x)<=1) and g.tiles[p]==g.TNT:g.tiles[p]=g.STONE
        var a:Vector2=g.cell_to_local(tnt)+Vector2.ONE*30
        var b:Vector2=g.cell_to_local(other)+Vector2.ONE*30
        var before:int=g.tnt_count
        check(g.break_cluster(tnt)>2 and g.tnt_count==before+2,"actual two-TNT chain removal")
        check(fx.bursts.size()==2,"exactly two emitters")
        check(fx.bursts.map(func(x):return x.p).has(a) and fx.bursts.map(func(x):return x.p).has(b),"actual unique cell centers")
        check(g.break_cluster(tnt)==0 and g.break_cluster(other)==0 and fx.bursts.size()==2,"repeated erased cells do not emit")
        check(fx.bursts.all(func(x):return x.age==0.0),"new effects begin at zero")
        g._update_fx(.10)
        check(fx.bursts.all(func(x):return is_equal_approx(x.age,.1)),"single existing fixed timeline")
        check(g.pause_run(),"actual manual pause")
        var frozen:Array=fx.bursts.duplicate(true)
        for _i in range(5):await process_frame
        check(fx.bursts==frozen,"pause freezes exact emitter ages and centers")
        check(g.resume_run(),"actual resume")
        # Trigger existing actual row-shift path while no contact is present.
        g.pick.freeze=true;g.pick.position.y=(g.REBASE_ROWS+1)*g.CELL
        var old_offset:int=g.row_offset
        check(g._maybe_rebase(),"actual scene rebase")
        var dy:float=(g.row_offset-old_offset)*g.CELL
        check(fx.bursts.map(func(x):return x.p).has(a-Vector2(0,dy)) and fx.bursts.map(func(x):return x.p).has(b-Vector2(0,dy)),"visual centers follow authoritative rebase")
        g._update_fx(.25)
        check(fx.bursts.size()==2 and fx.bursts.all(func(x):return is_equal_approx(x.age,.35)),"smoke outlasts .32 second flash")
        g._update_fx(.51)
        check(fx.bursts.is_empty(),"all visual effects expire by .85 simulated seconds")
        for i in range(fx.MAX_BURSTS+9):fx.emit_at(Vector2(i,0))
        check(fx.bursts.size()==fx.MAX_BURSTS and fx.bursts[-1].p==Vector2(fx.MAX_BURSTS+8,0),"bounded pool preserves newest emitters")
        g._finish(false)
        check(fx.bursts.is_empty(),"terminal result clears TNT visual")
        g.reset_run();g.drop()
        var fresh:=find_cell(g,g.TNT)
        check(g.break_cluster(fresh)>0 and not fx.bursts.is_empty(),"fresh run actual TNT")
        g.reset_run()
        check(fx.bursts.is_empty(),"reset clears TNT visual")
        check(fx.get_child_count()==0,"no per-blast nodes or physics bodies")
    if paused:paused=false
    g.sfx.stop_all();g.feedback.cancel_gameplay();g.queue_free()
    await process_frame;await process_frame;OS.delay_msec(150);await process_frame
    print("TNT VFX ",checks-bad,"/",checks)
    quit(0 if bad==0 else 1)
