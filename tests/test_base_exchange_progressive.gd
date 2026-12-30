extends SceneTree
# Approved storage curve: integer batch debit, same whitelist, no inflation.
const P=preload("res://scripts/progression.gd")
const Defs=preload("res://scripts/base_defs.gd")
const D=preload("res://scripts/progression_defs.gd")
const EXPECT_1:=[8,8,8,7,7,7,6,6,6,5]
const EXPECT_5:=[40,39,37,35,34,32,30,29,27,25]
const EXPECT_10:=[80,77,74,70,67,64,60,57,54,50]
class Cut extends "res://scripts/progression.gd":
    var interrupt:=false
    func _stage_file(path:String,data:Dictionary)->bool:
        if interrupt and path==_path+".tmp":return false
        return super._stage_file(path,data)
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func put(path:String,v:Dictionary)->void:
    var f:=FileAccess.open(path,FileAccess.WRITE);assert(f!=null);f.store_string(JSON.stringify(v));f.close()
func _run()->void:
    var p=P.new("")
    if not p.has_method("base_exchange_cost"):
        ck(false,"progressive batch quote API absent")
        print("Progressive exchange RED ",checks-bad,"/",checks)
        quit(1);return
    for invalid_rank in [-1,0,11,1.0,1.5,true,"2",null]:
        ck(Defs.exchange_cost(invalid_rank,10)==0,"invalid storage rank quote rejected "+str(invalid_rank))
    var fresh:=p.snapshot()
    ck(p.base_exchange_cost(10)==0 and not p.base_exchange("stone","gravel",10) and p.snapshot()==fresh,"locked base zero quote")
    var original:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/bottomless-v11-crafted.json")))
    for id in D.resources():original.resources[id]=100000
    p._state=original.duplicate(true)
    ck(p.base_exchange_cost(5)==0 and p.base_exchange_options().is_empty(),"rank zero cannot exchange")
    for invalid in [0,-1,1001,1.0,0.5,true,"1",null]:
        ck(p.base_exchange_cost(invalid)==0 and not p.base_exchange("stone","gravel",invalid),"locked malformed quote/mutation "+str(invalid))
    # Exact visible examples at each rank, and exhaustive quantity formula.
    # Per batch ceil(x/3) is subadditive: ceil(a/3)+ceil(b/3)>=ceil((a+b)/3).
    # All quantities 1..1000 and representative 5,10,half,1 partitions.
    for rank in range(1,11):
        p._state=original.duplicate(true);p._state.base_levels.storage=rank
        var snapshot:=p.snapshot()
        ck(p.base_exchange_cost(1)==EXPECT_1[rank-1] and p.base_exchange_cost(5)==EXPECT_5[rank-1] and p.base_exchange_cost(10)==EXPECT_10[rank-1],"approved display examples rank "+str(rank))
        ck(p.base_exchange_rate()==EXPECT_1[rank-1],"legacy single-unit quote rank "+str(rank))
        if rank>1:ck(EXPECT_5[rank-1]<EXPECT_5[rank-2] and EXPECT_10[rank-1]<EXPECT_10[rank-2],"each rank tangible batch savings")
        var accurate:=true;var split_safe:=true
        for qty in range(1,1001):
            var q:int=p.base_exchange_cost(qty)
            accurate=accurate and q==ceili(float((25-rank)*qty)/3.0) and q>=5*qty
            for split in [1,5,10,qty/2]:
                if split<=0 or split>=qty:continue
                split_safe=split_safe and q<=p.base_exchange_cost(split)+p.base_exchange_cost(qty-split)
        ck(accurate,"all 1000 bounded exact quotes rank "+str(rank))
        ck(split_safe,"rounding up prevents split discount rank "+str(rank))
        ck(p.snapshot()==snapshot,"all quotes read-only")
        for invalid in [0,-1,1001,1.0,0.5,true,"1",null]:
            ck(p.base_exchange_cost(invalid)==0 and not p.base_can_exchange("stone","gravel",invalid) and not p.base_exchange("stone","gravel",invalid),"strict type/range "+str(invalid))
        for pair in [["stone","gravel"],["blackstone","magma"],["purpur","magenta_glass"],["moss_stone","gilded_brick"]]:
            for qty in [1,5,10,7,1000]:
                var before:=p.snapshot()
                var debit:int=ceili(float((25-rank)*qty)/3.0)
                ck(p.base_exchange_cost(qty)==debit and p.base_can_exchange(pair[0],pair[1],qty) and p.base_exchange(pair[0],pair[1],qty),"real batch trade "+str([rank,pair,qty]))
                before.resources[pair[0]]-=debit;before.resources[pair[1]]+=qty
                ck(p.snapshot()==before,"only exact integer bank debit/credit")
        for pair in [["stone","stone"],["stone","fire_stone"],["diamond_ore","stone"],["grass","stone"],["tnt","stone"],["stone","unknown"]]:
            var before:=p.snapshot()
            ck(not p.base_can_exchange(pair[0],pair[1],10) and not p.base_exchange(pair[0],pair[1],10) and p.snapshot()==before,"existing whitelist unchanged "+str(pair))
    p._state=original.duplicate(true);p._state.base_levels.storage=2
    p._state.resources.stone=76
    ck(p.base_exchange_cost(10)==77 and not p.base_exchange("stone","gravel",10),"one short of exact rounded quote rejected")
    p._state.resources.stone=77
    var x:=p.snapshot()
    ck(p.base_exchange("stone","gravel",10) and p.snapshot().resources.stone==0 and p.snapshot().resources.gravel==x.resources.gravel+10,"exact affordability, no remainder")
    p._state.resources.stone=1000;p._state.resources.gravel=p.LIMIT-9
    x=p.snapshot()
    ck(not p.base_exchange("stone","gravel",10) and p.snapshot()==x,"output cap checked before debit")
    p._state.resources.gravel=p.LIMIT-10
    ck(p.base_exchange("stone","gravel",10) and p.snapshot().resources.gravel==p.LIMIT,"exact cap permitted")
    var path:="user://progressive-exchange-%d.json"%Time.get_ticks_usec()
    put(path,p.snapshot())
    var cut=Cut.new(path)
    var before:=cut.snapshot();var bytes:=FileAccess.get_file_as_bytes(path)
    cut.interrupt=true
    ck(not cut.base_exchange("stone","dark_stone",10) and cut.snapshot()==before and FileAccess.get_file_as_bytes(path)==bytes,"failed batch write is atomic")
    cut.interrupt=false
    ck(cut.base_exchange("stone","dark_stone",10),"explicit retry succeeds")
    before.resources.stone-=77;before.resources.dark_stone+=10
    ck(cut.snapshot()==before and P.new(path).snapshot()==before,"retry exact debit once, persist")
    var run:=cut.begin_run("endless");var reserved:=cut.snapshot()
    ck(not run.is_empty() and not cut.base_exchange("stone","dark_stone",5) and cut.snapshot()==reserved,"active run cannot mutate bank")
    cut.record_block("stone",run.token);cut.interrupt=true
    ck(not cut.finish_run(20,false,run.token) and not cut.base_exchange("stone","dark_stone",10) and cut.snapshot()==reserved,"pending receipt fences trade")
    var recovered=P.new(path);var saved:=recovered.snapshot()
    ck(not recovered.profile_blocked() and saved.tool_records[run.tool]==20 and saved.resources.stone==reserved.resources.stone+1,"P3 record/loot recovery unaffected by exchange")
    var future:=saved.duplicate(true);future.version=17;put(path,future)
    var blocked=P.new(path)
    ck(blocked.profile_blocked() and not blocked.base_exchange("stone","dark_stone",10),"future profile blocks mutations")
    print("Progressive exchange ",checks-bad,"/",checks)
    quit(1 if bad else 0)
