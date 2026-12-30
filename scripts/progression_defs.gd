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
    "stone":{"name":"Каменная","hp":500,"resistance":1,"power":2,"recipe":{"stone":80,"gravel":6},"requires":"wood","world":"ordinary","texture":"res://assets/tools/pickaxe_stone.png"},
    "copper":{"name":"Медная","hp":625,"resistance":2,"power":3,"recipe":{"stone":180,"copper_ore":55},"requires":"stone","world":"ordinary","texture":"res://assets/tools/pickaxe_copper.png"},
    "iron":{"name":"Железная","hp":781,"resistance":3,"power":3,"recipe":{"stone":300,"iron_ore":100,"coal_ore":50},"requires":"copper","world":"ordinary","texture":"res://assets/tools/pickaxe_iron.png"},
    "gold":{"name":"Золотая","hp":977,"resistance":4,"power":3,"recipe":{"stone":300,"gold_ore":180,"red_ore":80},"requires":"iron","world":"ordinary","texture":"res://assets/tools/pickaxe_gold.png"},
    "diamond":{"name":"Алмазная","hp":1221,"resistance":5,"power":4,"recipe":{"dark_stone":650,"diamond_ore":180,"emerald_ore":70},"requires":"gold","world":"ordinary","texture":"res://assets/tools/pickaxe_diamond.png"},
    "netherite":{"name":"Незеритовая","hp":1526,"resistance":6,"power":4,"recipe":{"fire_stone":350,"fire_ore":35,"quartz_ore":120},"requires":"diamond","world":"fire","texture":"res://assets/tools/pickaxe_netherite.png"},
    "fire":{"name":"Огненно-обсидиановая","hp":1907,"resistance":7,"power":5,"recipe":{"fire_stone":500,"obsidian":160,"fire_ore":140},"requires":"netherite","world":"fire","texture":"res://assets/tools/pickaxe_fire_obsidian.png"},
    "void":{"name":"Пустотная","hp":2384,"resistance":8,"power":5,"recipe":{"end_stone":700,"purpur":300,"void_crystal":160},"requires":"fire","world":"void","texture":"res://assets/tools/pickaxe_void.png"},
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
    "wood":{"durability":[{"stone":50,"dirt":4},{"stone":50,"grass":3},{"stone":55,"gravel":8},{"stone":60,"dirt":8},{"stone":65,"gravel":12},{"stone":70,"grass":5}],"efficiency":[{"stone":45,"gravel":5},{"stone":50,"coal_ore":6},{"stone":55,"coal_ore":9},{"stone":60,"copper_ore":7},{"stone":65,"copper_ore":11},{"stone":75,"coal_ore":12}]},
    "stone":{"durability":[{"stone":70,"gravel":12},{"stone":75,"coal_ore":15},{"stone":80,"dark_stone":35},{"stone":85,"dark_stone":40},{"stone":95,"gravel":25},{"stone":105,"dark_stone":130}],"efficiency":[{"stone":70,"copper_ore":10},{"stone":75,"copper_ore":12},{"stone":80,"coal_ore":20},{"stone":90,"red_ore":12},{"stone":95,"copper_ore":18},{"stone":110,"red_ore":20}]},
    "copper":{"durability":[{"stone":120,"copper_ore":12},{"stone":130,"iron_ore":15},{"stone":140,"coal_ore":24},{"dark_stone":120,"copper_ore":20},{"dark_stone":135,"iron_ore":24},{"stone":165,"copper_ore":25}],"efficiency":[{"stone":100,"coal_ore":16},{"stone":110,"red_ore":18},{"stone":120,"lapis_ore":20},{"stone":130,"red_ore":24},{"dark_stone":140,"lapis_ore":25},{"stone":150,"iron_ore":35}]},
    "iron":{"durability":[{"stone":150,"iron_ore":24},{"stone":160,"coal_ore":35},{"dark_stone":150,"iron_ore":35},{"stone":180,"obsidian":28},{"dark_stone":180,"iron_ore":40},{"stone":200,"dark_stone":180}],"efficiency":[{"stone":140,"iron_ore":20},{"dark_stone":150,"gold_ore":24},{"stone":160,"lapis_ore":35},{"stone":180,"red_ore":40},{"dark_stone":200,"gold_ore":40},{"stone":220,"emerald_ore":30}]},
    "gold":{"durability":[{"dark_stone":200,"gold_ore":30},{"stone":200,"gold_ore":40},{"dark_stone":260,"gold_ore":45},{"stone":235,"amethyst_ore":35},{"dark_stone":320,"obsidian":42},{"stone":280,"gold_ore":65}],"efficiency":[{"stone":190,"gold_ore":32},{"stone":220,"red_ore":35},{"dark_stone":240,"lapis_ore":40},{"stone":240,"gold_ore":48},{"dark_stone":320,"emerald_ore":45},{"dark_stone":400,"gold_ore":70}]},
    "diamond":{"durability":[{"dark_stone":180,"diamond_ore":50},{"stone":220,"obsidian":40},{"dark_stone":220,"diamond_ore":65},{"stone":260,"emerald_ore":50},{"dark_stone":260,"obsidian":55},{"dark_stone":300,"diamond_ore":80}],"efficiency":[{"dark_stone":150,"amethyst_ore":50},{"stone":225,"lapis_ore":45},{"dark_stone":200,"diamond_ore":60},{"stone":280,"red_ore":55},{"dark_stone":250,"emerald_ore":70},{"dark_stone":310,"diamond_ore":100}]},
    "netherite":{"durability":[{"fire_stone":150,"basalt":45},{"fire_stone":170,"blackstone":45},{"basalt":110,"bone_block":45},{"fire_stone":210,"nether_bricks":60},{"blackstone":140,"obsidian":55},{"fire_stone":260,"basalt":120}],"efficiency":[{"quartz_ore":70,"fire_stone":150},{"quartz_ore":90,"glowstone":48},{"fire_stone":180,"soul_sand":55},{"quartz_ore":110,"fire_ore":35},{"fire_stone":220,"red_nether_bricks":80},{"fire_ore":65,"quartz_ore":140}]},
    "fire":{"durability":[{"basalt":90,"magma":45},{"fire_stone":220,"soul_soil":65},{"blackstone":110,"nether_bricks":70},{"fire_stone":280,"bone_block":60},{"basalt":140,"obsidian":90},{"fire_stone":340,"fire_ore":80}],"efficiency":[{"quartz_ore":110,"crimson_nylium":60},{"glowstone":90,"warped_nylium":65},{"fire_stone":240,"shroomlight":65},{"quartz_ore":160,"red_nether_bricks":90},{"fire_stone":300,"magma":80},{"fire_stone":360,"fire_ore":120}]},
    "void":{"durability":[{"end_stone":275,"end_stone_bricks":70},{"end_stone":320,"purpur_pillar":60},{"purpur":240,"purple_shulker":45},{"end_stone":420,"crying_obsidian":30},{"end_stone":465,"bedrock":40},{"end_stone":530,"end_portal_frame":60}],"efficiency":[{"end_stone":260,"chorus_plant":65},{"purpur":190,"chorus_flower":70},{"purpur":240,"magenta_glass":80},{"end_stone":350,"amethyst_ore":80},{"purpur":300,"void_crystal":150},{"end_stone":490,"void_crystal":185}]},
    "legendary":{"durability":[{"temple_stone":100,"moss_stone":50},{"temple_brick":120,"abyss_stone":70},{"temple_stone":150,"gilded_brick":48},{"temple_brick":165,"moss_stone":85},{"temple_stone":210,"abyss_stone":115},{"temple_brick":230,"rune":24}],"efficiency":[{"moss_stone":80,"sun_ore":45},{"abyss_stone":85,"tide_crystal":25},{"gilded_brick":48,"sun_ore":65},{"abyss_stone":100,"tide_crystal":40},{"moss_stone":110,"sun_ore":95},{"gilded_brick":70,"tide_crystal":55}]}
}
static func is_collectible(id:String)->bool:
    return id!="tnt" and NAMES.has(id)

static func resources()->Dictionary:
    var result:Dictionary={}
    for id in NAMES:
        if not is_collectible(id):continue
        result[id]={"name":NAMES[id],"texture":"res://assets/%s.png"%id}
    return result
