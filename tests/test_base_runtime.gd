extends SceneTree
# Native mechanics and routing. Test-only synthetic profile, never exported.
const L=preload("res://scripts/run_layout.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var successes:=0
var failures:=0
func ck(condition:bool,label:String)->void:
    if condition:successes+=1
    else:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()

func _tap(game,pos:Vector2,now:int=1000)->void:
    var e:=InputEventScreenTouch.new()
    e.index=0;e.position=pos;e.pressed=true
    game.mobile.handle_event(e,now)
    e=InputEventScreenTouch.new();e.index=0;e.position=pos;e.pressed=false
    game.mobile.handle_event(e,now+90)

func _run()->void:
    var g=load("res://game.tscn").instantiate()
    ck(g.has_method("base_open") and g.has_method("open_base") and g.has_method("base_action"),"dedicated native base navigation methods")
    if failures:
        g.free();quit(1);return
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    var p=g.progression
    ck(not g.open_base() and g.menu_open and not g.base_open(),"fresh player cannot enter")
    if not p.has_method("base_levels"):
        ck(false,"persisted base levels API");quit(1);return
    var data:Dictionary=F.historical_all(p)
    data.seed_salt="0123456789abcdef0123456789abcdef"
    for id in p.Artifacts.ITEMS:
        var art:Dictionary=p.Artifacts.ITEMS[id]
        data.collection.seen[art.block]=true
        data.collection.artifacts[id]={"attempts":1,"depth":art.min}
    data.collection.blocks=100
    data.worlds.temple=true
    data.tools.void.durability_rank=6;data.tools.void.efficiency_rank=6;data.tools.void.mastery_rank=6
    for id in p.Defs.TOOLS.legendary.recipe:data.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
    p._state=data
    ck(p.craft("legendary") and p.equip("wood") and p.select_world("fire"),"legitimate prerequisite crafts and existing world")
    g.reset_run()
    # The base is a separate menu. Even direct methods cannot click through.
    var safe:Rect2=g.mobile.safe_area
    var r:Rect2=g.front.menu_action_rect("base",safe)
    var play_pos:Vector2=g.front.menu_action_rect("play",safe).get_center()
    ck(r.has_area() and g.tap_target(r.get_center())=="main_base","base button unlocked")
    _tap(g,r.get_center())
    ck(g.base_open() and g.menu_open and g.mode==g.READY,"physical tap opens dedicated base")
    ck(not g.open_workshop() and not g.open_settings() and not g.menu_play() and not g.menu_endless(),"all underneath navigation blocked")
    ck(not g.tap_target(play_pos).begins_with("main_"),"base target never routes underlying play")
    var held:=InputEventScreenTouch.new();held.index=1;held.position=play_pos;held.pressed=true
    g.mobile.handle_event(held,1300)
    ck(g.mobile.handle_back_request(false) and not g.base_open() and g.menu_open,"Android Back returns to main")
    # A second contact while the pre-Back pointer is still held cannot
    # become a new valid tap in the exposed main menu.
    _tap(g,play_pos,1350)
    held.pressed=false;g.mobile.handle_event(held,1500)
    ck(g.menu_open and g.mode==g.READY and not p.active(),"held release cannot start game after Back")
    ck(p.snapshot().selected_world=="fire","normal world unaffected")
    ck(not g.base_action("base_back") and not g.base_action("main_play"),"stale base actions while closed are harmless")

    # Capture on READY then again on DROP. Mid-run values stay immutable.
    p._state.base_levels={"forge":10,"storage":10,"lift":10,"repair":10}
    ck(g.menu_play() and g.active_world=="fire","regular run entry")
    ck(g.max_durability==400 and g._net_wear(1000)==1000,"ordinary world entirely unaffected")
    g._set_health_units(100000);g._activate_buff(g.ANVIL)
    ck(g._health_units()==160000,"legacy anvil 15 percent unchanged")
    ck(g.open_main_menu() and g.menu_endless(),"endless entry")
    ck(g.depth_m()==0 and g.max_durability==416 and g.durability==416,"10 lift ranks add 4% integer HP, spawn stays at top")
    p._state.base_levels={"forge":3,"storage":4,"lift":5,"repair":7}
    g.drop()
    ck(g.mode==g.FALLING and g.max_durability==408 and g.durability==408,"actual start snapshots rank changed since ready")
    p._state.base_levels={"forge":10,"storage":10,"lift":10,"repair":10} # test-only mutation; impossible normal API
    g.wear_percent_remainder=0
    var exact:=0;var actual:=0
    g.run_resistance=9
    for d in [0,63,64,127,128,255,256,319,320,900]:
        g.deepest_y=(L.SURFACE_ROW+d)*g.CELL
        for raw in [1,2,17,349,761,33]:
            exact+=raw*91*(100+mini(5,d/64)*6)*(1000-6*3)
            actual+=g._net_wear(raw)
    ck(actual==exact/10000000 and g.wear_percent_remainder==exact%10000000,"forge reduction composes with pressure and resistance; exact residue across boundaries")
    g._set_health_units(100000)
    g._activate_buff(g.WORKBENCH)
    var upgraded_hp:int=p.ranked_stats("stone",g.original_durability_rank,g.original_efficiency_rank).hp*1020/1000
    ck(g.effective_tool=="stone" and g.max_durability==upgraded_hp and g._health_units()==100000,"workbench gets captured lift but does not heal")
    g._activate_buff(g.ANVIL)
    ck(g._health_units()==100000+upgraded_hp*1000*37/200,"anvil heals 18.5% using captured repair and effective max")
    g._set_health_units(g.max_durability*1000-5)
    g._activate_buff(g.ANVIL)
    ck(g._health_units()==g.max_durability*1000 and g.wear_percent_remainder==0,"anvil clamp retains no stale fractional wear")
    g._finish(false,"manual")
    ck(g.effective_tool=="wood" and g.max_durability==408 and g._health_units()<=408000,"terminal tool restored to captured original lifted capacity")
    var settled:Dictionary=g.progression.snapshot()
    var target:Rect2=g.front.result_action_rect("base",g.mobile.safe_area)
    ck(g.result_summary().get("world")=="endless" and target.has_area() and g.tap_target(target.get_center())=="result_base","base button on saved result")
    _tap(g,target.get_center(),3000)
    ck(g.base_open() and g.menu_open and g.max_durability==400 and g.active_world=="fire","direct base navigation restores campaign")
    ck(not g.open_result_base() and g.progression.snapshot()==settled,"cannot repeat result payout")
    ck(g.base_action("base_back") and g.menu_open and not g.base_open(),"leaving base returns to menu")
    # Full rank boundary and old zero-rank accounting path.
    ck(g.menu_endless(),"return to endless")
    g.run_resistance=9;g.wear_percent_remainder=0
    g.deepest_y=(L.SURFACE_ROW+999)*g.CELL
    ck(g._net_wear(10000)==11120 and g.wear_percent_remainder==2000000,"full forge rank 6% and depth cap exact")
    g._set_health_units(100000);g._activate_buff(g.ANVIL)
    ck(g._health_units()==183200,"full repair rank heals 20%")
    ck(g.open_main_menu(),"leave ready")
    p._state.base_levels={"forge":0,"storage":0,"lift":0,"repair":0}
    ck(g.menu_endless(),"enter with zero ranks")
    g.run_resistance=9;g.wear_percent_remainder=0
    g.deepest_y=(L.SURFACE_ROW+128)*g.CELL
    ck(g.max_durability==400 and g._net_wear(17)==17 and g.wear_percent_remainder==3264,"zero rank exact stage5 residue representation")
    # All ten tiers use exact integer math, not floats or rounded-per-hit
    # reductions. Sample enough unit hits to expose lost fractional units.
    for rank in range(1,11):
        g._base_run_levels={"forge":rank,"storage":rank,"lift":rank,"repair":rank}
        g.run_resistance=15
        g.wear_percent_remainder=0
        exact=0;actual=0
        for d in [0,63,64,127,128,191,192,255,256,319,320,640]:
            g.deepest_y=(L.SURFACE_ROW+d)*g.CELL
            for raw in [1,2,7,17,349,761,33,13000]:
                exact+=raw*85*(100+mini(5,d/64)*6)*(1000-6*rank)
                actual+=g._net_wear(raw)
        ck(actual==exact/10000000 and g.wear_percent_remainder==exact%10000000,"rank "+str(rank)+" exact wear fixed point")
        g.max_durability=g._lifted_capacity(2980)
        ck(g.max_durability==2980*(1000+4*rank)/1000,"rank "+str(rank)+" capacity floor")
        g._set_health_units(100000);g.anvil_count=0;g._activate_buff(g.ANVIL)
        ck(g._health_units()==100000+g.max_durability*1000*(30+rank)/200,"rank "+str(rank)+" exact repair")

    g.sfx.stop_all();g.feedback.set_active(false)
    g.queue_free();await process_frame
    # Allow the audio mixer to release the final UI tap before engine teardown.
    OS.delay_msec(250)
    await process_frame
    print("Base native runtime ",successes,"/",successes+failures)
    quit(1 if failures else 0)
