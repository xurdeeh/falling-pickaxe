extends SceneTree
# The accepted style-9 edge deflection, with genuine-contact guard and
# additive checkpoint state. The geometry fixture below tests the policy
# independently of Godot's contact enumeration; natural tests exercise the
# resolver itself.
const P=preload("res://scripts/progression.gd")
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func expected_timing(value:Variant)->bool:
    return value is Array and value.size()==3 and value[0]==4 and value[1]==170 and value[2]==250
func make_game(path:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=path;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.set_physics_process(false)
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func close_game(g)->void:
    g.free();paused=false;await process_frame
func put(path:String,blob:Dictionary)->void:
    var data:=JSON.stringify(blob,"",true,true)
    var f=FileAccess.open(path+".checkpoint",FileAccess.WRITE)
    f.store_string(data.sha256_text()+"\n"+data);f.close()
func _run()->void:
    var g=await make_game("")
    g.drop()
    ck(g.has_method("_edge_ricochet"),"accepted edge-ricochet policy exists")
    if failures:await close_game(g);quit(1);return
    g.active_tool="copper";g.mining_tick=200;g.contact_count=1
    g.edge_lane=3;g.edge_lane_from=0;g.edge_next_tick=0
    var c:=Vector2i(3,8)
    g.tiles.clear();g.block_damage.clear()
    g.tiles[c+Vector2i(-1,-1)]=g.STONE
    g.tiles[c+Vector2i(1,2)]=g.STONE
    var match_contact:={"normal":Vector2.UP,"arm":Vector2(10,25),"cell":c,"tick":200,"contact":1}
    var motion:=Vector2(60,-40);g.pick.linear_velocity=motion
    var before:Dictionary=g.progression.get_run_loot()
    var charge:int=g.ability.charge
    var hp:int=g._health_units()
    var pos:Vector2=g.pick.position
    ck(g._edge_ricochet(c,g.STONE,match_contact),"real broken-cell input and clear two-lane exit eligible")
    ck(g.pick.linear_velocity.is_equal_approx(Vector2(229,-197)),"exact style-9 lift and lateral coefficients")
    ck(g.edge_lane_from==200 and g.edge_next_tick==388,"style-9 cooldown")
    ck(g.pick.position==pos and g.progression.get_run_loot()==before and g.ability.charge==charge and g._health_units()==hp,"only motion changes")
    var held:Vector2=g.pick.linear_velocity
    ck(not g._edge_ricochet(c,g.STONE,match_contact) and g.pick.linear_velocity==held,"cooldown prevents repeated deflection")
    for mode_name in ["not_broken","blocked","wrong_contact","stale","wall_normal","special","warp","young_lane"]:
        g.edge_next_tick=0;g.edge_lane_from=0;g._energy_warped=false
        g.tiles.erase(c);g.tiles.erase(c+Vector2i(1,-1))
        var proof:Dictionary=match_contact.duplicate()
        var material:int=g.STONE
        match mode_name:
            "not_broken":g.tiles[c]=g.STONE
            "blocked":g.tiles[c+Vector2i(1,-1)]=g.STONE
            "wrong_contact":proof.contact=2
            "stale":proof.tick=199
            "wall_normal":proof.normal=Vector2.LEFT
            "special":material=g.WORKBENCH
            "warp":g._energy_warped=true
            "young_lane":g.edge_lane_from=86
        var velocity:Vector2=g.pick.linear_velocity
        ck(not g._edge_ricochet(c,material,proof) and g.pick.linear_velocity==velocity,"reject "+mode_name)
    g.edge_next_tick=0;g.edge_lane_from=0;g._energy_warped=false
    g.tiles.erase(c);g.tiles.erase(c+Vector2i(1,-1));g.active_tool="wood"
    g.pick.linear_velocity=motion
    ck(g._edge_ricochet(c,g.STONE,match_contact),"wood uses gentler real edge")
    ck(g.pick.linear_velocity.is_equal_approx(Vector2(229,-197).limit_length(218.0)) and g.edge_next_tick==425,"wood exact cap and cooldown")
    await close_game(g)
    var file:="user://edge-ricochet-checkpoint-%d.json"%Time.get_ticks_usec()
    g=await make_game(file);g.drop()
    g.mining_tick=200;g.edge_lane=4;g.edge_lane_from=170;g.edge_next_tick=250
    g.save_checkpoint()
    var raw:=FileAccess.get_file_as_string(file+".checkpoint")
    var blob=JSON.parse_string(raw.substr(65))
    ck(blob is Dictionary and expected_timing(blob.get("ricochet")),"checkpoint stores bounded lane timing")
    if not blob is Dictionary or not blob.has("ricochet"):await close_game(g);quit(1);return
    ck(expected_timing(P.Checkpoint.read(P.new(file)).get("ricochet")),"validated checkpoint preserves exact timing")
    await close_game(g)
    for invalid in [[-2,170,250],[10,170,250],[4,201,250],[4,-1,250],[4,170,426],[4,170,-1],[4,170,250,1],[4,170,true],[4.5,170,250]]:
        var bad:Dictionary=blob.duplicate(true);bad.ricochet=invalid;put(file,bad)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"reject malformed timing "+str(invalid))
    put(file,blob)
    g=await make_game(file)
    ck(g.manual_paused and g.edge_lane==4 and g.edge_lane_from==170 and g.edge_next_tick==250,"cold resume restores exact timing")
    await close_game(g)
    blob.erase("ricochet");put(file,blob)
    ck(not P.Checkpoint.read(P.new(file)).is_empty(),"older v7 checkpoint can still load")
    g=await make_game(file)
    ck(g.manual_paused and g.edge_lane_from==g.mining_tick and g.edge_next_tick==g.mining_tick,"legacy cold resume starts conservative fresh wait")
    await close_game(g)
    print("EDGE RICOCHET ",checks-failures,"/",checks)
    quit(1 if failures else 0)
