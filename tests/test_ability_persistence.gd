extends SceneTree
const P=preload("res://scripts/progression.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
class Cut extends "res://scripts/progression.gd":
    var failure:=""
    func _stage_file(path:String,data:Dictionary)->bool:
        if failure=="unpaid" and path==_path+".tmp":return false
        return super._stage_file(path,data)
    func _clear_settlement_file()->void:
        if failure!="paid":super._clear_settlement_file()
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func path(tag:String)->String:return "user://ability-%s-%d.json"%[tag,Time.get_ticks_usec()]
func model(file:String="",cap:bool=false)->RefCounted:
    var p=Cut.new(file)
    var before=F.historical_all(p)
    before.selected_tool="gold"
    if cap:before.resources.gold_ore=P.LIMIT-2
    ck(p._commit(before),"install synthetic valid gold profile")
    return p
func gather(p,token:int)->void:
    for i in 105:ck(p.record_block("stone",token),"charge physical")
    for i in 11:
        ck(p.record_block("gold_ore",token),"gold physical")
        ck(p.record_ability_bonus("gold_ore",token)==(i<6),"six extra maximum")
func verify_credit(p,before:Dictionary,expected:int)->void:
    var s=p.snapshot()
    ck(s.resources.stone==before.resources.stone+105,"physical stones once")
    ck(s.resources.gold_ore==expected,"bank includes bounded extra once")
    ck(s.collection.blocks==before.collection.blocks+116,"physical blocks ledger unchanged")
    ck(s.collection.challenges.gold_ore==11 and not P.Challenges.available(s,"gold"),"extra cannot advance trial")
    ck(s.last_run_id==before.last_run_id+1,"one completed run")
func _initialize()->void:
    var probe=P.new("")
    ck(probe.has_method("record_ability_bonus"),"bonus API present")
    if failures:quit(1);return
    var run=probe.begin_run()
    ck(probe.record_block("stone",run.token),"non-gold physical")
    ck(not probe.record_ability_bonus("stone",run.token),"other tool cannot award")
    var m=model();run=m.begin_run();var token:int=run.token
    ck(m.record_block("stone",token) and not m.record_ability_bonus("stone",token),"cannot award before charge")
    for i in 104:m.record_block("stone",token)
    ck(m.record_block("gold_ore",token),"first paid block")
    ck(not m.record_ability_bonus("stone",token) and not m.record_ability_bonus("gold_ore",token+1),"wrong resource/token reject")
    ck(m.record_ability_bonus("gold_ore",token),"first credit")
    ck(not m.record_ability_bonus("gold_ore",token),"repeated transaction reject")
    ck(m.get_run_loot()=={"stone":105,"gold_ore":1},"physical tally unchanged")
    for i in 5:
        m.record_block("gold_ore",token)
        ck(m.record_ability_bonus("gold_ore",token),"remaining first activation slot")
    m.record_block("stone",token)
    ck(not m.record_ability_bonus("stone",token),"no seventh slot")
    for i in 98:m.record_block("stone",token)
    for i in 6:
        m.record_block("gold_ore",token)
        ck(m.record_ability_bonus("gold_ore",token),"second possible activation slot")
    ck(m.get_run_ability_bonus()=={"gold_ore":12},"second activation not hard capped at six")
    ck(m.abort_run(),"abort discards bonus")
    run=m.begin_run();ck(not m.record_ability_bonus("gold_ore",run.token),"no carry to next run")
    for failure in ["normal","unpaid","paid","capacity"]:
        var file=path(failure);var cap:bool=failure=="capacity";m=model(file,cap)
        var before:Dictionary=m.snapshot();run=m.begin_run();token=run.token
        gather(m,token)
        ck(m.get_run_loot()=={"stone":105,"gold_ore":11},"11 actual gold")
        m.failure=failure
        var done:bool=m.finish_run(25,false,token,"manual",45.0,116)
        ck(done==(failure!="unpaid"),"terminal result status "+failure)
        if failure in ["paid","unpaid"]:
            var raw=JSON.parse_string(FileAccess.get_file_as_string(file+".settlement"))
            ck(raw.version==2 and raw.bonus.size()==1 and int(raw.bonus.gold_ore)==6 and raw.tally.gold_ore==11 and raw.pending.blocks==116,"v2 separates both ledgers")
            var can:Dictionary=m._canonical_receipt(raw)
            ck(not can.is_empty(),"v2 validates")
            for bad in [{"gold_ore":7},{"gold_ore":12},{"stone":6,"gold_ore":1},{"tnt":1},{"diamond_ore":1},{"gold_ore":true},{"gold_ore":1.25},{}]:
                var invalid=raw.duplicate(true);invalid.bonus=bad
                ck(m._canonical_receipt(invalid).is_empty(),"reject malformed bonus "+str(bad))
            var invalid=raw.duplicate(true);invalid.version=1
            ck(m._canonical_receipt(invalid).is_empty(),"legacy cannot smuggle bonus")
            var stale=P.new(file)
            verify_credit(stale,before,before.resources.gold_ore+17)
            ck(stale.result_summary().earned.gold_ore==17 and stale.result_summary().ability_bonus.gold_ore==6,"recovered display includes bonus")
            ck(not stale.active() and not FileAccess.file_exists(file+".settlement"),"receipt retired")
            ck(P.new(file).snapshot()==stale.snapshot(),"cold restart idempotent")
            if failure=="unpaid":
                m.failure=""
                ck(not m.finish_run(25,false,token),"stale writer cannot award twice")
        else:
            verify_credit(m,before,P.LIMIT if cap else before.resources.gold_ore+17)
            var sum:Dictionary=m.result_summary()
            ck(sum.earned.gold_ore==(2 if cap else 17),"result shows banked amount")
            ck(sum.ability_bonus==({} if cap else {"gold_ore":6}),"bonus attribution prioritizes physical loot")
            ck(P.new(file).snapshot()==m.snapshot(),"persisted exact state")
            ck(m.latest_loot.gold_ore==17,"workshop raw collected amount includes bonus before overflow")
    print("Ability persistence ",checks-failures,"/",checks)
    quit(1 if failures else 0)
