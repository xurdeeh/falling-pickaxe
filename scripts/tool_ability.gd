extends RefCounted
## One manual slot, bound to the permanent tool at the start of this run.
## Simulation owns all transitions. The HUD only reads status; previews never arm it.
const COSTS:={"wood":45,"stone":55,"copper":65,"iron":85,"gold":105,"diamond":125,"netherite":145,"fire":180,"void":195,"legendary":140}
# Label, explanation, in-run feedback after activation.
const INFO:={
    "wood":["Ремонт","Верни до 8% прочности","Ремонт"],
    "stone":["Сильный удар","+4 к силе следующего удара","Следующий удар +4"],
    "copper":["Волна","Удар заденет до 2 соседних блоков","Волна при ударе"],
    "iron":["Защита","На 30% меньше износа на 12 ударов","Износ −30%"],
    "gold":["Двойная добыча","+1 ресурс за каждый из 6 блоков","Добыча ×2"],
    "diamond":["Пробой","+4 к силе на 2 крепких блока за 12 ударов","+4 по крепким блокам"],
    "netherite":["Напор","+2 к силе на 6 ударов","Сила +2"],
    "fire":["Вспышка","Разбей до 3 ослабленных блоков рядом","Вспышка"],
    "void":["Притяжение","Притяни кирку к редкой руде внизу","Кирку тянет к руде"],
    "legendary":["Эхо","Эхо удара заденет до 4 соседних блоков","Эхо следующего удара"]
}
const COUNTS:={"stone":1,"copper":1,"iron":12,"gold":6,"diamond":2,"netherite":6,"legendary":1}
const IDLE:=0
const ARMED:=1
const TIMED:=2
const NO_CELL:=Vector2i(-1,-1)
const ECHO_TICKS:=12       # fixed 60 Hz simulation, also at x1.5 / x2
const PULL_TICKS:=48
const PULL_STEP:=90.0/PULL_TICKS
const LIMIT:=preload("res://scripts/challenges.gd").BANK_LIMIT
const KEYS:=["tool","charge","spent","phase","hits","window","ticks","x","row","power","iron_rem"]
var tool:="wood"
var mastery_rank:=0
var charge:=0
var spent:=0
var phase:=IDLE
var hits:=0
var window:=0
var ticks:=0
var anchor:=NO_CELL
var power:=0
var iron_rem:=0

func reset(start_tool:String,start_mastery_rank:int=0)->void:
    assert(required_for(start_tool,start_mastery_rank)>0)
    tool=start_tool;mastery_rank=start_mastery_rank;charge=0;spent=0;iron_rem=0
    clear_effect()

func clear_effect()->void:
    phase=IDLE;hits=0;window=0;ticks=0;anchor=NO_CELL;power=0

# Exact ceiling: integer blocks, never a float-rounded or early activation.
static func required_for(id:String,rank:int=0)->int:
    if not COSTS.has(id) or rank<0 or rank>6:return 0
    return (int(COSTS[id])*(100-3*rank)+99)/100

func required()->int:return required_for(tool,mastery_rank)
func active()->bool:return phase!=IDLE
func ready()->bool:return phase==IDLE and charge==required()

func earn_block()->void:
    # Ignore all breaks while at capacity or armed: one slot, not a queue.
    if not active() and charge<required():charge+=1

func begin(target:Vector2i=NO_CELL)->bool:
    if not ready() or (tool=="void" and not valid_anchor(target)):return false
    charge=0;spent+=1
    if tool=="void":
        phase=TIMED;ticks=PULL_TICKS;anchor=target
    elif COUNTS.has(tool):
        phase=ARMED;hits=int(COUNTS[tool]);window=12 if tool=="diamond" else 0
    return true

func strike_power(base:int,full_hp:int)->int:
    if phase!=ARMED:return base
    if tool=="stone" or (tool=="diamond" and full_hp>=12):return mini(9,base+4)
    if tool=="netherite":return mini(9,base+2)
    return base

