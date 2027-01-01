extends RefCounted
# Pure world-space layout: seed and absolute chunk index are its only
# inputs. No SceneTree, no gameplay/FX RNG, no global or growing cache.
const COLS:=8
const CHUNK_ROWS:=16
const SURFACE_ROW:=5
const CHUNK_CELLS:=COLS*CHUNK_ROWS
const AIR:=-1
const TNT:=5
const GRASS:=13
const ANVIL:=43
const WORKBENCH:=44
const RUNE:=51
const TEMPLE:=[
    {45:41,46:31,47:5,48:22,49:3,50:18,51:2,52:6},
    {45:35,46:32,47:7,48:16,49:5,50:22,51:2,52:9},
    {45:29,46:30,47:9,48:12,49:7,50:27,51:3,52:11},
    {45:24,46:29,47:11,48:8,49:10,50:30,51:3,52:13}]
const TEMPLE_CENTRAL:=[{47:2,49:1,51:1},{47:3,49:2,51:1},{47:4,49:3,51:1},{47:5,49:4,51:1}]
# Each material pack is [host rock, secondary rock, ore vein, accent vein].
# The first two rocks are soft. A dedicated generator keeps the 4 palettes in
# contiguous, gently offset beds rather than scattering 50 colours at random.
const ENDLESS_PACKS:=[
    [[0,1,7,2],[1,0,9,11],[0,14,8,6],[1,0,12,15],[0,1,3,10],[0,4,6,8]],
    [[16,17,20,22],[17,18,26,21],[16,27,22,32],[17,28,31,30],[18,29,33,19]],
    [[23,24,25,38],[34,23,41,39],[24,35,25,40],[23,34,42,37],[35,24,36,39]],
    [[45,48,47,51],[46,45,49,52],[48,46,50,51],[45,46,52,47]]]
const ENDLESS_COUNTS:=[16,9,4,3]
const BED_EDGE:=[0,1,1,1,0,-1,-1,-1] # zero sum preserves exactly 32 cells per world
const HP:=preload("res://scripts/block_durability.gd").HP
# Each stratum spans two 16-row chunks (32 m). Exact quotas total 128 cells.
# Start rich in accessible materials, gradually enrich hard/deep ore; the fourth
# stratum repeats indefinitely. Overlays consume only common materials.
const ORDINARY:=[{0:52,1:12,2:4,3:4,4:9,6:9,7:7,8:9,9:4,10:2,11:1,12:5,14:7,15:3},
    {0:43,1:25,2:6,3:4,4:4,6:7,7:9,8:8,9:5,10:2,11:4,12:3,14:4,15:4},
    {0:37,1:29,2:7,3:4,4:3,6:6,7:8,8:5,9:5,10:4,11:9,12:4,14:3,15:4},
    {0:32,1:31,2:7,3:4,4:3,6:4,7:6,8:4,9:5,10:5,11:14,12:5,14:3,15:5}]
const FIRE:=[{2:5,15:3,16:34,17:9,18:7,19:7,20:14,21:6,22:2,26:2,27:5,28:5,29:6,30:7,31:5,32:6,33:5},
    {2:5,15:5,16:30,17:11,18:10,19:5,20:11,21:5,22:6,26:5,27:6,28:6,29:6,30:4,31:4,32:4,33:5},
    {2:5,15:7,16:27,17:14,18:11,19:4,20:8,21:5,22:8,26:7,27:6,28:6,29:5,30:4,31:3,32:4,33:4},
    {2:5,15:9,16:25,17:15,18:12,19:4,20:7,21:4,22:10,26:9,27:5,28:6,29:4,30:3,31:3,32:3,33:4}]
const VOID:=[{1:5,12:7,15:8,21:5,23:48,24:16,25:2,34:11,35:5,36:4,37:6,38:2,39:4,40:3,41:1,42:1},
    {1:4,12:6,15:10,21:4,23:42,24:18,25:5,34:12,35:7,36:3,37:4,38:2,39:4,40:3,41:2,42:2},
    {1:2,12:6,15:13,21:2,23:35,24:18,25:8,34:10,35:8,36:3,37:4,38:4,39:3,40:4,41:4,42:4},
    {1:1,12:5,15:16,21:1,23:28,24:20,25:10,34:9,35:8,36:3,37:3,38:5,39:3,40:4,41:6,42:6}]
const ORDINARY_CENTRAL:=[{6:3,7:4,8:4,10:1,11:1,12:2,15:1},
    {2:2,6:3,7:4,8:3,10:1,11:3,12:1,15:1},
    {2:3,6:2,7:3,8:2,10:2,11:5,12:2,15:1},
    {2:3,6:2,7:3,8:2,10:2,11:7,12:2,15:2}]
const FIRE_CENTRAL:=[{2:2,15:2,20:4,22:2},
    {2:2,15:3,20:4,22:3},
    {2:2,15:4,20:3,22:5},
    {2:2,15:5,20:3,22:6}]
