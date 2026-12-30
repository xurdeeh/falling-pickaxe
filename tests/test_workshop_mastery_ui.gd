extends SceneTree
# Real model, UI, native safe-area geometry and action dispatch. No profile IO.
const Progress=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
class CompactWorkshop extends "res://scripts/workshop.gd":
    var density:=1.0
    func _display_density()->float:return density
class LegacyWorkshop extends CompactWorkshop:
    func _shown_equipped_id()->String:return ""
var checks:=0
var failed:=0
var w:Control
var actions:Array=[]
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:failed+=1;printerr("FAIL "+what)
func label(key:String)->String:
    var node:Control=w.get_control(key)
    return node.text if is_instance_valid(node) and (node is Label or node is Button) else ""
func fixture(owned:bool=true,rank:int=2):
    var m=Progress.new("")
    for k in m._state.tools:m._state.tools[k].mastery_rank=0
    for k in ["wood","stone"]:m._state.tools[k]={"owned":true,"durability_rank":6,"efficiency_rank":6,"mastery_rank":6}
    m._state.tools.copper={"owned":owned,"durability_rank":2 if owned else 0,"efficiency_rank":2 if owned else 0,"mastery_rank":rank if owned else 0}
    m._state.selected_tool="copper" if owned else "stone"
    for mat in m._state.resources:m._state.resources[mat]=620
    return m
func show_tool(m,id:String="copper")->void:
    w.configure(m,{},{"tab":"upgrades","tool":id})
func tap(key:String)->void:
    var b:Control=w.get_control(key)
    if is_instance_valid(b):b.pressed.emit()
func verify_geometry(native:Vector2i)->void:
    var rects:Array[Rect2]=[]
    var panel:Control=w.get_control("upgrade_panel")
    for kind in ["durability","efficiency","mastery"]:
        var b:Button=w.get_control("upgrade_"+kind)
        if not is_instance_valid(b):continue
        var rect:=b.get_global_rect()
        check(panel.get_global_rect().grow(.5).encloses(rect),"hit inside panel "+kind+" "+str(native))
        for before in rects:check(not rect.grow(-.01).intersects(before),"disjoint hits "+kind)
        rects.append(rect)
        var logical:Vector2=root.get_visible_rect().size
        var ratio:=minf(native.x/logical.x,native.y/logical.y)
        check(rect.size.x*ratio/w.density>=47.5 and rect.size.y*ratio/w.density>=47.5,"48dp hit "+kind+" "+str(native))
    check(w.layout_inside_safe_area(),"safe all buttons")
    check(is_instance_valid(w.get_control("inventory_panel")) and is_instance_valid(w.get_control("tab_upgrades")) and is_instance_valid(w.get_control("play")) and is_instance_valid(w.get_control("ability_name")),"ability inventory nav play preserved")
