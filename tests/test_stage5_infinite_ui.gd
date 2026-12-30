extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Test only the UI projection; gameplay/persistence remains authoritative.
var checks:=0
var bad:=0
class EndState:
    extends RefCounted
    var ended_at_floor:=true # stale historic field cannot restore bottom UI
    var depth:=87
    func depth_m()->int:return depth
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;push_error(label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var view:Node=load("res://scripts/front.gd").new()
    view.game=EndState.new()
    check(view.has_method("result_title") and view.has_method("result_depth_m"),"authoritative endless result projection API")
    if view.has_method("result_title") and view.has_method("result_depth_m"):
        check(view.result_title()=="Кирка сломалась","no legacy bottom terminal label")
        check(view.result_depth_m()==87,"real depth beyond old 44m remains visible")
        view.game.depth=12345
        check(view.result_depth_m()==12345,"no old UI depth clamp or duplicate projection")
    view.free()
    var model=load("res://scripts/progression.gd").new("")
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui);await process_frame
    ui.set_safe_area(Rect2(0,0,480,1040))
    ui.configure(model);ui.get_control("tab_worlds").pressed.emit()
    check(ui._world_requirements("fire")==["Верхний мир · 0/96 м","Кирка на старте: Алмазная"],"actual locked Fire requirements")
    check(ui._world_requirements("void")==["Огненный мир · 0/128 м","Кирка на старте: Огненно-обсидиановая"],"actual locked Void requirements")
    var r:Dictionary=model.begin_run()
    check(model.finish_run(135,false,r.token),"unqualified deep ordinary record")
    ui.refresh()
    check(ui._world_requirements("fire")==["Верхний мир · 0/96 м","Кирка на старте: Алмазная"] and ui.get_control("world_fire").disabled,"deep general record cannot count as a diamond record")
    Fixtures.through(model,"diamond");model.equip("diamond")
    r=model.begin_run()
    check(model.finish_run(82,false,r.token),"partial qualified milestone")
    ui.refresh()
    check(ui._world_requirements("fire")==["Верхний мир · 82/96 м","Кирка на старте: Алмазная"] and ui.get_control("world_fire").disabled,"real partial progress displayed using permanent pick")
    ui.queue_free();await process_frame
    print("Stage5.3 endless UI: ",checks-bad,"/",checks)
    quit(1 if bad else 0)
