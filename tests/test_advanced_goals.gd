extends SceneTree
const P=preload("res://scripts/progression.gd")
const C=preload("res://scripts/challenges.gd")
const A=preload("res://scripts/achievements.gd")
var checks:=0
var failures:=0
func _check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FAIL: "+label)
const G=preload("res://scripts/advanced_goals.gd")
func _initialize()->void:
    var p=P.new("")
    _check(C.GOALS.size()==30,"30 stable trial IDs")
    _check(A.list(p.snapshot()).size()==60,"60 stable achievements")
    _check(p.VERSION==18,"advanced profile schema")
    var total:=0
    for id in C.GOALS:
        if String(id).begins_with("extra_"):total+=int(C.GOALS[id].amount)
    _check(total==673,"approved award vector")
    _trials(p)
    _badges(p)
    _persist()
    _receipt_cut()
    print("ADVANCED GOALS %d/%d"%[checks-failures,checks])
    quit(1 if failures>0 else 0)

func _m(g,needs:Dictionary)->void:
    var i:=0
    for id in needs:
        for j in int(needs[id]):
            g.credit_resource(id,Vector2i(i%8,5+i/8),true,1,0);i+=1
func _one(g,id:String,world:String,tool:String,depth:int,yes:bool)->void:
    var p:=P.new("").snapshot()
    G.apply(p,g.snapshot(),{"world":world,"tool":tool},depth)
    _check(G.progress(p,id)==int(yes),id+" boundary")
    if yes:
        # Saturation at exactly the number of qualifying runs.
        for i in G.TARGETS[id]+3:G.apply(p,g.snapshot(),{"world":world,"tool":tool},depth)
        _check(G.progress(p,id)==G.TARGETS[id],id+" capped")
func _trials(_p)->void:
    var g=G.new()
    _m(g,{"coal_ore":6,"iron_ore":6,"copper_ore":6})
    _one(g,"extra_tri","ordinary","wood",59,false);_one(g,"extra_tri","ordinary","wood",60,true)
    _one(g,"extra_tri","ordinary","gold",60,false)
    g.reset();g.ability_begin();g.wood_repair(500,580,1000,20,0)
    _one(g,"extra_wood","ordinary","wood",31,false);g.wood_repair(499,579,1000,20,0)
    _one(g,"extra_wood","ordinary","wood",29,false);_one(g,"extra_wood","ordinary","wood",30,true)
    g.reset();g.tnt(1);_one(g,"extra_tnt","ordinary","wood",30,false);g.tnt(2);_one(g,"extra_tnt","ordinary","wood",30,true)
    g.reset();g.pickup("bench");g.bench();_m(g,{"stone":11});_one(g,"extra_bench","ordinary","wood",60,false)
    _m(g,{"stone":1});_one(g,"extra_bench","ordinary","wood",59,false);_one(g,"extra_bench","ordinary","wood",60,true)
    g.reset();g.pickup("anvil");g.anvil(401,550,1000,20);_one(g,"extra_anvil","ordinary","wood",40,false)
    g.anvil(400,499,1000,20);_one(g,"extra_anvil","ordinary","wood",40,false)
    g.anvil(400,500,1000,20);_one(g,"extra_anvil","ordinary","wood",39,false);_one(g,"extra_anvil","ordinary","wood",40,true)
    g.reset();g.ability_begin();g.copper(1,0);_one(g,"extra_copper","ordinary","copper",40,false)
    g.copper(2,0);_one(g,"extra_copper","ordinary","copper",40,true)
    g.reset();g.pickup("growth");g.energy_begin(0);g.growth(Vector2i(1,10));g.growth(Vector2i(1,10))
    _one(g,"extra_growth","ordinary","wood",40,false);g.pickup("growth");g.energy_begin(0);g.growth(Vector2i(2,10))
    _one(g,"extra_growth","ordinary","wood",40,false);g.growth(Vector2i(3,10));_one(g,"extra_growth","ordinary","wood",40,true)
    g.reset();g.pickup("rage");g.rage();_one(g,"extra_rage","ordinary","wood",40,false);g.rage();_one(g,"extra_rage","ordinary","wood",40,true)
    g.reset();g.pickup("shield");for i in 5:g.shield()
    _one(g,"extra_shield","ordinary","wood",40,false);g.pickup("shield");g.energy_begin(2);g.shield();_one(g,"extra_shield","ordinary","wood",40,false)
    for i in 5:g.shield()
    _one(g,"extra_shield","ordinary","wood",40,true)
    g.reset();g.ability_begin();for i in 6:g.gold("stone",0)
    _one(g,"extra_gold","ordinary","gold",40,false)
    g.ability_begin();for id in ["stone","stone","coal_ore","copper_ore","stone","coal_ore"]:g.gold(id,0)
    _one(g,"extra_gold","ordinary","gold",40,true)
    g.reset();g.ability_begin();g.diamond(Vector2i(1,10),0);g.diamond(Vector2i(1,10),0)
    _one(g,"extra_diamond","ordinary","diamond",100,false);g.diamond(Vector2i(2,10),0)
    _one(g,"extra_diamond","ordinary","diamond",99,false);_one(g,"extra_diamond","ordinary","diamond",100,true)
    g.reset();g.pickup("warp");g.warp_success();for i in 8:g.credit_resource("stone",Vector2i(i,10),false,10,0)
    _one(g,"extra_warp","ordinary","wood",100,false);_m(g,{"stone":7})
    g.pickup("warp");g.warp_success();_m(g,{"stone":1});_one(g,"extra_warp","ordinary","wood",100,false)
    _m(g,{"stone":7});_one(g,"extra_warp","ordinary","wood",100,true)
    g.reset();_m(g,{"magma":12,"basalt":15,"fire_stone":19})
    _one(g,"extra_fire_loot","fire","fire",150,false);_m(g,{"fire_stone":1})
    _one(g,"extra_fire_loot","fire","fire",149,false);_one(g,"extra_fire_loot","fire","fire",150,true)
    g.reset();g.ability_begin();g.fire(1,0);_one(g,"extra_fire_ability","fire","fire",130,false)
    g.fire(2,0);_one(g,"extra_fire_ability","fire","fire",130,true)
    g.reset();_m(g,{"purpur":12,"end_stone":20,"void_crystal":9})
    _one(g,"extra_void_loot","void","void",160,false);_m(g,{"void_crystal":1})
    _one(g,"extra_void_loot","void","void",159,false);_one(g,"extra_void_loot","void","void",160,true)
    g.reset();g.rune(1);_one(g,"extra_rune","temple","legendary",100,false);g.rune(2)
    _one(g,"extra_rune","temple","legendary",99,false);_one(g,"extra_rune","temple","legendary",100,true)
    g.reset();_m(g,{"stone":10,"fire_stone":10,"end_stone":10,"temple_stone":9})
    _one(g,"extra_endless","endless","legendary",220,false);_m(g,{"temple_stone":1})
    _one(g,"extra_endless","endless","legendary",219,false);_one(g,"extra_endless","endless","legendary",220,true)
    g.reset();g.ability_begin();g.echo(true,1,0);_one(g,"extra_echo","temple","legendary",100,false);g.echo(false,2,0)
    _one(g,"extra_echo","temple","legendary",100,true)
