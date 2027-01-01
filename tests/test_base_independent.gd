extends SceneTree
# Independent acceptance: pinned real interrupted v12 settlement, exhaustive
# exchange graph, exact aggregate economy, and fixed point runtime effects.
# All seeded bank or terrain fixtures live only in this excluded test script.
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const ZERO:={"forge":0,"storage":0,"lift":0,"repair":0}
const MAX:={"forge":10,"storage":10,"lift":10,"repair":10}
const GROUPS:={"ordinary":["stone","dark_stone","dirt","gravel","coal_ore","copper_ore","iron_ore","red_ore","lapis_ore"],
    "fire":["fire_stone","basalt","blackstone","soul_sand","quartz_ore","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","bone_block","shroomlight","glowstone"],
    "void":["end_stone","purpur","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","magenta_glass","purple_shulker"],
    "temple":["temple_stone","temple_brick","moss_stone","abyss_stone","gilded_brick"]}
const OLD_PRIMARY:="res://tests/base-v12-before.json"
const OLD_RECEIPT:="res://tests/base-v12-receipt.json"
var checks:=0
var failures:=0
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",what)
func _initialize()->void:main.call_deferred()
func copy_file(from:String,to:String)->void:
    var f:=FileAccess.open(to,FileAccess.WRITE)
    f.store_buffer(FileAccess.get_file_as_bytes(from));f.close()
func crafted(p)->Dictionary:
    var data:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/bottomless-v11-crafted.json")))
    data.seed_salt="00112233445566778899aabbccddeeff"
    return data
func receipt()->void:
    ck(FileAccess.get_sha256(OLD_PRIMARY)=="b4b02eff65012d36f347419aa6a41d05ce15020b76df790ce672b6e015334a56" and FileAccess.get_sha256(OLD_RECEIPT)=="1d5a69dbed0d703a77b8844f44ad064758327166de07c51555e403df26524224","actual delivered v12 primary and interrupted endless settlement pinned")
    var path:="user://base-old-recovery-%s.json"%Time.get_ticks_usec()
    copy_file(OLD_PRIMARY,path);copy_file(OLD_RECEIPT,path+".settlement")
    var raw:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OLD_PRIMARY))
    var old_receipt:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OLD_RECEIPT))
    ck(raw.version==12 and not raw.has("base_levels") and raw==old_receipt.before and old_receipt.run.world=="endless","source receipt identity and prior schema")
    var p=P.new(path);var now:Dictionary=p.snapshot()
    ck(not p.profile_blocked() and not p.pending_save() and p.base_unlocked() and p.base_levels()==ZERO and now.version==18,"v12 recovery unlocks base with exactly zero levels")
    ck(now.best_depth.endless==106 and now.completed_runs.endless==1 and now.last_run_id==int(raw.last_run_id)+1 and now.attempt_serial==int(raw.attempt_serial) and now.endless_last_attempt==int(raw.endless_last_attempt),"historical record settles in exact same run")
    for mat in raw.resources:
        ck(now.resources[mat]==int(raw.resources[mat])+int(old_receipt.tally.get(mat,0)),"exact recovered bank "+mat)
    for world in ["ordinary","fire","void","temple"]:
        for field in ["best_depth","completed_runs","recent_layouts","gate_depths","world_completed","worlds"]:
            ck(now[field][world]==raw[field][world],"unchanged regular world "+world+"/"+field)
    ck(now.selected_tool==raw.selected_tool and now.selected_world==raw.selected_world and now.recent_layouts==raw.recent_layouts,"no selection/history reset")
    ck(not FileAccess.file_exists(path+".settlement") and P.new(path).snapshot()==now,"primary canonical and receipt removed")
    copy_file(OLD_RECEIPT,path+".settlement")
    ck(P.new(path).snapshot()==now and not FileAccess.file_exists(path+".settlement"),"actual stale v12 receipt cannot replay")
    # A subsequently paid v13 rank and trade are part of bank identity.
    # Reappearance of the old receipt cannot roll them back or replay loot.
    var later=P.new(path)
    ck(later.base_upgrade("storage") and later.base_exchange("stone","dark_stone",3),"paid actions after old save migration")
    var purchased:Dictionary=later.snapshot()
    copy_file(OLD_RECEIPT,path+".settlement")
    ck(P.new(path).snapshot()==purchased and not FileAccess.file_exists(path+".settlement"),"stale v12 receipt preserves actual later v13 rank and exchange")