const VOID_CENTRAL:=[{12:4,15:3,25:1},
    {12:3,15:4,25:3},
    {12:3,15:4,25:5,38:1,41:1},
    {12:2,15:5,25:6,38:2,41:2,42:2}]
# Bands in game metres below the row-five ground datum. Every pair of
# adjacent bands has a two-row gap; no retries or arbitrary relocation.
const BUFF_BANDS:=[Vector3i(WORKBENCH,7,11),Vector3i(ANVIL,14,18),Vector3i(WORKBENCH,21,25),
    Vector3i(ANVIL,28,32),Vector3i(WORKBENCH,35,37),Vector3i(ANVIL,40,43)]
# Only the third pair moves for the higher-capacity equipped tiers. The
# first two pairs (including start-of-run opportunities and the canonical
# first-two-chunk fingerprint) remain exact. No HP-adaptive placement, no
# new buffs in the infinite tail, and no variation in the six RNG draws.
const LATE_BUFF_BANDS:Dictionary={
    "diamond":[Vector3i(WORKBENCH,64,74),Vector3i(ANVIL,82,94)],
    "netherite":[Vector3i(WORKBENCH,72,84),Vector3i(ANVIL,94,106)],
    "fire":[Vector3i(WORKBENCH,82,96),Vector3i(ANVIL,106,118)],
    "void":[Vector3i(WORKBENCH,88,102),Vector3i(ANVIL,114,128)],
    "legendary":[Vector3i(WORKBENCH,104,118),Vector3i(ANVIL,132,146)],
}
var seed_hex:String
var world:String
var surface_heights:=PackedInt32Array()
var surface:PackedInt32Array:
    get:return surface_heights.duplicate()
var specials:Dictionary={}
var variant_salt:int
var version:=1
var _energy_cache:Dictionary={} # Four pairs, bounded by the streaming window.
var _solid_cache:Dictionary={}
var _solid_group_cache:Dictionary={}

static func attempt_seed(salt:String,attempt:int,world_id:String,nonce:int=0)->String:
    # Length-framed keys avoid delimiter collisions and do not consume the
    # gameplay/particle PRNG. Persisted attempt serial supplies uniqueness.
    return ("mine-layout-v1|%d:%s|%d|%d:%s|%d"%[salt.length(),salt,attempt,world_id.length(),world_id,nonce]).sha256_text()
static func chunk_index(absrow:int)->int:
    # Integer floor division also for negative rows (no float precision).
    var n:=absrow-SURFACE_ROW
    return (n-posmod(n,CHUNK_ROWS))/CHUNK_ROWS
static func chunk_start(index:int)->int:return SURFACE_ROW+index*CHUNK_ROWS
static func cell_slot(cell:Vector2i)->int:return (cell.y-chunk_start(chunk_index(cell.y)))*COLS+cell.x

func buff_plan(tool_id:String)->Array:
    var bands:Array=BUFF_BANDS.duplicate()
    if LATE_BUFF_BANDS.has(tool_id):
        bands[4]=LATE_BUFF_BANDS[tool_id][0]
        bands[5]=LATE_BUFF_BANDS[tool_id][1]
    return bands

func _init(seed:String,world_id:String,tool_id:String="",generation_version:int=1)->void:
    version=generation_version
    seed_hex=seed
    world=world_id
    var g:=_rng("surface",0)
    var h:=g.randi_range(3,5)
    for x in range(COLS):
        if x>0:h=clampi(h+g.randi_range(-1,1),3,5)
        surface_heights.append(h)
    # Force a real central landing datum, with adjoining steps no larger
    # than a single cell. Guarantee at least one lower surface shoulder.
    var middle:=g.randi_range(2,5)
    _level_peak(middle,5)
    if not surface_heights.has(3):
        var edge:=0 if g.randi_range(0,1)==0 else COLS-1
        _level_peak(edge,3)
    variant_salt=_rng("variants",0).randi_range(0,2147483647)
    var buffs:=_rng("finite-buffs",0)
    for band:Vector3i in buff_plan(tool_id):
        var c:=Vector2i(buffs.randi_range(2,5),SURFACE_ROW+buffs.randi_range(band.y,band.z))
        specials[c]=band.x

func _level_peak(x:int,height:int)->void:
    surface_heights[x]=height
    for i in range(x-1,-1,-1):
        surface_heights[i]=clampi(surface_heights[i],surface_heights[i+1]-1,surface_heights[i+1]+1)
    for i in range(x+1,COLS):
        surface_heights[i]=clampi(surface_heights[i],surface_heights[i-1]-1,surface_heights[i-1]+1)
func _rng(domain:String,index:int)->RandomNumberGenerator:
    var g:=RandomNumberGenerator.new()
    var digest:=("%s|%s|%s|%d"%[seed_hex,world,domain,index]).sha256_text()
    # 60 bits fit signed GDScript int on each platform.
    g.seed=digest.substr(0,15).hex_to_int()
    return g

func _endless_packs(index:int)->Array:
    var g:=_rng("bed-materials",index)
    var packs:=[]
    for options:Array in ENDLESS_PACKS:packs.append(options[g.randi_range(0,options.size()-1)])
    return packs

