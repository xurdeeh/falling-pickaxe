extends SceneTree
# Controlled accepted-contact engine fixture. Uses genuine generated blocks,
# valid manual charge and a real picked-up Rage tile, never award/settlement.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var bad:=0
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: "+what)
func _initialize()->void:_run.call_deferred()
func make(tool:String,seed:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    var p=g.progression
    var d:Dictionary=F.historical_all(p)
    for id in d.tools:
        if id=="legendary":continue
        d.tools[id].durability_rank=6;d.tools[id].efficiency_rank=6;d.tools[id].mastery_rank=6
    d.seed_salt=seed.sha256_text().substr(0,32)
    p._state=d;ck(p.equip(tool),"genuine permanent "+tool)
    g.reset_run();g.drop();g.set_physics_process(false)
    for i in 12:g._load_chunk(i)
    return g
func main_cell(g,wanted_hp:int,require_neighbor:bool)->Vector2i:
    for c:Vector2i in g.tiles:
        if not g._ability_ordinary(c) or g.BLOCK_HP[g.tiles[c]]!=wanted_hp:continue
        if not require_neighbor:return c
        for off in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
            var a:Vector2i=c+off
            if g._ability_ordinary(a) and int(g.tiles[a]) in g.layout.replacement_materials():return c
    return Vector2i(-1,-1)
func neighbors(g,c:Vector2i)->Array[Vector2i]:
    var out:Array[Vector2i]=[]
    for off in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
        var a:Vector2i=c+off
        if g._ability_ordinary(a) and int(g.tiles[a]) in g.layout.replacement_materials():out.append(a)
    return out
func charge(g,protected:Array)->void:
    for c:Vector2i in g.tiles.keys():
        if c in protected or not g._ability_ordinary(c):continue
        g.break_cluster(c,false,true,false)
        if g.ability.ready():break
    ck(g.ability.ready() and g.progression._total>=g.ability.required(),"legally credited charge")
func pickup_rage(g)->void:
    for pair in 100:
        var overlay:Dictionary=g.layout.energy_overlay(pair)
        for c:Vector2i in overlay:
            if overlay[c]!=g.EnergyBuffs.RAGE:continue
            g._load_chunk(g.RunLayout.chunk_index(c.y))
            if not g.tiles.has(c):continue
            ck(g._apply_block_strike(c,g._strike_power(false),5),"real generated Rage pickup")
            ck(g.energy.rage_hits==g.EnergyBuffs.RAGE_HITS,"active Rage")
            return
    ck(false,"find real Rage")
func dispose(g)->void:
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame
func _run()->void:
    # Rage alone supplies exactly the damage of the max stack. Netherite
    # must not get positive extra-cell/tactic/dual-effect credit.
    var g=await make("netherite","effect-counterfactual-nether")
    var c:=main_cell(g,12,false)
    ck(c.x>=0,"actual HP12 hard cell")
    if c.x<0:quit(1);return
    for a in neighbors(g,c):g.break_cluster(a,false,false,false)
    charge(g,[c])
    ck(g.activate_ability(),"Netherite manual activation")
    pickup_rage(g)
    var power:int=g._strike_power(false)
    var before:int=g.block_hp_remaining(c)
    ck(power==4 and before==12,"exact native counterfactual fixture")
    g._apply_block_strike(c,power,5)
    ck(before-g.block_hp_remaining(c)==7,"unchanged max-stack damage")
    ck(g.goals.s.energy_mask&2!=0,"Rage contributed real primary delta")
    ck(g.goals.s.ability_successes==0,"Rage-dominated Netherite not successful")
    ck(g.goals.s.nether_extra_cells.is_empty(),"no extra cell from dominated ability")
    ck(g.goals.s.combo_mask==0,"no falsely dual effect")
    await dispose(g)

    # Chip-floor clipping erases Stone's nominal extra power; the same
    # contact without the manual ability still deals all five actual HP.
    g=await make("stone","effect-counterfactual-chip")
    c=main_cell(g,6,false)
    ck(c.x>=0,"actual HP6 intact chip-floor cell")
    if c.x<0:quit(1);return
    for a in neighbors(g,c):g.break_cluster(a,false,false,false)
    charge(g,[c]);ck(g.activate_ability(),"Stone manual activation");pickup_rage(g)
    power=g._strike_power(false);before=g.block_hp_remaining(c)
    g._apply_block_strike(c,power,5)
    ck(before-g.block_hp_remaining(c)==5,"unchanged chip-floor damage")
    ck(g.goals.s.ability_successes==0 and g.goals.s.combo_mask==0,"clipped nominal Stone boost not credited")
    await dispose(g)

    # Positive control: stronger Stone power really adds one primary HP;
    # Rage independently adds real damage to an available neighboring cell.
    g=await make("stone","effect-counterfactual-dual")
    c=main_cell(g,12,true)
    ck(c.x>=0,"actual hard cell with adjacent host")
    if c.x<0:quit(1);return
    var rests:=neighbors(g,c)
    var protect:Array=[c];protect.append_array(rests)
    charge(g,protect);ck(g.activate_ability(),"manual +4");pickup_rage(g)
    power=g._strike_power(false);before=g.block_hp_remaining(c)
    var other_before:=0
    for a in rests:other_before+=g.block_hp_remaining(a)
    g._apply_block_strike(c,power,5)
    var other_after:=0
    for a in rests:
        if g.tiles.has(a):other_after+=g.block_hp_remaining(a)
    ck(before-g.block_hp_remaining(c)==6 and other_before>other_after,"two genuine damage outcomes")
    ck(g.goals.s.ability_successes==1 and g.goals.s.energy_mask&2!=0 and g.goals.s.combo_mask&2!=0,"both independently useful")
    await dispose(g)

    # Positive control without a competing effect.
    g=await make("netherite","effect-counterfactual-alone")
    c=main_cell(g,12,false);ck(c.x>=0,"fresh hard block")
    charge(g,[c]);ck(g.activate_ability(),"manual +2")
    power=g._strike_power(false);before=g.block_hp_remaining(c)
    g._apply_block_strike(c,power,5)
    ck(before-g.block_hp_remaining(c)==6 and g.goals.s.ability_successes==1 and g.goals.s.nether_extra_cells.size()==1,"unmasked genuine ability retained")
    ck(g.goals.s.combo_mask==0,"no energy means no dual proof")
    await dispose(g)
    print("ADVANCED EFFECT ATTRIBUTION ",checks-bad,"/",checks)
    quit(1 if bad>0 else 0)
