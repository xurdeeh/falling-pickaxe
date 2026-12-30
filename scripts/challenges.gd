extends RefCounted

# Stable keys are used in saves. Each page contains three independent goals.
const BANK_LIMIT:=1000000000
const GOALS:={
    "blast":{"title":"Подрывник","task":"Взорви 3 TNT","icon":"blast","stat":"tnt","goal":3,"reward":"copper_ore","amount":6},
    "depth":{"title":"На глубине","task":"Достигни 50 м","icon":"deep","stat":"depth","goal":50,"reward":"stone","amount":15},
    "breaker":{"title":"Камнедробитель","task":"Разрушь 150 блоков","icon":"digger","stat":"blocks","goal":150,"reward":"iron_ore","amount":10},
    "gold":{"title":"Золотая жила","task":"Добудь 12 ед. золотой руды","icon":"prospector","stat":"gold_ore","goal":12,"reward":"gold_ore","amount":12},
    "gems":{"title":"Алмазная лихорадка","task":"Добудь 15 алмазов","icon":"diamond","stat":"diamond_ore","goal":15,"reward":"diamond_ore","amount":12},
    "mine":{"title":"Богатый взрыв","task":"5 видов ресурсов за взрыв TNT","icon":"tnt","stat":"burst","goal":5,"reward":"dark_stone","amount":45},
    "fire":{"title":"Сквозь пламя","task":"110 м в Огненном мире","icon":"fire","stat":"fire","goal":110,"reward":"fire_ore","amount":14},
    "void":{"title":"В глубинах Пустоты","task":"140 м в Пустоте","icon":"void","stat":"void","goal":140,"reward":"void_crystal","amount":24},
    "master":{"title":"Коллекционер","task":"По 15 ед. 8 видов ресурсов","icon":"collector","stat":"variety","goal":8,"reward":"amethyst_ore","amount":16},
    "guardian":{"title":"Хранитель храма","task":"В Храме: 10 рун и 20 кристаллов прилива","icon":"portal","stat":"pair","goal":30,"reward":"sun_ore","amount":18},
    "abyss":{"title":"Покоритель бездны","task":"256 м в Бездонной шахте","icon":"endless280","stat":"endless","goal":256,"reward":"temple_brick","amount":80},
    "sturdy":{"title":"Несокрушимый","task":"250 м с запасом прочности ≥ 25%","icon":"master","stat":"healthy","goal":250,"reward":"obsidian","amount":40}
}

const BATCH:=15
const RUNES:=10
const CRYSTALS:=20
const OLD_GOALS:={"mine":250,"master":500}

static func extra()->Dictionary:
    return {"burst":0,"variety":0,"runes":0,"crystals":0,"healthy":0,"legacy_blocks":0}

static func fresh()->Dictionary:
    return {"blocks":0,"tnt":0,"gold_ore":0,"diamond_ore":0,"claimed":{},"records":extra()}

static func record(c:Dictionary,pending:Dictionary,tally:Dictionary,world:String)->void:
    var r:Dictionary=c.records
    r.burst=maxi(r.burst,pending.burst)
    r.healthy=maxi(r.healthy,pending.healthy)
    var variety:=0
    for qty in tally.values():
        if qty>=BATCH:variety+=1
    r.variety=maxi(r.variety,variety)
    if world=="temple":
        # Store a single run, never combine independent maxima.
        var runes:=mini(RUNES,tally.get("rune",0))
        var crystals:=mini(CRYSTALS,tally.get("tide_crystal",0))
        if runes+crystals>r.runes+r.crystals:
            r.runes=runes
            r.crystals=crystals
    for key in ["blocks","tnt"]:
        c[key]=maxi(c[key],pending[key])
    for key in ["gold_ore","diamond_ore"]:
        c[key]=maxi(c[key],tally.get(key,0))

static func progress(profile:Dictionary,id:String)->int:
    var stat:String=GOALS[id].stat
    if stat=="depth":return profile.best_depth.values().max()
    var r:Dictionary=profile.collection.challenges.records
    if OLD_GOALS.has(id) and r.legacy_blocks>=OLD_GOALS[id]:return GOALS[id].goal
    if stat=="pair":return r.runes+r.crystals
    if r.has(stat):return r[stat]
    if stat in ["fire","void","endless"]:return profile.best_depth[stat]
    return profile.collection.challenges[stat]

static func completed_count(profile:Dictionary)->int:
    var count:=0
    for id in GOALS:
        if progress(profile,id)>=GOALS[id].goal:count+=1
    return count

static func available(profile:Dictionary,id:String)->bool:
    return GOALS.has(id) and not profile.collection.challenges.claimed.has(id) and progress(profile,id)>=GOALS[id].goal

static func missing_space(profile:Dictionary,id:String)->int:
    var goal:Dictionary=GOALS[id]
    return maxi(0,int(profile.resources[goal.reward])+int(goal.amount)-BANK_LIMIT)

static func claimable(profile:Dictionary,id:String)->bool:
    return available(profile,id) and missing_space(profile,id)==0
