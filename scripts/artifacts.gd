extends RefCounted

# Stable keys, in atlas order. The cap counts eligible blocks, not runs.
const ITEMS:={
    "compass":{"world":"ordinary","block":"iron_ore","min":20,"cap":48,"name":"Компас первопроходца","hint":"Разбивай железную руду","lore":["Стрелка дрожит у каждой","запечатанной двери."]},
    "shell":{"world":"ordinary","block":"dark_stone","min":48,"cap":190,"name":"Древняя раковина","hint":"Разбивай глубинный сланец","lore":["В её завитках слышен прибой","давно исчезнувшего моря."]},
    "idol":{"world":"ordinary","block":"emerald_ore","min":82,"cap":40,"name":"Страж недр","hint":"Добывай изумруды","lore":["В темноте его глаза светятся","цветом изумрудной жилы."]},
    "heart":{"world":"fire","block":"magma","min":32,"cap":90,"name":"Сердце вулкана","hint":"Разбивай магму","lore":["Под чёрной коркой камня","всё ещё пульсирует лава."]},
    "crown":{"world":"fire","block":"fire_ore","min":70,"cap":125,"name":"Корона пепла","hint":"Разбивай огненную руду","lore":["Огонь расплавил трон,","но пощадил корону."]},
    "key":{"world":"fire","block":"obsidian","min":101,"cap":48,"name":"Рубиновый ключ","hint":"Разбивай обсидиан","lore":["На бородке ключа видны","следы застывшей лавы."]},
    "clock":{"world":"void","block":"purpur","min":48,"cap":245,"name":"Часы безвременья","hint":"Разбивай пурпур","lore":["Песчинки в этих часах","падают вверх."]},
    "bloom":{"world":"void","block":"chorus_flower","min":80,"cap":60,"name":"Хрустальный лотос","hint":"Разбивай цветки хоруса","lore":["Раз в столетие его лепестки","ловят свет далёких звёзд."]},
    "moon":{"world":"void","block":"void_crystal","min":120,"cap":65,"name":"Осколок луны","hint":"Добывай кристаллы Пустоты","lore":["Внутри полумесяца мерцает","последняя звезда Пустоты."]}
}

static func chance(cap:int,attempt:int)->float:
    if attempt>=cap:return 1.0
    return (0.8+2.4*(attempt-1)/float(cap-1))/cap

static func record(profile:Dictionary,changes:Dictionary,block:String,depth:int)->void:
    for id in ITEMS:
        var a:Dictionary=ITEMS[id]
        if a.block!=block or a.world!=profile.selected_world or depth<a.min:continue
        var prior:Dictionary=changes.get(id,profile.collection.artifacts.get(id,{}))
        if prior.get("depth",0)>0:return
        var attempt:int=prior.get("attempts",0)+1
        # A separate deterministic roll keeps physics, layouts and particles unchanged.
        var key:="%s|artifact|%s|%d"%[profile.seed_salt,id,attempt]
        var roll:=key.sha256_text().left(8).hex_to_int()/4294967296.0
        changes[id]={"attempts":attempt,"depth":depth if roll<chance(a.cap,attempt) else 0}
        return

static func found(records:Dictionary,id:String)->bool:
    return records.get(id,{}).get("depth",0)>0

static func count(records:Dictionary,world:String="")->int:
    var total:=0
    for id in ITEMS:
        if (world.is_empty() or ITEMS[id].world==world) and found(records,id):total+=1
    return total

static func complete(records:Dictionary)->bool:
    return count(records)==ITEMS.size()
