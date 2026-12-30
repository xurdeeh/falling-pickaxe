extends RefCounted
# Permanent appended material IDs. Every section is a deterministic authored
# pattern; no reward randomizer, reroll or extra RNG in the physical solver.
const FIRE_STONE:=16
const BASALT:=17
const BLACKSTONE:=18
const SOUL_SAND:=19
const QUARTZ:=20
const GLOWSTONE:=21
const FIRE_ORE:=22
const END_STONE:=23
const PURPUR:=24
const VOID_CRYSTAL:=25
const FIRE_VEINS: Array[Vector2i]=[Vector2i(3,13),Vector2i(4,20),Vector2i(3,27),Vector2i(4,34),Vector2i(3,41)]
const VOID_VEINS: Array[Vector2i]=[Vector2i(3,12),Vector2i(4,22),Vector2i(3,32),Vector2i(4,42)]
const ORD_SHIFT: Array[int]=[0,1,-1,2]
# Four authored lower seam variations (the surface remains exact). Ensure
# the core harvesting corridor always contains copper/iron/coal in variants.
const ORD_COPPER: Array[Vector2i]=[Vector2i(3,21),Vector2i(4,29)]
const ORD_IRON: Array[Vector2i]=[Vector2i(4,23),Vector2i(3,29),Vector2i(4,33)]
const ORD_COAL: Array[Vector2i]=[Vector2i(3,20),Vector2i(4,26),Vector2i(3,35)]
# A compact deep vein in each alternate lower section. The first map is
# untouched, and low-tier tools cannot reach most of this seam. Actual first
# cumulative simulation found 310/360 diamonds by run72; this fixes depth
# accessibility without reducing the approved recipe or granting inventory.
const ORD_DIAMOND: Array[Vector2i]=[Vector2i(4,45),Vector2i(3,46),Vector2i(4,47),Vector2i(3,48),Vector2i(4,49),Vector2i(3,50),Vector2i(4,50),Vector2i(3,51),Vector2i(3,52)]

static func material_at(world:String,section:int,x:int,y:int,original:Callable)->int:
    var s:int=posmod(section,4)
    var c:=Vector2i(x,y)
    if world=="ordinary":
        if s==0 or y<18 or c in [Vector2i(6,25),Vector2i(2,32)]:return int(original.call(x,y))
        if c in ORD_COPPER:return 8
        if c in ORD_IRON:return 7
        if c in ORD_COAL:return 6
        if c in ORD_DIAMOND:return 11
        var k:int=int(original.call(posmod(x+ORD_SHIFT[s],8),y+s*2))
        return 0 if k==5 else k # Keep exactly the two original lower TNT sites.
    if world=="fire":
        for ore in FIRE_VEINS:
            if c==ore+Vector2i(0,s%2):return FIRE_ORE
        if x in [0,7] and y in [22+s,39+s]:return FIRE_ORE
        var band:int=posmod(x*5+y*3+floori(float(y)/4)*7+s*5,24)
        var k:int=FIRE_STONE
        if y<11 and (x+y+s)%4==0:k=SOUL_SAND
        elif band<9:k=FIRE_STONE
        elif band<13:k=BASALT
        elif band<16:k=BLACKSTONE
        elif band<18:k=SOUL_SAND
        elif band<20:k=QUARTZ
        elif band<22:k=GLOWSTONE
        else:k=2 if band==22 else 15
        # All eight additions are visible in authored side strata; preserve
        # the guaranteed rare veins and gold/obsidian on every section.
        if k in [2,15]:return k
        if x in [0,7]:return 26+posmod(y+2*x+s,8)
        # Equal-hardness accents along the active corridor keep actual raw
        # HP loss and material collection path unchanged. Most base fire
        # stone remains available for the two upgrade branches.
        if posmod(x*7+y+s,5)==0:
            match k:
                BASALT:return 27
                BLACKSTONE:return 28
                SOUL_SAND:return 29
                GLOWSTONE:return 32
        if k==FIRE_STONE and posmod(x*3+y+s,11)==0:return [26,30,31,33][posmod(y+s,4)]
        return k
    if world=="void":
        for ore in VOID_VEINS:
            if c==ore+Vector2i(0,s%2):return VOID_CRYSTAL
        if x in [0,7] and y in [19+s,38+s]:return VOID_CRYSTAL
        var band:int=posmod(x*7+y*5+floori(float(y)/5)*3+s*3,20)
        var k:int=END_STONE if band<12 else (PURPUR if band<17 else (15 if band<19 else 12))
        # Eleven late-world side accents include the already approved
        # slate/glowstone and two additional ordinary breakable materials.
        # Keep all old variants; never
        # replace actual crystals, obsidian or amethyst recipe resources.
        if k in [15,12]:return k
        if x in [0,7]:return [34,35,36,37,38,39,40,1,21,41,42][posmod(y+2*x+s,11)]
        if posmod(x*7+y+s,6)==0:return 34 if k==END_STONE else 35
        # Sparse non-required common strata add collectible flora, glass
        # and a decorative shulker-material block, with no container reward.
        if posmod(x+2*y+s,23)==0:return [36,37,39,40][posmod(y+s,4)]
        return k
    return int(original.call(x,y))

# Stage 5.2 finite authored depth bands. Never consume a rare recipe vein.
# This is a stable deterministic overlay; no reseeding or procedural reroll.
const ANVIL:=43
const WORKBENCH:=44
const BUFF_BANDS: Array[Vector3i]=[Vector3i(WORKBENCH,14,19),Vector3i(ANVIL,20,24),Vector3i(WORKBENCH,25,29),Vector3i(ANVIL,30,34),Vector3i(WORKBENCH,35,39),Vector3i(ANVIL,43,48)]
static func special_cells(world:String,section:int,original:Callable)->Dictionary:
    var s:=posmod(section,4)
    var result:Dictionary={}
    var occupied:Array[Vector2i]=[]
    if world=="ordinary":occupied.assign([Vector2i(0,7),Vector2i(6,25),Vector2i(2,32)])
    var bands:=BUFF_BANDS.duplicate()
    if world!="ordinary":bands.append_array([Vector3i(5,23,26),Vector3i(5,39,42)])
    # Prefer expendable common strata, never copper/iron/coal/gold/diamond,
    # obsidian/amethyst, fire ore, void crystals, guaranteed veins or decoration.
    var allowed:Array=[0,4,14] if world=="ordinary" else ([16,17,18,19,26,27,28,29,30,31,32,33] if world=="fire" else [23,24,34,35,36,37,39,40])
    var base:int=0 if world=="ordinary" else (16 if world=="fire" else 23)
    for i in bands.size():
        var band:Vector3i=bands[i]
        var kind:int=band.x
        var preferred:int=3+posmod(s+i,2) if kind!=5 else (2 if posmod(s+i,2)==0 else 5)
        var best:=Vector2i(-1,-1)
        var best_cost:=2147483647
        for y in range(band.y,band.z+1):
            for x in range(1,7) if kind==5 else range(2,6):
                var c:=Vector2i(x,y)
                var old:int=material_at(world,s,x,y,original)
                if old not in allowed:continue
                if occupied.any(func(other):return maxi(absi(c.x-other.x),absi(c.y-other.y))<=1):continue
                var cost:int=absi(x-preferred)*40+absi(2*y-band.y-band.z)*5+(20 if old==base else 0)
                if cost<best_cost:best_cost=cost;best=c
        if best.x<0:
            push_error("Authored special slot missing: %s/%d/%d"%[world,s,i]);continue
        result[best]=kind;occupied.append(best)
    return result
