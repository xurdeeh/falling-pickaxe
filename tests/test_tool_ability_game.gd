extends SceneTree
# Synthetic contact fixtures exercise production transactions, not alternate reward code.
# Native natural-pair coverage is separate; all scenes are in-memory.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const C:=Vector2i(3,10)
var n:=0
var bad:=0
func check(ok:bool,what:String)->void:
    n+=1
    if not ok:bad+=1;printerr("FAIL: ",what)
func _initialize()->void:_run.call_deferred()
func init_game(id:String="wood"):
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false;root.add_child(g)
    g.set_physics_process(false)
    if id!="wood":
        var p=g.progression;var d:Dictionary=F.historical_all(p)
        if id=="legendary":
            for k in d.tools:
                if k!="legendary":d.tools[k].durability_rank=6;d.tools[k].efficiency_rank=6
            d.tools.void.mastery_rank=6
            for key in p.Artifacts.ITEMS:
                var a:Dictionary=p.Artifacts.ITEMS[key]
                d.collection.seen[a.block]=true;d.collection.artifacts[key]={"attempts":1,"depth":a.min}
            d.collection.blocks=100;d.worlds.temple=true
            for k in p.Defs.TOOLS.legendary.recipe:d.resources[k]=p.Defs.TOOLS.legendary.recipe[k]
        p._state=d
        if id=="legendary":check(p.craft(id),"legendary fixture craft")
        check(p.equip(id),"genuine permanent tool "+id)
        g.reset_run()
    return g
func put(g,c:Vector2i,k:int)->void:
    g._remove_tile_body(c);g.block_damage.erase(c);g.journal._set_entry(c,0)
    if k<0:g.tiles.erase(c);return
    g.tiles[c]=k
    var b=g._make_tile_body(c,k);b.set_meta(&"cell",c);g.colliders[c]=b
func clear_patch(g,c:Vector2i,r:int=2)->void:
    for x in range(-r,r+1):
        for y in range(-r,r+1):
            if c.x+x>=0 and c.x+x<8:put(g,c+Vector2i(x,y),-1)
func arm(g)->void:
    for i in g.ability.required():g.ability.earn_block()