func _initialize()->void:_run.call_deferred()
func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
    for legacy in [false,true]:
        for spec in [[938,2032,2.0],[640,1136,2.0],[320,694,1.0]]:
            var native:=Vector2i(spec[0],spec[1]);root.size=native
            await process_frame;await process_frame
            w=LegacyWorkshop.new() if legacy else CompactWorkshop.new()
            w.density=spec[2];w.animate_tabs=false
            root.add_child(w);await process_frame
            w.set_presentation(root.get_visible_rect(),native==Vector2i(640,1136),72.0)
            w.action_requested.connect(func(a,payload):actions.append([a,payload]))
            var m=fixture();show_tool(m)
            var upgrade:Button=w.get_control("upgrade_mastery")
            var stage:=str(native)+" legacy="+str(legacy)
            check(is_instance_valid(upgrade),"third upgrade action "+stage)
            check(label("upgrade_title_mastery")=="Мастерство" and label("upgrade_rank_mastery")=="2/6","third row ranks "+stage)
            check(label("upgrade_stat_mastery")=="Заряд: 62 → 60" and "62 блока" in label("ability_name"),"current/next threshold concise no percent "+stage)
            check(label("upgrade_cost_mastery_iron_ore")=="620/51" and label("upgrade_cost_mastery_gravel")=="620/42","actual third-rank resource price")
            if is_instance_valid(upgrade):
                check(not upgrade.disabled,"affordable action")
                verify_geometry(native)
                actions.clear();tap("upgrade_mastery")
                check(actions==[["upgrade",{"tool_id":"copper","kind":"mastery"}]],"exactly one real mastery dispatch")
                check(m.upgrade("copper","mastery"),"model accepts mastery action")
                w.refresh()
                check(label("upgrade_rank_mastery")=="3/6" and "60 блоков" in label("ability_name"),"rank and charge update after spend")
            m=fixture();m._state.resources.gravel=9;show_tool(m)
            upgrade=w.get_control("upgrade_mastery")
            if is_instance_valid(upgrade):
                check(upgrade.disabled,"missing resource disables")
                var cost:Label=w.get_control("upgrade_cost_mastery_gravel")
                check(cost.text=="9/42" and cost.get_theme_color("font_color")==w.RECIPE_SHORTAGE,"shortage red")
                actions.clear();tap("upgrade_mastery");check(actions.is_empty(),"disabled cannot dispatch")
            m=fixture(true,2);m._state.tools.copper.durability_rank=6;m._state.tools.copper.efficiency_rank=6;show_tool(m)
            check(not is_instance_valid(w.get_control("max_upgrade_next")) and not m.is_craft_gate_open("iron"),"mastery gates max/craft")
            check(is_instance_valid(w.get_control("upgrades_notification_dot")),"mastery alone triggers upgrade notification")
            actions.clear()
            m._state.resources.gravel=9
            tap("upgrade_mastery")
            check(actions.is_empty() and w.get_control("upgrade_mastery").disabled and not is_instance_valid(w.get_control("upgrades_notification_dot")),"stale mastery action rechecks resources and clears last available notification")
            m._state.resources.gravel=620
            w.configure(m,{},{"tab":"craft","tool":"iron"})
            check("Мастерство 2/6" in w.get_control("craft_action").text,"actual missing mastery gate caption")
            m._state.tools.copper.mastery_rank=6;show_tool(m)
            check(label("upgrade_rank_mastery")=="6/6" and label("upgrade_stat_mastery")=="Заряд: 54 блока" and label("upgrade_mastery")=="Максимум","max truthful result")
            check(is_instance_valid(w.get_control("max_upgrade_next")),"complete 6+6+6 next route")
            var next_button:Button=w.get_control("max_upgrade_next")
            if is_instance_valid(next_button):
                var logical:Vector2=root.get_visible_rect().size
                var ratio:=minf(native.x/logical.x,native.y/logical.y)
                check(next_button.get_global_rect().size.y*ratio/w.density>=47.5,"48dp next route")
            m=fixture(false);show_tool(m)
            check(not is_instance_valid(w.get_control("upgrade_mastery")) and label("upgrade_stat_mastery")=="Заряд: 65 блоков","unowned base stat only")
            check(is_instance_valid(w.get_control("locked_upgrade_craft")) and label("locked_upgrade_status")=="Кирка не создана","single locked route")
            var locked_cta:Button=w.get_control("locked_upgrade_craft")
            if is_instance_valid(locked_cta):
                var logical:Vector2=root.get_visible_rect().size
                var ratio:=minf(native.x/logical.x,native.y/logical.y)
                check(locked_cta.get_global_rect().size.y*ratio/w.density>=47.5,"48dp locked recipe route")
            # Already owned Echo remains previewable in a migrated profile, without
            # granting unowned Echo access at an incomplete Void mastery.
            m._state.tools.legendary.owned=true
            show_tool(m,"legendary")
            check(is_instance_valid(w.get_control("upgrade_mastery")) and label("ability_name").begins_with("Эхо"),"owned migrated legendary remains visible")
            root.remove_child(w);w.free()
    print("Mastery UI ",checks-failed,"/",checks)
    quit(1 if failed>0 else 0)