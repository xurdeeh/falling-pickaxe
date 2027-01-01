extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    var p=g.progression
    check(p.snapshot().resources.size()==51 and p.snapshot().resources.has("tnt"),"legacy TNT stored key remains")
    check(p.get_resource_defs().size()==50 and not p.get_resource_defs().has("tnt"),"TNT hidden from visible inventory")
    p._state.resources.tnt=37
    g.drop()
    check(not p.record_block("tnt",g.run_token),"authoritative TNT accrual forbidden")
    check(not p.record_block("anvil",g.run_token) and not p.record_block("workbench",g.run_token),"new special resources rejected")
    var tnt_cell:=find_cell(g,g.TNT)
    var initial:int=g.destroyed_count
    var removed:int=g.break_cluster(tnt_cell)
    check(removed>1 and not p.get_run_loot().has("tnt") and p.get_run_loot().values().reduce(func(a,b):return a+b,0)==removed-1 and g.destroyed_count==initial+removed,"actual TNT cluster only collectible collateral")
    check(g.break_cluster(tnt_cell)==0,"removed TNT cannot repeat")
    g._finish(false)
    check(p.snapshot().resources.tnt==37 and not p.latest_loot.has("tnt"),"legacy TNT count retained exactly after finish")
    check(g.TERRAIN_ART.size()==57,"stable appended terrain definitions including temple")
    if g.TERRAIN_ART.size()==57:
        check(g.TERRAIN_ART[43]=="anvil" and g.TERRAIN_ART[44]=="workbench" and g.BLOCK_HP[43]==1 and g.BLOCK_HP[44]==1,"two HP1 special IDs")
        g.reset_run();g.drop();var original=p.snapshot();var token:int=g.run_token
        for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
        var anvils:Array=[];var benches:Array=[]
        for cell in g.tiles:
            if g.tiles[cell]==43:anvils.append(cell)
            elif g.tiles[cell]==44:benches.append(cell)
        check(anvils.size()==3 and benches.size()==3,"finite 3 of each in real map")
        if anvils.size()==3 and benches.size()==3:
            g.durability=200;g.wear_remainder=750
            check(g._apply_block_strike(anvils[0],g._strike_power(false),10) and g.durability==260 and g.wear_remainder==750 and g.anvil_count==1,"exact fractional heal without wear")
            check(not g._apply_block_strike(anvils[0],g._strike_power(false),10) and g.anvil_count==1,"single use repair")
            g.durability=200;g.wear_remainder=500
            var rid:int=g.pick.get_instance_id();var pos:Vector2=g.pick.position;var vel:Vector2=g.pick.linear_velocity
            check(g._apply_block_strike(benches[0],g._strike_power(false),10) and g.effective_tool=="stone" and g.max_durability==500 and g.durability==200 and g.wear_remainder==500,"next tier keeps exact absolute current HP and milliwear")
            check(g.pick.get_instance_id()==rid and g.pick.position==pos and g.pick.linear_velocity==vel and g.pick_tex.resource_path==p.get_tool_defs().stone.texture,"same rigidbody and temporary visual")
            check(g._apply_block_strike(benches[1],g._strike_power(false),10) and g.effective_tool=="copper" and g._apply_block_strike(benches[2],g._strike_power(false),10) and g.effective_tool=="iron" and g.max_durability==781 and g.run_resistance==3 and g.durability==200 and g.wear_remainder==500,"three successive tier changes, no absolute HP recovery")
            check(p.snapshot()==original and p.active_token()==token and g.active_tool=="wood" and p.get_run_loot().is_empty(),"no permanent ownership/loot/gate or original token changes")
            check(g._apply_block_strike(anvils[1],g._strike_power(false),5) and g.durability==317 and g.wear_remainder==350,"only real anvil adds exact 15% of effective max (117.15 HP)")
            check(g.pause_run() and not g._apply_block_strike(anvils[2],g._strike_power(false),5) and g.tiles.has(anvils[2]),"manual pause blocks benefit")
            check(g.resume_run(),"actual resume")
            g.durability=g.max_durability;g.wear_remainder=500
            check(g._apply_block_strike(anvils[2],g._strike_power(false),5) and g.durability==g.max_durability and g.wear_remainder==0,"repair capped, no fractional carry beyond full")
            g._finish(false);check(g.effective_tool=="wood" and g.void_overcharge==0 and p.snapshot().selected_tool=="wood" and p.latest_run.tool=="wood","terminal temporary tier cleared, original earned run")
            g.reset_run();check(g.max_durability==400 and g.effective_tool=="wood" and g.bench_count==0 and g.anvil_count==0 and g.special_removed==0,"reset clears buffs")
    if g.TERRAIN_ART.size()==57:
        for kind in [g.ANVIL,g.WORKBENCH]:
            var tex:Texture2D=g.art[kind];var path:String="res://assets/"+g.TERRAIN_ART[kind]+".png"
            var raw:=Image.new();raw.load_png_from_buffer(FileAccess.get_file_as_bytes(path));raw.convert(Image.FORMAT_RGBA8)
            var imported:Image=tex.get_image();imported.convert(Image.FORMAT_RGBA8)
            var exact:=true
            for y in range(128):
                for x in range(128):
                    var a:=raw.get_pixel(x,y);var b:=imported.get_pixel(x,y)
                    if a.a!=b.a or (a.a>0 and a!=b):exact=false
            check(exact and tex.get_size()==Vector2(128,128) and tex.resource_path==path,"exact imported J visible RGBA "+g.TERRAIN_ART[kind])
            var wanted:= "2f4160d4f11b60b641a139e67513e07faeb4f84c74c8b0d6653fbee66acac4c5" if kind==g.ANVIL else "baced09bb80a2e3de0c9b5403311212ef814af108d18963fe269d7ab70e02615"
            check(FileAccess.get_sha256(path)==wanted,"approved J source SHA "+g.TERRAIN_ART[kind])
        var all_maps:=true;var rare_preserved:=true;var exactly_slots:=true
        for world in ["ordinary","fire","void"]:
            for section in range(4):
                var generated=g.RunLayout.new(g.RunLayout.attempt_seed("fixture-buffs",section+1,world),world)
                var counts:Dictionary={};var original:Dictionary={}
                for chunk in range(6):
                    var base:PackedInt32Array=generated.base_chunk(chunk)
                    var now:PackedInt32Array=generated.chunk(chunk)
                    for i in base.size():
                        counts[now[i]]=int(counts.get(now[i],0))+1;original[base[i]]=int(original.get(base[i],0))+1
                        if base[i]!=now[i]:
                            var surface_grass:bool=world=="ordinary" and chunk==0 and i<g.COLS and generated.surface_heights[i]==g.RunLayout.SURFACE_ROW and now[i]==g.GRASS
                            exactly_slots=exactly_slots and (now[i] in [g.TNT,g.ANVIL,g.WORKBENCH] or surface_grass)
                            rare_preserved=rare_preserved and base[i] in generated.replacement_materials()
                check(counts.get(g.ANVIL,0)==3 and counts.get(g.WORKBENCH,0)==3 and counts.get(g.TNT,0)==(6 if world=="ordinary" else 3),"exact finite buffs and bounded TNT distribution "+world+"/"+str(section))
                all_maps=all_maps and original.keys().all(func(k):return counts.has(k))
        check(all_maps and rare_preserved and exactly_slots,"all12 generated layouts retain base materials; overlays only common slots")
        # The selected artwork's actual visible alpha and existing physics
        # body must agree. Query the actual PhysicsServer static shape in a
        # transparent side recess, then real visible top/neck/base.
        g.reset_run();await physics_frame
        var c_anvil:=Vector2i(-1,-1)
        for c in g.tiles:
            if g.tiles[c]==g.ANVIL:c_anvil=c;break
        check(g.break_cluster(c_anvil,true)==0 and g.tiles.has(c_anvil) and g.anvil_count==0,"forged READY special helper cannot activate")
        if not g.tiles.has(c_anvil):g.reset_run();await physics_frame
        var body:StaticBody2D=g.colliders[c_anvil]
        check(body.get_child_count()==4,"J anvil four fitted rectangular shapes, not a square")
        var space:PhysicsDirectSpaceState2D=g.get_world_2d().direct_space_state
        var corners:=[Vector2(-25,0),Vector2(25,0),Vector2(-25,-20),Vector2(0,0),Vector2(0,25)]
        for i in corners.size():
            var query:=PhysicsPointQueryParameters2D.new();query.position=body.position+corners[i];query.collision_mask=1
            var inside:=false
            for result in space.intersect_point(query):
                if result.collider==body:inside=true
            check(inside==(i>=2),"actual physical alpha recess/plate/neck/base point "+str(i))
        var before:Dictionary=p.snapshot()
        g.drop();var old_body:StaticBody2D=g.colliders[c_anvil]
        g.reset_run();g.drop();g.pending.clear();g._on_contact(old_body)
        check(g.pending.is_empty(),"stale collider generation cannot hit new run")
        g.reset_run();g.drop()
        # Chain with both special neighbours: no bonus activation, no damage
        # to their cells, ordinary resource ledger remains exact.
        var tnt:=find_cell(g,g.TNT);var extra:=tnt+Vector2i(1,0);var ca:=tnt+Vector2i(0,1);var cb:=tnt+Vector2i(1,1)
        g.tiles[extra]=g.TNT;g.tiles[ca]=g.ANVIL;g.tiles[cb]=g.WORKBENCH
        var hp_before:int=g.durability
        check(g.break_cluster(ca)==0 and g.tiles.has(ca),"direct non-contact helper cannot consume anvil")
        check(g._apply_block_strike(tnt,2,4),"actual primary TNT chain")
        check(g.tiles.has(ca) and g.tiles.has(cb) and g.anvil_count==0 and g.bench_count==0 and g.tnt_count==2 and g.durability==hp_before-4,"TNT preserves both buff cells and one primary wear")
        check(p.get_run_loot().values().reduce(func(a,b):return a+b,0)+g.special_removed==g.destroyed_count,"TNT chain exact collectible + special ledger")
        # Real locked Void profile fixture used only to exercise top-tier
        # run-local effect and original rank inheritance.
        g.reset_run();p._state=Fixtures.historical_all(p)
        p._state.selected_world="void";p._state.selected_tool="void";p._state.tools.void.durability_rank=4;p._state.tools.void.efficiency_rank=4
        g.reset_run();g.drop()
        for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
        var void_profile:Dictionary=p.snapshot();var void_benches:Array=[]
        for c in g.tiles:
            if g.tiles[c]==g.WORKBENCH:void_benches.append(c)
        for i in void_benches.size():
            check(g._apply_block_strike(void_benches[i],g._strike_power(false),6) and g.effective_tool=="void" and g.void_overcharge==i+1 and g.max_durability==2479 and g.durability==2479,"Void overcharge exactly one, capped at three "+str(i))
        check(p.snapshot()==void_profile and g.run_resistance==12,"Void buff does not touch rank/profile")
        var synthetic_extra:=Vector2i(-1,-1)
        for c in g.tiles:
            if g.tiles[c]!=g.TNT and not g.is_run_buff(g.tiles[c]):synthetic_extra=c;break
        var former_id:int=g.tiles[synthetic_extra];g.tiles[synthetic_extra]=g.WORKBENCH
        check(not g._apply_block_strike(synthetic_extra,g._strike_power(false),4) and g.tiles.has(synthetic_extra) and g.bench_count==3 and g.void_overcharge==3,"defensive fourth-bench rejection, no infinite overcharge or removal")
        g.tiles[synthetic_extra]=former_id
        var target:=Vector2i(-1,-1)
        for c in g.tiles:
            if g.BLOCK_HP[g.tiles[c]]>=10:target=c;break
        var old_hp:int=g.block_hp_remaining(target)
        check(not g._apply_block_strike(target,2,6) and g.block_hp_remaining(target)==old_hp,"only actual effective hit strength accepted")
        g._apply_block_strike(target,8,6)
        check(g.block_hp_remaining(target)==old_hp-8,"maximum overcharged Void normal eight damage, genuine per-cell wear")
        g._finish(false);check(g.void_overcharge==0 and g.effective_tool=="void" and p.snapshot().selected_tool=="void","terminal top-tier power reset")
        # Bench upgrades preserve original ranks.
        g.reset_run();p._state.selected_tool="gold";p._state.tools.gold.efficiency_rank=2;p._state.tools.gold.durability_rank=4;g.reset_run();g.drop()
        for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
        var gold_benches:Array=[]
        for c in g.tiles:
            if g.tiles[c]==g.WORKBENCH:gold_benches.append(c)
        check(g._apply_block_strike(gold_benches[0],g._strike_power(false),4) and g.effective_tool=="diamond" and g.max_durability==1269 and g.run_resistance==7 and g.durability==1016 and g.wear_remainder==0,"full ranked gold to diamond changes only max/appearance, no repair or resistance downgrade")
        var partial:=Vector2i(-1,-1)
        for c in g.tiles:
            if g.BLOCK_HP[g.tiles[c]]>=10:partial=c;break
        g._apply_block_strike(partial,g._strike_power(false),9)
        var partial_before:Dictionary=g.block_damage.damaged[partial].duplicate(true)
        var hp_before_bench:int=g.durability;var wear_before_bench:int=g.wear_remainder
        check(g._apply_block_strike(gold_benches[1],g._strike_power(false),4) and g.effective_tool=="netherite" and g.max_durability==1587 and g.durability==hp_before_bench and g.wear_remainder==wear_before_bench,"fractional absolute current HP stays identical after partial block and next tier")
        check(g.block_damage.damaged[partial]==partial_before,"temporary tier switching preserves existing block damage and first-hit wear budget")
        # Gold is mandatory. As capacity increases,
        # the physical iron→gold bench must not repair *or* cut current/max HP.
        g.reset_run();p._state=Fixtures.historical_all(p)
        p._state.selected_tool="iron";g.reset_run();g.drop()
        for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
        var iron_benches:Array=[]
        for c in g.tiles:
            if g.tiles[c]==g.WORKBENCH:iron_benches.append(c)
        g.durability=530;g.wear_remainder=375
        var iron_capacity:int=g.max_durability;var iron_hp:int=g._health_units()
        var iron_power:int=g.run_power;var iron_state:Dictionary=p.snapshot()
        check(iron_benches.size()==3,"all three actual iron-run benches loaded")
        if iron_benches.size()==3:
            check(g._apply_block_strike(iron_benches[0],g._strike_power(false),7) and g.effective_tool=="gold" and g.max_durability==977 and g.max_durability>iron_capacity and g._health_units()==iron_hp and g.run_power>=iron_power and g.run_resistance==p.get_tool_defs().gold.resistance,"iron→gold exact HP, capacity, higher gold resistance and no power downgrade")
            check(g._apply_block_strike(iron_benches[1],g._strike_power(false),7) and g.effective_tool=="diamond" and g._health_units()==iron_hp and g.max_durability==p.get_tool_defs().diamond.hp and p.snapshot()==iron_state,"following real bench advances gold→diamond without free repair or permanent change")
        g.reset_run();p._state=p._defaults();g.reset_run();g.drop()
        var focus_anvil:=Vector2i(-1,-1)
        for c in g.tiles:
            if g.tiles[c]==g.ANVIL:focus_anvil=c;break
        g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
        check(paused and not g._apply_block_strike(focus_anvil,2,5) and g.anvil_count==0,"background cannot activate a buff")
        g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
        check(paused and g.anvil_count==0,"focus return alone does not activate")
        var down:=InputEventScreenTouch.new();down.index=0;down.position=g.front.pause_action_rect("continue",g.mobile.safe_area).get_center();down.pressed=true;g.mobile.handle_event(down,1000)
        var up:=InputEventScreenTouch.new();up.index=0;up.position=down.position;up.pressed=false;g.mobile.handle_event(up,1050)
        check(not paused and g.anvil_count==0,"fresh explicit resume preserves unconsumed buff")
        # Same actual scene, ordinary physical capsules and fitted J anvil
        # in a controlled single-cell chamber. Collision signal, not fake input.
        g.reset_run()
        for child in g.collider_root.get_children():g.collider_root.remove_child(child);child.queue_free()
        g.tiles.clear();g.colliders.clear()
        var chamber:=Vector2i(3,12);g.tiles[chamber]=g.ANVIL
        var fitted:StaticBody2D=g._make_tile_body(chamber,g.ANVIL);fitted.set_meta(&"cell",chamber);g.colliders[chamber]=fitted
        g.pick.position=Vector2((chamber.x+0.5)*60,chamber.y*60-50);await physics_frame;g.drop();g.durability=200;g.pick.linear_velocity=Vector2(0,35);g.pick.angular_velocity=0.0
        for i in range(90):
            if g.anvil_count>0:break
            await physics_frame
        check(g.anvil_count==1 and not g.tiles.has(chamber) and g.contact_count==1 and g.durability==260 and p.get_run_loot().is_empty(),"actual fitted anvil collision heals once, no loot")
        # Real persisted migration/profile round trip under isolated XDG.
        var Model=load("res://scripts/progression.gd");var seed=Model.new("");var data:Dictionary=seed.snapshot();data.resources.tnt=392
        var path:="user://stage52-legacy-tnt.json";var save:=FileAccess.open(path,FileAccess.WRITE);save.store_string(JSON.stringify(data));save.close()
        var loaded=Model.new(path);var run:Dictionary=loaded.begin_run()
        check(loaded.snapshot().resources.tnt==392 and not loaded.get_resource_defs().has("tnt") and not loaded.record_block("tnt",run.token),"old persisted TNT retained and invisible")
        check(loaded.record_block("stone",run.token) and loaded.finish_run(1,false,run.token) and Model.new(path).snapshot().resources.tnt==392 and Model.new(path).snapshot().resources.stone==1,"ordinary save transaction never changes legacy TNT")
    g.sfx.stop_all();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage5.2 run buffs: %d / %d checks passed"%[checks-bad,checks]);quit(1 if bad else 0)

# Select an actual generated tile; never assume the old authored coordinates.
func find_cell(g,kind:int)->Vector2i:
    for c:Vector2i in g.tiles:
        if g.tiles[c]==kind:return c
    assert(false,"required generated material "+str(kind))
    return Vector2i(-1,-1)