func economy()->void:
    var p=P.new("");p._state=crafted(p)
    var recipes:Dictionary=load("res://scripts/base_defs.gd").RECIPES
    var required:={};var phases:=[0,0,0];var total:=0
    var expected_module:={"forge":34820,"storage":40049,"lift":26625,"repair":31195}
    for id in expected_module:
        var sum:=0
        ck(recipes[id].size()==10,"exact ten authored sequential recipes "+id)
        for i in 10:
            for mat in recipes[id][i]:
                var count:int=recipes[id][i][mat]
                ck(typeof(recipes[id][i][mat])==TYPE_INT and count>0 and D.is_collectible(mat),"valid positive existing material "+mat)
                required[mat]=int(required.get(mat,0))+count
                phases[0 if i<3 else (1 if i<6 else 2)]+=count
                sum+=count;total+=count
        ck(sum==expected_module[id],"approved module total "+id)
    ck(total==132689 and phases==[15900,33795,82994] and required.size()==50 and D.resources().keys().all(func(k):return required.has(k)),"all 40 costs use precisely all 50 collectible resources and approved totals")
    # Exactly funded synthetic inherited bank, consume every recipe with a
    # different order than model agent's linear four-module test.
    for mat in required:p._state.resources[mat]=required[mat]
    var before:Dictionary=p.snapshot()
    for rank in range(1,11):
        for id in ["repair","lift","storage","forge"]:
            ck(p.base_next_cost(id)==recipes[id][rank-1],"not a skip: exact next price "+id+str(rank))
            ck(p.base_upgrade(id),"interleaved paid purchase "+id+str(rank))
            for mat in recipes[id][rank-1]:before.resources[mat]-=recipes[id][rank-1][mat]
            before.base_levels[id]=rank
            # The fourth module reaching 5/10 earns the approved new badge.
            # Continue comparing the entire profile; no other delta is allowed.
            if id=="forge" and rank==5:before.unread_achievements.adv_roof=true
            if id=="forge" and rank==10:before.unread_achievements.restoration40=true
            ck(p.snapshot()==before,"only single level and exact debit "+id+str(rank))
    ck(p.base_levels()==MAX and p.snapshot().resources.values().all(func(q):return q==0),"no bank duplication; all exact materials exhausted")
    var ended:Dictionary=p.snapshot()
    ck(not p.base_upgrade("forge") and not p.base_upgrade("storage") and not p.base_upgrade("lift") and not p.base_upgrade("repair") and p.snapshot()==ended,"rank eleven forbidden")
    # Isolate permission graph from affordability. Every ordered pair across
    # all 51 stored resource keys, incl hidden TNT, is tested independently.
    for id in required:p._state.resources[id]=10000
    var funded:Dictionary=p.snapshot()
    ck(p.base_exchange_options()==GROUPS and p.base_exchange_rate()==5,"approved common groups and max rate")
    for a in funded.resources:
        for b in funded.resources:
            var allowed:=false
            for ids in GROUPS.values():
                if a!=b and a in ids and b in ids:allowed=true
            ck(p.base_can_exchange(a,b,1)==allowed,"whitelisted exchange exactly "+a+"→"+b)
    ck(p.snapshot()==funded,"permission checks cannot mutate or generate income")
    for id in GROUPS:
        var a:String=GROUPS[id][0];var b:String=GROUPS[id][1]
        var snapshot:Dictionary=p.snapshot()
        ck(p.base_exchange(a,b,1000),"explicit bulk same-world exchange "+id)
        snapshot.resources[a]-=5000;snapshot.resources[b]+=1000
        ck(p.snapshot()==snapshot,"one exact batch loses four thousand total units "+id)
        ck(p.base_exchange(b,a,100),"reverse exchange not a free conversion "+id)
        snapshot.resources[b]-=500;snapshot.resources[a]+=100
        ck(p.snapshot()==snapshot,"round trip only consumes net bank "+id)
    var total_before:int=p.snapshot().resources.values().reduce(func(a,b):return a+b,0)
    var active:Dictionary=p.begin_run("endless")
    ck(not active.is_empty() and not p.base_exchange("stone","dark_stone",1) and not p.base_upgrade("forge"),"actual reserved attempt fences exchange and build")
    ck(p.snapshot().resources.values().reduce(func(a,b):return a+b,0)==total_before,"active mutation no bank change")
    ck(p.abort_run(),"controlled active attempt abort")
    print("Approved material volume ",total,", common exchange pairs ",GROUPS.values().reduce(func(a,g):return a+g.size()*(g.size()-1),0))
