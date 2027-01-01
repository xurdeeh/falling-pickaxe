extends SceneTree
# Real generated cells, exact damage transactions. The contact collector is
# independently verified by native runs; this fixture injects its already
# selected secondary list solely to pin the adversarial co-active dedup.
class RecordingGame:
    extends "res://scripts/game.gd"
    var forced_contacts:Array[Vector2i]=[]
    var use_forced:=false
    var extra_hits:Array[Dictionary]=[]
    func _growth_contact_candidates(primary:Vector2i)->Array[Vector2i]:
        if use_forced:return forced_contacts.duplicate()
        return super._growth_contact_candidates(primary)
    func _ability_damage(cell:Vector2i,amount:int)->bool:
        var accepted:=super._ability_damage(cell,amount)
        if accepted:extra_hits.append({"cell":cell,"amount":amount})
        return accepted
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g:=RecordingGame.new()
    g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    g.drop();g.set_physics_process(false)
    var fresh:=Vector2i(-1,-1)
    var main:=Vector2i(-1,-1)
    var neighbours:Array[Vector2i]=[]
    for c:Vector2i in g.tiles:
        if g.tiles[c]==0 and not g.block_damage.damaged.has(c) and fresh.x<0:fresh=c
        if main.x>=0 or int(g.tiles[c]) not in g.layout.replacement_materials():continue
        var adjacent:Array[Vector2i]=[]
        for off:Vector2i in g.ABILITY_OFFSETS:
            if g._ability_ordinary(c+off):adjacent.append(c+off)
        if adjacent.size()>=2 and int(g.tiles[adjacent[0]]) in g.layout.replacement_materials():
            main=c;neighbours=adjacent
    check(fresh.x>=0 and main.x>=0,"actual ordinary fixture cells")
    if fresh.x>=0:
        g.energy.collect(g.EnergyBuffs.RAGE)
        var before:=g.block_hp_remaining(fresh)
        var power:=g._strike_power(false)
        g._apply_block_strike(fresh,power,5)
        check(g.energy.rage_hits==5,"fresh intact normal strike spends one rage charge")
        check(g.block_hp_remaining(fresh)==before-mini(power+3,before-1),"fresh block receives boosted damage with original chip floor")
        g.energy.reset()
    if main.x>=0 and g.tiles.has(main):
        check(g._growth_contact_candidates(main).is_empty(),"no simultaneous primary contact in clear sky => no bonus target")
        var kind:int=g.tiles[main]
        var remain:int=g.block_hp_remaining(main)
        if remain>1:
            var damage:=g.block_damage.collateral_strike(main,kind,remain-1,5)
            if not damage.is_empty():g.journal.save_damage(main,g.block_damage.damaged[main])
        check(g.block_hp_remaining(main)==1,"actual primary prepared with one remaining HP")
        g.energy.collect(g.EnergyBuffs.GROWTH);check(g._sync_energy_size(),"actual growth collider enabled")
        g.energy.collect(g.EnergyBuffs.RAGE);g.energy.collect(g.EnergyBuffs.SHIELD)
        g.ability.reset("copper")
        for i in g.ability.required():g.ability.earn_block()
        check(g.ability.begin(),"Copper wave armed for matching impact")
        g.forced_contacts=neighbours.duplicate()
        g.use_forced=true
        g.extra_hits.clear()
        var before_hp:=g._health_units()
        var first:=neighbours[0]
        var first_before:=g.block_hp_remaining(first)
        check(g._apply_block_strike(main,g._strike_power(false),5),"primary accepted")
        check(g.energy.rage_hits==5 and g.energy.shield_hits==5 and g._health_units()==before_hp,"one primary rage and shield charge, no secondary wear")
        var seen:Dictionary={}
        var duplicate:=false
        for e:Dictionary in g.extra_hits:
            if seen.has(e.cell):duplicate=true
            seen[e.cell]=e.amount
        check(not duplicate and seen.size()<=4,"Copper/Growth/Rage never free-strike same neighbour twice")
        check(seen.has(first) and int(seen[first])==2,"Copper neighbour receives exactly its own single hit")
        check(not g.tiles.has(first) or g.block_hp_remaining(first)==maxi(0,first_before-2),"unbroken shared neighbour demonstrates no double damage")
    g._finish(false)
    g.queue_free();await process_frame;await process_frame
    print("BALANCED CONTACTS ",checks-bad,"/",checks)
    quit(1 if bad else 0)
