extends SceneTree
# Test-only seeded late-game fixture; no synthetic funding enters production.
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const KEYS:=["forge","storage","lift","repair"]
const ZERO:={"forge":0,"storage":0,"lift":0,"repair":0}
class Cut extends "res://scripts/progression.gd":
    var interrupt:=false
    func _stage_file(path:String,data:Dictionary)->bool:
        if interrupt and path==_path+".tmp":return false
        return super._stage_file(path,data)
var checks:=0
var failures:=0
func ck(condition:bool,label:String)->void:
    checks+=1
    if not condition:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func put(path:String,v:Dictionary)->void:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    file.store_string(JSON.stringify(v));file.close()
func read_json(path:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(path))
func armed(p:Variant,rich:=true)->Dictionary:
    var v:Dictionary=p._normalize(read_json("res://tests/bottomless-v11-crafted.json"))
    if rich:
        for id in D.NAMES:v.resources[id]=0 if id=="tnt" else 100000
    return v
func older(v:Dictionary)->Dictionary:
    var d:=v.duplicate(true);d.version=12;preload("res://tests/stage54b_legacy_fixtures.gd").strip_mastery(d);d.erase("base_levels");d.erase("tool_records");d.collection.challenges.erase("records");d.erase("unread_achievements");return d
func run()->void:
    var p:Variant=P.new("")
    if not p.has_method("base_upgrade"):
        ck(false,"v13 base API absent in 0.5.19")
        print("Base RED ",checks-failures,"/",checks)
        quit(1);return
    ck(p.VERSION==18 and p.base_levels()==ZERO and not p.base_unlocked(),"fresh v17 locked")
    var z:Dictionary=p.snapshot()
    ck(not p.base_can_upgrade("forge") and not p.base_upgrade("forge") and p.base_exchange_rate()==0 and p.base_exchange_options().is_empty(),"locked mutation and exchange")
    ck(not p.base_exchange("stone","dark_stone",1) and p.snapshot()==z,"locked bank immutable")
    ck(p._normalize(older(z))==z,"v12 migration exact, zero ranks")
    var invalid:=z.duplicate(true);invalid.base_levels.forge=1
    ck(p._normalize(invalid).is_empty(),"locked progress forged rank")
    p._state=armed(p)
    var v:Dictionary=p.snapshot()
    ck(p.base_unlocked() and p.base_levels()==ZERO and p._normalize(older(v))==v,"v11/v12 Echo unmaxed immediately opens, no free ranks")
    for value in [-1,11,0.25,true,"1",null]:
        invalid=v.duplicate(true);invalid.base_levels.forge=value
        ck(p._normalize(invalid).is_empty(),"malformed rank "+str(value))
    invalid=v.duplicate(true);invalid.base_levels.light=0;ck(p._normalize(invalid).is_empty(),"unknown rank key")
    invalid=v.duplicate(true);invalid.base_levels.erase("repair");ck(p._normalize(invalid).is_empty(),"missing rank key")
    invalid=older(v);invalid.base_levels=ZERO.duplicate();ck(p._normalize(invalid).is_empty(),"old schema rejects injection")
    var alias:Dictionary=p.base_levels();alias.forge=10
    ck(p.base_levels()==ZERO and not p.base_can_upgrade("other") and p.base_next_cost("other").is_empty(),"copies and invalid object")
    var used:Dictionary={};var total:=0
    var sums:=[];var phases:=[0,0,0]
    for id in KEYS:
        var sum_:=0
        for rank in range(1,11):
            var cost:Dictionary=p.base_next_cost(id)
            ck(not cost.is_empty() and cost.keys().all(func(k):return D.is_collectible(k)) and cost.values().all(func(q):return typeof(q)==TYPE_INT and q>0),"valid recipe "+id+str(rank))
            var copied:Dictionary=p.base_next_cost(id)
            for k in copied:copied[k]=0
            ck(cost==p.base_next_cost(id),"immutable recipe "+id+str(rank))
            var before:Dictionary=p.snapshot()
            ck(p.base_can_upgrade(id) and p.base_upgrade(id),"paid upgrade "+id+str(rank))
            for k in cost:
                used[k]=int(used.get(k,0))+int(cost[k]);sum_+=int(cost[k])
                phases[0 if rank<=3 else (1 if rank<=6 else 2)]+=int(cost[k])
                before.resources[k]-=cost[k]
            before.base_levels[id]=rank
            if id=="repair" and rank==5:before.unread_achievements.adv_roof=true
            if id=="repair" and rank==10:before.unread_achievements.restoration40=true
            ck(p.snapshot()==before,"exact atomic debit & one rank "+id+str(rank))
            if id=="storage":
                ck(p.base_exchange_rate()==(8 if rank<=3 else (7 if rank<=6 else (6 if rank<=9 else 5))),"rate rank "+str(rank))
        sums.append(sum_);total+=sum_
        ck(p.base_next_cost(id).is_empty() and not p.base_can_upgrade(id) and not p.base_upgrade(id),"max rank lock "+id)
    ck(sums==[34820,40049,26625,31195] and total==132689 and phases==[15900,33795,82994],"exact price totals & phases")
    ck(used.keys().size()==50 and used.grass==24 and used.bedrock==360 and used.end_portal_frame==420 and used.crying_obsidian==480,"full 50 resource union and rare caps")
    ck(D.resources().keys().all(func(k):return used.has(k)),"every collectible is useful")
    verify_exchange(p)
    verify_transactions(v)
    verify_v12_receipt(v)
    verify_exchange_groups(v)
    print("Base progression ",checks-failures,"/",checks)
    quit(1 if failures else 0)