func hit(g,c:Vector2i,b:float=5.0)->bool:return g._apply_block_strike(c,g._strike_power(false),b)
func dispose(g)->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free()
func _run()->void:
    var g=init_game()
    check(g.has_method("ability_status") and g.has_method("activate_ability"),"game exposes manual slot")
    if bad:dispose(g);await process_frame;quit(1);return
    arm(g)
    check(not g.activate_ability(),"menu/ready cannot activate")
    g.drop()
    check(g.ability.charge==0 and g.ability.tool=="wood","fresh run resets all charge")
    arm(g);check(not g.activate_ability() and g.ability.ready() and not g.ability_status().usable,"full health no consume")
    g._set_health_units(260123)
    for field in ["focus_lost","resume_required","app_paused"]:
        g.mobile.set(field,true)
        check(not g.activate_ability() and g.ability.ready(),field+" does not spend")
        g.mobile.set(field,false)
    var old_token:int=g.run_token
    g.run_token=old_token+1
    check(not g.activate_ability() and g.ability.ready(),"stale reservation cannot spend")
    g.run_token=old_token
    g.pause_run();check(not g.activate_ability() and g.ability.ready(),"pause no consume");g.resume_run()
    check(g.activate_ability() and g._health_units()==292123 and not g.activate_ability(),"wood exact 8 percent, one tap")
    g._activate_buff(g.WORKBENCH)
    check(g.effective_tool!="wood" and g.ability_status().tool=="wood","bench never changes ability")
    arm(g);var before:int=g._health_units();g.activate_ability()
    check(g._health_units()==mini(g.max_durability*1000,before+g.max_durability*80),"wood follows effective maximum")
    clear_patch(g,C);put(g,C,g.TNT);put(g,C+Vector2i.DOWN,g.DIRT);hit(g,C)
    check(g.ability.charge==0 and g.progression.get_run_loot().get("dirt",0)==1,"no TNT primary/collateral charge")
    put(g,C,g.RunLayout.RUNE);put(g,C+Vector2i.LEFT,g.DIRT);put(g,C+Vector2i.RIGHT,g.DIRT)
    while g.tiles.has(C):hit(g,C)
    check(g.ability.charge==1,"only direct rune counted, not its neighbors")
    hit(g,C);check(g.ability.charge==1,"ghost cannot earn charge")
    put(g,C,g.ANVIL);hit(g,C);check(g.ability.charge==1,"anvil cannot earn charge")
    g._finish(false,"manual")
    check(g.ability.charge==0 and not g.activate_ability(),"terminal state cleared")
    dispose(g);await process_frame
    for id in ["stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]:
        g=init_game(id);g.drop();clear_patch(g,C,3)
        check(g.ability_status().tool==id and not g.activate_ability(),"real run starts empty "+id)
        # Gold model independently caps duplicate awards by real direct credits.
        if id=="gold":
            for i in g.ability.required():
                put(g,C,g.DIRT)
                while g.tiles.has(C):hit(g,C,2.0)
        else:arm(g)
        var a=g.ability
        var pw:int=g._strike_power(false)
        match id:
            "stone","diamond","netherite":
                check(g.activate_ability(),id+" activation")
                put(g,C,g.OBSIDIAN);var pre:int=g.block_hp_remaining(C);hit(g,C)
                check(pre-g.block_hp_remaining(C)==mini(9,pw+(2 if id=="netherite" else 4)),id+" actual boosted hard block")
                if id=="stone":check(not a.active() and a.charge==0,"stone one hit")
                elif id=="diamond":
                    for i in 11:
                        put(g,C,g.STONE);hit(g,C)
                    check(not a.active(),"diamond hard-only timeout")
                else:
                    check(a.hits==5,"netherite 5 left")
                    for i in 5:put(g,C,g.OBSIDIAN);hit(g,C)
                    check(not a.active(),"netherite exactly 6")
            "copper":
                put(g,C,g.STONE)
                for off in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:put(g,C+off,g.OBSIDIAN)
                put(g,C+Vector2i.UP,g.TNT)
                check(g.activate_ability(),"copper armed");hit(g,C)
                var damaged:=0
                for off in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
                    if g.block_hp_remaining(C+off)==14:damaged+=1
                check(damaged==2 and g.block_hp_remaining(C+Vector2i.UP)==1 and not a.active(),"wave exactly 2, no TNT")
                var wave_origin:=C+Vector2i.LEFT
                var before_money:Dictionary=g.progression.get_run_loot()
                var health:int=g._health_units()
                # A partially paid, newly damaged cell survives an unload/reload identically.
                var entry:Dictionary=g.journal.damage(wave_origin)
                check(not entry.is_empty() and entry.hp==14 and g.block_damage.damaged[wave_origin]==entry,"wave saves actual cumulative paid + HP")
                g._unload_chunk(g.RunLayout.chunk_index(wave_origin.y))
                g._load_chunk(g.RunLayout.chunk_index(wave_origin.y))
                # Test fixture material may differ from generated map, but the canonical
                # damage entry and actual health/loot must not change in either case.
                check(g.journal.damage(wave_origin)==entry and g._health_units()==health and g.progression.get_run_loot()==before_money,"streaming doesn't replay collateral loot/wear")
            "iron":
                check(g.activate_ability(),"iron activation");var units:int=g._health_units()
                # Twelve pristine HP4 blocks with an immutable budget of 2.5;
                # strong enough power (rank-zero iron) chosen using active bench when needed.
                var expected_num:=0
                for i in 12:
                    put(g,C,g.OBSIDIAN)
                    hit(g,C,2.5)
                    var paid:int=g.block_damage.damaged[C].paid
                    expected_num+=paid*(100-int(g.run_resistance))*7
                check(units-g._health_units()==expected_num/1000 and not a.active(),"iron 30 percent over exactly 12, fixed point")
            "gold":
                check(g.activate_ability(),"gold armed after 105 genuine direct records")
                for i in 6:
                    put(g,C,g.DIRT)
                    while g.tiles.has(C):hit(g,C,2.0)
                check(g.ability_message=="Бонус за забег +6","HUD shows actual extra yield")
                check(not a.active() and a.charge==0 and g.destroyed_count==111,"gold never inflates physical counters or charges")
                if g.progression.has_method("get_run_ability_bonus"):
                    check(g.progression.get_run_ability_bonus().get("dirt",0)==6 and g.progression.get_run_loot().dirt==111,"six bonus, separate physical tally")
                else:check(false,"real progression gold API integrated")
            "fire":
                g.pick.position=g.cell_to_local(C)+Vector2(30,30)
                check(not g.activate_ability() and a.ready(),"fire no target no consume")
                for off in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:put(g,C+off,g.STONE)
                check(g.activate_ability() and g.destroyed_count==3 and a.charge==0 and not a.active(),"fire burns max three with remaining 6; no charge")
            "void":
                g.pick.position=g.cell_to_local(C)+Vector2(30,30)
                check(not g.activate_ability() and a.ready(),"void no target no consume")
                put(g,C+Vector2i(2,1),g.DIAMOND);put(g,C+Vector2i(-1,1),g.EMERALD)
                check(g.activate_ability() and a.anchor==C+Vector2i(-1,1),"nearest visible rare below")
                g.mobile.focus_lost=true;g._step_ability();g.mobile.focus_lost=false
                check(a.ticks==48,"timed pull freezes in background")
                var pull:Dictionary=a.snapshot()
                g.pick.linear_velocity=Vector2(350,12);g._step_ability()
                check(g.pick.linear_velocity.x==350,"previous solver impulse outside cap is not overwritten")
                g.ability.restore(pull,"void")
                g.pick.linear_velocity=Vector2(20,88)
                for i in 48:g._step_ability()
                check(not a.active() and is_equal_approx(g.pick.linear_velocity.x,-70) and g.pick.linear_velocity.y==88,"48 sim ticks; cumulative impulse 90 only on x")
            "legendary":
                put(g,C,g.OBSIDIAN);put(g,C+Vector2i.LEFT,g.OBSIDIAN);put(g,C+Vector2i.RIGHT,g.TNT);put(g,C+Vector2i.DOWN,g.RunLayout.RUNE)
                check(g.activate_ability(),"echo armed");hit(g,C)
                var hp:int=g.block_hp_remaining(C)
                check(a.ticks==12 and a.anchor==C,"echo anchored to actual absolute cell")
                g.pause_run();g._step_ability();g.resume_run()
                check(a.ticks==12,"echo does not advance during pause")
                for i in 11:g._step_ability()
                check(g.block_hp_remaining(C)==hp,"echo not early")
                g._step_ability()
                check(g.block_hp_remaining(C)==hp-maxi(1,pw/2) and g.block_hp_remaining(C+Vector2i.LEFT)==14,"echo center half and neighboring two")
                check(g.tiles.has(C+Vector2i.RIGHT) and g.block_hp_remaining(C+Vector2i.DOWN)==g.BLOCK_HP[g.RunLayout.RUNE] and not a.active(),"no echo special-chain")
        dispose(g);await process_frame
    await process_frame;OS.delay_msec(350);await process_frame
    print("ABILITY_GAME ",n," checks; failures=",bad);quit(mini(1,bad))
