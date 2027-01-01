extends SceneTree
# Durable award tickets are distinct from physical mined cells and charge.
const P=preload("res://scripts/progression.gd")
const L=preload("res://scripts/run_layout.gd")
var checks:=0
var bad:=0
func ck(condition:bool,label:String)->void:
    checks+=1
    if not condition:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var file:="user://warp-ledger-%d.json"%Time.get_ticks_usec()
    var p=P.new(file)
    var state:Dictionary=p.snapshot();state.seed_salt="00112233445566778899aabbccddeeff"
    ck(p._commit(state),"isolated fixture")
    var r:Dictionary=p.begin_run()
    if not p.has_method("record_warp_bonus"):ck(false,"warp ledger implemented");quit(1);return
    var layout=L.new(r.seed,r.world,"wood",2)
    var warp:=Vector2i(-1,-1)
    for pair in 100:
        for c in layout.energy_overlay(pair):
            if layout.energy_overlay(pair)[c]==55:warp=c;break
        if warp.x>=0:break
    ck(warp.x>=0,"seed has valid portal")
    if bad:quit(1);return
    var resource:String=layout.warp_reward_resource(warp)
    var token:=p.active_token()
    ck(not p.record_warp_bonus(warp,resource,9,token+1,2.4),"wrong token refused")
    ck(not p.record_warp_bonus(warp,resource,9,token,2.2),"amount must equal floor(actual metres *4)")
    ck(not p.record_warp_bonus(warp,"diamond_ore",9,token,2.4),"wrong material refused")
    ck(not p.record_warp_bonus(warp,resource,17,token,4.0),"cap enforced")
    ck(not p.record_warp_bonus(warp,resource,8,token,1.99),"minimum distance enforced")
    ck(not p.record_warp_bonus(warp,resource,16,token,4.1),"maximum distance enforced")
    ck(not p.record_warp_bonus(warp+Vector2i(0,1),resource,9,token,2.4),"non-portal cell refused")
    ck(p.record_warp_bonus(warp,resource,9,token,2.4),"one actual award")
    ck(not p.record_warp_bonus(warp,resource,9,token,2.4),"same portal cannot reward twice")
    ck(p.get_run_loot().is_empty() and p._total==0 and p._artifact_changes.is_empty() and p.get_run_ability_bonus().is_empty(),"no charge, tally, artifacts or gold")
    ck(p.get_run_warp_bonus()=={resource:9},"bank-only award ledger")
    var before:Dictionary=p.snapshot()
    ck(before.resources[resource]==state.resources[resource],"no premature bank write")
    var depth:int=layout.warp_target(warp).y-L.SURFACE_ROW+1
    # Receipt uses same authority as real sidecar: cryptographic profile
    # revision, reserved seed, unique portal, bounded actual distance.
    var receipt:Dictionary=p._make_settlement_receipt()
    receipt.pending=p._pending_values(before,r.world,r.tool,depth,"manual",1000)
    receipt.pending.merge({"blocks":1,"tnt":0,"burst":0,"healthy":0,"artifacts":{}})
    var key:String=p._warp_key(warp)
    ck(receipt.version==3 and not p._canonical_receipt(receipt).is_empty(),"new strict terminal receipt")
    for mode in ["wrong_seed","wrong_resource","wrong_amount","distance","depth","fake_portal","no_special","extra"]:
        var fake:Dictionary=receipt.duplicate(true)
        match mode:
            "wrong_seed":fake.seed="0".repeat(64)
            "wrong_resource":fake.warp[key].resource="diamond_ore"
            "wrong_amount":fake.warp[key].amount=10
            "distance":fake.warp[key].distance_units=1999999
            "depth":fake.pending.depth=0
            "fake_portal":fake.warp[p._warp_key(warp+Vector2i.DOWN)]=fake.warp[key];fake.warp.erase(key)
            "no_special":fake.pending.blocks=0
            "extra":fake.warp[key].unsafe=true
        ck(p._canonical_receipt(fake).is_empty(),"reject receipt "+mode)
    ck(p.finish_run(depth,false,token,"manual",1.0,1),"durable terminal settlement")
    ck(p.snapshot().resources[resource]==before.resources[resource]+9,"bank receives exactly once")
    ck(p.snapshot().collection.blocks==before.collection.blocks+1,"only the physical portal counted")
    ck(p.result_summary().get("warp_bonus")=={resource:9} and p.result_summary().earned=={resource:9},"result states the separate award")
    ck(not p.active() and p.get_run_warp_bonus().is_empty(),"no award after settlement")
    var fresh=P.new(file)
    ck(fresh.snapshot()==p.snapshot(),"reload exact settled profile")
    ck(not fresh.record_warp_bonus(warp,resource,9,token,2.4),"stale token rejected")
    # Old terminal receipt restored after a simulated interruption must
    # never credit the already-settled run again.
    write_json(file+".settlement",receipt)
    fresh=P.new(file)
    ck(fresh.snapshot()==p.snapshot() and fresh.result_summary().get("warp_bonus")=={resource:9},"already-paid receipt recovered without duplication")
    # Overflow attribution: physical mining then gold then warp. The exact
    # projected settlement/result can be inspected without rewriting bank.
    var bank:Dictionary=p.snapshot();bank.resources[resource]=P.LIMIT-11
    var warp_map:Dictionary=receipt.warp
    var next:Dictionary=p._settlement_next(bank,receipt.run,receipt.pending,{resource:4},{resource:2},warp_map)
    var result:Dictionary=p._terminal_result(receipt.run,receipt.pending,{resource:4},next.overflow,true,{resource:2},warp_map)
    ck(next.state.resources[resource]==P.LIMIT and next.overflow=={resource:4},"combined physical/gold/warp saturates bank")
    ck(result.earned=={resource:11} and result.ability_bonus=={resource:2} and result.warp_bonus=={resource:5},"overflow attributed to warp after gold")
    bank.resources[resource]=P.LIMIT-5
    next=p._settlement_next(bank,receipt.run,receipt.pending,{resource:4},{resource:2},warp_map)
    result=p._terminal_result(receipt.run,receipt.pending,{resource:4},next.overflow,true,{resource:2},warp_map)
    ck(result.earned=={resource:5} and result.ability_bonus=={resource:1} and result.warp_bonus.is_empty(),"overflow exhausts warp before reducing gold")
    unpaid_recovery()
    combined_gold_recovery()
    await checkpoint_case()
    print("Warp ledger ",checks-bad,"/",checks)
    quit(1 if bad else 0)