func runtime()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await physics_frame
    var p=g.progression
    var data:Dictionary=crafted(p);data.selected_tool="wood";data.selected_world="fire"
    for mat in data.resources:
        if mat!="tnt":data.resources[mat]=10000
    for rank in [0,1,3,6,9,10]:
        p._state=data.duplicate(true)
        for id in ZERO:p._state.base_levels[id]=rank
        g.reset_run();g.menu_open=true
        ck(g.menu_endless(),"dedicated endless remains available")
        ck(g.depth_m()==0 and g.pick.position==g.START and g.row_offset==0 and g.active_world=="endless","lift never starts deeper "+str(rank))
        var predicted:int=400*(1000+4*rank)/1000
        ck(g.max_durability==predicted and g.durability==predicted,"READY lifted capacity "+str(rank))
        g.drop()
        ck(g.mode==g.FALLING and g.max_durability==predicted and g._base_run_levels.forge==rank,"captured future bonus only "+str(rank))
        var original:Dictionary=p.snapshot()
        ck(not p.base_upgrade("repair") and not p.base_exchange("stone","dark_stone",1) and p.snapshot()==original,"no active action changes captured ranks")
        g.wear_percent_remainder=0
        var exact:=0;var actual:=0
        var resistance:int=int(g.run_resistance)
        for depth in [0,63,64,127,128,191,192,255,256,319,320,500,2000]:
            g.deepest_y=(g.RunLayout.SURFACE_ROW+depth)*g.CELL
            for raw in [1,3,7,9,13,27,777]:
                exact+=raw*(100-resistance)*(100+6*mini(5,depth/64))*(1000-6*rank)
                actual+=g._net_wear(raw)
        var remainder:int=exact%10000000
        ck(actual==exact/10000000 and g.wear_percent_remainder==(remainder/1000 if rank==0 else remainder),"fixed point combined capped pressure, forge and fractional carry "+str(rank))
        for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
        var bench:=Vector2i(-1,-1);var anvils:Array[Vector2i]=[]
        for c:Vector2i in g.tiles:
            if g.tiles[c]==g.WORKBENCH:bench=c
            if g.tiles[c]==g.ANVIL:anvils.append(c)
        g._set_health_units(12001)
        var units:int=g._health_units()
        ck(g.tiles.has(bench) and g._apply_block_strike(bench,g._strike_power(false),4),"real accepted bench transaction "+str(rank))
        var stone:Dictionary=P.ranked_stats("stone",0,0)
        ck(g.effective_tool=="stone" and g.max_durability==int(stone.hp)*(1000+4*rank)/1000 and g._health_units()==units,"bench lift scales capacity, not health or permanent equipment "+str(rank))
        if anvils.size()>0:
            var restore:int=g.max_durability*g.BlockDurability.WEAR_SCALE*(30+rank)/200
            ck(g._apply_block_strike(anvils[0],g._strike_power(false),4) and g._health_units()==mini(units+restore,g.max_durability*g.BlockDurability.WEAR_SCALE),"real accepted anvil heals exactly base+rank "+str(rank))
            if anvils.size()>1:
                g._set_health_units(g.max_durability*g.BlockDurability.WEAR_SCALE-1)
                ck(g._apply_block_strike(anvils[1],g._strike_power(false),4) and g._health_units()==g.max_durability*g.BlockDurability.WEAR_SCALE,"anvil cap never overfills "+str(rank))
        else:ck(false,"generated anvil control")
        g._finish(false,"manual")
        ck(g.effective_tool=="wood" and g.max_durability==predicted and p.snapshot().tools.wood==data.tools.wood and p.snapshot().base_levels==original.base_levels,"terminal restores original effective tool, keeps permanent base")
        ck(g.open_main_menu(),"back to regular menu")
    # Max base benefits must be absent in every normal world.
    for world in ["ordinary","fire","void","temple"]:
        p._state=data.duplicate(true);p._state.base_levels=MAX.duplicate();p._state.selected_world=world
        g.reset_run();g.menu_open=true;ck(g.menu_play(),"regular entry "+world)
        ck(g.active_world==world and g._base_run_levels==ZERO and g.max_durability==400 and g.depth_m()==0,"no benefit in regular READY "+world)
        g.drop()
        g.deepest_y=(g.RunLayout.SURFACE_ROW+900)*g.CELL;g.wear_percent_remainder=0
        ck(g.max_durability==400 and g._net_wear(9999)==9999,"no forged wear or lifted capacity "+world)
        g._finish(false,"manual");g.open_main_menu()
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
func main()->void:
    if P.VERSION!=18:
        ck(false,"new schema is absent");quit(1);return
    receipt();economy();await runtime()
    print("Independent base checks ",checks-failures,"/",checks)
    quit(1 if failures>0 else 0)
