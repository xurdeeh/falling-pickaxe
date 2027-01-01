extends RefCounted
# Optional milestone telemetry. No reward, collectible, RNG or simulation mutation.
# Counters are saturating; one settled run can contribute once per row.
const Defs=preload("res://scripts/progression_defs.gd")
const Layout=preload("res://scripts/run_layout.gd")
const Artifacts=preload("res://scripts/artifacts.gd")
const TOOL_IDS=["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]
const WORLD_IDS=["ordinary","fire","void"]
const ENERGY_PICKUPS=["growth","rage","shield","warp"]
const WORLD_TARGETS={"extra_tri":["ordinary",60],"extra_fire_loot":["fire",150],"extra_void_loot":["void",160],"extra_rune":["temple",100],"extra_endless":["endless",220]}
const BADGE_TEXT={
    "adv_old_friends":["Старые друзья","Дерево 65 м; камень 75 м; медь 90 м; железо 110 м","route"],
    "adv_geologist":["Местный геолог","Все породы и 100 м в Верхнем мире","expert"],
    "adv_balanced":["Ровная заточка","У 3 кирок все ветки ≥3/6","upgrade"],
    "adv_master_school":["Школа мастерства","Мастерство 6/6 у 5 кирок","master"],
    "adv_crack":["По трещине","Сильный удар по трещине; 60 м. 3 забега","stone"],
    "adv_iron":["Железная хватка","Защита сберегла износ 12 ударов. 2 забега","master"],
    "adv_nether":["Полный напор","Напор: 4 цели, 2 усиленные. 3 забега","boom"],
    "adv_pull":["Точно в жилу","Добыть цель Притяжения. 2 забега","rare"],
    "adv_tactics":["Мастер приёмов","Реальная способность 7 кирок","arsenal"],
    "adv_energies":["Четыре энергии","Каждая энергия полезна в 3 забегах","crystals"],
    "adv_combo":["Двойной приём","Способность + энергия: 3 забега, 2 вида","triple"],
    "adv_field":["Полевая коллекция","По 2 артефакта из первых 3 миров","collector"],
    "adv_roof":["Под одной крышей","Все 4 модуля базы ≥5/10","workshop"],
    "adv_clean":["Чистая работа","2 полезных способности; 80 м. 3 забега","conquer"],
    "adv_same_tool":["Свой инструмент","Одна кирка: по 80 м и 50 прямых блоков в Верхнем, Огненном мире и Пустоте","arsenal"]
}
const TARGETS={
    "extra_tri":2,
    "extra_wood":3,
    "extra_tnt":3,
    "extra_bench":2,
    "extra_anvil":2,
    "extra_copper":3,
    "extra_growth":2,
    "extra_rage":2,
    "extra_shield":3,
    "extra_gold":3,
    "extra_diamond":2,
    "extra_warp":2,
    "extra_fire_loot":2,
    "extra_fire_ability":2,
    "extra_void_loot":2,
    "extra_rune":3,
    "extra_endless":2,
    "extra_echo":3,
    "adv_crack":3,
    "adv_iron":2,
    "adv_nether":3,
    "adv_pull":2,
    "adv_combo":3,
    "adv_clean":3
}
const FLAG_TOOL={
    "extra_wood":"wood","extra_copper":"copper","extra_gold":"gold",
    "extra_diamond":"diamond","extra_fire_ability":"fire","extra_echo":"legendary",
    "adv_crack":"stone","adv_iron":"iron","adv_nether":"netherite","adv_pull":"void"
}
const EVENT_FLAGS=["extra_tnt","extra_copper","extra_growth","extra_rage","extra_shield",
    "extra_gold","extra_diamond","extra_warp","extra_fire_ability","extra_rune","extra_echo",
    "adv_crack","adv_iron","adv_nether","adv_pull"]
const FAMILIES=[
    ["stone","dark_stone","coal_ore","gold_ore","iron_ore","red_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","dirt","grass","gravel","obsidian"],
    ["fire_stone","basalt","blackstone","soul_sand","quartz_ore","glowstone","fire_ore","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","shroomlight","bone_block"],
    ["end_stone","purpur","void_crystal","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","crying_obsidian","magenta_glass","purple_shulker","bedrock","end_portal_frame"],
    ["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"]
]
const ORES=["coal_ore","gold_ore","iron_ore","red_ore","copper_ore","lapis_ore","emerald_ore","diamond_ore","amethyst_ore","quartz_ore","fire_ore","void_crystal","sun_ore","tide_crystal"]
var s:Dictionary={}
func _init()->void:reset()
static func fresh_profile()->Dictionary:
    var counts:Dictionary={}
    for id in TARGETS:counts[id]=0
    return {"counts":counts,"tactics":0,"energy_runs":[0,0,0,0],"combo_effects":0,
        "tour":[0,0,0,0,0,0,0,0,0,0]}
static func _integer(v:Variant,lo:int,hi:int)->bool:
    return typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(v) and v==floor(v) and v>=lo and v<=hi
static func _keys(v:Variant,ks:Variant)->bool:
    if not v is Dictionary or v.size()!=ks.size():return false
    for k in ks:
        if not v.has(k):return false
    return true
static func _bitcount(n:int)->int:
    var count:=0
    while n>0:
        count+=n&1
        n>>=1
    return count
static func canonical_profile(raw:Variant,p:Dictionary)->Dictionary:
    var out:=fresh_profile()
    if not _keys(raw,out) or not _keys(raw.counts,TARGETS):return {}
    var runs:int=int(p.last_run_id)
    for id in TARGETS:
        if not _integer(raw.counts[id],0,mini(TARGETS[id],runs)):return {}
        if raw.counts[id]>0 and FLAG_TOOL.has(id) and not p.tools[FLAG_TOOL[id]].owned:return {}
        if raw.counts[id]>0 and WORLD_TARGETS.has(id):
            var target:Array=WORLD_TARGETS[id]
            if raw.counts[id]>p.completed_runs[target[0]] or p.best_depth[target[0]]<target[1]:return {}
        out.counts[id]=int(raw.counts[id])
    if not _integer(raw.tactics,0,1023) or _bitcount(int(raw.tactics))>runs or not _integer(raw.combo_effects,0,7):return {}
    if (raw.combo_effects==0)!=(out.counts.adv_combo==0):return {}
    out.tactics=int(raw.tactics);out.combo_effects=int(raw.combo_effects)
    if not raw.energy_runs is Array or raw.energy_runs.size()!=4 or not raw.tour is Array or raw.tour.size()!=10:return {}
    for i in 4:
        if not _integer(raw.energy_runs[i],0,mini(3,runs)):return {}
        out.energy_runs[i]=int(raw.energy_runs[i])
    var tours_total:=0
    var world_tours:=[0,0,0]
    for i in 10:
        if not _integer(raw.tour[i],0,7):return {}
        tours_total+=_bitcount(int(raw.tour[i]))
        if (raw.tour[i]>0 or out.tactics&(1<<i)!=0) and not p.tools[TOOL_IDS[i]].owned:return {}
        for j in 3:
            if int(raw.tour[i])&(1<<j)!=0:
                world_tours[j]+=1
                if p.completed_runs[WORLD_IDS[j]]<world_tours[j] or p.best_depth[WORLD_IDS[j]]<80:return {}
        out.tour[i]=int(raw.tour[i])
    if tours_total>runs:return {}
    return out
static func fresh_run()->Dictionary:
    return {"from_start":true,"pickups":{"bench":0,"anvil":0,"growth":0,"rage":0,"shield":0,"warp":0},
        "physical":{},"direct":0,"flags":{},"wood_at":-1,"anvil_at":-1,
        "bench":-1,"warp":-1,"growth_cells":[],"rage_hits":0,"shield_hits":0,
        "ability_started":false,"ability_seen":false,"ability_successes":0,
        "gold_count":0,"gold_types":[],"diamond_cells":[],"iron_saved":0,
        "nether_cells":[],"nether_extra_cells":[],"pull_cell":[],
        "energy_mask":0,"current_energy":0,"pending_combo":0,"combo_mask":0}
func reset()->void:s=fresh_run()
# An older active checkpoint supplies no history of our new goals. Only
# events after resume can contribute; old active energy cannot prove a pickup.
func resume_legacy()->void:s.from_start=false
func pickup(id:String)->void:
    if s.pickups.has(id):s.pickups[id]=mini(3 if id in ["bench","anvil"] else 1000000000,int(s.pickups[id])+1)
func _picked_energy_mask()->int:
    var mask:=0
    for i in ENERGY_PICKUPS.size():
        if s.pickups[ENERGY_PICKUPS[i]]>0:mask|=1<<i
    return mask
func snapshot()->Dictionary:return s.duplicate(true)
static func _coords(v:Variant,max_size:int)->bool:
    if not v is Array or v.size()>max_size:return false
    var seen:Dictionary={}
    for pos in v:
        if not pos is Array or pos.size()!=2 or not _integer(pos[0],0,7) or not _integer(pos[1],-11,16000020):return false
        var cell:=Vector2i(int(pos[0]),int(pos[1]))
        if seen.has(cell):return false
        seen[cell]=true
    return true
# Checkpoint and terminal receipt share exact canonical validation. Existing
# source receipts without telemetry never fabricate retroactive resource goals.
static func canonical_run(raw:Variant,run:Dictionary,pending:Dictionary,tally:Dictionary,threshold:int,special_rest:int=-1)->Dictionary:
    var out:=fresh_run()
    if not _keys(raw,out) or not raw.physical is Dictionary or not raw.flags is Dictionary:return {}
    if typeof(raw.from_start)!=TYPE_BOOL or not _keys(raw.pickups,out.pickups):return {}
    out.from_start=raw.from_start
    var picked_mask:=0
    var picked:=0
    for id in out.pickups:
        if not _integer(raw.pickups[id],0,3 if id in ["bench","anvil"] else 1000000000):return {}
        out.pickups[id]=int(raw.pickups[id]);picked+=int(out.pickups[id])
    if special_rest>=0 and (picked>special_rest or (out.from_start and picked!=special_rest)):return {}
    for i in ENERGY_PICKUPS.size():
        if out.pickups[ENERGY_PICKUPS[i]]>0:picked_mask|=1<<i
    var total:=0
    for id in raw.physical:
        if typeof(id)!=TYPE_STRING or not Defs.is_collectible(id) or not _integer(raw.physical[id],1,mini(50,int(tally.get(id,0)))):return {}
        out.physical[id]=int(raw.physical[id]);total+=int(raw.physical[id])
    if not _integer(raw.direct,0,mini(50,total)):return {}
    out.direct=int(raw.direct)
    var bounds={"wood_at":[-1,int(pending.depth)],"anvil_at":[-1,int(pending.depth)],"bench":[-1,12],"warp":[-1,8],
        "rage_hits":[0,2],"shield_hits":[0,6],"ability_successes":[0,2],"gold_count":[0,6],"iron_saved":[0,12],
        "energy_mask":[0,15],"current_energy":[0,7],"pending_combo":[0,7],"combo_mask":[0,7]}
    for id in bounds:
        if not _integer(raw[id],bounds[id][0],bounds[id][1]):return {}
        out[id]=int(raw[id])
    for id in raw.flags:
        if typeof(id)!=TYPE_STRING or id not in EVENT_FLAGS or not is_same(raw.flags[id],true):return {}
        if FLAG_TOOL.has(id) and FLAG_TOOL[id]!=run.tool:return {}
        out.flags[id]=true
    for id in ["ability_started","ability_seen"]:
        if typeof(raw[id])!=TYPE_BOOL:return {}
        out[id]=raw[id]
    for id in {"growth_cells":2,"diamond_cells":2,"nether_cells":4,"nether_extra_cells":2}:
        if not _coords(raw[id],{"growth_cells":2,"diamond_cells":2,"nether_cells":4,"nether_extra_cells":2}[id]):return {}
        out[id]=[]
        for pos in raw[id]:out[id].append([int(pos[0]),int(pos[1])])
    if not raw.pull_cell is Array or (not raw.pull_cell.is_empty() and not _coords([raw.pull_cell],1)):return {}
    out.pull_cell=[] if raw.pull_cell.is_empty() else [int(raw.pull_cell[0]),int(raw.pull_cell[1])]
    if not raw.gold_types is Array or raw.gold_types.size()>6 or raw.gold_types.size()>out.gold_count:return {}
    for id in raw.gold_types:
        if typeof(id)!=TYPE_STRING or not Defs.is_collectible(id) or id in out.gold_types or not tally.has(id):return {}
        out.gold_types.append(id)
    var t_sum:=0
    for qty in tally.values():t_sum+=int(qty)
    if out.ability_successes>0 and (threshold<=0 or t_sum<out.ability_successes*threshold):return {}
    if out.ability_seen and (not out.ability_started or out.ability_successes<1):return {}
    if out.wood_at>=0 and (run.tool!="wood" or not out.ability_started or out.ability_successes<1):return {}
    if (out.bench>=0 and out.pickups.bench<1) or (out.anvil_at>=0 and out.pickups.anvil<1):return {}
    if (out.energy_mask&picked_mask)!=out.energy_mask or (out.pending_combo&picked_mask)!=out.pending_combo:return {}
    if not out.ability_started and (out.ability_successes>0 or out.gold_count>0 or out.iron_saved>0 or not out.diamond_cells.is_empty() or not out.nether_cells.is_empty() or not out.pull_cell.is_empty()):return {}
    if (out.wood_at>=0 and run.tool!="wood") or (out.gold_count>0 and run.tool!="gold") or (out.iron_saved>0 and run.tool!="iron") or (not out.diamond_cells.is_empty() and run.tool!="diamond") or ((not out.nether_cells.is_empty() or not out.nether_extra_cells.is_empty()) and run.tool!="netherite") or (not out.pull_cell.is_empty() and run.tool!="void"):return {}
    if (out.current_energy&out.energy_mask)!=out.current_energy or (out.combo_mask&out.energy_mask)!=out.combo_mask:return {}
    if out.combo_mask>0 and out.ability_successes<1:return {}
    if out.bench>out.direct or out.warp>out.direct:return {}
    if out.flags.has("extra_tnt"):
        var ores:=0
        for ore in ORES:
            if out.physical.has(ore):ores+=1
        if int(pending.tnt)<1 or ores<2:return {}
    if out.flags.has("extra_rune") and (run.world!="temple" or int(out.physical.get("rune",0))<1 or total<3):return {}
    if (out.warp>=0 or out.flags.has("extra_warp")) and out.energy_mask&8==0:return {}
    if (out.rage_hits>0 or out.flags.has("extra_rage")) and out.energy_mask&2==0:return {}
    if (out.shield_hits>0 or out.flags.has("extra_shield")) and out.energy_mask&4==0:return {}
    if (not out.growth_cells.is_empty() or out.flags.has("extra_growth")) and out.energy_mask&1==0:return {}
    for id in FLAG_TOOL:
        if out.flags.has(id) and out.ability_successes<1:return {}
    return out

# The terminal receipt contains separate physical, gold and Warp ledgers.
# A missing or unrelated special pickup cannot prove a positive effect.
static func ledger_coherent(a:Dictionary,pending:Dictionary,tally:Dictionary,bonus:Dictionary,warp:Dictionary,special_rest:int=-1)->bool:
    if a.is_empty():return true
    var physical:=0
    for qty in tally.values():physical+=int(qty)
    var special:=int(pending.blocks)-physical-int(pending.tnt)
    if special<0 or (special_rest>=0 and special!=special_rest):return false
    var picked:=0
    for id in a.pickups:picked+=int(a.pickups[id])
    if picked>special or (a.from_start and picked!=special):return false
    if (a.bench>=0 and a.pickups.bench<1) or (a.anvil_at>=0 and a.pickups.anvil<1):return false
    for i in ENERGY_PICKUPS.size():
        if (int(a.energy_mask)&(1<<i))!=0 and a.pickups[ENERGY_PICKUPS[i]]<1:return false
    # Accepted portal erasure on these layouts always has an actual award.
    # A resumed pre-v18 run may include uncounted earlier accepted portals.
    if int(a.pickups.warp)>warp.size() or (a.from_start and int(a.pickups.warp)!=warp.size()):return false
    if int(a.energy_mask)&8!=0 and warp.is_empty():return false
    var copies:=0
    for qty in bonus.values():copies+=int(qty)
    return int(a.gold_count)<=copies and (not a.flags.has("extra_gold") or copies>=6)
func restore(snapshot_data:Dictionary)->void:s=snapshot_data.duplicate(true)
func _add_cell(id:String,c:Vector2i,limit:int)->void:
    var xy:=[c.x,c.y]
    if s[id].size()<limit and xy not in s[id]:s[id].append(xy)
func _flag(id:String)->void:s.flags[id]=true
func energy_begin(index:int)->void:
    var bit:=1<<index
    s.current_energy&=~bit;s.pending_combo&=~bit
    if index==0:s.growth_cells=[]
    elif index==2:s.shield_hits=0
func _use_energy(index:int)->void:
    var bit:=1<<index
    s.energy_mask|=bit
    if index<3:
        s.current_energy|=bit
        s.combo_mask|=s.pending_combo&bit
func ability_begin(target:Vector2i=Vector2i(-1,-1))->void:
    s.ability_started=true;s.ability_seen=false
    s.gold_count=0;s.gold_types=[];s.diamond_cells=[];s.iron_saved=0;s.nether_cells=[];s.nether_extra_cells=[]
    s.pull_cell=[] if target.x<0 else [target.x,target.y]
func ability_effect(active_mask:int)->void:
    if not s.ability_started:return
    if not s.ability_seen:
        s.ability_seen=true;s.ability_successes=mini(2,int(s.ability_successes)+1)
    active_mask&=_picked_energy_mask()
    s.pending_combo|=active_mask&7
    s.combo_mask|=active_mask&int(s.current_energy)&7
func wood_repair(before:int,after:int,capacity:int,depth:int,mask:int)->void:
    if after<=before or capacity<=0 or not s.ability_started:return
    ability_effect(mask)
    if before*2<capacity and s.wood_at<0:s.wood_at=depth
func anvil(before:int,after:int,capacity:int,depth:int)->void:
    if s.pickups.anvil>0 and capacity>0 and before*5<=capacity*2 and (after-before)*10>=capacity and s.anvil_at<0:s.anvil_at=depth
func bench()->void:
    if s.pickups.bench>0 and s.bench<0:s.bench=0
func warp_success()->void:
    if s.pickups.warp<1:return
    _use_energy(3);s.warp=0;s.pull_cell=[]
func credit_resource(id:String,cell:Vector2i,direct:bool,depth:int,mask:int)->void:
    if not Defs.is_collectible(id):return
    s.physical[id]=mini(50,int(s.physical.get(id,0))+1)
    if not direct:return
    if not s.pull_cell.is_empty() and [cell.x,cell.y]==s.pull_cell:
        if depth<=cell.y-Layout.SURFACE_ROW+5:
            ability_effect(mask);_flag("adv_pull")
        s.pull_cell=[]
    if id=="rune":return
    s.direct=mini(50,int(s.direct)+1)
    if s.bench>=0:s.bench=mini(12,int(s.bench)+1)
    if s.warp>=0:
        s.warp=mini(8,int(s.warp)+1)
        if s.warp>=8:_flag("extra_warp")
func tnt(ore_count:int)->void:
    if ore_count>=2:_flag("extra_tnt")
func rune(adjacent:int)->void:
    if adjacent>=2:_flag("extra_rune")
func growth(target:Vector2i)->void:
    if s.pickups.growth<1:return
    _use_energy(0);_add_cell("growth_cells",target,2)
    if s.growth_cells.size()>=2:_flag("extra_growth")
func rage()->void:
    if s.pickups.rage<1:return
    _use_energy(1);s.rage_hits=mini(2,int(s.rage_hits)+1)
    if s.rage_hits>=2:_flag("extra_rage")
func shield()->void:
    if s.pickups.shield<1:return
    _use_energy(2);s.shield_hits=mini(6,int(s.shield_hits)+1)
    if s.shield_hits>=6:_flag("extra_shield")
func gold(id:String,mask:int)->void:
    if not s.ability_started:return
    ability_effect(mask);s.gold_count=mini(6,int(s.gold_count)+1)
    if id not in s.gold_types:s.gold_types.append(id)
    if s.gold_count>=6 and s.gold_types.size()>=3:_flag("extra_gold")
func stone(cracked:bool,mask:int)->void:
    if not s.ability_started:return
    ability_effect(mask)
    if cracked:_flag("adv_crack")
func copper(neighbors:int,mask:int)->void:
    if neighbors<1 or not s.ability_started:return
    ability_effect(mask)
    if neighbors>=2:_flag("extra_copper")
func diamond(cell:Vector2i,mask:int)->void:
    if not s.ability_started:return
    ability_effect(mask);_add_cell("diamond_cells",cell,2)
    if s.diamond_cells.size()>=2:_flag("extra_diamond")
func iron(mask:int)->void:
    if not s.ability_started:return
    ability_effect(mask);s.iron_saved=mini(12,int(s.iron_saved)+1)
    if s.iron_saved>=12:_flag("adv_iron")
func nether(cell:Vector2i,extra:bool,mask:int)->void:
    if not s.ability_started:return
    _add_cell("nether_cells",cell,4)
    if extra:
        ability_effect(mask);_add_cell("nether_extra_cells",cell,2)
    if s.nether_cells.size()>=4 and s.nether_extra_cells.size()>=2:_flag("adv_nether")
func fire(destroyed:int,mask:int)->void:
    if destroyed<1 or not s.ability_started:return
    ability_effect(mask)
    if destroyed>=2:_flag("extra_fire_ability")
func echo(primary:bool,neighbors:int,mask:int)->void:
    if not s.ability_started or (not primary and neighbors<1):return
    ability_effect(mask)
    if neighbors>=2:_flag("extra_echo")
static func damage_at(power:int,full:int,remaining:int)->int:
    return mini(remaining,mini(power,full-1) if remaining==full and full>=6 else power)
static func _has_materials(tally:Dictionary,requirements:Dictionary)->bool:
    for id in requirements:
        if tally.get(id,0)<requirements[id]:return false
    return true
static func _families(tally:Dictionary)->bool:
    for family in FAMILIES:
        var qty:=0
        for id in family:qty+=int(tally.get(id,0))
        if qty<10:return false
    return true
# Pure deterministic settlement projection. Caller only invokes on the
# next reserved completed run; replay/repair is handled by Progression.
static func apply(p:Dictionary,raw:Dictionary,run:Dictionary,depth:int)->void:
    if raw.is_empty():return
    var m:Dictionary=p.advanced_goals
    var flags:Dictionary=raw.flags.duplicate()
    var t:Dictionary=raw.physical
    var world:String=run.world;var tool:String=run.tool
    if world=="ordinary" and tool in ["wood","stone"] and depth>=60 and _has_materials(t,{"coal_ore":6,"iron_ore":6,"copper_ore":6}):flags.extra_tri=true
    if tool=="wood" and raw.wood_at>=0 and depth>=raw.wood_at+10:flags.extra_wood=true
    if raw.bench>=12 and depth>=60:flags.extra_bench=true
    if raw.anvil_at>=0 and depth>=raw.anvil_at+20:flags.extra_anvil=true
    if depth<100:flags.erase("extra_diamond");flags.erase("extra_rune")
    if depth<60:flags.erase("adv_crack")
    if world=="fire" and depth>=150 and _has_materials(t,{"magma":12,"basalt":15,"fire_stone":20}):flags.extra_fire_loot=true
    if world=="void" and depth>=160 and _has_materials(t,{"purpur":12,"end_stone":20,"void_crystal":10}):flags.extra_void_loot=true
    if world=="endless" and depth>=220 and _families(t):flags.extra_endless=true
    if raw.combo_mask>0:flags.adv_combo=true
    if raw.ability_successes>=2 and depth>=80:flags.adv_clean=true
    for id in flags:
        if TARGETS.has(id):m.counts[id]=mini(TARGETS[id],int(m.counts[id])+1)
    var tool_index:=TOOL_IDS.find(tool)
    if raw.ability_successes>0 and tool_index>=0:m.tactics|=1<<tool_index
    for i in 4:
        if raw.energy_mask&(1<<i)!=0:m.energy_runs[i]=mini(3,int(m.energy_runs[i])+1)
    m.combo_effects|=int(raw.combo_mask)
    var world_index:=WORLD_IDS.find(world)
    if tool_index>=0 and world_index>=0 and depth>=80 and raw.direct>=50:m.tour[tool_index]|=1<<world_index
static func progress(p:Dictionary,id:String)->int:
    return int(p.get("advanced_goals",{}).get("counts",{}).get(id,0))
static func _badge(id:String,n:int,goal:int)->Array:
    var b:Array=BADGE_TEXT[id]
    return [b[0],b[1],mini(n,goal),goal,id]
static func badge_rows(p:Dictionary)->Array:
    var m:Dictionary=p.get("advanced_goals",fresh_profile())
    var old_friends:=0
    for id in {"wood":65,"stone":75,"copper":90,"iron":110}:
        if p.get("tool_records",{}).get(id,0)>={"wood":65,"stone":75,"copper":90,"iron":110}[id]:old_friends+=1
    # Match the collection's actual ordinary strata, not shared/special IDs.
    var ordinary:Array=FAMILIES[0]
    var geo:=int(p.best_depth.ordinary>=100)
    for id in ordinary:
        if p.collection.seen.has(id):geo+=1
    var balanced:=0;var mastered:=0
    for t in p.tools.values():
        if mini(int(t.durability_rank),mini(int(t.efficiency_rank),int(t.get("mastery_rank",0))))>=3:balanced+=1
        if t.get("mastery_rank",0)>=6:mastered+=1
    var field:=0
    for world in WORLD_IDS:field+=mini(2,Artifacts.count(p.collection.get("artifacts",{}),world))
    var roof:=0
    for rank in p.get("base_levels",{}).values():
        if rank>=5:roof+=1
    var tours:=0
    for bits in m.tour:tours=maxi(tours,_bitcount(int(bits)))
    var values={
        "adv_old_friends":[old_friends,4],"adv_geologist":[geo,ordinary.size()+1],
        "adv_balanced":[balanced,3],"adv_master_school":[mastered,5],
        "adv_crack":[m.counts.adv_crack,3],"adv_iron":[m.counts.adv_iron,2],
        "adv_nether":[m.counts.adv_nether,3],"adv_pull":[m.counts.adv_pull,2],
        "adv_tactics":[_bitcount(m.tactics),7],"adv_energies":[int(m.energy_runs[0])+int(m.energy_runs[1])+int(m.energy_runs[2])+int(m.energy_runs[3]),12],
        "adv_combo":[mini(int(m.counts.adv_combo),2) if _bitcount(m.combo_effects)<2 else int(m.counts.adv_combo),3],
        "adv_field":[field,6],"adv_roof":[roof,4],"adv_clean":[m.counts.adv_clean,3],
        "adv_same_tool":[tours,3]}
    var rows:=[]
    for id in BADGE_TEXT:rows.append(_badge(id,values[id][0],values[id][1]))
    return rows
