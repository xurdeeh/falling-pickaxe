extends SceneTree
# Approved static recipe rebalance: exact new rows and structural gates.
# Real natural pace is separately verified by route tests; no fake loot here.
const D=preload("res://scripts/progression_defs.gd")
const EXPECTED={"wood":{"recipe":{},"durability":[{"stone":50,"dirt":24},{"stone":50,"grass":13},{"stone":50,"gravel":19},{"stone":55,"dirt":30},{"stone":60,"gravel":27},{"stone":65,"grass":20}],"efficiency":[{"stone":45,"gravel":11},{"stone":50,"coal_ore":20},{"stone":50,"coal_ore":29},{"stone":55,"copper_ore":30},{"stone":60,"copper_ore":40},{"stone":70,"coal_ore":35}]},"stone":{"recipe":{"stone":70,"gravel":8},"durability":[{"stone":65,"gravel":60},{"stone":70,"coal_ore":65},{"stone":75,"dark_stone":40},{"stone":75,"dark_stone":35},{"stone":85,"dirt":75},{"stone":95,"dark_stone":120}],"efficiency":[{"stone":65,"copper_ore":30},{"stone":70,"copper_ore":35},{"stone":70,"coal_ore":75},{"stone":80,"red_ore":32},{"stone":85,"copper_ore":55},{"stone":100,"red_ore":40}]},"copper":{"recipe":{"stone":170,"copper_ore":90},"durability":[{"stone":100,"copper_ore":50},{"stone":110,"iron_ore":45},{"stone":120,"coal_ore":85},{"dark_stone":110,"copper_ore":80},{"dark_stone":125,"iron_ore":75},{"stone":105,"copper_ore":80}],"efficiency":[{"stone":85,"coal_ore":70},{"stone":90,"red_ore":45},{"stone":100,"lapis_ore":65},{"stone":110,"red_ore":55},{"dark_stone":130,"lapis_ore":65},{"stone":125,"iron_ore":110}]},"iron":{"recipe":{"stone":230,"iron_ore":145,"coal_ore":110},"durability":[{"stone":160,"iron_ore":60},{"stone":170,"coal_ore":85},{"dark_stone":160,"iron_ore":85},{"stone":160,"obsidian":120},{"dark_stone":190,"copper_ore":145},{"stone":180,"dark_stone":190}],"efficiency":[{"stone":150,"iron_ore":70},{"dark_stone":160,"gold_ore":75},{"gravel":150,"lapis_ore":125},{"stone":180,"red_ore":70},{"dark_stone":210,"copper_ore":145},{"stone":225,"emerald_ore":95}]},"gold":{"recipe":{"stone":280,"gold_ore":180,"red_ore":85},"durability":[{"dark_stone":185,"gold_ore":80},{"stone":350,"iron_ore":250},{"dark_stone":240,"gold_ore":115},{"stone":350,"amethyst_ore":200},{"dark_stone":295,"obsidian":210},{"stone":415,"copper_ore":330}],"efficiency":[{"stone":325,"gold_ore":80},{"stone":350,"red_ore":165},{"dark_stone":220,"lapis_ore":180},{"stone":430,"copper_ore":245},{"dark_stone":295,"emerald_ore":125},{"dark_stone":370,"gold_ore":180}]},"diamond":{"recipe":{"dark_stone":170,"diamond_ore":330,"emerald_ore":80},"durability":[{"dark_stone":210,"diamond_ore":200},{"stone":425,"obsidian":140},{"dark_stone":250,"copper_ore":180},{"stone":500,"emerald_ore":115},{"dark_stone":290,"copper_ore":180},{"dark_stone":330,"diamond_ore":275}],"efficiency":[{"dark_stone":180,"amethyst_ore":250},{"stone":465,"lapis_ore":200},{"dark_stone":230,"diamond_ore":230},{"stone":525,"iron_ore":300},{"dark_stone":280,"emerald_ore":135},{"dark_stone":340,"copper_ore":180}]},"netherite":{"recipe":{"fire_stone":335,"fire_ore":40,"quartz_ore":135},"durability":[{"fire_stone":145,"basalt":85},{"fire_stone":160,"blackstone":100},{"basalt":210,"bone_block":150},{"fire_stone":200,"nether_bricks":200},{"blackstone":230,"obsidian":180},{"fire_stone":245,"basalt":220}],"efficiency":[{"quartz_ore":100,"fire_stone":145},{"quartz_ore":125,"glowstone":175},{"fire_stone":170,"soul_sand":150},{"quartz_ore":155,"fire_ore":70},{"fire_stone":210,"red_nether_bricks":175},{"fire_ore":125,"quartz_ore":195}]},"fire":{"recipe":{"fire_stone":475,"obsidian":170,"fire_ore":145},"durability":[{"basalt":210,"magma":135},{"fire_stone":210,"soul_soil":220},{"blackstone":320,"nether_bricks":235},{"fire_stone":265,"bone_block":175},{"basalt":320,"obsidian":240},{"fire_stone":325,"fire_ore":125}],"efficiency":[{"quartz_ore":190,"crimson_nylium":210},{"glowstone":220,"warped_nylium":210},{"fire_stone":230,"shroomlight":220},{"quartz_ore":280,"red_nether_bricks":260},{"fire_stone":285,"magma":190},{"fire_stone":340,"fire_ore":185}]},"void":{"recipe":{"end_stone":705,"purpur":305,"void_crystal":150},"durability":[{"end_stone":260,"end_stone_bricks":235},{"end_stone":305,"purpur_pillar":220},{"purpur":320,"purple_shulker":110},{"end_stone":400,"crying_obsidian":75},{"end_stone":440,"bedrock":70},{"end_stone":505,"end_portal_frame":95}],"efficiency":[{"end_stone":245,"chorus_plant":180},{"purpur":255,"chorus_flower":195},{"purpur":320,"magenta_glass":145},{"end_stone":335,"amethyst_ore":240},{"purpur":350,"void_crystal":175},{"end_stone":465,"void_crystal":215}]},"legendary":{"recipe":{"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24},"durability":[{"temple_stone":120,"moss_stone":50},{"temple_brick":140,"abyss_stone":90},{"temple_stone":180,"gilded_brick":50},{"temple_brick":190,"moss_stone":85},{"temple_stone":250,"abyss_stone":145},{"temple_brick":265,"rune":24}],"efficiency":[{"moss_stone":80,"sun_ore":45},{"abyss_stone":115,"tide_crystal":27},{"gilded_brick":50,"sun_ore":60},{"abyss_stone":130,"tide_crystal":45},{"moss_stone":110,"sun_ore":90},{"gilded_brick":70,"tide_crystal":55}]}}
const ORDER=["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",msg)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    ck(D.TOOLS.keys()==ORDER and D.UPGRADES.keys()==ORDER,"ten original tiers")
    var used:Dictionary={}
    var rank_count:=0
    var craft_total:=0
    var craft_budgets:=[0,78,260,485,545,580,510,790,1160,84]
    for i in ORDER.size():
        var id:String=ORDER[i]
        var actual:Dictionary=D.TOOLS[id].recipe
        ck(actual==EXPECTED[id].recipe,"exact craft "+id)
        var budget:int=actual.values().reduce(func(a,b):return a+b,0)
        ck(budget==craft_budgets[i],"same total craft budget "+id)
        craft_total+=budget
        ck(D.TOOLS[id].requires==("" if i==0 else ORDER[i-1]),"predecessor "+id)
        for k in actual:used[k]=true
        for b in ["durability","efficiency"]:
            var rows:Array=D.UPGRADES[id][b]
            ck(rows.size()==6 and rows==EXPECTED[id][b],"exact six ranks "+id+"/"+b)
            for row:Dictionary in rows:
                rank_count+=1
                ck(row.size()==2 and row.keys().all(func(k):return D.is_collectible(k)) and row.values().all(func(n):return typeof(n)==TYPE_INT and n>0),"two positive collectible ingredients")
                for k in row:used[k]=true
    ck(D.TOOLS.copper.recipe=={"stone":170,"copper_ore":90} and D.TOOLS.copper.recipe.values().reduce(func(a,b):return a+b,0)==260,"approved copper split; same 260 total")
    ck(craft_total==4492,"same total spend on nine crafts")
    ck(rank_count==120,"all original upgrade slots")
    ck(used.size()==50 and D.resources().keys().all(func(k):return used.has(k)),"all collectible materials remain in recipes")
    ck(D.UPGRADES.copper.durability[5]=={"stone":105,"copper_ore":80},"concrete D6 redistribution")
    ck(D.TOOLS.void.recipe=={"end_stone":705,"purpur":305,"void_crystal":150},"preserve established Void entry budget with balanced ingredient split")
    ck(D.WORLDS.fire.depth_required==96 and D.WORLDS.void.depth_required==128,"depth gates unchanged")
    print("Approved recipe rebalance ",checks-bad,"/",checks)
    quit(1 if bad else 0)