func quota(index:int)->Dictionary:
    if world=="endless":
        var counts:={}
        for pack:Array in _endless_packs(index):
            for i in 4:counts[pack[i]]=ENDLESS_COUNTS[i]
        return counts
    var band:=clampi(index>>1,0,3)
    if world=="fire":return FIRE[band].duplicate()
    if world=="void":return VOID[band].duplicate()
    if world=="temple":return TEMPLE[band].duplicate()
    return ORDINARY[band].duplicate()
func central_minima(index:int)->Dictionary:
    if world=="endless":return {} # coverage by family/stratum, not individual ore
    var band:=clampi(index>>1,0,3)
    if world=="fire":return FIRE_CENTRAL[band].duplicate()
    if world=="void":return VOID_CENTRAL[band].duplicate()
    if world=="temple":return TEMPLE_CENTRAL[band].duplicate()
    return ORDINARY_CENTRAL[band].duplicate()
func replacement_materials()->Array[int]:
    if world=="endless":return [0,1,16,17,18,23,24,34,35,45,46,48] # host rock only
    if world=="fire":return [16,17,18,19,29,26,27,28]
    if world=="void":return [23,24,34,35]
    if world=="temple":return [45,46,48]
    return [0,1,4,14]

func _tnt_cell(index:int)->Vector2i:
    if index<0:return Vector2i(-1,-1)
    # Fire/Void exactly one of each pair of neighbouring chunks, chosen
    # from a separate seed domain. Never at chunk boundaries or near buffs.
    if world!="ordinary" and posmod(index,2)!=_rng("tnt-pair",(index-posmod(index,2))/2).randi_range(0,1):
        return Vector2i(-1,-1)
    var choices:Array[Vector2i]=[]
    for y in range(chunk_start(index)+2,chunk_start(index)+14):
        for x in range(1,7):
            var cell:=Vector2i(x,y)
            var okay:=true
            for b:Vector2i in specials:
                if maxi(absi(cell.x-b.x),absi(cell.y-b.y))<=1:okay=false;break
            if okay:choices.append(cell)
    # The six finite bands cannot occupy all 72 eligible interior slots.
    assert(not choices.is_empty(),"no safe TNT cell in seeded chunk")
    return choices[_rng("tnt-cell",index).randi_range(0,choices.size()-1)]

# Private to exactly one chunk build, never kept by the generator. Updating
# counts beside a newly assigned tile replaces repeated four-way neighbor
# probes for every material and every candidate without changing the order,
# weights or number of RNG draws.
class ChunkBag:
    const MATERIALS:=53
    var adjacency:=PackedByteArray()
    var remaining:=PackedInt32Array()
    var kinds:=PackedInt32Array()
    var soft:=PackedInt32Array()
    var common_soft:=PackedInt32Array()
    var cumulative:=PackedInt32Array()

    func _init(counts:Dictionary,common:Array[int])->void:
        adjacency.resize(CHUNK_CELLS*MATERIALS)
        remaining.resize(MATERIALS)
        cumulative.resize(CHUNK_CELLS)
        # Iteration order must match the 0.5.14 quota dictionary.
        for k:int in counts:
            remaining[k]=counts[k]
            kinds.append(k)
            if HP[k]<=10:
                soft.append(k)
                if common.has(k):common_soft.append(k)

    func assign(out:PackedInt32Array,slot:int,k:int)->void:
        assert(out[slot]==AIR and remaining[k]>0,"invalid quota assignment")
        out[slot]=k;remaining[k]-=1
        var ix:=slot*MATERIALS+k
        var x:=slot%COLS
        if x>0:adjacency[ix-MATERIALS]+=1
        if x<COLS-1:adjacency[ix+MATERIALS]+=1
        if slot>=COLS:adjacency[ix-COLS*MATERIALS]+=1
        if slot<CHUNK_CELLS-COLS:adjacency[ix+COLS*MATERIALS]+=1

    # Finds the same half-open interval as subtracting weights in order.
    # Zero-count kinds can have duplicate cumulative endpoints.
    func choose(g:RandomNumberGenerator,count:int,total:int)->int:
        assert(count>0 and total>0,"empty weighted bag")
        var draw:=g.randi_range(0,total-1)
        var low:=0;var high:=count-1
        while low<high:
            var mid:=(low+high)>>1
            if draw<cumulative[mid]:high=mid
            else:low=mid+1
        return low

    func pick_type(g:RandomNumberGenerator,slot:int,order:PackedInt32Array)->int:
        var base:=slot*MATERIALS
        var total:=0
        for i in order.size():
            var k:=order[i]
            total+=remaining[k]*(8+9*adjacency[base+k])
            cumulative[i]=total
        return order[choose(g,order.size(),total)]

    func vein_slot(g:RandomNumberGenerator,positions:Array[int],k:int)->int:
        var total:=0
        for i in positions.size():
            total+=1+6*adjacency[positions[i]*MATERIALS+k]
            cumulative[i]=total
        return positions[choose(g,positions.size(),total)]