func write_json(file:String,data:Dictionary,checksum:bool=false)->void:
    var json:=JSON.stringify(data,"",true,true)
    var f=FileAccess.open(file,FileAccess.WRITE)
    f.store_string(json.sha256_text()+"\n"+json if checksum else json);f.close()
func checkpoint_case()->void:
    var file:="user://warp-cp-%d.json"%Time.get_ticks_usec()
    var p=P.new(file);var r:Dictionary=p.begin_run()
    var layout=L.new(r.seed,r.world,"wood",2)
    var portal:=Vector2i(-1,-1)
    var rage:=Vector2i(-1,-1)
    var shield:=Vector2i(-1,-1)
    for i in 100:
        for c in layout.energy_overlay(i):
            match layout.energy_overlay(i)[c]:
                54:if rage.x<0:rage=c
                55:if portal.x<0:portal=c
                56:if shield.x<0:shield=c
        if portal.x>=0 and rage.x>=0 and shield.x>=0:break
    ck(portal.x>=0 and rage.x>=0 and shield.x>=0,"deterministic seeded energy cells")
    if portal.x<0 or rage.x<0 or shield.x<0:return
    var resource:String=layout.warp_reward_resource(portal)
    ck(p.record_warp_bonus(portal,resource,16,p.active_token(),4.0),"maximum successful warp ticket")
    var current:Dictionary=p._make_settlement_receipt()
    var depth:int=maxi(maxi(rage.y,shield.y),layout.warp_target(portal).y+1)-L.SURFACE_ROW
    current.pending=p._pending_values(p._state,r.world,r.tool,depth,"manual",1000)
    current.pending.merge({"blocks":3,"tnt":0,"burst":0,"healthy":0,"artifacts":{}})
    var a=P.Ability.new();a.reset("wood")
    var cp:={"version":6,"receipt":current,"seed":r.seed,"pose":[230.,200.,0.,0.,0.,0.,float(depth+L.SURFACE_ROW)*60.,200.,0.],"counts":[0,40000,0,0,0,3,200,0],"cells":[],"rng":"123","ability":a.snapshot(),"energy":{"growth_ticks":0,"rage_hits":6,"shield_hits":6},"grown":false}
    for c in [portal,rage,shield]:cp.cells.append([L.chunk_index(c.y),L.cell_slot(c),-1])
    write_json(file+".checkpoint",cp,true)
    var saved:Dictionary=P.Checkpoint.read(P.new(file))
    ck(saved.get("energy")==cp.energy and saved.get("receipt",{}).get("warp")==current.warp,"v6 exact new caps and portal receipt")
    for mode in ["no_portal","pose","bad_award","legacy_with_award","over_rage","over_shield","extra_reward"]:
        var fake:=cp.duplicate(true)
        match mode:
            "no_portal":fake.cells.pop_front();fake.counts[5]=2;fake.receipt.pending.blocks=2
            "pose":fake.pose[6]=100.0
            "bad_award":fake.receipt.warp[p._warp_key(portal)].amount=9
            "legacy_with_award":fake.version=5;fake.energy.rage_hits=4;fake.energy.shield_hits=3
            "over_rage":fake.energy.rage_hits=7
            "over_shield":fake.energy.shield_hits=7
            "extra_reward":fake.ability.charge=1
        write_json(file+".checkpoint",fake,true)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"v6 reject "+mode)
    var legacy:=cp.duplicate(true);legacy.version=5;legacy.receipt.version=1
    for key in ["bonus","warp","seed"]:legacy.receipt.erase(key)
    legacy.energy.rage_hits=4;legacy.energy.shield_hits=3
    write_json(file+".checkpoint",legacy,true)
    saved=P.Checkpoint.read(P.new(file))
    ck(saved.get("energy")==legacy.energy and saved.get("layout_version")==2 and not saved.receipt.has("warp"),"private v5 retained old caps without retroactive rewards")
    for name in ["rage_hits","shield_hits"]:
        var impossible:=legacy.duplicate(true);impossible.energy[name]=5
        write_json(file+".checkpoint",impossible,true)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"v5 cannot invent added "+name)

