extends SceneTree
# Pure data/terrain contract; no player profile, no physical solver or rewards.
const Defs=preload("res://scripts/progression_defs.gd")
const Layout=preload("res://scripts/run_layout.gd")
const HP=preload("res://scripts/block_durability.gd").HP
const ORDER=["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]
const WORLD_BY_TOOL=["ordinary","ordinary","ordinary","ordinary","ordinary","ordinary","fire","fire","void","temple"]
var count:=0
var bad:=0

func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
    count+=1
    if not ok:
        bad+=1
        if bad<=35:print("FAIL ",label)
func _cost_ok(cost:Dictionary,local:Dictionary,max_ingredients:int)->bool:
    if cost.is_empty() or cost.size()>max_ingredients:return false
    for id in cost:
        if not Defs.is_collectible(id) or not local.has(id) or typeof(cost[id])!=TYPE_INT or int(cost[id])<=0:return false
    return true
func _local_materials(world:String)->Dictionary:
    var g=Layout.new("a".repeat(64),world)
    var keys=preload("res://scripts/game.gd").TERRAIN_ART
    var result:Dictionary={}
    # Costs cannot force rare materials exclusive to beyond the first two
    # strata, let alone to a world not yet open. Grass comes from the surface.
    for index in [0,2]:
        for id in g.quota(index):
            if id>=0 and id<keys.size():result[keys[id]]=true
    if world=="ordinary":result["grass"]=true
    return result
func _run()->void:
    var used:Dictionary={}
    var seen_powers:Dictionary={}
    var locals:Dictionary={}
    for world in ["ordinary","fire","void","temple"]:locals[world]=_local_materials(world)
    check(Defs.TOOLS.keys()==ORDER,"canonical ladder contains mandatory gold")
    for i in range(ORDER.size()):
        var id:String=ORDER[i]
        var d:Dictionary=Defs.TOOLS[id]
        var local:Dictionary=locals[WORLD_BY_TOOL[i]]
        check(d.requires==("" if i==0 else ORDER[i-1]) and d.world==WORLD_BY_TOOL[i],"strict predecessor and source "+id)
        var pow_value:Variant=d.get("power",null)
        check(typeof(pow_value)==TYPE_INT and int(pow_value if pow_value!=null else 0)>=2 and int(pow_value if pow_value!=null else 0)<=5,"tool has bounded real integer power "+id)
        if pow_value!=null:seen_powers[pow_value]=true
        if i>0:
            if id=="legendary":
                var reachable:Dictionary={}
                for world in locals:reachable.merge(locals[world])
                check(d.recipe.size()==4 and _cost_ok(d.recipe,reachable,4),"legendary craft consumes four reachable-world resources")
                check(used.size()==42 and used.keys().all(func(k):return k not in Defs.TEMPLE_IDS),"legacy 42 collectible materials still have economic use")
            else:check(_cost_ok(d.recipe,local,3) and d.recipe.size()>=2,"craft costs from reachable world "+id)
            for k in d.recipe:used[k]=true
        else:check(d.recipe.is_empty(),"wood starts owned and free")
        for kind in ["durability","efficiency","mastery"]:
            var levels:Variant=Defs.MASTERY_UPGRADES[id] if kind=="mastery" else Defs.UPGRADES[id][kind]
            check(levels is Array and levels.size()==6,"six fixed "+kind+" costs "+id)
            if not levels is Array:continue
            for level in range(levels.size()):
                var cost:Dictionary=levels[level]
                check(_cost_ok(cost,local,2),"valid reachable "+id+"/"+kind+"/"+str(level+1))
                for k in cost:used[k]=true
    var names=Defs.resources()
    check(seen_powers.size()>=4,"four differentiated material strengths")
    check(names.size()==50 and used.size()==names.size() and used.keys().all(func(k):return names.has(k)),"every one of 50 collectible materials has actual economic use; no specials")
    check(int(Defs.WORLDS.fire.depth_required)==96 and int(Defs.WORLDS.void.depth_required)==128,"approved depth goals")
    check("96" in Defs.WORLDS.fire.description and "128" in Defs.WORLDS.void.description,"depth goals rendered from actual rules")
    for world in ["ordinary","fire","void"]:
        for n in range(32):
            var seed:String=Layout.attempt_seed("54".repeat(16),n,world)
            var gen=Layout.new(seed,world)
            var ranges:Array=[]
            var previous_rare:=0
            var rare:int=11 if world=="ordinary" else 22 if world=="fire" else 25
            for i in range(4):
                var quota:Dictionary=gen.quota(i*2)
                check(quota==gen.quota(i*2+1),"32 m layer holds for two 16-row chunks")
                check(quota.values().reduce(func(a,b):return a+b,0)==128 and quota.values().all(func(v):return int(v)>0),"full quota 128 positive cells")
                check(not quota in ranges,"four meaningful 32m strata "+world+"/"+str(i))
                ranges.append(quota)
                check(int(quota.get(rare,0))>previous_rare,"ore enrichment deeper "+world+"/"+str(i))
                previous_rare=int(quota.get(rare,0))
            check(gen.quota(10000)==ranges[3],"infinite tail beyond fourth band")
            var heights:PackedInt32Array=gen.surface_heights
            var specials:Dictionary=gen.specials
            check(heights.size()==8 and Array(heights).min()>=3 and Array(heights).max()==5,"natural surface preserved")
            var special_counts:Dictionary={}
            for c in specials:special_counts[specials[c]]=int(special_counts.get(specials[c],0))+1
            check(special_counts=={43:3,44:3},"3 buffs each, no overwrite")
            for idx in [0,1,2,3,4,5,6,7,10000+n]:
                var arr:PackedInt32Array=gen.chunk(idx)
                var base:PackedInt32Array=gen.base_chunk(idx)
                var histogram:Dictionary={}
                var central:Dictionary={}
                var valid:=arr.size()==128 and base.size()==128
                var tnt_count:=0
                for y in range(16):
                    var soft:=0
                    for x in range(8):
                        var slot:int=y*8+x
                        var k:int=arr[slot]
                        var old:int=base[slot]
                        valid=valid and old>=0 and old<=42 and k>=0 and k<=44
                        histogram[old]=int(histogram.get(old,0))+1
                        if x>=2 and x<=5:
                            central[k]=int(central.get(k,0))+1
                            if HP[k]<=10:soft+=1
                        if old!=k:valid=valid and (k in [5,13,43,44]) and old in gen.replacement_materials()
                        if k==5:tnt_count+=1
                    valid=valid and soft>=2
                check(valid and tnt_count<=1,"safe central route and overlays "+world+"/"+str(idx))
                check(histogram==gen.quota(idx),"exact generated quota "+world+"/"+str(idx))
                var minima:Dictionary=gen.central_minima(idx)
                check(minima.keys().all(func(k):return central.get(k,0)>=minima[k]),"central deposits survive special overlays "+world+"/"+str(idx))
                if n%8==0:check(arr==Layout.new(seed,world).chunk(idx),"deterministic generation")
    print("Stage54B economy/layout: ",count-bad,"/",count," passed")
    quit(1 if bad else 0)