func _center_candidates(out:PackedInt32Array,k:int)->Array[int]:
    var slots:Array[int]=[]
    for y in range(CHUNK_ROWS):
        var hard:=0
        for x in range(2,6):
            var cell:=out[y*COLS+x]
            if cell>=0 and HP[cell]>10:hard+=1
        if HP[k]>10 and hard>=2:continue
        for x in range(2,6):
            var slot:=y*COLS+x
            if out[slot]==AIR:slots.append(slot)
    return slots
func base_chunk(index:int)->PackedInt32Array:
    return _base_chunk(index,_tnt_cell(index))

# Choose a cell touching the growing vein where possible. If a body guard
# divides the bed, start a neighbouring pocket rather than violating the
# protected central lane or changing the material quota.
func _pack_vein(out:PackedInt32Array,available:Array[int],kind:int,count:int,g:RandomNumberGenerator)->void:
    assert(available.size()>=count,"endless bed exhausted")
    for step in count:
        var best:=-1;var ties:=0;var chosen:=0
        for i in available.size():
            var slot:=available[i];var x:=slot%COLS;var near:=0
            if x>0 and out[slot-1]==kind:near+=1
            if x<COLS-1 and out[slot+1]==kind:near+=1
            if slot>=COLS and out[slot-COLS]==kind:near+=1
            if slot<CHUNK_CELLS-COLS and out[slot+COLS]==kind:near+=1
            if near>best:best=near;ties=1;chosen=i
            elif near==best:
                ties+=1
                if g.randi_range(1,ties)==1:chosen=i
        out[available[chosen]]=kind
        available.remove_at(chosen)

func _endless_chunk(index:int,tnt_cell:Vector2i)->PackedInt32Array:
    var packs:=_endless_packs(index)
    var g:=_rng("bed-shape",index)
    for i in range(3,0,-1):
        var j:=g.randi_range(0,i)
        var swap:Array=packs[i];packs[i]=packs[j];packs[j]=swap
    var shifts:=[g.randi_range(0,7),g.randi_range(0,7),g.randi_range(0,7)]
    var out:=PackedInt32Array();out.resize(CHUNK_CELLS)
    var beds:Array=[[],[],[],[]]
    var soft_lane:=PackedByteArray();soft_lane.resize(CHUNK_CELLS)
    var overlays:={}
    if tnt_cell.x>=0:overlays[cell_slot(tnt_cell)]=true
    for cell:Vector2i in specials:
        if chunk_index(cell.y)==index:overlays[cell_slot(cell)]=true
    for y in CHUNK_ROWS:
        # Keep two soft central slots at every depth, including bed boundaries.
        var left:=g.randi_range(2,4)
        for x in COLS:
            var bed:=0
            while bed<3 and y>=(bed+1)*4+int(BED_EDGE[(x+int(shifts[bed]))%COLS]):bed+=1
            var slot:=y*COLS+x
            out[slot]=packs[bed][0]
            soft_lane[slot]=int(x==left or x==left+1)
            if not overlays.has(slot):beds[bed].append(slot)
    # Rare pockets first; the larger secondary vein grows in remaining rock.
    for bed in 4:
        var pack:Array=packs[bed]
        for face in [2,3,1]:
            var kind:int=pack[face]
            var available:Array[int]=[]
            for slot:int in beds[bed]:
                if out[slot]==pack[0] and (HP[kind]<=10 or soft_lane[slot]==0):
                    available.append(slot)
            _pack_vein(out,available,kind,ENDLESS_COUNTS[face],g)
    return out