func unpaid_recovery()->void:
    var file:="user://warp-receipt-unpaid-%d.json"%Time.get_ticks_usec()
    var p=P.new(file);var r:Dictionary=p.begin_run()
    var terrain=L.new(r.seed,r.world,"wood",2)
    var portal:=Vector2i(-1,-1)
    for i in 100:
        for c in terrain.energy_overlay(i):
            if terrain.energy_overlay(i)[c]==55:portal=c;break
        if portal.x>=0:break
    ck(portal.x>=0,"portal for unpaid recovery")
    if portal.x<0:return
    var resource:String=terrain.warp_reward_resource(portal)
    ck(p.record_warp_bonus(portal,resource,8,p.active_token(),2.0),"unpaid ticket earned")
    var before:Dictionary=p.snapshot()
    var receipt:Dictionary=p._make_settlement_receipt()
    receipt.pending=p._pending_values(before,r.world,r.tool,terrain.warp_target(portal).y-L.SURFACE_ROW+1,"manual",1000)
    receipt.pending.merge({"blocks":1,"tnt":0,"burst":0,"healthy":0,"artifacts":{}})
    # Simulate termination after atomic receipt rename but before bank write.
    write_json(file+".settlement",receipt)
    var recovery=P.new(file)
    ck(not recovery.profile_blocked() and recovery.snapshot().resources[resource]==before.resources[resource]+8,"unpaid receipt recovered once")
    ck(recovery.snapshot().collection.blocks==before.collection.blocks+1 and recovery.result_summary().get("warp_bonus")=={resource:8},"recovery distinguishes physical and reward ledgers")
    var settled:Dictionary=recovery.snapshot()
    write_json(file+".settlement",receipt)
    recovery=P.new(file)
    ck(recovery.snapshot()==settled,"repeated recovery never replays warp credit")

func combined_gold_recovery()->void:
    var file:="user://warp-gold-overflow-%d.json"%Time.get_ticks_usec()
    var p=P.new(file)
    var fixture=load("res://tests/stage54b_legacy_fixtures.gd")
    var state:Dictionary=fixture.historical_all(p)
    state.selected_world="ordinary";state.selected_tool="gold"
    var needed:=P.Ability.required_for("gold",int(state.tools.gold.mastery_rank))
    var physical:=needed+2
    state.resources.stone=P.LIMIT-physical-1
    ck(p._commit(state),"isolated valid gold near cap")
    var run:Dictionary=p.begin_run()
    if run.is_empty():ck(false,"begin gold");return
    var token:=p.active_token()
    for i in needed:p.record_block("stone",token)
    for i in 2:
        ck(p.record_block("stone",token) and p.record_ability_bonus("stone",token),"gold physical ticket "+str(i))
    var terrain=L.new(run.seed,run.world,"gold",2)
    var portal:=Vector2i(-1,-1)
    for pair in 100:
        for c in terrain.energy_overlay(pair):
            if terrain.energy_overlay(pair)[c]==55:portal=c;break
        if portal.x>=0:break
    if portal.x<0:ck(false,"gold portal");return
    ck(p.record_warp_bonus(portal,terrain.warp_reward_resource(portal),8,token,2.0),"gold and warp ledger coexist")
    var receipt:Dictionary=p._make_settlement_receipt()
    receipt.pending=p._pending_values(p._state,run.world,run.tool,terrain.warp_target(portal).y-L.SURFACE_ROW+1,"manual",1000)
    receipt.pending.merge({"blocks":physical+1,"tnt":0,"burst":0,"healthy":0,"artifacts":{}})
    ck(receipt.version==3 and not p._canonical_receipt(receipt).is_empty(),"mixed gold/warp receipt valid")
    write_json(file+".settlement",receipt)
    p=P.new(file)
    var result:Dictionary=p.result_summary()
    ck(not p.profile_blocked() and p.snapshot().resources.stone==P.LIMIT,"mixed actual receipt saturates resources")
    ck(result.get("earned")=={"stone":physical+1} and result.get("ability_bonus")=={"stone":1} and result.get("warp_bonus")=={},"true recovered terminal overflow attribution exact")
    ck(p.snapshot().collection.blocks==state.collection.blocks+physical+1,"combined bonus grants no new physical blocks")