func verify_exchange(p:Variant)->void:
    var groups:Dictionary=p.base_exchange_options()
    ck(groups.keys().size()==4 and groups.keys().all(func(k):return k in ["ordinary","fire","void","temple"]),"strict separate exchange groups")
    var seen:Dictionary={}
    for world in groups:
        for id in groups[world]:
            ck(not seen.has(id) and D.is_collectible(id),"unique allowed material "+id)
            seen[id]=true
    for id in ["tnt","anvil","workbench","obsidian","crying_obsidian","bedrock","end_portal_frame","grass","diamond_ore","fire_ore","gold_ore","emerald_ore","amethyst_ore","void_crystal","sun_ore","tide_crystal","rune"]:
        ck(not seen.has(id) and not p.base_can_exchange(id,"stone",1) and not p.base_can_exchange("stone",id,1),"excluded exchange "+id)
    ck(seen.size()==36,"complete allowed union")
    groups.ordinary.clear();ck(not p.base_exchange_options().ordinary.is_empty(),"groups are copies")
    var before:Dictionary=p.snapshot()
    for bad in [0,-1,1001,1.0,1.1,true,"1",null,1000000000000000000]:
        ck(not p.base_exchange("stone","dark_stone",bad),"reject quantity "+str(bad))
    for pair in [["stone","stone"],["stone","fire_stone"],["fake","stone"],["stone","fake"]]:
        ck(not p.base_exchange(pair[0],pair[1],1),"reject pair "+str(pair))
    ck(p.snapshot()==before,"invalid calls do not mutate")
    ck(p.base_can_exchange("stone","dark_stone",1000) and p.base_exchange("stone","dark_stone",1000),"bulk max legal")
    before.resources.stone-=5000;before.resources.dark_stone+=1000
    ck(p.snapshot()==before,"exact debit/credit and no phantom collection records")
    p._state.resources.stone=4;ck(not p.base_can_exchange("stone","dark_stone",1),"insufficient")
    p._state.resources.stone=100000;p._state.resources.dark_stone=p.LIMIT
    ck(not p.base_exchange("stone","dark_stone",1),"overflow rejection")
    p._state.resources.dark_stone=p.LIMIT-1
    ck(p.base_exchange("stone","dark_stone",1) and p.snapshot().resources.dark_stone==p.LIMIT,"exact cap accepted")
func verify_transactions(v:Dictionary)->void:
    var path:="user://base-test-%d.json"%Time.get_ticks_usec()
    put(path,v)
    var p:Variant=Cut.new(path)
    var before:Dictionary=p.snapshot()
    var disk:=FileAccess.get_file_as_bytes(path)
    p.interrupt=true
    ck(not p.base_upgrade("storage") and p.snapshot()==before and FileAccess.get_file_as_bytes(path)==disk,"interrupted upgrade atomic")
    p.interrupt=false
    ck(p.base_upgrade("storage"),"paid rank persist")
    before=p.snapshot();disk=FileAccess.get_file_as_bytes(path);p.interrupt=true
    ck(not p.base_exchange("stone","dark_stone",4) and p.snapshot()==before and FileAccess.get_file_as_bytes(path)==disk,"interrupted exchange atomic")
    p.interrupt=false
    ck(p.base_exchange("stone","dark_stone",4),"paid exchange persist")
    before=p.snapshot()
    var r:Dictionary=p.begin_run("endless")
    ck(not r.is_empty() and p.base_levels().storage==1,"real reservation preserves base levels")
    var reserved:Dictionary=p.snapshot()
    ck(not p.base_upgrade("forge") and not p.base_exchange("stone","dark_stone",1) and p.snapshot()==reserved,"active run cannot mutate base")
    p.record_block("stone",r.token);p.interrupt=true
    ck(not p.finish_run(20,false,r.token),"real interrupted result")
    ck(not p.base_upgrade("forge") and not p.base_exchange("stone","dark_stone",1),"pending result blocks base")
    var profile:Variant=P.new(path)
    ck(not profile.profile_blocked() and profile.snapshot().base_levels==reserved.base_levels and profile.snapshot().resources.stone==reserved.resources.stone+1 and not FileAccess.file_exists(path+".settlement"),"receipt restores exact rank + one loot")
    var future:Dictionary=profile.snapshot();future.version=19
    put(path,future)
    var blocked:Variant=P.new(path)
    ck(blocked.profile_blocked() and not blocked.base_upgrade("lift") and not blocked.base_exchange("stone","dark_stone",1),"future profile immutable")

