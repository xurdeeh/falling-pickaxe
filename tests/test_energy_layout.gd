extends SceneTree
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",label)
func _initialize()->void:
    var script=load("res://scripts/run_layout.gd")
    var old=script.new("test-energy-seed","ordinary","wood")
    check(old.has_method("energy_overlay"),"versioned deterministic layout API")
    if not old.has_method("energy_overlay"):
        quit(1)
        return
    var e=script.new("test-energy-seed","ordinary","wood",2)
    check(old.energy_overlay(0).is_empty(),"legacy unchanged")
    check(old.warp_reward_resource(Vector2i(3,20)).is_empty(),"legacy cannot claim warp reward")
    check(old.fingerprint()==e.fingerprint(),"versioned overlay leaves durable base identity unchanged")
    var kinds:Dictionary={}
    for world in ["ordinary","fire","void","temple","endless"]:
        var count:=0
        for seed in 8:
            var v1=script.new("seed-"+str(seed),world,"wood")
            var v2=script.new("seed-"+str(seed),world,"wood",2)
            var seen:Dictionary={}
            for pair in 8:
                var overlay:Dictionary=v2.energy_overlay(pair)
                var power_count:=0
                for c:Vector2i in overlay:
                    var kind:int=overlay[c]
                    check(v2.cell_at(c)==kind,"overlay applied")
                    check(v1.cell_at(c) in v1.replacement_materials(),"only common host displaced")
                    if kind>=53:
                        power_count+=1
                        count+=1
                        kinds[kind]=true
                        check(c.y>=5+pair*32+12 and c.y<=5+pair*32+24,"band")
                        if seen.has(pair/4):
                            check(kind not in seen[pair/4],"no kind repeats in group")
                        else:seen[pair/4]=[]
                        seen[pair/4].append(kind)
                        if kind==55:
                            var expected_hosts:Dictionary={"ordinary":"stone","fire":"fire_stone","void":"end_stone","temple":"temple_stone"}
                            var reward_id:String=v2.warp_reward_resource(c)
                            check(reward_id in ["stone","fire_stone","end_stone","temple_stone"] and (world=="endless" or reward_id==expected_hosts[world]),"deterministic ordinary host reward only")
                            var target:Vector2i=v2.warp_target(c)
                            check(target.x>=0 and target.y-c.y in [2,3],"planned warp safe depth")
                            for x in 2:
                                for y in 2:
                                    check(v2.cell_at(target+Vector2i(x,y))==-1,"pocket air")
                check(power_count<=1,"one at most per pair")
            check(v2.energy_overlay(0)==script.new("seed-"+str(seed),world,"wood",2).energy_overlay(0),"reload deterministic")
        check(count>25,"energy placement in "+world)
    check(kinds.size()==4,"all four kinds")
    print("ENERGY LAYOUT ",checks-bad,"/",checks)
    quit(1 if bad else 0)