func _base_chunk(index:int,tnt_cell:Vector2i)->PackedInt32Array:
    if world=="endless" and index>=0:return _endless_chunk(index,tnt_cell)
    # Exposed for deterministic quota diagnostics. Caller receives a unique
    # array, never a reference into mutable generator state.
    var out:=PackedInt32Array()
    out.resize(CHUNK_CELLS);out.fill(AIR)
    if index<0:
        if index==-1:
            for y in range(chunk_start(index),SURFACE_ROW):
                for x in range(COLS):
                    if y>=surface_heights[x]:
                        var k:=GRASS if y==surface_heights[x] else 4
                        if world=="fire":k=16
                        elif world=="void":k=23
                        elif world=="temple":k=48
                        elif world=="endless":k=1
                        out[(y-chunk_start(index))*COLS+x]=k
        return out
    var bag:=ChunkBag.new(quota(index),replacement_materials())
    var g:=_rng("chunk-bag",index)
    # Reserve special underlying material before placement, ensuring overlays
    # consume only common strata, never a rare/progression vein.
    var reserved:Array[int]=[]
    for c:Vector2i in specials:
        if chunk_index(c.y)==index:reserved.append(cell_slot(c))
    if tnt_cell.x>=0:reserved.append(cell_slot(tnt_cell))
    if world=="ordinary" and index==0:
        for x in range(COLS):
            if surface_heights[x]==SURFACE_ROW:reserved.append(x)
    for slot:int in reserved:
        # Reservations are distinct by bands/interior restrictions. At
        # most a handful of common cells per chunk.
        if out[slot]==AIR:bag.assign(out,slot,bag.pick_type(g,slot,bag.common_soft))
    # Seed actual veins into the 4-column playable center. Allocate high
    # HP veins first, while limiting each row to at most two hard cells.
    var minima:=central_minima(index)
    var ordered:Array=minima.keys()
    ordered.sort_custom(func(a,b):return HP[a]>HP[b] if HP[a]!=HP[b] else int(a)<int(b))
    for k:int in ordered:
        for step in range(int(minima[k])):
            var candidates:=_center_candidates(out,k)
            bag.assign(out,bag.vein_slot(g,candidates,k),k)
    # Reserve at least two genuinely soft central cells in every row.
    # This holds irrespective of the later bag fill or special overlays.
    for y in range(CHUNK_ROWS):
        var soft:=0
        var free:Array[int]=[]
        for x in range(2,6):
            var slot:=y*COLS+x
            if out[slot]==AIR:free.append(slot)
            elif HP[out[slot]]<=10:soft+=1
        while soft<2:
            var i:=g.randi_range(0,free.size()-1)
            var slot:=free[i];free.remove_at(i)
            bag.assign(out,slot,bag.pick_type(g,slot,bag.soft))
            soft+=1
    # Remaining cells, exactly weighted by the unconsumed bag. Alternating
    # traversal direction avoids fixed left-biased veins.
    for y in range(CHUNK_ROWS):
        var reverse:=g.randi_range(0,1)==1
        for j in range(COLS):
            var x:=COLS-1-j if reverse else j
            var slot:=y*COLS+x
            if out[slot]==AIR:bag.assign(out,slot,bag.pick_type(g,slot,bag.kinds))
    assert(bag.remaining.count(0)==bag.remaining.size(),"quota discrepancy")
    return out

func _legacy_chunk(index:int)->PackedInt32Array:
    var tnt_cell:=_tnt_cell(index)
    var out:=_base_chunk(index,tnt_cell)
    if index<0:return out
    if world=="ordinary" and index==0:
        for x in range(COLS):
            if surface_heights[x]==SURFACE_ROW:out[x]=GRASS
    for c:Vector2i in specials:
        if chunk_index(c.y)==index:out[cell_slot(c)]=int(specials[c])
    if tnt_cell.x>=0:out[cell_slot(tnt_cell)]=TNT
    return out
# v2 preserves v1 seed identity, base RNG and material veins. An isolated
# per-pair overlay RNG chooses only common hosts after the legacy layout exists.
func _legacy_energy_overlay(pair_index:int,known_index:int=-999,known_base:PackedInt32Array=PackedInt32Array())->Dictionary:
    if version<2 or pair_index<0:return {}
    if _energy_cache.has(pair_index):return _energy_cache[pair_index].duplicate()
    var group:int=pair_index/4
    var g:=_rng("energy-bag",group)
    var bag:Array[int]=[53,54,55,56]
    for i in range(3,0,-1):
        var j:=g.randi_range(0,i)
        var swap:=bag[i];bag[i]=bag[j];bag[j]=swap
    var kind:int=bag[posmod(pair_index,4)]
    var first_index:int=pair_index*2
    var top:=chunk_start(first_index)
    var first:=known_base if known_index==first_index else _legacy_chunk(first_index)
    var second:=known_base if known_index==first_index+1 else _legacy_chunk(first_index+1)
    var common:=replacement_materials()
    var choices:Array[Vector2i]=[]
    var near_choices:Array[Vector2i]=[]
    var pockets:Dictionary={}
    for y in range(top+12,top+25):
        for x in range(2,6):
            var c:=Vector2i(x,y)
            if not _safe_energy_host(c,top,first,second,common):continue
            if kind==55:
                var available:Array[Vector2i]=[]
                for dy in [2,3]:
                    for left in [x-1,x]:
                        var point:=Vector2i(left,y+dy)
                        var safe:=true
                        for dy2 in 2:
                            for dx2 in 2:
                                if not _safe_energy_host(point+Vector2i(dx2,dy2),top,first,second,common):safe=false
                        if safe:available.append(point)
                if available.is_empty():continue
                var near:Array[Vector2i]=[]
                for point:Vector2i in available:
                    if point.y==y+2:near.append(point)
                if not near.is_empty():
                    near_choices.append(c)
                    pockets[c]=near
                else:pockets[c]=available
            choices.append(c)
    var overlay:Dictionary={}
    if kind==55 and not near_choices.is_empty():choices=near_choices
    if not choices.is_empty():
        var choose:=_rng("energy-position",pair_index)
        var selected:Vector2i=choices[choose.randi_range(0,choices.size()-1)]
        overlay[selected]=kind
        if kind==55:
            var points:Array=pockets[selected]
            var point:Vector2i=points[choose.randi_range(0,points.size()-1)]
            for y in 2:
                for x in 2:overlay[point+Vector2i(x,y)]=AIR
    if _energy_cache.size()>=4:_energy_cache.erase(_energy_cache.keys()[0])
    _energy_cache[pair_index]=overlay
    return overlay.duplicate()

