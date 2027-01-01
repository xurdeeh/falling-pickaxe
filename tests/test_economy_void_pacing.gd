extends SceneTree
# Keep the approved shorter Void craft gate. The later economy rebalance
# intentionally changes total rank expenditure across all ten tools.
const P:=preload("res://scripts/progression.gd")
const D:=preload("res://scripts/progression_defs.gd")
const Base:=preload("res://scripts/base_defs.gd")
const OLD_CRAFT:={"end_stone":1550,"purpur":700,"void_crystal":340}
const NEW_CRAFT:={"end_stone":705,"purpur":305,"void_crystal":150}
const NEW_RANKS:={"durability":[{"end_stone":260,"end_stone_bricks":235},{"end_stone":305,"purpur_pillar":220},{"purpur":320,"purple_shulker":110},{"end_stone":400,"crying_obsidian":75},{"end_stone":440,"bedrock":70},{"end_stone":505,"end_portal_frame":95}],"efficiency":[{"end_stone":245,"chorus_plant":180},{"purpur":255,"chorus_flower":195},{"purpur":320,"magenta_glass":145},{"end_stone":335,"amethyst_ore":240},{"purpur":350,"void_crystal":175},{"end_stone":465,"void_crystal":215}]}
const EXPECTED_TOTAL:={"end_stone":3660,"purpur":1550,"void_crystal":540,"end_stone_bricks":235,"purpur_pillar":220,"purple_shulker":110,"crying_obsidian":75,"bedrock":70,"end_portal_frame":95,"chorus_plant":180,"chorus_flower":195,"magenta_glass":145,"amethyst_ore":240}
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
    check(total==EXPECTED_TOTAL,"exact rebalanced spend by resource ID through max Void")
    check(total.values().reduce(func(a,b):return a+b,0)==7315,"approved new rank budget")
    check(price.values().reduce(func(a,b):return a+b,0)<OLD_CRAFT.values().reduce(func(a,b):return a+b,0),"old heavy craft gate remains removed")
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
        p._state.tools[tool]={"owned":true,"durability_rank":6,"efficiency_rank":6,"mastery_rank":6}
    for id in total:p._state.resources[id]=total[id]
    check(not p._normalize(p.snapshot()).is_empty(),"valid isolated pre-void state")
    p._state.tools.fire.efficiency_rank=5
    check(not p.can_craft("void"),"predecessor 6/5 gate unchanged")
    p._state.tools.fire.efficiency_rank=6
    p._state.tools.fire.mastery_rank=5
    check(not p.can_craft("void"),"third branch also gates Void")
    p._state.tools.fire.mastery_rank=6
    check(p.craft("void"),"actual Void craft succeeds")
    for branch:String in ["durability","efficiency"]:
        for rank in range(1,7):
            check(not p.can_craft("legendary"),"legendary remains locked before both 6/6 and Temple")
            check(p.upgrade("void",branch),"paid actual Void upgrade")
            check(p.snapshot().tools.void[branch+"_rank"]==rank,"one rank per atomic payment")
    check(total.keys().all(func(id):return p.snapshot().resources[id]==0),"all exact revised craft and established rank prices consumed")
    # The newly approved third branch is additional, never silently free.
    for rank in range(6):
        var bill:Dictionary=p.get_upgrade_cost("void","mastery")
        check(bill==D.MASTERY_UPGRADES.void[rank] and not p.can_upgrade("void","mastery"),"mastery has independent exact price")
        for id in bill:p._state.resources[id]=bill[id]
        check(p.upgrade("void","mastery") and p.snapshot().tools.void.mastery_rank==rank+1 and bill.keys().all(func(id):return p.snapshot().resources[id]==0),"mastery debit one rank")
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
    var raw:Dictionary=legacy.snapshot();raw.version=16
    preload("res://tests/stage54b_legacy_fixtures.gd").strip_mastery(raw)
    var normalized:Dictionary=legacy._normalize(raw)
    check(not normalized.is_empty(),"old-owned profile still normalizes")
    check(normalized.tools.void=={"owned":true,"durability_rank":3,"efficiency_rank":4,"mastery_rank":0},"ownership and paid ranks preserved unchanged")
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
