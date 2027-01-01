extends RefCounted
const Advanced=preload("res://scripts/advanced_goals.gd")
# All conditions depend only on permanent, monotonic profile values.
static func _has(seen:Dictionary,ids:Array)->int:
    var count:=0
    for id in ids:
        if seen.has(id):count+=1
    return count

static func list(p:Dictionary)->Array:
    var c:Dictionary=p.collection
    var d:Dictionary=p.best_depth
    var s:Dictionary=c.seen
    var n:int=s.size()
    var runs:int=p.last_run_id
    var tools:=0
    var upgrades:=0
    var masters:=0
    # Legacy completion achievements stay earned after adding a new tier. New
    # paid upgrades still count for the existing cumulative-upgrades goal.
    const LEGACY_TOOLS=preload("res://scripts/progression_defs.gd").LEGACY_TOOL_IDS
    var legacy_maxed:Dictionary=p.get("mastery_legacy_maxed",{})
    for id in p.tools:
        var t:Dictionary=p.tools[id]
        if id in LEGACY_TOOLS:
            if t.owned:tools+=1
            if t.durability_rank+t.efficiency_rank==12 and (int(t.get("mastery_rank",0))==6 or bool(legacy_maxed.get(id,false))):masters+=1
        upgrades+=t.durability_rank+t.efficiency_rank+int(t.get("mastery_rank",0))
    var echo:Dictionary=p.tools.legendary
    var echo_ranks:int=int(echo.durability_rank)+int(echo.efficiency_rank)+int(echo.get("mastery_rank",0))
    if bool(legacy_maxed.get("legendary",false)):echo_ranks=18
    var restored:=0
    for rank in p.base_levels.values():restored+=int(rank)
    return [
        ["Первый спуск","Заверши забег",runs,1,"start"],
        ["Горняк","Разбей 500 блоков",c.blocks,500,"miner"],
        ["На разведку","Найди 10 видов блоков",n,10,"explore"],
        ["Первые шаги","Пройди 30 м в Верхнем мире",d.ordinary,30,"surface"],
        ["Снова в шахту","Заверши 10 забегов",runs,10,"ten"],

        ["На пробу","Улучши кирку на верстаке",upgrades,1,"upgrade"],
        ["Подрывник","Взорви 25 блоков TNT",c.tnt,25,"blast"],
        ["Землекоп","Пройди 1 000 м за все забеги",c.depth,1000,"digger"],
        ["Блеск в породе","Найди алмаз",int(s.has("diamond_ore")),1,"diamond"],
        ["Каменный век","Создай каменную кирку",int(p.tools.stone.owned),1,"stone"],

        ["Старатель","Разбей 5 000 блоков",c.blocks,5000,"prospector"],
        ["На пределе","Прокачай кирку до конца",masters,1,"master"],
        ["Глубокая шахта","Пройди 80 м в Верхнем мире",d.ordinary,80,"deep"],
        ["Кузнец","Собери 4 кирки",tools,4,"smith"],
        ["Взрывная волна","Взорви 100 блоков TNT",c.tnt,100,"boom"],

        ["Проходчик","Заверши 50 забегов",runs,50,"fifty"],
        ["Драгоценности","Найди 15 видов блоков",n,15,"rare"],
        ["Мастерская","Сделай 50 улучшений",upgrades,50,"workshop"],
        ["Жаркий приём","Открой Огненный мир",int(p.worlds.fire),1,"fire"],
        ["Поток лавы","Пройди 64 м в Огненном мире",d.fire,64,"lava"],

        ["Большая добыча","Разбей 25 000 блоков",c.blocks,25000,"haul"],
        ["Полная смена","Заверши 100 забегов",runs,100,"hundred"],
        ["Подземный путь","Пройди 10 000 м за все забеги",c.depth,10000,"route"],
        ["Знаток пород","Найди 30 видов блоков",n,30,"expert"],
        ["За горизонтом","Открой Пустоту",int(p.worlds.void),1,"void"],

        ["В невесомости","Пройди 100 м в Пустоте",d.void,100,"float"],
        ["Арсенал","Собери первые 9 кирок",tools,LEGACY_TOOLS.size(),"arsenal"],
        ["Покоритель","Пройди 160 м в Пустоте",d.void,160,"conquer"],
        ["Коллекционер","Найди 42 вида блоков",n,42,"collector"],
        ["Мастер кирок","Улучши первые 9 кирок до конца",masters,LEGACY_TOOLS.size(),"all"],

        ["На самом дне","Найди бедрок",int(s.has("bedrock")),1,"bedrock",true],
        ["Палитра","Найди лазурит, изумруд и красную руду",_has(s,["lapis_ore","emerald_ore","red_ore"]),3,"palette",true],
        ["Три кристалла","Найди алмаз, аметист и кристалл Пустоты",_has(s,["diamond_ore","amethyst_ore","void_crystal"]),3,"crystals",true],
        ["Игра света","Найди светокамень и грибосвет",_has(s,["glowstone","shroomlight"]),2,"lights",true],
        ["Слёзы камня","Найди оба вида обсидиана",_has(s,["obsidian","crying_obsidian"]),2,"tears",true],
        ["Две души","Найди песок душ и почву душ",_has(s,["soul_sand","soul_soil"]),2,"souls",true],
        ["Ботаник","Найди хорус и его цветок",_has(s,["chorus_plant","chorus_flower"]),2,"plant",true],
        ["За гранью","Найди рамку портала",int(s.has("end_portal_frame")),1,"portal",true],
        ["Три сотни","Пройди по 100 м в первых трёх мирах",min(d.ordinary,d.fire,d.void),100,"triple",true],
        ["Фейерверк","Взорви 777 блоков TNT",c.tnt,777,"fireworks",true],

        ["Полная коллекция","Найди все 50 видов блоков",n,50,"collector50"],
        ["Эхо глубин","Создай кирку «Эхо глубин»",int(echo.owned),1,"echo_craft"],
        ["Легендарный мастер","Прокачай «Эхо глубин» до конца",echo_ranks,18,"echo_max"],
        ["За пределами","Пройди 280 м в Бездонной шахте",d.endless,280,"endless280"],
        ["Возрождение шахты","Восстанови базу полностью",restored,40,"restoration40"]
    ]+Advanced.badge_rows(p)

static func earned(p:Dictionary)->int:
    var count:=0
    for b in list(p):
        if b[2]>=b[3]:count+=1
    return count