# A deterministic energy bag contains one bonus of each kind per four
# pairs. Prefer preserving every original rare/ordinary position; if the
# portal's own pair has no naturally solid certified exit, exchange energy
# kinds with the nearest qualifying pair in that SAME bag. The replacement
# remains a common host of the original kind in the original host's chunk.
# Rare material relocation is the last fallback, only at layout creation.
func energy_overlay(pair_index:int,known_index:int=-999,known_base:PackedInt32Array=PackedInt32Array())->Dictionary:
    var old:=_legacy_energy_overlay(pair_index,known_index,known_base)
    if version<3 or pair_index<0:return old
    var g:=_warp_group_plan(pair_index/4,known_index,known_base)
    return g.get("overlays",{}).get(pair_index,old).duplicate()

func _solid_warp_plan(pair_index:int)->Dictionary:
    var g:=_warp_group_plan(pair_index/4)
    return g.get("plans",{}).get(pair_index,{})

func _natural_warp_site(pair_index:int,source:Vector2i,known_index:int=-999,known_base:PackedInt32Array=PackedInt32Array())->Dictionary:
    var first_index:=pair_index*2
    var top:=chunk_start(first_index)
    var first:=known_base if known_index==first_index else _legacy_chunk(first_index)
    var second:=known_base if known_index==first_index+1 else _legacy_chunk(first_index+1)
    var cells:=first.duplicate();cells.append_array(second)
    var old_slot:=(source.y-top)*COLS+source.x
    var common:=replacement_materials()
    var protected:Dictionary={}
    for s in cells.size():
        if cells[s] not in [TNT,ANVIL,WORKBENCH,RUNE]:continue
        for dy in range(-1,2):
            for dx in range(-1,2):
                var x:=s%COLS+dx;var y:=s/COLS+dy
                if x>=0 and x<COLS and y>=0 and y<32:protected[y*COLS+x]=true
    var best:Dictionary={};var best_score:=INF
    # Keep the original displaced energy tile inside its own chunk, and
    # use only the four central columns (never push it to the outer walls).
    for y:int in range(5 if pair_index==0 else 0,28):
        if y/CHUNK_ROWS!=(source.y-top)/CHUNK_ROWS:continue
        for x:int in range(2,6):
            var slot:=y*COLS+x
            if cells[slot] not in common or protected.has(slot):continue
            for left:int in [x-1,x]:
                var good:=true;var near_special:=false
                for yy in range(y+2,y+5):
                    for xx in range(left,left+2):
                        var j:=yy*COLS+xx
                        if cells[j] not in common:good=false
                        if protected.has(j):near_special=true
                if not good:continue
                var same_host:=cells[slot]==cells[old_slot]
                # Prefer exact unchanged common material too, then the
                # normal depth band and distance to the prior energy source.
                var score:float=Vector2i(x,y+top).distance_squared_to(source)
                if not same_host:score+=100000.0
                if near_special:score+=1000.0
                if y<12 or y>=25:score+=500.0
                if score>=best_score:continue
                var edits:Dictionary={}
                var cell:=Vector2i(x,y+top)
                if not same_host:
                    edits[cell]=cells[old_slot]
                    edits[source]=cells[slot]
                best={"portal":cell,"start":Vector2i(left,top+y+2),"edits":edits,"host":cells[old_slot],"relocated":0}
                best_score=score
    return best

func _warp_group_plan(group_index:int,known_index:int=-999,known_base:PackedInt32Array=PackedInt32Array())->Dictionary:
    if _solid_group_cache.has(group_index):return _solid_group_cache[group_index]
    var sources:Dictionary={};var original_warp:=-1
    var first_pair:=group_index*4
    for pair:int in range(first_pair,first_pair+4):
        var old:=_legacy_energy_overlay(pair,known_index,known_base)
        for cell:Vector2i in old:
            if old[cell]<53:continue
            sources[pair]={"cell":cell,"kind":int(old[cell])}
            if old[cell]==55:original_warp=pair
    var result:Dictionary={"overlays":{},"plans":{},"fallback":false}
    if original_warp>=0:
        var nearby:Array=sources.keys()
        nearby.sort_custom(func(a,b):
            var da:=absi(int(a)-original_warp);var db:=absi(int(b)-original_warp)
            return da<db if da!=db else int(a)<int(b))
        var selected:=-1;var plan:Dictionary={}
        for pair:int in nearby:
            plan=_natural_warp_site(pair,sources[pair].cell,known_index,known_base)
            if plan.is_empty():continue
            selected=pair;break
        if selected<0:
            # No natural certified centre exit anywhere in the group:
            # retain the pickup frequency. Minimize exact moved non-common
            # coordinates across the existing group, then common edits and
            # pair distance. All swaps stay within their source chunks.
            var score:=INF
            for pair:int in nearby:
                var candidate:=_relocated_warp_plan(pair,{sources[pair].cell:55},known_index,known_base,true,true)
                if candidate.is_empty():continue
                var s:float=float(candidate.relocated)*100000.0+candidate.edits.size()*100.0+absi(pair-original_warp)
                if s<score:
                    score=s;selected=pair;plan=candidate
            result.fallback=selected>=0
        # A truly impossible group may omit the portal, never spawn a
        # nonfunctional or pre-cut bonus. Tested groups retain all counts.
        if selected>=0:
            result.overlays[selected]={plan.portal:55}
            result.plans[selected]=plan
            if selected!=original_warp:result.overlays[original_warp]={sources[original_warp].cell:sources[selected].kind}
        else:result.overlays[original_warp]={}
    if _solid_group_cache.size()>=2:_solid_group_cache.erase(_solid_group_cache.keys()[0])
    _solid_group_cache[group_index]=result
    return result


