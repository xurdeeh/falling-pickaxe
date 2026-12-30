extends SceneTree
# Redistribution contract: shorten the initial Void craft gate without
# reducing the total expenditure of even one resource through max Void.
const P:=preload("res://scripts/progression.gd")
const D:=preload("res://scripts/progression_defs.gd")
const Base:=preload("res://scripts/base_defs.gd")
const OLD_CRAFT:={"end_stone":1550,"purpur":700,"void_crystal":340}
const NEW_CRAFT:={"end_stone":700,"purpur":300,"void_crystal":160}
const OLD_RANKS:={"durability":[{"end_stone":200,"end_stone_bricks":70},{"end_stone":230,"purpur_pillar":60},{"purpur":140,"purple_shulker":45},{"end_stone":300,"crying_obsidian":30},{"end_stone":340,"bedrock":40},{"end_stone":400,"end_portal_frame":60}],"efficiency":[{"end_stone":180,"chorus_plant":65},{"purpur":110,"chorus_flower":70},{"purpur":140,"magenta_glass":80},{"end_stone":250,"amethyst_ore":80},{"purpur":180,"void_crystal":65},{"end_stone":360,"void_crystal":90}]}
const NEW_RANKS:={"durability":[{"end_stone":275,"end_stone_bricks":70},{"end_stone":320,"purpur_pillar":60},{"purpur":240,"purple_shulker":45},{"end_stone":420,"crying_obsidian":30},{"end_stone":465,"bedrock":40},{"end_stone":530,"end_portal_frame":60}],"efficiency":[{"end_stone":260,"chorus_plant":65},{"purpur":190,"chorus_flower":70},{"purpur":240,"magenta_glass":80},{"end_stone":350,"amethyst_ore":80},{"purpur":300,"void_crystal":150},{"end_stone":490,"void_crystal":185}]}
var n:=0
var bad:=0
func check(ok:bool,label:String)->void:
    n+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var price:Dictionary=D.TOOLS.void.recipe
    check(price==NEW_CRAFT and price.values().reduce(func(a,b):return a+b,0)==1160,"lower single pre-craft gate, same three resource types")
    check(D.UPGRADES.void==NEW_RANKS,"cost shifted into the agreed existing rank recipes")
    var total:Dictionary=price.duplicate(true)
    for branch in ["durability","efficiency"]:
        var rows:Array=D.UPGRADES.void[branch]
        check(rows.size()==6,"six ranks "+branch)
        for row:Dictionary in rows:
            check(row.size()==2 and row.values().all(func(v):return typeof(v)==TYPE_INT and v>0) and row.keys().all(func(id):return D.is_collectible(id)),"two positive real material chips per rank")
            for id in row:total[id]=int(total.get(id,0))+int(row[id])
    var original_total:Dictionary=OLD_CRAFT.duplicate(true)
    for branch:String in ["durability","efficiency"]:
        for row:Dictionary in OLD_RANKS[branch]:
            for id in row:original_total[id]=int(original_total.get(id,0))+int(row[id])
    check(total==original_total,"exact spend by resource ID conserved through 6+6")
    check(total.values().reduce(func(a,b):return a+b,0)==6175,"1160 craft + 5015 rank total equals prior 6175")
    check(D.TOOLS.void.requires=="fire" and D.TOOLS.void.world=="void" and D.TOOLS.legendary.requires=="void","no bypass or gate change")
    # Prove actual progression uses those prices; lower craft never bypasses
    # max Fire or max Void and every rank atomically consumes its own bill.
    var p=P.new("")
    for field in ["ordinary","fire"]:
        p._state.worlds[field]=true
        p._state.world_completed[field]=true
        p._state.gate_depths[field]=96 if field=="ordinary" else 128
        p._state.best_depth[field]=p._state.gate_depths[field]
        p._state.completed_runs[field]=1
    p._state.last_run_id=2;p._state.attempt_serial=2
    p._state.worlds.void=true
    for tool in D.LEGACY_TOOL_IDS:
        if tool=="void":break
        p._state.tools[tool]={"owned":true,"durability_rank":6,"efficiency_rank":6}
    for id in total:p._state.resources[id]=total[id]
    check(not p._normalize(p.snapshot()).is_empty(),"valid isolated pre-void state")
    p._state.tools.fire.efficiency_rank=5
    check(not p.can_craft("void"),"predecessor 6/5 gate unchanged")
    p._state.tools.fire.efficiency_rank=6
    check(p.craft("void"),"actual Void craft succeeds")
    for branch:String in ["durability","efficiency"]:
        for rank in range(1,7):
            check(not p.can_craft("legendary"),"legendary remains locked before both 6/6 and Temple")
            check(p.upgrade("void",branch),"paid actual Void upgrade")
            check(p.snapshot().tools.void[branch+"_rank"]==rank,"one rank per atomic payment")
    check(total.keys().all(func(id):return p.snapshot().resources[id]==0),"all exact revised recipe and rank prices consumed through max Void")
    # Old ownership and paid ranks survive normalization unchanged. Prices
    # for unpurchased ranks are intentionally changed in this development build.
    var legacy=P.new("")
    for field in ["ordinary","fire"]:
        legacy._state.worlds[field]=true
        legacy._state.world_completed[field]=true
        legacy._state.gate_depths[field]=96 if field=="ordinary" else 128
        legacy._state.best_depth[field]=legacy._state.gate_depths[field]
        legacy._state.completed_runs[field]=1
    legacy._state.last_run_id=2;legacy._state.attempt_serial=2
    legacy._state.worlds.void=true
    for tool in D.LEGACY_TOOL_IDS:
        legacy._state.tools[tool]={"owned":true,"durability_rank":6 if tool!="void" else 0,"efficiency_rank":6 if tool!="void" else 0}
    legacy._state.tools.void.durability_rank=3
    legacy._state.tools.void.efficiency_rank=4
    legacy._state.resources.end_stone=570
    legacy._state.resources.purpur=200
    var normalized:Dictionary=legacy._normalize(legacy.snapshot())
    check(not normalized.is_empty(),"old-owned profile still normalizes")
    check(normalized.tools.void==legacy.snapshot().tools.void,"ownership and paid ranks preserved unchanged")
    check(normalized.resources==legacy.snapshot().resources,"old bank preserved unchanged")
    var sink:Dictionary={}
    for id in D.TOOLS:
        for k in D.TOOLS[id].recipe:sink[k]=true
        for list in D.UPGRADES[id].values():
            for row in list:for k in row:sink[k]=true
    for list in Base.RECIPES.values():
        for row in list:for k in row:sink[k]=true
    check(sink.size()==50 and D.resources().keys().all(func(id):return sink.has(id)),"all 50 collectible sinks retained")
    print("Void pacing contract ",n-bad,"/",n)
    quit(1 if bad else 0)
