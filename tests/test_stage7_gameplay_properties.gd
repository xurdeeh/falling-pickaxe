extends SceneTree
# Controlled model/property fixtures, deliberately separate from measured natural routes.
# No production profile is opened or written. No timing here counts as real play.
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const A=preload("res://scripts/achievements.gd")
const B=preload("res://scripts/block_durability.gd")
const J=preload("res://scripts/chunk_journal.gd")
const L=preload("res://scripts/run_layout.gd")
const G=preload("res://scripts/game.gd")
const ORDER=["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]
var checks:=0
var bad:Array[String]=[]
var consumed:Dictionary={}
var transitions:=0
var strikes:=0
var lane_min:=99
var layout_total:=0
var receipts:=0
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:
        bad.append(what)
        if bad.size()<16:print("FAIL ",what)
func _initialize()->void:_run.call_deferred()
func expected_state(before:Dictionary,cost:Dictionary)->Dictionary:
    var after:=before.duplicate(true)
    for k in cost:after.resources[k]-=cost[k]
    return after
func attempt(p,tool:String,branch:String,price:Dictionary)->void:
    var is_rank:=branch!=""
    var base:Dictionary=p.snapshot()
    # Restock each case on a controlled fixture; these are not earned quantities.
    for k in p._state.resources:p._state.resources[k]=0
    for k in price:p._state.resources[k]=price[k]
    var funded:Dictionary=p.snapshot()
    var tag:=tool+":"+branch+":"+str(funded.tools[tool].get(branch+"_rank",-1))
    for k in price:
        p._state.resources[k]-=1
        var short:Dictionary=p.snapshot()
        var eligible:bool=p.can_upgrade(tool,branch) if is_rank else p.can_craft(tool)
        var success:bool=p.upgrade(tool,branch) if is_rank else p.craft(tool)
        check(not eligible and not success and p.snapshot()==short,tag+" one short "+str(k))
        p._state.resources[k]+=1
    # Extra unknown IDs/branch spellings must not alias valid purchases.
    check(not p.craft(tool.to_upper()) and not p.upgrade(tool,branch+"?") and p.snapshot()==funded,tag+" invalid aliases")
    var eligible:bool=p.can_upgrade(tool,branch) if is_rank else p.can_craft(tool)
    var success:bool=p.upgrade(tool,branch) if is_rank else p.craft(tool)
    var expect:=expected_state(funded,price)
    if is_rank:expect.tools[tool][branch+"_rank"]+=1
    else:expect.tools[tool].owned=true
    # v15 marks only achievements newly earned by the exact purchase. Derive
    # the expected unread set from the two independent expected snapshots;
    # never copy notifications from the model being tested.
    var prior_earned:Dictionary={}
    for badge in A.list(funded):
        if badge[2]>=badge[3]:prior_earned[badge[4]]=true
    for badge in A.list(expect):
        if badge[2]>=badge[3] and not prior_earned.has(badge[4]):expect.unread_achievements[badge[4]]=true
    check(eligible and success and p.snapshot()==expect,tag+" exact debit, purchase and newly earned notifications")
    # Repeat immediately, still empty on at least one cost ingredient, no free duplicate.
    var again:bool=p.upgrade(tool,branch) if is_rank else p.craft(tool)
    check(not again and p.snapshot()==expect,tag+" no free repeats")
    for k in price:consumed[k]=int(consumed.get(k,0))+int(price[k])
    receipts+=1
    p._state.resources=base.resources.duplicate(true)
func economy()->void:
    var p=P.new("")
    p._state.seed_salt="a751eeb978994af38399b38184b13294"
    for i in ORDER.size():
        var tool:String=ORDER[i]
        check(p.equip(tool),"owns current "+tool)
        var world:String=D.TOOLS[tool].world
        check(p.select_world(world),"can enter "+world)
        var succ:String=(ORDER[i+1] if i+1<ORDER.size() else "")
        if succ!="":
            # Unlock necessary world via synthetic gate, once, at the exact threshold.
            var gate:String=D.TOOLS[succ].world
            if gate!=world:
                for k in D.TOOLS[succ].recipe:p._state.resources[k]=D.TOOLS[succ].recipe[k]
                var locked:Dictionary=p.snapshot()
                p._state.tools[tool].durability_rank=6;p._state.tools[tool].efficiency_rank=6;p._state.tools[tool].mastery_rank=6
                check(not p.can_craft(succ) and not p.is_craft_gate_open(succ),succ+" maxed previous tool still needs world")
                p._state=locked
                var r:Dictionary=p.begin_run()
                check(not r.is_empty() and p.finish_run(int(D.WORLDS[gate].depth_required)-1,false,int(r.token)) and not p.snapshot().worlds[gate],"gate one metre short "+gate)
                r=p.begin_run()
                check(not r.is_empty() and p.finish_run(int(D.WORLDS[gate].depth_required),false,int(r.token)) and p.snapshot().worlds[gate],"gate opens exactly "+gate)
            var cp:Dictionary=p.snapshot()
            for k in D.TOOLS[succ].recipe:p._state.resources[k]=D.TOOLS[succ].recipe[k]
            for dur in 7:
                for eff in 7:
                    for mastery in 7:
                        p._state.tools[tool].durability_rank=dur;p._state.tools[tool].efficiency_rank=eff;p._state.tools[tool].mastery_rank=mastery
                        var ready:bool=dur==6 and eff==6 and mastery==6
                        check(p.can_craft(succ)==ready and p.is_craft_gate_open(succ)==ready,succ+" gate "+str(dur)+"/"+str(eff)+"/"+str(mastery))
                        if not ready:
                            var before:Dictionary=p.snapshot()
                            check(not p.craft(succ) and before==p.snapshot(),succ+" locked debit unchanged")
            p._state=cp
        for branch in ["mastery","efficiency","durability"] if i%2 else ["durability","efficiency","mastery"]:
            for rank in 6:
                var price:Dictionary=p.get_upgrade_cost(tool,branch)
                var expected_price:Dictionary=D.MASTERY_UPGRADES[tool][rank] if branch=="mastery" else D.UPGRADES[tool][branch][rank]
                check(price==expected_price,tool+"/"+branch+" quoted cost")
                attempt(p,tool,branch,price)
            var maxed:Dictionary=p.snapshot()
            check(p.get_upgrade_cost(tool,branch).is_empty() and not p.can_upgrade(tool,branch) and not p.upgrade(tool,branch) and p.snapshot()==maxed,tool+"/"+branch+" no rank seven")
        if succ!="":
            for k in D.TOOLS[succ].recipe:p._state.resources[k]=D.TOOLS[succ].recipe[k]
            var r:Dictionary=p.begin_run()
            var flight:Dictionary=p.snapshot()
            check(not r.is_empty() and not p.craft(succ) and not p.equip(tool) and not p.select_world(world) and p.snapshot()==flight,succ+" active run locks transactions")
            check(p.abort_run(),succ+" leave controlled run")
            attempt(p,succ,"",D.TOOLS[succ].recipe)
    var all:Dictionary=D.resources()
    for id in D.TEMPLE_IDS:all.erase(id)
    check(receipts==162+8 and consumed.size()==42 and all.keys().all(func(k):return consumed.has(k) and consumed[k]>0) and consumed.keys().all(func(k):return all.has(k)),"all 42 resources debited by actual transactions; no specials")
    print("ACTIVE_PURCHASE_CONTRACT ",JSON.stringify({"receipts":receipts,"resources":consumed,"pickaxes":9,"rank_purchases":162,"crafts":8,"rank_gate_combinations":8*343}))

func crack_oracle(hp:int,left:int)->int:
    if left<=0 or left>=hp:return -1
    return ((hp-left)*10-1)/hp
func damage_journal()->void:
    # Vary strike power and offered resistance budget between hits. The first
    # accepted hit owns the price; rehydrate from packed coordinates after every hit.
    for k in B.HP.size():
        var hp:int=B.HP[k]
        for half in range(4,27):
            for start in range(2,10):
                var b=B.new();var j=J.new()
                var cell:=Vector2i((k+half)%8,[-11,-1,4,5,20,21,65535,1000000000][start-2])
                var step:=0;var prior:=hp;var paid:=0
                var previous_stage:=-1
                while prior>0 and step<20:
                    var power:=2+posmod(start-2+3*step,8)
                    var offered:=half*0.5 if step==0 else (26-(half%23))*0.5
                    var hit:Dictionary=b.strike(cell,k,power,offered)
                    var left:=maxi(0,prior-power)
                    if step==0 and hp>=6:left=maxi(left,1)
                    var target:int=(half*500*(hp-left))/hp
                    var stage:=crack_oracle(hp,left)
                    var valid:bool=not hit.is_empty() and hit.remaining==left and hit.full==hp and hit.stage==stage and hit.broken==(left==0) and hit.wear==target-paid and hit.wear>=0
                    check(valid,"price/power/material "+str([k,half,start,step]))
                    if not valid:break
                    if left>0:
                        check(stage>=previous_stage and stage>=0 and stage<=9,"monotone cracks")
                        var state:Dictionary=b.damaged[cell].duplicate()
                        j.save_damage(cell,state);b.erase(cell)
                        var restored:Dictionary=j.damage(cell)
                        check(restored==state and restored.hp==left and restored.budget==half*0.5 and restored.paid==target and typeof(restored.budget)==(TYPE_INT if half%2==0 else TYPE_FLOAT),"journal preserves exact first price, wear, health")
                        b.damaged[cell]=restored
                    else:
                        j.mark_destroyed(cell)
                        j.save_damage(cell,{"hp":1,"budget":2,"paid":0})
                        check(j.destroyed(cell) and j.damage(cell).is_empty() and b.strike(cell,k,power,offered).is_empty() and target==half*500,"no double wear or resurrection")
                    previous_stage=stage;prior=left;paid=target;step+=1;strikes+=1
                transitions+=1
    print("DAMAGE_JOURNAL_CONTRACT ",JSON.stringify({"materials":B.HP.size(),"budgets":23,"opening_powers":8,"complete_cells":transitions,"accepted_strikes":strikes}))

func layouts()->void:
    var distinct:Dictionary={}
    var known_regions:Dictionary={}
    for world in ["ordinary","fire","void"]:
        for n in 24:
            var salt:String=("s7-geo/"+str(n)).sha256_text()
            var gen=L.new(L.attempt_seed(salt,104729*n+65537,world),world)
            var fresh=L.new(gen.seed_hex,world)
            var coords:=[0,1,2,3,4,5,6,7,30,31,255,256,1023,1024,32767,32768,62499998,62499999]
            # Deliberately nonmonotone/strided; include last safe pair under the
            # profile's depth bound. This tests future chunks, not human reach.
            var visited:Dictionary={}
            var seen_buffs:Dictionary={}
            for pos in coords.size():
                var idx:int=coords[(5*pos+n)%coords.size()]
                var arr:PackedInt32Array=gen.chunk(idx)
                var base:PackedInt32Array=gen.base_chunk(idx)
                var histogram:Dictionary={};var tnt:=0;var legal:=true
                for y in 16:
                    var soft:=0
                    for x in 8:
                        var slot:=y*8+x
                        var mat:int=arr[slot];var orig:int=base[slot]
                        histogram[orig]=int(histogram.get(orig,0))+1
                        if x>=2 and x<=5 and B.HP[mat]<=10:soft+=1
                        if mat==L.TNT:tnt+=1
                        if mat in [L.ANVIL,L.WORKBENCH]:
                            var code:=Vector2i(x,L.chunk_start(idx)+y)
                            legal=legal and not seen_buffs.has(code) and gen.specials.get(code,-99)==mat
                            seen_buffs[code]=mat
                        if mat!=orig:legal=legal and (mat in [L.TNT,L.GRASS,L.ANVIL,L.WORKBENCH]) and orig in gen.replacement_materials()
                    lane_min=mini(lane_min,soft)
                    legal=legal and soft>=2
                visited[idx]=tnt
                check(legal and histogram==gen.quota(idx) and arr.size()==128,"quotas/lanes/overlays "+str([world,n,idx]))
                var frozen:PackedInt32Array=arr.duplicate()
                arr[0]=-9000
                check(fresh.chunk(idx)==frozen and gen.chunk(idx)==frozen and gen.cell_at(Vector2i(0,L.chunk_start(idx)))==frozen[0] and gen.cell_at(Vector2i(7,L.chunk_start(idx)+15))==frozen[127],"detached and query-order/seam stable "+str([world,n,idx]))
                if idx<8:
                    for m in frozen:
                        if m!=L.TNT and m!=L.ANVIL and m!=L.WORKBENCH:known_regions[G.TERRAIN_ART[m]]=true
                layout_total+=1
            check(seen_buffs==gen.specials and seen_buffs.values().count(L.ANVIL)==3 and seen_buffs.values().count(L.WORKBENCH)==3, "finite charged buffs")
            for pair in [0,2,4,6,30,62499998]:
                check(visited[pair]+visited[pair+1]==(2 if world=="ordinary" else 1),"exact paired TNT budget")
            var key:String=world+gen.fingerprint()
            check(not distinct.has(key) and gen.chunk(-2).count(L.AIR)==128,"unique run geometry and no roof")
            distinct[key]=true
    check(known_regions.size()==42 and known_regions.keys().all(func(k):return consumed.has(k)),"all 42 debited IDs actually spawn in the tested layers")
    print("GENERATOR_CONTRACT ",JSON.stringify({"seeds":distinct.size(),"chunks":layout_total,"slots":layout_total*128,"worlds":3,"furthest_generated_row":L.chunk_start(62499999)+15,"min_soft_central":lane_min,"collectibles_seen":known_regions.size()}))
func _run()->void:
    economy();damage_journal();layouts()
    print("STAGE7_GAMEPLAY_PROPERTIES ",checks-bad.size(),"/",checks," failures=",bad.size())
    quit(0 if bad.is_empty() else 1)
