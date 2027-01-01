extends SceneTree
# Natural physics with valid isolated fixture ownership. No injected contacts,
# damage, bonuses, manual charge, time skips, inventory credits or goal events.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const G=preload("res://scripts/advanced_goals.gd")
const WORLDS={"wood":"ordinary","stone":"ordinary","copper":"ordinary","iron":"ordinary","gold":"ordinary","diamond":"ordinary","netherite":"fire","fire":"fire","void":"void","legendary":"temple"}
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    var tool:=String(args[0]) if not args.is_empty() else "wood"
    var seed:=String(args[1]) if args.size()>1 else "advanced-natural-A"
    var world:String=args[2] if args.size()>2 else WORLDS[tool]
    var targeted:=args.has("targeted")
    var restored_base:=args.has("restored_base")
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    var p=g.progression
    if tool!="wood":
        var d:Dictionary=F.historical_all(p)
        for id in d.tools:
            if id!="legendary":
                d.tools[id].durability_rank=6;d.tools[id].efficiency_rank=6;d.tools[id].mastery_rank=6
        for id in p.Artifacts.ITEMS:
            var a:Dictionary=p.Artifacts.ITEMS[id]
            d.collection.seen[a.block]=true;d.collection.artifacts[id]={"attempts":1,"depth":a.min}
        d.collection.blocks=100;d.worlds.temple=true
        for id in p.Defs.TOOLS.legendary.recipe:d.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
        p._state=d
        if not p.craft("legendary") or not p.equip(tool) or not p.select_world("temple" if world=="endless" else world):
            printerr("invalid fixture");quit(2);return
        if tool=="legendary":
            for key in ["durability_rank","efficiency_rank","mastery_rank"]:p._state.tools.legendary[key]=6
        if restored_base:
            for key in p._state.base_levels:p._state.base_levels[key]=10
    p._state.seed_salt=seed.sha256_text().substr(0,32)
    g.reset_run()
    var initial:Dictionary=p.snapshot()
    if world=="endless":
        if not g.open_main_menu(false) or not g.menu_endless():printerr("cannot enter endless");quit(2);return
    g.drop()
    var ticks:=0
    var manual_uses:=0
    while g.mode==g.FALLING and ticks<36000:
        await physics_frame;ticks+=1
        if g.ability_status().usable and (not targeted or _timed(g,tool)) and g.activate_ability():manual_uses+=1
    var end:Dictionary=p.snapshot()
    var evidence:Dictionary=g.goals.snapshot()
    var ok:bool=g.mode==g.ENDED and g.result_summary().get("saved",false) and end.last_run_id==initial.last_run_id+1 and not p._normalize(end).is_empty()
    var expected:Dictionary=initial.duplicate(true)
    G.apply(expected,evidence,{"world":world,"tool":tool},g.depth_m())
    ok=ok and expected.advanced_goals==end.advanced_goals and int(evidence.ability_successes)<=manual_uses
    print("ADVANCED MATRIX ",JSON.stringify({"ok":ok,"tool":tool,"world":world,"depth":g.depth_m(),"uses":manual_uses,"flags":evidence.flags,"energy_mask":evidence.energy_mask,"goals":end.advanced_goals}))
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame
    quit(0 if ok else 1)

# Timing policy only reads the same nearby live blocks/HP the player sees.
func _timed(g,tool:String)->bool:
    if tool=="fire":
        var weak:=0
        for off in g.ABILITY_OFFSETS:
            if g._weak_ability_cell(g._ability_pick_cell()+off):weak+=1
        return weak>=2
    if tool=="stone":return g.block_damage.damaged.has(g.last_hit_cell)
    if tool=="diamond":
        var nearby:=0
        var center:Vector2i=g._ability_pick_cell()
        for y in range(center.y-1,center.y+4):
            for x in range(maxi(0,center.x-2),mini(8,center.x+3)):
                var c:=Vector2i(x,y)
                if g._ability_ordinary(c) and g.BLOCK_HP[g.tiles[c]]>=12 and g.block_hp_remaining(c)>g._strike_power(false):nearby+=1
        var hit:Vector2i=g.last_hit_cell
        if not g._ability_ordinary(hit) or g.BLOCK_HP[g.tiles[hit]]<12:return false
        var remaining:int=g.block_hp_remaining(hit)
        var power:int=g._strike_power(false)
        return nearby>=2 and remaining>power and remaining<=mini(9,power+4)
    return true
