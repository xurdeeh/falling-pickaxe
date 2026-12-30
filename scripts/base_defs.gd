extends RefCounted
# Stable save keys and the approved 40 fixed recipes. No player-dependent
# pricing, free resources or special material creation.
const MODULES:Dictionary={"forge":"Кузница","storage":"Склад","lift":"Подъёмник","repair":"Ремонтная станция"}
const MAX_LEVEL:=10
const MAX_EXCHANGE_BATCH:=1000
const RECIPES:Dictionary={
    "forge":[
        {"coal_ore":100,"iron_ore":60,"fire_stone":150,"basalt":105},
        {"stone":695,"copper_ore":320,"blackstone":385,"magma":500},
        {"fire_stone":665,"fire_ore":265,"nether_bricks":305,"red_nether_bricks":385},
        {"dark_stone":825,"basalt":625,"soul_sand":405,"quartz_ore":435},
        {"gold_ore":495,"fire_stone":1070,"blackstone":860,"crimson_nylium":625},
        {"obsidian":885,"fire_ore":495,"magma":1315,"temple_stone":1585},
        {"coal_ore":1295,"basalt":1070,"nether_bricks":700,"soul_soil":1650,"bone_block":575},
        {"fire_stone":1735,"quartz_ore":960,"fire_ore":685,"red_nether_bricks":1010},
        {"gold_ore":925,"blackstone":1600,"warped_nylium":665,"temple_brick":1695},
        {"obsidian":1590,"fire_stone":2470,"basalt":1745,"fire_ore":895}
    ],
    "storage":[
        {"stone":215,"dirt":90,"gravel":70},
        {"dark_stone":445,"end_stone":340,"bone_block":180,"end_stone_bricks":500},
        {"stone":965,"purpur":675,"temple_stone":840,"temple_brick":565},
        {"dark_stone":825,"red_nether_bricks":520,"crimson_nylium":515,"warped_nylium":295},
        {"end_stone":755,"temple_stone":1350,"moss_stone":915,"gilded_brick":500},
        {"end_stone":885,"nether_bricks":580,"purple_shulker":385,"temple_brick":1065},
        {"stone":2200,"dirt":1025,"grass":24,"fire_stone":1510,"purpur_pillar":985},
        {"magenta_glass":670,"temple_stone":2190,"temple_brick":1475,"gilded_brick":815},
        {"gravel":1010,"end_stone":1405,"bone_block":760,"end_stone_bricks":2085},
        {"stone":3915,"dark_stone":2300,"purpur":2290,"temple_brick":1915}
    ],
    "lift":[
        {"dark_stone":140,"iron_ore":60,"copper_ore":100,"quartz_ore":70},
        {"stone":695,"gold_ore":225,"iron_ore":190,"basalt":335},
        {"iron_ore":260,"obsidian":470,"end_stone":470,"purpur_pillar":435},
        {"copper_ore":745,"blackstone":710,"end_stone_bricks":925,"purpur_pillar":580},
        {"iron_ore":420,"obsidian":755,"crying_obsidian":185,"abyss_stone":595},
        {"diamond_ore":810,"end_stone":885,"bedrock":140,"end_portal_frame":160},
        {"iron_ore":765,"quartz_ore":745,"temple_stone":1910,"abyss_stone":845},
        {"gold_ore":805,"end_stone":1225,"purpur_pillar":1130,"crying_obsidian":295},
        {"dark_stone":1855,"bedrock":220,"end_portal_frame":260,"rune":325},
        {"diamond_ore":1455,"obsidian":1585,"end_stone":1590,"abyss_stone":1255}
    ],
    "repair":[
        {"stone":220,"red_ore":65,"coal_ore":100,"glowstone":70},
        {"lapis_ore":310,"soul_sand":220,"quartz_ore":235,"shroomlight":400},
        {"dark_stone":615,"copper_ore":445,"emerald_ore":150,"amethyst_ore":800},
        {"temple_stone":1110,"sun_ore":580,"moss_stone":760,"tide_crystal":595},
        {"lapis_ore":690,"fire_stone":1065,"soul_sand":490,"glowstone":520,"shroomlight":900},
        {"end_stone":885,"chorus_plant":300,"chorus_flower":295,"magenta_glass":485},
        {"void_crystal":865,"chorus_flower":355,"temple_brick":1280,"sun_ore":990,"gilded_brick":710},
        {"red_ore":875,"amethyst_ore":2095,"purpur":1765,"chorus_plant":420,"purple_shulker":535},
        {"sun_ore":1305,"tide_crystal":1345,"abyss_stone":1115,"rune":325},
        {"emerald_ore":500,"glowstone":1195,"void_crystal":1290,"moss_stone":1925}
    ]
}
# Explicit non-overlapping whitelist. Never infer permissions from the
# item atlas, the currently equipped tool, or the endgame's mixed layout.
const COMMON_GROUPS:Dictionary={
    "ordinary":["stone","dark_stone","dirt","gravel","coal_ore","copper_ore","iron_ore","red_ore","lapis_ore"],
    "fire":["fire_stone","basalt","blackstone","soul_sand","quartz_ore","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","bone_block","shroomlight","glowstone"],
    "void":["end_stone","purpur","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","magenta_glass","purple_shulker"],
    "temple":["temple_stone","temple_brick","moss_stone","abyss_stone","gilded_brick"]
}

static func fresh_levels()->Dictionary:
    return {"forge":0,"storage":0,"lift":0,"repair":0}

# Integer batch quotes. The exact effective ratio falls by 1/3 per
# purchased storage rank, from 8:1 to 5:1. Round the WHOLE batch upward:
# splitting an exchange into smaller transactions can never cost less.
static func exchange_cost(storage:Variant,quantity:Variant)->int:
    if typeof(storage)!=TYPE_INT or storage<1 or storage>MAX_LEVEL:return 0
    if typeof(quantity)!=TYPE_INT or quantity<1 or quantity>MAX_EXCHANGE_BATCH:return 0
    return ((25-int(storage))*int(quantity)+2)/3

# Compatibility: this is the cost of ONE received unit, not a batch ratio.
static func rate(storage:int)->int:return exchange_cost(storage,1)

static func exchange_pair(from:String,to:String)->bool:
    if from==to:return false
    for group in COMMON_GROUPS.values():
        if from in group and to in group:return true
    return false
