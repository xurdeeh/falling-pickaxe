extends SceneTree
# Select genuine generated Growth/Warp cells deterministically to exercise the
# maximum existing post-Warp downward speed. Native real contact trajectories
# are separately covered by test_edge_ricochet_warp_fixture and the RED seed.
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
    g.progression._state.seed_salt="00112233445566778899aabbccddeeff"
    g.reset_run();g.drop();g.pick.freeze=true;g.set_physics_process(false)
    var grown:Vector2i=Vector2i(-1,-1)
    for pair in 100:
        for c:Vector2i in g.layout.energy_overlay(pair):
            if g.layout.energy_overlay(pair)[c]==53:grown=c;break
        if grown.x>=0:break
    ck(grown.x>=0,"actual Growth host")
    if bad:quit(1);return
    g._load_chunk(g.RunLayout.chunk_index(grown.y))
    ck(g._apply_block_strike(grown,g._strike_power(false),5) and g._energy_size>1.0,"grown real capsules")
    var portal:=Vector2i(-1,-1)
    for pair in 100:
        for c:Vector2i in g.layout.energy_overlay(pair):
            if g.layout.energy_overlay(pair)[c]!=55:continue
            g._load_chunk(g.RunLayout.chunk_index(c.y))
            g._commit_energy_pose(g.cell_to_local(c)+Vector2.ONE*30.,Vector2(0,900))
            if g._prepare_energy_warp(c)!=Vector2.INF:portal=c;break
        if portal.x>=0:break
    ck(portal.x>=0,"actual fitted Warp")
    if bad:quit(1);return
    g.pick.freeze=false
    g._commit_energy_pose(g.pick.position,Vector2(0,900))
    g.pick.angular_velocity=8.5
    g.speed_limit=2;g.speed_index=2;g.sync_run_speed()
    var before_blocks:int=g.destroyed_count
    var before_charge:int=g.ability.charge
    var before_loot:Dictionary=g.progression.get_run_loot()
    ck(g._apply_block_strike(portal,g._strike_power(false),5),"real valid warp transaction")
    ck(g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_RAY and g.pick.linear_velocity==Vector2(0,450)
        and g.pick.collision_layer==2 and g.pick.collision_mask==1,"max existing landing velocity in continuous ray mode, colliders active")
    ck(g.destroyed_count==before_blocks+1 and g.ability.charge==before_charge
        and g.progression.get_run_loot()==before_loot and not g.progression.get_run_warp_bonus().is_empty(),"only actual portal and receipt")
    var previous:=Vector2(g.pick.position.x,g.absolute_pick_y())
    var max_step:=0.0;var normal_after:=-1;var outside:=0
    var contacts_before:int=g.contact_count
    g.set_physics_process(true)
    for i in 240:
        await physics_frame
        var position:=Vector2(g.pick.position.x,g.absolute_pick_y())
        if i<3:max_step=maxf(max_step,position.distance_to(previous))
        previous=position
        if not position.is_finite() or position.x<0 or position.x>480 or position.y<0:outside+=1
        if normal_after<0 and g.pick.continuous_cd==RigidBody2D.CCD_MODE_CAST_SHAPE:normal_after=i
    ck(outside==0 and max_step<60.0,"maximum-speed first solver step bounded within one normal tile")
    ck(normal_after>=0 and normal_after<=3 and g._warp_ray_frame<0,"shape CCD restores")
    ck(g.contact_count>contacts_before,"actual contacts after fast exit")
    g._finish(false,"manual")
    ck(g.result_summary().saved,"exact settlement")
    print("FAST WARP CCD ",n-bad,"/",n," first step ",max_step," normal after ",normal_after," post contacts ",g.contact_count-contacts_before)
    g.queue_free();await process_frame
    quit(1 if bad else 0)
