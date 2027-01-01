extends SceneTree
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    check("energy" in g,"live energy state")
    if not "energy" in g:
        g.queue_free();quit(1);return
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    g.drop()
    # Real block-strike transaction, not HUD or artificial reward.
    var selected:Vector2i=Vector2i(-1,-1)
    for i in 16:
        for c:Vector2i in g.layout.energy_overlay(i):
            if g.layout.energy_overlay(i)[c]==56:
                selected=c;break
        if selected.x>=0:break
    check(selected.x>=0,"shield finds a real deterministic placement")
    if selected.x>=0:
        g._load_chunk(g.RunLayout.chunk_index(selected.y))
        var hp:int=g._health_units()
        check(g.break_cluster(selected,false,false)==0 and g.break_cluster(selected,true,false)==0 and g.tiles.has(selected),"collateral cannot collect")
        check(g._apply_block_strike(selected,g._strike_power(false),5),"direct accepted strike picks up shield")
        check(g.energy.shield_hits==6 and g._health_units()==hp and g.progression.get_run_loot().is_empty(),"shield pickup consumes no health, grants no loot")
        var ore:Vector2i=Vector2i(-1,-1)
        for c:Vector2i in g.tiles:
            if g.tiles[c]==0:ore=c;break
        if ore.x>=0:
            g._apply_block_strike(ore,g._strike_power(false),5)
            check(g.energy.shield_hits==5 and g._health_units()==hp,"shield spends direct hit without wear")
    var tnt_cell:=Vector2i(-1,-1)
    for c:Vector2i in g.tiles:
        if g.tiles[c]==5:tnt_cell=c;break
    check(tnt_cell.x>=0,"direct TNT in loaded mine")
    if tnt_cell.x>=0:
        g.energy.collect(56)
        var before_tnt:int=g._health_units()
        check(g._apply_block_strike(tnt_cell,g._strike_power(false),5),"direct TNT breaks")
        check(g._health_units()==before_tnt and g.energy.shield_hits==5,"one shield for direct TNT wear; collateral no extra charge")
    g.energy.reset()
    var capsules:Array[CollisionShape2D]=[]
    var radii:Array[float]=[]
    for child in g.pick.get_children():
        if child is CollisionShape2D:
            capsules.append(child);radii.append((child.shape as CapsuleShape2D).radius)
    g.energy.collect(53);check(g._sync_energy_size(),"growth fits in clear sky")
    for i in capsules.size():
        check(is_equal_approx((capsules[i].shape as CapsuleShape2D).radius,radii[i]*1.2),"true capsule enlarges")
    check(is_equal_approx(g.pick_face.visible_rect().size.x,69.0*1.2),"painted shape enlarges too")
    for i in 300:g._advance_energy()
    check(g.energy.growth_ticks==0 and g._energy_size==1.0,"growth expires after 300 ticks")
    for i in capsules.size():
        check(is_equal_approx((capsules[i].shape as CapsuleShape2D).radius,radii[i]),"capsule restores")
    var portals:Array[Vector2i]=[]
    for i in 16:
        var overlay:Dictionary=g.layout.energy_overlay(i)
        for c:Vector2i in overlay:
            if overlay[c]==55:portals.append(c)
    check(portals.size()>=2,"two real portal placements")
    if portals.size()>=2:
        var invalid:=portals[0]
        g._load_chunk(g.RunLayout.chunk_index(invalid.y))
        var previous_pos:Vector2=g.pick.position
        var loot:Dictionary=g.progression.get_run_loot().duplicate(true)
        var warp0:Dictionary=g.progression.get_run_warp_bonus().duplicate(true)
        var charge:int=g.ability.charge
        check(not g._apply_block_strike(invalid,g._strike_power(false),5),"noncontact/stale portal cannot be consumed")
        check(g.tiles.has(invalid) and g._energy_warp_failed_left==0 and not g._energy_warped,"no failed pickup or misleading toast")
        check(g.pick.position==previous_pos and g.progression.get_run_loot()==loot and g.progression.get_run_warp_bonus()==warp0 and g.ability.charge==charge,"invalid portal no movement/loot/charge")
        var valid:=portals[1]
        g._load_chunk(g.RunLayout.chunk_index(valid.y))
        var center:Vector2=g.cell_to_local(valid)+Vector2.ONE*30.0
        g._commit_energy_pose(center,Vector2(0,120))
        check(g._apply_block_strike(valid,g._strike_power(false),5),"valid planned portal contact")
        var move:Vector2=g.pick.position-center
        check(g._energy_warped and move.y>=120 and move.y<=240 and absf(move.x)<=120,"strict safe displacement")
        check(g.progression.get_run_loot()==loot and g.ability.charge==charge,"warp gives zero ordinary physical loot/charge")
        var awarded:Dictionary=g.progression.get_run_warp_bonus()
        var host:String=g.layout.warp_reward_resource(valid)
        var reward:int=g.EnergyBuffs.warp_reward(move.y/g.CELL)
        check(int(awarded.get(host,0))-int(warp0.get(host,0))==reward+int(g.progression.get_run_warp_landing().get(host,0)) and reward>=8 and reward<=16,"separate actual-distance host reward")
        check(not g._apply_block_strike(valid,g._strike_power(false),5) and g.progression.get_run_warp_bonus()==awarded,"duplicate portal cannot reward again")
    var phase:float=g._energy_shimmer_seconds
    check(g.pause_run(),"pause")
    await process_frame
    await process_frame
    check(g._energy_shimmer_seconds==phase,"shimmer paused")
    check(g.resume_run(),"resume")
    g._finish(false)
    check(g.energy.snapshot()=={"growth_ticks":0,"rage_hits":0,"shield_hits":0},"finish clears all energy")
    print("ENERGY INTEGRATION ",checks-bad,"/",checks)
    g.queue_free()
    await process_frame
    await process_frame
    quit(1 if bad else 0)
