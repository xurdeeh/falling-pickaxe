extends RefCounted
## Pure layout/count contract for the chosen lower-center active indicator row.
## It observes real gameplay state; it owns no counters, input, or persistence.
const Energy:=preload("res://scripts/energy_buffs.gd")
const CARD:=Vector2(84,38)
const GAP:=6.0
const ABILITY_GAP:=10.0
const HIT_GAP:=6.0
const BLOCK_GAP:=4.0
const MIN_SCALE:=0.58

static func items(growth_ticks:int,energy_scale:float,rage_hits:int,shield_hits:int,warp_failed_ticks:int)->Array[Vector2i]:
    var out:Array[Vector2i]=[]
    if growth_ticks>0 and energy_scale>1.0:out.append(Vector2i(Energy.GROWTH,ceili(float(growth_ticks)/60.0)))
    if rage_hits>0:out.append(Vector2i(Energy.RAGE,rage_hits))
    if shield_hits>0:out.append(Vector2i(Energy.SHIELD,shield_hits))
    if warp_failed_ticks>0:out.append(Vector2i(Energy.WARP,-1))
    return out

static func label(item:Vector2i)->String:
    if item.y<0:return "×"
    if item.x==Energy.GROWTH:return "%d с"%item.y
    return "%d уд."%item.y

static func empty()->Dictionary:
    var cards:Array[Rect2]=[]
    return {"rect":Rect2(),"cards":cards,"scale":0.0}

static func _row_width(columns:int)->float:return CARD.x*columns+GAP*(columns-1)

# The normal layout is one fixed horizontal row directly above the visible
# ability bar. On thin safe regions, scale uniformly; only an exceptionally
# narrow viewport wraps the last card(s) to maintain readable units.
static func layout(safe:Rect2,count:int,ability_visual:Rect2,ability_hit:Rect2,reserved:Array=[])->Dictionary:
    if count<1 or count>4 or not safe.has_area() or not safe.position.is_finite() or not safe.size.is_finite():return empty()
    var available:=safe.size.x-16.0
    var columns:=count
    var fit:=minf(1.0,available/_row_width(columns))
    if fit<0.72 and count>2:
        columns=2
        fit=minf(1.0,available/_row_width(columns))
    if fit<MIN_SCALE:return empty()
    var rows:=ceili(float(count)/columns)
    var extent:=Vector2(_row_width(columns),CARD.y*rows+GAP*(rows-1))*fit
    var bottom:=safe.end.y-minf(34.0,safe.size.y*.07)
    if ability_visual.has_area():bottom=minf(bottom,ability_visual.position.y-ABILITY_GAP)
    if ability_hit.has_area():bottom=minf(bottom,ability_hit.position.y-HIT_GAP)
    var preferred:=bottom-extent.y
    var x:=safe.get_center().x-extent.x*.5
    var blockers:Array[Rect2]=[]
    for value in reserved:
        if value is Rect2 and value.has_area():blockers.append(value.grow(BLOCK_GAP))
    if ability_hit.has_area():blockers.append(ability_hit)
    var candidates:Array[float]=[preferred]
    # Lift the centered strip only when a real HUD or tool occupies the
    # desired anchor. Never put it beside HP or below the ability touch area.
    for block:Rect2 in blockers:candidates.append(minf(preferred,block.position.y-extent.y))
    var best:=Rect2()
    var best_y:=-INF
    for y:float in candidates:
        var r:=Rect2(Vector2(x,y),extent)
        if y<safe.position.y+4.0 or not safe.encloses(r):continue
        var valid:=true
        for block:Rect2 in blockers:
            if r.intersects(block):
                valid=false;break
        if valid and y>best_y:
            best=r;best_y=y
    if not best.has_area():return empty()
    var cards:Array[Rect2]=[]
    for row in rows:
        var in_row:=mini(columns,count-row*columns)
        var row_width:=_row_width(in_row)*fit
        var row_start:=safe.get_center().x-row_width*.5
        for i in in_row:
            var at:=Vector2(row_start+i*(CARD.x+GAP)*fit,best.position.y+row*(CARD.y+GAP)*fit)
            cards.append(Rect2(at,CARD*fit))
    return {"rect":best,"cards":cards,"scale":fit}
