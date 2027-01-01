extends RefCounted
# IDs are permanent save keys, the exact corresponding material texture stems.
const TEMPLE_IDS:=["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"]
const NAMES:Dictionary={
    "stone":"Камень","dark_stone":"Глубинный сланец","gold_ore":"Золотая руда","red_ore":"Красная руда","dirt":"Земля","tnt":"Динамит","coal_ore":"Уголь","iron_ore":"Железная руда","copper_ore":"Медная руда","lapis_ore":"Лазурит","emerald_ore":"Изумруд","diamond_ore":"Алмаз","amethyst_ore":"Аметист","grass":"Дёрн","gravel":"Гравий","obsidian":"Обсидиан",
    "fire_stone":"Огненная порода","basalt":"Базальт","blackstone":"Чернит","soul_sand":"Песок душ","quartz_ore":"Кварц","glowstone":"Светокамень","fire_ore":"Огненная руда","end_stone":"Камень Пустоты","purpur":"Пурпур","void_crystal":"Кристалл Пустоты",
    "magma":"Магма","nether_bricks":"Незерские кирпичи","red_nether_bricks":"Красные незерские кирпичи","soul_soil":"Почва душ","crimson_nylium":"Багровый нилий","warped_nylium":"Искажённый нилий","shroomlight":"Грибосвет","bone_block":"Костный блок","end_stone_bricks":"Кирпичи Пустоты","purpur_pillar":"Пурпурная колонна","chorus_plant":"Хорус","chorus_flower":"Цветок хоруса","crying_obsidian":"Плачущий обсидиан","magenta_glass":"Пурпурное стекло","purple_shulker":"Фиолетовый шалкер-блок","bedrock":"Бедрок","end_portal_frame":"Рамка портала",
    "temple_stone":"Храмовый камень","temple_brick":"Храмовый кирпич","sun_ore":"Солнечная руда","moss_stone":"Мшистый камень","tide_crystal":"Кристалл прилива","abyss_stone":"Камень бездны","rune":"Рунный блок","gilded_brick":"Позолоченный кирпич"
}
const LEGACY_RESOURCE_IDS: Array[String]=["stone","dark_stone","gold_ore","red_ore","dirt","tnt","coal_ore","iron_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","grass","gravel","obsidian","fire_stone","basalt","blackstone","soul_sand","quartz_ore","glowstone","fire_ore","end_stone","purpur","void_crystal"]
const LEGACY41_RESOURCE_IDS: Array[String]=["stone","dark_stone","gold_ore","red_ore","dirt","tnt","coal_ore","iron_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","grass","gravel","obsidian","fire_stone","basalt","blackstone","soul_sand","quartz_ore","glowstone","fire_ore","end_stone","purpur","void_crystal","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","shroomlight","bone_block","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","crying_obsidian","magenta_glass","purple_shulker"]
const LEGACY_TOOL_IDS: Array[String]=["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]
const TOOLS:Dictionary={
    "wood":{"name":"Деревянная","hp":400,"resistance":0,"power":2,"recipe":{},"requires":"","world":"ordinary","texture":"res://assets/tools/pickaxe_wood.png"},
    "stone":{"name":"Каменная","hp":500,"resistance":1,"power":2,"recipe":{"stone":70,"gravel":8},"requires":"wood","world":"ordinary","texture":"res://assets/tools/pickaxe_stone.png"},
    "copper":{"name":"Медная","hp":625,"resistance":2,"power":3,"recipe":{"stone":170,"copper_ore":90},"requires":"stone","world":"ordinary","texture":"res://assets/tools/pickaxe_copper.png"},
    "iron":{"name":"Железная","hp":781,"resistance":3,"power":3,"recipe":{"stone":230,"iron_ore":145,"coal_ore":110},"requires":"copper","world":"ordinary","texture":"res://assets/tools/pickaxe_iron.png"},
    "gold":{"name":"Золотая","hp":977,"resistance":4,"power":3,"recipe":{"stone":280,"gold_ore":180,"red_ore":85},"requires":"iron","world":"ordinary","texture":"res://assets/tools/pickaxe_gold.png"},
    "diamond":{"name":"Алмазная","hp":1221,"resistance":5,"power":4,"recipe":{"dark_stone":170,"diamond_ore":330,"emerald_ore":80},"requires":"gold","world":"ordinary","texture":"res://assets/tools/pickaxe_diamond.png"},
    "netherite":{"name":"Незеритовая","hp":1526,"resistance":6,"power":4,"recipe":{"fire_stone":335,"fire_ore":40,"quartz_ore":135},"requires":"diamond","world":"fire","texture":"res://assets/tools/pickaxe_netherite.png"},
    "fire":{"name":"Огненно-обсидиановая","hp":1907,"resistance":7,"power":5,"recipe":{"fire_stone":475,"obsidian":170,"fire_ore":145},"requires":"netherite","world":"fire","texture":"res://assets/tools/pickaxe_fire_obsidian.png"},
    "void":{"name":"Пустотная","hp":2384,"resistance":8,"power":5,"recipe":{"end_stone":705,"purpur":305,"void_crystal":150},"requires":"fire","world":"void","texture":"res://assets/tools/pickaxe_void.png"},
    "legendary":{"name":"Эхо глубин","hp":2980,"resistance":9,"power":5,"recipe":{"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24},"requires":"void","world":"temple","texture":"res://assets/tools/pickaxe_legendary.png"}
}
const WORLDS:Dictionary={
    "ordinary":{"name":"Верхний мир","requires_tool":"","requires_world":"","depth_required":0,"texture":"res://assets/background.png","description":"Камень, руды и глубокие пласты."},
    "fire":{"name":"Огненный мир","requires_tool":"diamond","requires_world":"ordinary","depth_required":96,"texture":"res://assets/background_fire.png","description":"96 м в Верхнем мире с экипированной алмазной киркой."},
    "void":{"name":"Пустота","requires_tool":"fire","requires_world":"fire","depth_required":128,"texture":"res://assets/background_void.png","description":"128 м в Огненном мире с экипированной огненной киркой."},
    "temple":{"name":"Затерянный храм","requires_tool":"","requires_world":"","depth_required":0,"texture":"res://assets/background_temple.png","description":"Соберите все 9 артефактов."},
    "endless":{"name":"Бездонная шахта","requires_tool":"legendary","requires_world":"","depth_required":0,"texture":"res://assets/background_endless.png","description":"Породы четырёх миров. Износ растёт на 6% каждые 64 м, максимум +30%."}
}
# Rank costs are explicit (not multiplied at purchase time). Each rank consumes
# local materials, uses at most two chips in the Workshop, and is reachable
# before the next tool. Legendary ranks remain optional endgame.
const UPGRADES:Dictionary={
    "wood":{"durability":[{"stone":50,"dirt":24},{"stone":50,"grass":13},{"stone":50,"gravel":19},{"stone":55,"dirt":30},{"stone":60,"gravel":27},{"stone":65,"grass":20}],"efficiency":[{"stone":45,"gravel":11},{"stone":50,"coal_ore":20},{"stone":50,"coal_ore":29},{"stone":55,"copper_ore":30},{"stone":60,"copper_ore":40},{"stone":70,"coal_ore":35}]},
    "stone":{"durability":[{"stone":65,"gravel":60},{"stone":70,"coal_ore":65},{"stone":75,"dark_stone":40},{"stone":75,"dark_stone":35},{"stone":85,"dirt":75},{"stone":95,"dark_stone":120}],"efficiency":[{"stone":65,"copper_ore":30},{"stone":70,"copper_ore":35},{"stone":70,"coal_ore":75},{"stone":80,"red_ore":32},{"stone":85,"copper_ore":55},{"stone":100,"red_ore":40}]},
    "copper":{"durability":[{"stone":100,"copper_ore":50},{"stone":110,"iron_ore":45},{"stone":120,"coal_ore":85},{"dark_stone":110,"copper_ore":80},{"dark_stone":125,"iron_ore":75},{"stone":105,"copper_ore":80}],"efficiency":[{"stone":85,"coal_ore":70},{"stone":90,"red_ore":45},{"stone":100,"lapis_ore":65},{"stone":110,"red_ore":55},{"dark_stone":130,"lapis_ore":65},{"stone":125,"iron_ore":110}]},
    "iron":{"durability":[{"stone":160,"iron_ore":60},{"stone":170,"coal_ore":85},{"dark_stone":160,"iron_ore":85},{"stone":160,"obsidian":120},{"dark_stone":190,"copper_ore":145},{"stone":180,"dark_stone":190}],"efficiency":[{"stone":150,"iron_ore":70},{"dark_stone":160,"gold_ore":75},{"gravel":150,"lapis_ore":125},{"stone":180,"red_ore":70},{"dark_stone":210,"copper_ore":145},{"stone":225,"emerald_ore":95}]},
    "gold":{"durability":[{"dark_stone":185,"gold_ore":80},{"stone":350,"iron_ore":250},{"dark_stone":240,"gold_ore":115},{"stone":350,"amethyst_ore":200},{"dark_stone":295,"obsidian":210},{"stone":415,"copper_ore":330}],"efficiency":[{"stone":325,"gold_ore":80},{"stone":350,"red_ore":165},{"dark_stone":220,"lapis_ore":180},{"stone":430,"copper_ore":245},{"dark_stone":295,"emerald_ore":125},{"dark_stone":370,"gold_ore":180}]},
    "diamond":{"durability":[{"dark_stone":210,"diamond_ore":200},{"stone":425,"obsidian":140},{"dark_stone":250,"copper_ore":180},{"stone":500,"emerald_ore":115},{"dark_stone":290,"copper_ore":180},{"dark_stone":330,"diamond_ore":275}],"efficiency":[{"dark_stone":180,"amethyst_ore":250},{"stone":465,"lapis_ore":200},{"dark_stone":230,"diamond_ore":230},{"stone":525,"iron_ore":300},{"dark_stone":280,"emerald_ore":135},{"dark_stone":340,"copper_ore":180}]},
    "netherite":{"durability":[{"fire_stone":145,"basalt":85},{"fire_stone":160,"blackstone":100},{"basalt":210,"bone_block":150},{"fire_stone":200,"nether_bricks":200},{"blackstone":230,"obsidian":180},{"fire_stone":245,"basalt":220}],"efficiency":[{"quartz_ore":100,"fire_stone":145},{"quartz_ore":125,"glowstone":175},{"fire_stone":170,"soul_sand":150},{"quartz_ore":155,"fire_ore":70},{"fire_stone":210,"red_nether_bricks":175},{"fire_ore":125,"quartz_ore":195}]},
    "fire":{"durability":[{"basalt":210,"magma":135},{"fire_stone":210,"soul_soil":220},{"blackstone":320,"nether_bricks":235},{"fire_stone":265,"bone_block":175},{"basalt":320,"obsidian":240},{"fire_stone":325,"fire_ore":125}],"efficiency":[{"quartz_ore":190,"crimson_nylium":210},{"glowstone":220,"warped_nylium":210},{"fire_stone":230,"shroomlight":220},{"quartz_ore":280,"red_nether_bricks":260},{"fire_stone":285,"magma":190},{"fire_stone":340,"fire_ore":185}]},
    "void":{"durability":[{"end_stone":260,"end_stone_bricks":235},{"end_stone":305,"purpur_pillar":220},{"purpur":320,"purple_shulker":110},{"end_stone":400,"crying_obsidian":75},{"end_stone":440,"bedrock":70},{"end_stone":505,"end_portal_frame":95}],"efficiency":[{"end_stone":245,"chorus_plant":180},{"purpur":255,"chorus_flower":195},{"purpur":320,"magenta_glass":145},{"end_stone":335,"amethyst_ore":240},{"purpur":350,"void_crystal":175},{"end_stone":465,"void_crystal":215}]},
    "legendary":{"durability":[{"temple_stone":120,"moss_stone":50},{"temple_brick":140,"abyss_stone":90},{"temple_stone":180,"gilded_brick":50},{"temple_brick":190,"moss_stone":85},{"temple_stone":250,"abyss_stone":145},{"temple_brick":265,"rune":24}],"efficiency":[{"moss_stone":80,"sun_ore":45},{"abyss_stone":115,"tide_crystal":27},{"gilded_brick":50,"sun_ore":60},{"abyss_stone":130,"tide_crystal":45},{"moss_stone":110,"sun_ore":90},{"gilded_brick":70,"tide_crystal":55}]}
}
# Ability mastery is deliberately a separate price table: the established 120
# durability/efficiency rows retain their established prices; craft costs above are independent.
const MASTERY_UPGRADES:Dictionary={
    "wood":[{"stone":23,"dark_stone":10},{"coal_ore":23,"iron_ore":10},{"dark_stone":24,"copper_ore":13},{"dirt":16,"dark_stone":27},{"dirt":26,"coal_ore":21},{"coal_ore":9,"stone":39}],
    "stone":[{"dark_stone":45,"gravel":10},{"stone":35,"copper_ore":25},{"red_ore":26,"stone":39},{"dark_stone":34,"red_ore":22},{"stone":40,"dark_stone":35},{"coal_ore":41,"stone":48}],
    "copper":[{"coal_ore":23,"dark_stone":53},{"amethyst_ore":14,"stone":59},{"iron_ore":51,"gravel":42},{"stone":59,"gravel":30},{"coal_ore":45,"iron_ore":54},{"lapis_ore":55,"iron_ore":50}],
    "iron":[{"stone":55,"iron_ore":55},{"amethyst_ore":66,"stone":57},{"copper_ore":24,"dark_stone":106},{"stone":79,"coal_ore":54},{"dark_stone":120,"obsidian":53},{"red_ore":40,"stone":133}],
    "gold":[{"dark_stone":137,"lapis_ore":31},{"stone":139,"diamond_ore":140},{"gold_ore":119,"lapis_ore":70},{"coal_ore":87,"gravel":219},{"amethyst_ore":163,"diamond_ore":68},{"stone":180,"coal_ore":144}],
    "diamond":[{"amethyst_ore":109,"gravel":101},{"obsidian":106,"gold_ore":202},{"stone":98,"red_ore":125},{"amethyst_ore":275,"iron_ore":85},{"obsidian":129,"red_ore":92},{"stone":149,"dark_stone":132}],
    "netherite":[{"soul_sand":50,"quartz_ore":69},{"blackstone":100,"soul_sand":40},{"red_nether_bricks":115,"fire_ore":55},{"crimson_nylium":101,"warped_nylium":55},{"fire_stone":125,"warped_nylium":74},{"basalt":120,"crimson_nylium":76}],
    "fire":[{"fire_stone":128,"red_nether_bricks":58},{"glowstone":92,"bone_block":123},{"nether_bricks":121,"quartz_ore":130},{"fire_ore":45,"soul_soil":200},{"bone_block":141,"glowstone":118},{"basalt":95,"red_nether_bricks":149}],
    "void":[{"end_stone":144,"void_crystal":86},{"end_stone":140,"purpur_pillar":104},{"end_stone":108,"end_stone_bricks":116},{"end_stone":165,"magenta_glass":98},{"purpur":180,"void_crystal":79},{"end_stone":239,"purpur_pillar":81}],
    "legendary":[{"temple_brick":25,"temple_stone":49},{"moss_stone":69,"tide_crystal":24},{"temple_brick":24,"abyss_stone":61},{"moss_stone":21,"temple_brick":92},{"gilded_brick":65,"temple_stone":84},{"temple_brick":70,"rune":34}]
}
static func is_collectible(id:String)->bool:
    return id!="tnt" and NAMES.has(id)

static func resources()->Dictionary:
    var result:Dictionary={}
    for id in NAMES:
        if not is_collectible(id):continue
        result[id]={"name":NAMES[id],"texture":"res://assets/%s.png"%id}
    return result
