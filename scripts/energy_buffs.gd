extends RefCounted
## Run-local state. All transitions only occur in the authoritative simulation.
const GROWTH:=53
const RAGE:=54
const WARP:=55
const SHIELD:=56
const GROWTH_TICKS:=300
const RAGE_HITS:=6
const RAGE_POWER:=3
const SHIELD_HITS:=6
const SCALE:=1.2
const KINDS:=[GROWTH,RAGE,WARP,SHIELD]
var growth_ticks:=0
var rage_hits:=0
var shield_hits:=0

static func is_energy(kind:int)->bool:return kind>=GROWTH and kind<=SHIELD

func reset()->void:
    growth_ticks=0;rage_hits=0;shield_hits=0

func collect(kind:int)->void:
    match kind:
        GROWTH:growth_ticks=GROWTH_TICKS
        RAGE:rage_hits=RAGE_HITS
        SHIELD:shield_hits=SHIELD_HITS

func step()->void:
    growth_ticks=maxi(0,growth_ticks-1)

func strike_power(base:int,ability_power:int,qualifies:bool)->int:
    # Not additive with a simultaneous active damage ability. Take the
    # stronger independent bonus, never stack two bonuses on the same hit.
    if rage_hits>0 and qualifies:return mini(9,maxi(ability_power,base+RAGE_POWER))
    return ability_power

func consume_hit(qualifies:bool,wear_hit:bool=true)->void:
    if qualifies:rage_hits=maxi(0,rage_hits-1)
    if wear_hit:shield_hits=maxi(0,shield_hits-1)

# Only the unused part of the fixed +3 budget may transfer to one other
# ordinary block. The legacy first-contact chip floor is respected.
static func rage_spill(ability_power:int,actual:int,remaining:int,full:int,cracked:bool)->int:
    var limit:=remaining if cracked or full<6 else full-1
    var extra:=maxi(0,mini(remaining,mini(limit,actual))-mini(remaining,mini(limit,ability_power)))
    return clampi(RAGE_POWER-extra,0,RAGE_POWER)

static func warp_reward(metres:float)->int:
    if not is_finite(metres) or metres<2.0 or metres>4.0:return 0
    return clampi(floori(4.0*metres),8,16)

func snapshot()->Dictionary:
    return {"growth_ticks":growth_ticks,"rage_hits":rage_hits,"shield_hits":shield_hits}

static func _integer(v:Variant,hi:int)->bool:
    return typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(v) and v>=0 and v<=hi and v==floor(v)

static func canonical_snapshot(raw:Variant)->Dictionary:
    if not raw is Dictionary or raw.size()!=3:return {}
    if not _integer(raw.get("growth_ticks"),GROWTH_TICKS) or not _integer(raw.get("rage_hits"),RAGE_HITS) or not _integer(raw.get("shield_hits"),SHIELD_HITS):return {}
    return {"growth_ticks":int(raw.growth_ticks),"rage_hits":int(raw.rage_hits),"shield_hits":int(raw.shield_hits)}

func restore(raw:Variant)->bool:
    var s:=canonical_snapshot(raw)
    if s.is_empty():return false
    growth_ticks=s.growth_ticks;rage_hits=s.rage_hits;shield_hits=s.shield_hits
    return true
