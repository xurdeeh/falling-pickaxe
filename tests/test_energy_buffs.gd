extends SceneTree
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",label)
func _initialize()->void:
    var script=load("res://scripts/energy_buffs.gd")
    check(script!=null,"run-local state script exists")
    if script!=null:
        var e=script.new()
        check(e.snapshot()=={"growth_ticks":0,"rage_hits":0,"shield_hits":0},"empty initial")
        e.collect(53)
        check(e.growth_ticks==300,"growth 300 ticks")
        e.step();e.collect(53)
        check(e.growth_ticks==300,"growth refresh")
        for i in 300:e.step()
        check(e.growth_ticks==0,"growth expires")
        e.collect(54);e.collect(56)
        check(e.rage_hits==6 and e.shield_hits==6,"exact hit counts")
        check(e.strike_power(5,5,false)==5 and e.strike_power(5,5,true)==8 and e.strike_power(6,9,true)==9,"all qualifying direct hits, no stacking, cap 9")
        e.consume_hit(false)
        check(e.rage_hits==6 and e.shield_hits==5,"shield consumes independent of cracks")
        e.consume_hit(true)
        check(e.rage_hits==5 and e.shield_hits==4,"rage any qualifying ordinary hit")
        check(script.has_method("rage_spill") and script.has_method("warp_reward"),"bounded rage transfer and warp reward calculators")
        if script.has_method("rage_spill") and script.has_method("warp_reward"):
            check(script.rage_spill(2,5,8,8,false)==0,"fresh ordinary target uses entire extra damage")
            check(script.rage_spill(2,5,3,6,true)==2,"two unused rage power at cracked target")
            check(script.rage_spill(6,6,6,6,false)==3,"unique ability does not stack on primary; rage budget may transfer")
            check(script.warp_reward(2.0)==8 and script.warp_reward(3.64)==14 and script.warp_reward(4.0)==16 and script.warp_reward(0.0)==0,"actual legal warp reward only")
        var saved=e.snapshot()
        e.reset()
        check(e.restore(saved) and e.snapshot()==saved,"round trip")
        check(script.canonical_snapshot({"growth_ticks":301,"rage_hits":0,"shield_hits":0}).is_empty(),"malformed state rejected")
    print("ENERGY ",checks-bad,"/",checks)
    quit(1 if bad else 0)
