extends SceneTree
# Native UI and authoritative economy; synthetic fixture values stay in RAM.
const Progress=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
class LegacyWorkshop extends "res://scripts/workshop.gd":
    func _shown_equipped_id()->String:return ""
var checks:=0
var failed:=0
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:
        failed+=1
        printerr("FAIL "+label)
func has_dot(w)->bool:return is_instance_valid(w.get_control("upgrades_notification_dot"))
func give_exact(p,cost:Dictionary)->void:
    for id in p._state.resources:p._state.resources[id]=0
    for id in cost:p._state.resources[id]=cost[id]
func _initialize()->void:_test.call_deferred()
func _test()->void:
    for legacy in [false,true]:
        var p=Progress.new("")
        var w=LegacyWorkshop.new() if legacy else Workshop.new()
        w.animate_tabs=false
        w.configure(p)
        root.add_child(w)
        await process_frame
        ck(not has_dot(w),"empty inventory has no upgrade")
        var cost:Dictionary=p.get_upgrade_cost("wood","durability")
        give_exact(p,cost)
        w.refresh()
        ck(p.can_upgrade("wood","durability") and has_dot(w),"exact cost shows dot")
        if has_dot(w):
            var dot=w.get_control("upgrades_notification_dot")
            ck(dot.mouse_filter==Control.MOUSE_FILTER_IGNORE and w.get_control("tab_upgrades").get_global_rect().encloses(dot.get_global_rect()),"gold dot inside tab without intercepting input")
        w._select_tab("upgrades")
        ck(has_dot(w),"visiting tab does not clear an available upgrade")
        ck(p.upgrade("wood","durability"),"actual upgrade consumes materials")
        w.refresh()
        ck(not has_dot(w),"last affordable upgrade spent")
        p._state.tools.wood.durability_rank=Progress.MAX_RANK
        p._state.tools.wood.efficiency_rank=Progress.MAX_RANK
        p._state.tools.wood.mastery_rank=Progress.MAX_RANK
        give_exact(p,p.get_upgrade_cost("stone","efficiency"))
        w.refresh()
        ck(not has_dot(w),"locked stone and maxed wood do not count")
        p._state.tools.stone.owned=true
        p._state.tools.stone.durability_rank=Progress.MAX_RANK
        w.refresh()
        ck(w.highlighted_tool=="wood" and p.can_upgrade("stone","efficiency") and has_dot(w),"unselected owned tool and efficiency-only upgrade count")
        p._version_blocked=true
        w.refresh()
        ck(not has_dot(w),"blocked profile is read-only")
        root.remove_child(w)
        w.free()
    print("Workshop upgrade indicator ",checks-failed,"/",checks)
    quit(1 if failed>0 else 0)
