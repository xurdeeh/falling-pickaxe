extends SceneTree
# TDD: test only public production behavior and strict migration.
const EXPECTED={"wood":[{"stone":23,"dark_stone":10},{"coal_ore":23,"iron_ore":10},{"dark_stone":24,"copper_ore":13},{"dirt":16,"dark_stone":27},{"dirt":26,"coal_ore":21},{"coal_ore":9,"stone":39}],"stone":[{"dark_stone":45,"gravel":10},{"stone":35,"copper_ore":25},{"red_ore":26,"stone":39},{"dark_stone":34,"red_ore":22},{"stone":40,"dark_stone":35},{"coal_ore":41,"stone":48}],"copper":[{"coal_ore":23,"dark_stone":53},{"amethyst_ore":14,"stone":59},{"iron_ore":51,"gravel":42},{"stone":59,"gravel":30},{"coal_ore":45,"iron_ore":54},{"lapis_ore":55,"iron_ore":50}],"iron":[{"stone":55,"iron_ore":55},{"amethyst_ore":66,"stone":57},{"copper_ore":24,"dark_stone":106},{"stone":79,"coal_ore":54},{"dark_stone":120,"obsidian":53},{"red_ore":40,"stone":133}],"gold":[{"dark_stone":137,"lapis_ore":31},{"stone":139,"diamond_ore":140},{"gold_ore":119,"lapis_ore":70},{"coal_ore":87,"gravel":219},{"amethyst_ore":163,"diamond_ore":68},{"stone":180,"coal_ore":144}],"diamond":[{"amethyst_ore":109,"gravel":101},{"obsidian":106,"gold_ore":202},{"stone":98,"red_ore":125},{"amethyst_ore":275,"iron_ore":85},{"obsidian":129,"red_ore":92},{"stone":149,"dark_stone":132}],"netherite":[{"soul_sand":50,"quartz_ore":69},{"blackstone":100,"soul_sand":40},{"red_nether_bricks":115,"fire_ore":55},{"crimson_nylium":101,"warped_nylium":55},{"fire_stone":125,"warped_nylium":74},{"basalt":120,"crimson_nylium":76}],"fire":[{"fire_stone":128,"red_nether_bricks":58},{"glowstone":92,"bone_block":123},{"nether_bricks":121,"quartz_ore":130},{"fire_ore":45,"soul_soil":200},{"bone_block":141,"glowstone":118},{"basalt":95,"red_nether_bricks":149}],"void":[{"end_stone":144,"void_crystal":86},{"end_stone":140,"purpur_pillar":104},{"end_stone":108,"end_stone_bricks":116},{"end_stone":165,"magenta_glass":98},{"purpur":180,"void_crystal":79},{"end_stone":239,"purpur_pillar":81}],"legendary":[{"temple_brick":25,"temple_stone":49},{"moss_stone":69,"tide_crystal":24},{"temple_brick":24,"abyss_stone":61},{"moss_stone":21,"temple_brick":92},{"gilded_brick":65,"temple_stone":84},{"temple_brick":70,"rune":34}]}
const COSTS={"wood":45,"stone":55,"copper":65,"iron":85,"gold":105,"diamond":125,"netherite":145,"fire":180,"void":195,"legendary":140}
const P=preload("res://scripts/progression.gd")
const A=preload("res://scripts/tool_ability.gd")
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func legacy16(p)->Dictionary:
    var s:Dictionary=p._defaults()
    s.version=16
    s.erase("advanced_goals")
    s.erase("mastery_legacy_owned")
    s.erase("mastery_legacy_maxed")
    for id in s.tools:s.tools[id].erase("mastery_rank")
    return s
