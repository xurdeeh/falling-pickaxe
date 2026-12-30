extends SceneTree
const Progression:=preload("res://scripts/progression.gd")
var failures:=0
var checks:=0

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL: ",label)

func bank(p,loot:Dictionary,depth:int)->void:
    var token:int=p.begin_run().token
    for id in loot:
        for i in loot[id]:p.record_block(id,token)
    check(p.finish_run(depth,false,token),"settled")

func _initialize()->void:
    var p:=Progression.new("")
    bank(p,{"stone":37,"dirt":26,"grass":3,"coal_ore":4},24)
    check(p.badge_names==["Первый спуск"],"only the newly earned badge")
    check(p.result_badges==[{"id":"start","title":"Первый спуск"}],"first badge identity")
    var info:=p.goal_progress()
    check(info.kind=="durability" and info.tool=="wood","closest recipe")
    check(info.rows==[{"id":"stone","have":37,"need":50},{"id":"dirt","have":24,"need":24}],"recipe amounts capped")
    bank(p,{"stone":15},12)
    check(p.badge_names.is_empty(),"no duplicates")
    check(p.goal_progress().rows[0].have==50,"inventory accumulated")
    var expected_upgrade_bank:Dictionary=p.snapshot().resources
    expected_upgrade_bank.stone-=50
    expected_upgrade_bank.dirt-=24
    check(p.upgrade("wood","durability"),"spend")
    check(p.snapshot().resources==expected_upgrade_bank,"exact wood upgrade debit and no other spend")
    check(p.goal_progress().rows[0].have==2,"progress refreshes after spending")
    bank(p,{"gravel":11,"stone":43,"diamond_ore":1},36)
    check(p.goal_progress().kind=="efficiency","available branch first")
    check(p.badge_names.has("Блеск в породе") and p.badge_names.size()>1 and not p.badge_names.has("На пробу"),"several titles, excluding prior workshop badge")
    check(p.result_badges==[{"id":"surface","title":"Первые шаги"},{"id":"diamond","title":"Блеск в породе"}],"rotation keeps each title paired with its collection icon")
    p=Progression.new("")
    p._state.tools.wood.durability_rank=6
    p._state.tools.wood.efficiency_rank=6
    p._state.tools.wood.mastery_rank=6
    bank(p,{"stone":80,"gravel":8},32)
    check(p.goal_progress().kind=="craft" and p.goal_progress().tool=="stone","craft after all branches")
    var expected_craft_bank:Dictionary=p.snapshot().resources
    expected_craft_bank.stone-=70
    expected_craft_bank.gravel-=8
    check(p.craft("stone") and p.goal_progress().tool=="stone" and p.goal_progress().kind!="craft","next recipe")
    check(p.snapshot().resources==expected_craft_bank,"exact stone craft debit and no other spend")
    print("Summary %d/%d"%[checks-failures,checks])
    quit(int(failures>0))