func verify_v12_receipt(v:Dictionary)->void:
    # Produce a real interrupted v16 transaction at zero levels, then use
    # precisely the earlier v12 shape for primary/backup/receipt.before.
    # This proves migration equality for both ordinary and mixed reservations.
    for world in ["fire","endless"]:
        var path:="user://base-v12-%s-%d.json"%[world,Time.get_ticks_usec()]
        put(path,v)
        var cut:Variant=Cut.new(path)
        ck(cut.select_world("fire"),"saved normal selection")
        var r:Dictionary=cut.begin_run(world if world=="endless" else "")
        if r.is_empty():ck(false,"real prerequisite");continue
        cut.record_block("stone",r.token);cut.interrupt=true
        ck(not cut.finish_run(25,false,r.token,"manual",2.5),"interrupted earlier "+world)
        var rec:=read_json(path+".settlement")
        var before:Dictionary=cut.snapshot()
        rec.pending.erase("burst");rec.pending.erase("healthy");rec.before=older(rec.before);put(path+".settlement",rec)
        for file in [path,path+".bak"]:put(file,older(read_json(file)))
        # Retain exact backup before this reservation; tear the newer primary.
        var broken:=FileAccess.open(path,FileAccess.WRITE);broken.store_string("{");broken.close()
        var saved:Variant=P.new(path)
        var s:Dictionary=saved.snapshot()
        ck(not saved.profile_blocked() and s.version==18 and s.base_levels==ZERO and s.resources.stone==before.resources.stone+1 and s.last_run_id==before.last_run_id+1,"v12 to v17 exact "+world+" pre-reservation fallback")
        ck(s.completed_runs[world]==before.completed_runs[world]+1 and saved.result_summary().world==world and not FileAccess.file_exists(path+".settlement"),"historical receipt settled to intended "+world)
        put(path+".settlement",rec)
        ck(P.new(path).snapshot()==s and not FileAccess.file_exists(path+".settlement"),"old committed receipt not duplicated")
func verify_exchange_groups(v:Dictionary)->void:
    var p:Variant=P.new("")
    p._state=v.duplicate(true)
    var cost:Dictionary=p.base_next_cost("forge")
    var first:String=cost.keys()[0]
    p._state.resources[first]=cost[first]-1
    var before:Dictionary=p.snapshot()
    ck(not p.base_can_upgrade("forge") and not p.base_upgrade("forge") and p.snapshot()==before,"insufficient one ingredient atomic")
    p._state=v.duplicate(true)
    ck(p.base_exchange_rate()==0 and p.base_exchange_options().is_empty() and not p.base_can_exchange("stone","dark_stone",1),"open base but storage 0 still refuses exchange")
    var exact:Dictionary={
        "ordinary":["stone","dark_stone","dirt","gravel","coal_ore","copper_ore","iron_ore","red_ore","lapis_ore"],
        "fire":["fire_stone","basalt","blackstone","soul_sand","quartz_ore","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","bone_block","shroomlight","glowstone"],
        "void":["end_stone","purpur","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","magenta_glass","purple_shulker"],
        "temple":["temple_stone","temple_brick","moss_stone","abyss_stone","gilded_brick"]
    }
    ck(p.base_upgrade("storage") and p.base_exchange_options()==exact,"paid storage rank1 exact approved whitelist")
    for from in D.NAMES:
        for to in D.NAMES:
            var allowed:=false
            for group in exact.values():
                if from!=to and from in group and to in group:allowed=true;break
            ck(p.base_can_exchange(from,to,1)==allowed,"exact exchange matrix "+from+"→"+to)
    for rank in range(1,11):
        p._state=v.duplicate(true);p._state.base_levels.storage=rank
        # Buying 3 received units has exact integer debit 25-rank.
        var debit:=25-rank
        before=p.snapshot()
        for pair in [["stone","gravel"],["blackstone","magma"],["purpur","magenta_glass"],["moss_stone","gilded_brick"]]:
            ck(p.base_exchange(pair[0],pair[1],3),"exchange "+str(pair)+" rank "+str(rank))
            before.resources[pair[0]]-=debit;before.resources[pair[1]]+=3
        ck(p.snapshot()==before,"exact batch debit/credit rank "+str(rank))