func _initialize()->void:
    var p=P.new("")
    ck(P.VERSION==18,"versioned mastery persistence schema")
    ck(p.has_method("get_ability_charge_required"),"shared mastery threshold API")
    ck(p.get_tool_stats("wood").get("mastery_rank",-1)==0,"fresh mastery zero")
    ck(p.get_upgrade_cost("wood","mastery")==EXPECTED.wood[0],"approved first mastery price")
    if bad:print("Mastery core ",checks-bad,"/",checks);quit(1);return
    var ability_class=load("res://scripts/tool_ability.gd")
    for id in EXPECTED:
        for rank in range(7):
            p._state.tools[id].mastery_rank=rank
            ck(p.get_upgrade_cost(id,"mastery")==({} if rank==6 else EXPECTED[id][rank]),"exact price %s/%d"%[id,rank])
            var threshold:int=ceili(float(COSTS[id])*(100.0-3.0*rank)/100.0)
            ck(p.get_ability_charge_required(id)==threshold,"quote %s/%d"%[id,rank])
            var a=A.new()
            a.call("reset",id,rank)
            ck(a.required()==threshold,"runtime same threshold")
            for i in threshold-1:a.earn_block()
            ck(not a.ready() and not a.begin(),"no early activation")
            a.earn_block();a.earn_block()
            ck(a.ready() and a.charge==threshold,"one slot exact threshold")
            var snapshot:Dictionary=a.snapshot()
            ck(ability_class.canonical_snapshot(snapshot,id,rank)==snapshot,"bounded canonical snapshot")
            snapshot.charge=threshold+1
            ck(ability_class.canonical_snapshot(snapshot,id,rank).is_empty(),"reject forged beyond threshold")
        p._state.tools[id].mastery_rank=0
    ck(p.get_ability_charge_required("none")==0 and p.get_ability_charge_required("wood",7)==0,"invalid quote")
    var old:=legacy16(p);old.tools.wood.durability_rank=6;old.tools.wood.efficiency_rank=6;old.tools.stone.owned=true
    var m:Dictionary=p._normalize(old)
    ck(not m.is_empty() and m.tools.wood.mastery_rank==0 and m.tools.stone.owned and m.mastery_legacy_owned.stone and m.mastery_legacy_maxed.wood,"old ownership and completion retained")
    ck(p._normalize(m)==m,"migrated profile stable")
    p=P.new("")
    var seeded:Dictionary=p.snapshot()
    seeded.tools.wood.durability_rank=6;seeded.tools.wood.efficiency_rank=6
    for id in seeded.resources:seeded.resources[id]=10000
    ck(p._commit(seeded),"install test-funded profile")
    ck(not p.can_craft("stone") and not p.craft("stone"),"6+6 without mastery cannot unlock stone")
    ck(p.next_goal().kind=="upgrade" and p.goal_progress().kind=="mastery","next goal identifies mastery")
    for rank in range(6):
        var before:Dictionary=p.snapshot()
        ck(p.can_upgrade("wood","mastery") and p.upgrade("wood","mastery"),"purchase exactly one rank")
        var after:Dictionary=p.snapshot()
        ck(after.tools.wood.mastery_rank==rank+1 and after.tools.wood.durability_rank==6 and after.tools.wood.efficiency_rank==6,"only mastery rank changes")
        for id in before.resources:
            ck(int(before.resources[id])-int(after.resources[id])==int(EXPECTED.wood[rank].get(id,0)),"debit exact materials")
    ck(not p.can_upgrade("wood","mastery") and not p.upgrade("wood","mastery"),"no duplicate beyond max")
    ck(p.can_craft("stone") and p.craft("stone"),"6+6+6 unlocks successor")
    var current:Dictionary=p.snapshot()
    current.tools.wood.mastery_rank=5
    ck(p._normalize(current).is_empty(),"new owned successor rejects incomplete predecessor")
    current=p.snapshot();current.tools.stone.mastery_rank=1.5
    ck(p._normalize(current).is_empty(),"fractional mastery rejected")
    current=p.snapshot();current.tools.copper.mastery_rank=1
    ck(p._normalize(current).is_empty(),"unowned mastery rejected")
    ck(p.equip("wood"),"equip permanent tool")
    var run:Dictionary=p.begin_run()
    ck(run.get("mastery_rank",-1)==6 and run.get("ability_required",0)==37,"run reservation captures permanent threshold")
    ck(not p.upgrade("stone","mastery"),"active run immutable")
    p.abort_run()
    print("Mastery core ",checks-bad,"/",checks);quit(1 if bad else 0)