func _badge(p:Dictionary,id:String,yes:bool)->void:
    for row in A.list(p):
        if row[4]==id:
            _check((row[2]>=row[3])==yes,id+" threshold");return
    _check(false,id+" present")
func _badges(model)->void:
    var p:Dictionary=model.snapshot()
    for id in G.BADGE_TEXT:_badge(p,id,false)
    p.tool_records.merge({"wood":65,"stone":75,"copper":90,"iron":110},true)
    _badge(p,"adv_old_friends",true)
    p.best_depth.ordinary=100
    for id in G.FAMILIES[0]:p.collection.seen[id]=true
    _badge(p,"adv_geologist",true)
    for id in G.TOOL_IDS.slice(0,5):
        p.tools[id].durability_rank=3;p.tools[id].efficiency_rank=3;p.tools[id].mastery_rank=6
    _badge(p,"adv_balanced",true);_badge(p,"adv_master_school",true)
    var g=G.new();g.ability_begin();g.stone(true,0)
    for i in 3:G.apply(p,g.snapshot(),{"world":"ordinary","tool":"stone"},60)
    _badge(p,"adv_crack",true)
    g.reset();g.ability_begin();for i in 12:g.iron(0)
    for i in 2:G.apply(p,g.snapshot(),{"world":"ordinary","tool":"iron"},60)
    _badge(p,"adv_iron",true)
    g.reset();g.ability_begin();for i in 4:g.nether(Vector2i(i,10),i<2,0)
    for i in 3:G.apply(p,g.snapshot(),{"world":"fire","tool":"netherite"},60)
    _badge(p,"adv_nether",true)
    g.reset();g.ability_begin(Vector2i(3,10));g.credit_resource("diamond_ore",Vector2i(3,10),false,7,0)
    _check(not g.s.flags.has("adv_pull"),"collateral cannot resolve pull")
    g.credit_resource("diamond_ore",Vector2i(3,10),true,10,0)
    for i in 2:G.apply(p,g.snapshot(),{"world":"void","tool":"void"},60)
    _badge(p,"adv_pull",true)
    for id in G.TOOL_IDS.slice(0,7):
        g.reset();g.ability_begin();g.ability_effect(0);G.apply(p,g.snapshot(),{"world":"ordinary","tool":id},80)
    _badge(p,"adv_tactics",true)
    g.reset();g.pickup("growth");g.energy_begin(0);g.growth(Vector2i(1,10));g.pickup("rage");g.rage();g.pickup("shield");g.shield();g.pickup("warp");g.warp_success()
    for i in 3:G.apply(p,g.snapshot(),{"world":"ordinary","tool":"wood"},80)
    _badge(p,"adv_energies",true)
    g.reset();g.pickup("growth");g.growth(Vector2i(1,10));g.ability_begin();g.ability_effect(1)
    for i in 3:G.apply(p,g.snapshot(),{"world":"ordinary","tool":"wood"},80)
    _badge(p,"adv_combo",false)
    g.reset();g.pickup("rage");g.rage();g.ability_begin();g.ability_effect(2);G.apply(p,g.snapshot(),{"world":"ordinary","tool":"wood"},80)
    _badge(p,"adv_combo",true)
    for id in G.Artifacts.ITEMS:p.collection.artifacts[id]={"attempts":1,"depth":G.Artifacts.ITEMS[id].min}
    _badge(p,"adv_field",true)
    for id in p.base_levels:p.base_levels[id]=5
    _badge(p,"adv_roof",true)
    g.reset();g.ability_begin();g.ability_effect(0);g.ability_begin();g.ability_effect(0)
    for i in 3:G.apply(p,g.snapshot(),{"world":"ordinary","tool":"wood"},80)
    _badge(p,"adv_clean",true)
    g.reset();_m(g,{"stone":50})
    for world in G.WORLD_IDS:G.apply(p,g.snapshot(),{"world":world,"tool":"gold"},80)
    _badge(p,"adv_same_tool",true)