func scale_guarded_numerator(n:int,guarded:bool)->int:
    if not guarded:return n
    # Multiply the exact resistance/pressure/forge numerator BEFORE rounding.
    # Preserve the tenth separately so paid wear is invariant to hit splitting.
    var v:=n*7+iron_rem
    iron_rem=v%10
    return v/10

func use_hit()->void:
    hits-=1
    if hits<=0:clear_effect()

func accept_damage(full_hp:int,cell:Vector2i,damage_power:int)->void:
    if phase!=ARMED:return
    match tool:
        "stone","copper","iron","netherite":use_hit()
        "diamond":
            window-=1
            if full_hp>=12:use_hit()
            if window<=0:clear_effect()
        "legendary":
            if valid_anchor(cell):
                phase=TIMED;hits=0;anchor=cell;power=damage_power;ticks=ECHO_TICKS
            else:clear_effect()
        # Gold consumes one slot only in the direct, successfully credited break.

static func valid_anchor(c:Vector2i)->bool:
    return c.x>=0 and c.x<8 and c.y>=-11 and c.y<=16000020

func snapshot()->Dictionary:
    return {"tool":tool,"charge":charge,"spent":spent,"phase":phase,"hits":hits,"window":window,
        "ticks":ticks,"x":anchor.x,"row":anchor.y,"power":power,"iron_rem":iron_rem}

static func _integer(v:Variant,lo:int,hi:int)->bool:
    if typeof(v)==TYPE_INT:return v>=lo and v<=hi
    return typeof(v)==TYPE_FLOAT and is_finite(v) and v>=lo and v<=hi and v==floor(v)

static func canonical_snapshot(raw:Variant,expected_tool:String,expected_mastery_rank:int=0)->Dictionary:
    var threshold:=required_for(expected_tool,expected_mastery_rank)
    if threshold==0 or not raw is Dictionary or raw.size()!=KEYS.size() or raw.get("tool")!=expected_tool:return {}
    var s:={"tool":expected_tool}
    for key:String in KEYS:
        if key=="tool":continue
        if not raw.has(key) or not _integer(raw[key],-11,LIMIT):return {}
        s[key]=int(raw[key])
    if not _integer(s.charge,0,threshold) or not _integer(s.spent,0,LIMIT/threshold):return {}
    if not _integer(s.iron_rem,0,9 if expected_tool=="iron" and s.spent>0 else 0):return {}
    if s.phase!=IDLE and (s.charge!=0 or s.spent==0):return {}
    if s.phase==TIMED:
        if s.hits!=0 or s.window!=0 or not valid_anchor(Vector2i(s.x,s.row)):return {}
        if expected_tool=="void" and s.power==0 and _integer(s.ticks,1,PULL_TICKS):return s
        if expected_tool=="legendary" and _integer(s.power,2,9) and _integer(s.ticks,1,ECHO_TICKS):return s
        return {}
    if s.x!=-1 or s.row!=-1 or s.ticks!=0 or s.power!=0:return {}
    if s.phase==IDLE:return s if s.hits==0 and s.window==0 else {}
    if s.phase!=ARMED or not COUNTS.has(expected_tool) or not _integer(s.hits,1,COUNTS[expected_tool]):return {}
    if expected_tool=="diamond":
        # At most one successful hard hit per consumed contact; if only one
        # of the two is left then at least one of the 12 contacts was spent.
        if not _integer(s.window,1,12-(2-s.hits)):return {}
    elif s.window!=0:return {}
    return s

func restore(raw:Variant,expected_tool:String,expected_mastery_rank:int=0)->bool:
    var s:=canonical_snapshot(raw,expected_tool,expected_mastery_rank)
    if s.is_empty():return false
    tool=s.tool;mastery_rank=expected_mastery_rank;charge=s.charge;spent=s.spent;phase=s.phase;hits=s.hits;window=s.window
    ticks=s.ticks;anchor=Vector2i(s.x,s.row);power=s.power;iron_rem=s.iron_rem
    return true
