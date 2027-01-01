extends SceneTree
# Focused engine transaction fixture: direct accepted strikes on real
# generated hard blocks, no player-profile use and no resource award/settlement.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var n:=0
var bad:=0
func ck(ok:bool,what:String)->void:
    n+=1
    if not ok:bad+=1;printerr("FAIL: "+what)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    var p=g.progression
    var d:Dictionary=F.historical_all(p)
    for id in d.tools:
        if id=="legendary":continue
        d.tools[id].durability_rank=6;d.tools[id].efficiency_rank=6;d.tools[id].mastery_rank=6
    d.seed_salt="advanced-hard-targets".sha256_text().substr(0,32)
    p._state=d;ck(p.equip("diamond"),"native diamond")
    g.reset_run();g.drop();g.set_physics_process(false)
    for i in 8:g._load_chunk(i)
    var hard:Array[Vector2i]=[]
    for c:Vector2i in g.tiles:
        if g._ability_ordinary(c) and g.BLOCK_HP[g.tiles[c]]>=12:hard.append(c)
        if hard.size()==2:break
    ck(hard.size()==2,"distinct actual generated hard cells")
    if bad:quit(1);return
    for c:Vector2i in g.tiles.keys():
        if c in hard or not g._ability_ordinary(c):continue
        g.break_cluster(c,false,true,false)
        if g.ability.ready():break
    ck(g.ability.ready() and p._total>=g.ability.required(),"legally credited charge")
    var power:int=g._strike_power(false)
    for c in hard:
        while g.tiles.has(c) and g.block_hp_remaining(c)>mini(9,power+4):g._apply_block_strike(c,power,5)
        ck(g.tiles.has(c) and g.block_hp_remaining(c)>power,"pre-cracked live target requires bonus")
    ck(g.activate_ability(),"real manual activation")
    ck(not g.goals.s.flags.has("extra_diamond"),"tap alone not a proof")
    var before_a:int=g.block_hp_remaining(hard[0])
    ck(g._apply_block_strike(hard[0],power,5) and before_a>power,"first extra damage breaks actual hard cell")
    ck(not g.goals.s.flags.has("extra_diamond"),"only one distinct cell not sufficient")
    var before_b:int=g.block_hp_remaining(hard[1])
    ck(g._apply_block_strike(hard[1],power,5) and before_b>power,"second extra damage breaks different hard cell")
    ck(g.goals.s.flags.has("extra_diamond"),"actual two distinct-cell accepted proof")
    ck(g.goals.s.diamond_cells.size()==2,"bounded evidence")
    ck(p.snapshot().advanced_goals.counts.extra_diamond==0,"no speculative settlement or award")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame
    print("ADVANCED TRANSACTION ",n-bad,"/",n)
    quit(1 if bad>0 else 0)