func _persist()->void:
    var path:="user://advanced-goals-fixture-"+str(Time.get_ticks_usec())+".json"
    var p=P.new(path)
    var original:=p.snapshot()
    var legacy:=original.duplicate(true);legacy.version=17;legacy.erase("advanced_goals")
    var canonical:=p._normalize(legacy)
    _check(canonical==original,"strict v17 additive migration")
    legacy.advanced_goals=G.fresh_profile()
    _check(p._normalize(legacy).is_empty(),"reject new fields on v17")
    for run_id in 2:
        var r:=p.begin_run()
        _check(not r.is_empty(),"durable reservation")
        var g=G.new()
        for id in ["coal_ore","iron_ore","copper_ore"]:
            for i in 6:
                _check(p.record_block(id,r.token),"physical ledger")
                g.credit_resource(id,Vector2i(i,10),true,10,0)
        _check(p.finish_run(60,false,r.token,"natural",90,18,0,0,0,g.snapshot()),"proof settles")
        _check(G.progress(p.snapshot(),"extra_tri")==run_id+1,"one unit per settlement")
        _check(not p.finish_run(60,false,r.token,"natural",90,18,0,0,0,g.snapshot()),"retired token cannot replay")
        p=P.new(path)
        _check(G.progress(p.snapshot(),"extra_tri")==run_id+1,"cold exact")
    _check(p.claim_challenge("extra_tri"),"manual resource settlement")
    _check(p.snapshot().resources.stone==22,"exact approved reward")
    _check(not p.claim_challenge("extra_tri"),"no duplicate claim")
    p=P.new(path)
    _check(not p.claim_challenge("extra_tri") and p.snapshot().resources.stone==22,"claim replay cold")
    var r:=p.begin_run();var g=G.new();g.credit_resource("stone",Vector2i(0,8),true,8,0)
    _check(not p.finish_run(60,false,r.token,"natural",60,1,0,0,0,g.snapshot()),"false physical claim rejected")
    _check(p.abort_run(),"rejected evidence does not freeze invalid pending run")

class Cut extends "res://scripts/progression.gd":
    var cut:=false
    func _commit(next:Dictionary)->bool:
        if cut and int(next.last_run_id)>int(_state.last_run_id):return false
        return super._commit(next)
func _receipt_cut()->void:
    var path:="user://goals-receipt-cut-"+str(Time.get_ticks_usec())+".json"
    var p=Cut.new(path)
    var r:Dictionary=p.begin_run()
    var g=G.new()
    for id in ["coal_ore","iron_ore","copper_ore"]:
        for i in 6:
            p.record_block(id,r.token)
            g.credit_resource(id,Vector2i(i,10),true,10,0)
    p.cut=true
    _check(not p.finish_run(60,false,r.token,"natural",90,18,0,0,0,g.snapshot()),"interrupted after receipt")
    _check(p.pending_save() and G.progress(p.snapshot(),"extra_tri")==0,"no speculative progress")
    var stored:=FileAccess.get_file_as_bytes(path+".settlement")
    _check(not stored.is_empty(),"durable proof")
    var q=P.new(path)
    var settled:=q.snapshot()
    _check(settled.last_run_id==1 and G.progress(settled,"extra_tri")==1,"receipt exactly once")
    var f:=FileAccess.open(path+".settlement",FileAccess.WRITE)
    f.store_buffer(stored);f.close()
    var replay=P.new(path)
    _check(replay.snapshot()==settled,"already paid receipt no repeat")
    _check(not replay.claim_challenge("extra_tri"),"still one of two required runs")