func _pair_family(k:int)->int:
    if world!="endless":return 0
    if k<16:return 0
    if k in [16,17,18,19,20,21,22,26,27,28,29,30,31,32,33]:return 1
    if k in [23,24,25,34,35,36,37,38,39,40,41,42]:return 2
    return 3

func _soft_lane_hard_count(cells:PackedInt32Array,row:int)->int:
    var n:=0
    for x in range(2,6):
        var k:=cells[row*COLS+x]
        if k>=0 and HP[k]>10:n+=1
    return n

func _relocated_warp_plan(pair_index:int,old:Dictionary={},known_index:int=-999,known_base:PackedInt32Array=PackedInt32Array(),strict_family:bool=true,wide_rows:bool=false)->Dictionary:
    if _solid_cache.has(pair_index):return _solid_cache[pair_index]
    if old.is_empty():old=_legacy_energy_overlay(pair_index,known_index,known_base)
    var old_portal:=Vector2i(-1,-1)
    for c:Vector2i in old:
        if old[c]==55:old_portal=c
    if old_portal.x<0:return {}
    var first_index:=pair_index*2
    var top:=chunk_start(first_index)
    var first:=known_base if known_index==first_index else _legacy_chunk(first_index)
    var second:=known_base if known_index==first_index+1 else _legacy_chunk(first_index+1)
    var original:=first.duplicate();original.append_array(second)
    var old_slot:=(old_portal.y-top)*COLS+old_portal.x
    var common:=replacement_materials()
    var protected:Dictionary={}
    for z in original.size():
        if original[z] not in [TNT,ANVIL,WORKBENCH,RUNE]:continue
        for dy in range(-1,2):
            for dx in range(-1,2):
                var x:=z%COLS+dx;var y:=z/COLS+dy
                if x>=0 and x<COLS and y>=0 and y<32:protected[y*COLS+x]=true
    var choices:Array[Vector2i]=[]
    for y:int in (range(5 if pair_index==0 else 0,28) if wide_rows else range(12,25)):
        if y/CHUNK_ROWS != (old_portal.y-top)/CHUNK_ROWS:continue
        for x in range(2,6):
            var slot:=y*COLS+x
            if original[slot] in common and not protected.has(slot):choices.append(Vector2i(x,y))
    # Stable nearest-first ordering; only accept swaps preserving each
    # chunk's material census, the central-lane hardness guarantee and special rings.
    choices.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
        var da:float=a.distance_squared_to(old_portal-Vector2i(0,top))
        var db:float=b.distance_squared_to(old_portal-Vector2i(0,top))
        return da<db if da!=db else (a.y*COLS+a.x)<(b.y*COLS+b.x))
    var best:Dictionary={};var best_score:=INF
    for pos:Vector2i in choices:
        var portal:=pos.y*COLS+pos.x
        for left:int in [pos.x-1,pos.x]:
            var zone:Dictionary={};var needed:Array[int]=[];var valid:=true
            for y in range(pos.y+2,pos.y+5):
                for x in range(left,left+2):
                    var slot:=y*COLS+x
                    zone[slot]=true
                    if protected.has(slot):valid=false
                    if original[slot] not in common:needed.append(slot)
            if not valid:continue
            var cost:float=needed.size()*100000.0+pos.distance_squared_to(old_portal-Vector2i(0,top))
            if cost>=best_score:continue
            var changed:=original.duplicate()
            # Preserve the exact old replaced host material (and its chunk).
            # Only ordinary/common material can change here.
            if original[portal]!=original[old_slot]:
                if strict_family and _pair_family(original[portal])!=_pair_family(original[old_slot]):continue
                changed[portal]=original[old_slot];changed[old_slot]=original[portal]
            var used:Dictionary={}
            for slot:int in needed:
                var row:=slot/COLS;var col:=slot%COLS
                var central:=col>=2 and col<=5
                var donor:=-1;var nearest:=9999
                var start:=(row/CHUNK_ROWS)*CHUNK_CELLS
                for j in range(start,start+CHUNK_CELLS):
                    var jy:=j/COLS;var jx:=j%COLS
                    if j==portal or zone.has(j) or protected.has(j) or used.has(j) or changed[j] not in common:continue
                    if central!=(jx>=2 and jx<=5) or (strict_family and _pair_family(changed[j])!=_pair_family(changed[slot])):continue
                    if central and jy!=row and HP[changed[slot]]>10 and _soft_lane_hard_count(changed,jy)>=2:continue
                    var distance:=2*absi(jy-row)+absi(jx-col)
                    if distance<nearest:nearest=distance;donor=j
                if donor<0:valid=false;break
                var k:=changed[slot];changed[slot]=changed[donor];changed[donor]=k;used[donor]=true
            if not valid:continue
            var edits:Dictionary={}
            for slot in changed.size():
                if changed[slot]!=original[slot]:
                    edits[Vector2i(slot%COLS,top+slot/COLS)]=changed[slot]
            best={"portal":pos+Vector2i(0,top),"start":Vector2i(left,top+pos.y+2),"edits":edits,"host":original[old_slot],"relocated":needed.size()}
            best_score=cost
            if cost==0.0:break
        if best_score==0.0:break
    if best.is_empty() and not wide_rows:
        return _relocated_warp_plan(pair_index,old,known_index,known_base,strict_family,true)
    if best.is_empty() and strict_family and world=="endless":
        return _relocated_warp_plan(pair_index,old,known_index,known_base,false,true)
    if _solid_cache.size()>=4:_solid_cache.erase(_solid_cache.keys()[0])
    _solid_cache[pair_index]=best
    return best

