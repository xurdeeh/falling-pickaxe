extends RefCounted
# Per-run damage, deliberately not included in the persistent profile.
# The first accepted strike fixes each block's old wear/resistance budget.
const HP: Array[int]=[6,8,9,7,4,1,6,10,8,8,11,12,6,4,4,16,5,8,9,4,7,5,14,9,8,13,6,9,9,4,5,5,4,7,10,9,3,4,17,3,6,20,18,1,1,9,10,12,6,15,12,8,11,1,1,1,1]
const WEAR_SCALE:=1000
var damaged:Dictionary={}

func clear()->void:damaged.clear()
func erase(cell:Vector2i)->void:damaged.erase(cell)
func remaining(cell:Vector2i,material:int)->int:
    return int(damaged[cell].hp) if damaged.has(cell) else HP[material]

static func crack_stage(max_hp:int,remaining_hp:int)->int:
    if remaining_hp<=0 or remaining_hp>=max_hp or max_hp<=0:return -1
    # Integer-equivalent ceil of the percentage; no float boundary drift.
    return clampi(floori(float((max_hp-remaining_hp)*10+max_hp-1)/max_hp)-1,0,9)

# Existing integer budgets are accepted unchanged. Half-unit budgets are
# exactly representable and the cumulative ledger still uses thousandths.
static func valid_budget(budget:float)->bool:
    return is_finite(budget) and budget>=2.0 and budget<=13.0 and budget*2.0==floor(budget*2.0)

static func canonical_budget(half_units:int)->Variant:
    if half_units%2==0:return half_units>>1
    return float(half_units)*0.5

func strike(cell:Vector2i,material:int,power:int,budget:float)->Dictionary:
    if material<0 or material>=HP.size() or power<2 or power>9 or not valid_budget(budget):return {}
    return _apply_damage(cell,material,power,budget,true)

# Secondary effects share the same damage and paid-wear ledger. There is no
# direct-contact minimum of two, or first-contact chip floor, for an effect.
func collateral_strike(cell:Vector2i,material:int,power:int,budget:float)->Dictionary:
    if material<0 or material>=HP.size() or power<1 or power>9 or not valid_budget(budget):return {}
    return _apply_damage(cell,material,power,budget,false)

func _apply_damage(cell:Vector2i,material:int,power:int,budget:float,direct:bool)->Dictionary:
    var full:int=HP[material]
    var state:Dictionary=damaged.get(cell,{"hp":full,"budget":canonical_budget(int(budget*2.0)),"paid":0})
    var before:int=state.hp
    if before<=0:return {}
    var damage:=power
    if direct and before==full and full>=6:damage=mini(damage,full-1)
    var remain:=maxi(0,before-damage)
    var half_units:=int(float(state.budget)*2.0)
    var target:=floori(float(half_units*500*(full-remain))/full)
    var due:int=target-int(state.paid)
    state.hp=remain
    state.paid=target
    damaged[cell]=state
    return {"remaining":remain,"full":full,"stage":crack_stage(full,remain),"wear":due,"broken":remain==0}