func warp_landing_cells(c:Vector2i)->Array[Vector2i]:
    var out:Array[Vector2i]=[]
    var start:=warp_target(c)
    if start.x<0:return out
    for y in (3 if version>=3 else 2):
        for x in 2:out.append(start+Vector2i(x,y))
    return out


func _legacy_pair_at(c:Vector2i,top:int,first:PackedInt32Array,second:PackedInt32Array)->int:
    if c.x<0 or c.x>=COLS or c.y<top or c.y>=top+32:return AIR
    var y:=c.y-top
    return first[y*COLS+c.x] if y<16 else second[(y-16)*COLS+c.x]

func _safe_energy_host(c:Vector2i,top:int,first:PackedInt32Array,second:PackedInt32Array,common:Array[int])->bool:
    if not _legacy_pair_at(c,top,first,second) in common:return false
    for oy in range(-1,2):
        for ox in range(-1,2):
            var k:=_legacy_pair_at(c+Vector2i(ox,oy),top,first,second)
            if k in [TNT,ANVIL,WORKBENCH,RUNE]:return false
    return true

func warp_target(c:Vector2i)->Vector2i:
    if c.y<SURFACE_ROW:return Vector2i(-1,-1)
    if version>=3:
        var plan:=_solid_warp_plan(chunk_index(c.y)/2)
        return plan.start if plan.get("portal")==c else Vector2i(-1,-1)
    var overlay:=energy_overlay(chunk_index(c.y)/2)
    if overlay.get(c,-1)!=55:return Vector2i(-1,-1)
    var left:=COLS;var top:=c.y+10
    for cell:Vector2i in overlay:
        if overlay[cell]==AIR:
            left=mini(left,cell.x);top=mini(top,cell.y)
    return Vector2i(left,top) if left<COLS else Vector2i(-1,-1)

func chunk(index:int)->PackedInt32Array:
    var out:=_legacy_chunk(index)
    if version>=2 and index>=0:
        var overlay:=energy_overlay(index/2,index,out)
        if version>=3 and overlay.values().has(55):
            var plan:=_solid_warp_plan(index/2)
            for cell:Vector2i in plan.edits:
                if chunk_index(cell.y)==index:out[cell_slot(cell)]=plan.edits[cell]
        for c:Vector2i in overlay:
            if chunk_index(c.y)==index:out[cell_slot(c)]=overlay[c]
    return out

# The portal's reward is a distinct, ordinary host resource, never the
# skipped terrain. In the mixed endless mine derive the host family from
# the exact legacy material beneath the seeded portal.
func warp_reward_resource(c:Vector2i)->String:
    if c.x<0 or c.x>=COLS or c.y<SURFACE_ROW or energy_overlay(chunk_index(c.y)/2).get(c,AIR)!=55:return ""
    match world:
        "ordinary":return "stone"
        "fire":return "fire_stone"
        "void":return "end_stone"
        "temple":return "temple_stone"
        "endless":
            var k:int=_solid_warp_plan(chunk_index(c.y)/2).host if version>=3 else _legacy_chunk(chunk_index(c.y))[cell_slot(c)]
            if k in [16,17,18]:return "fire_stone"
            if k in [23,24,34,35]:return "end_stone"
            if k in [45,46,48]:return "temple_stone"
            return "stone"
    return ""

func cell_at(cell:Vector2i)->int:
    if cell.x<0 or cell.x>=COLS or cell.y<chunk_start(-1):return AIR
    return chunk(chunk_index(cell.y))[cell_slot(cell)]
func fingerprint()->String:
    var h:=HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(surface_heights.to_byte_array())
    # The durable attempt identity remains the original base map digest.
    h.update(_legacy_chunk(0).to_byte_array())
    h.update(_legacy_chunk(1).to_byte_array())
    return h.finish().hex_encode()
