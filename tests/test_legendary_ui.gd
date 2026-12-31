extends SceneTree
# Stage 4 UI only; in-memory model, never opens a persistent profile.
const Model=preload("res://scripts/progression.gd")
const Workshop=preload("res://scripts/workshop.gd")
const Pick=preload("res://scripts/pick_render.gd")
const Front=preload("res://scripts/front.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
const COST={"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24}
var checks:=0
var failed:=0
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:
        failed+=1
        push_error(what)
func _initialize()->void:
    call_deferred("_main")
func _set_profile(model)->void:
    Fixtures.through(model,"void",true)
    model._state.selected_tool="void"
    for id in ["ordinary","fire","void","temple"]:model._state.worlds[id]=true
    for id in Model.Artifacts.ITEMS:model._state.collection.artifacts[id]={"attempts":1,"depth":Model.Artifacts.ITEMS[id].min}
    for id in COST:model._state.resources[id]=0
func _recipe(ui:Control,model,tag:String)->void:
    var panel:Control=ui.get_control("craft_panel")
    var output:Control=ui.get_control("recipe_result")
    var action:Button=ui.get_control("craft_action")
    check(is_instance_valid(panel) and is_instance_valid(output) and is_instance_valid(action),"recipe controls "+tag)
    var taken:Array[Rect2]=[]
    var rows:Dictionary={}
    var cols:Dictionary={}
    for id in COST:
        var chip:Control=ui.get_control("ingredient_"+id)
        var count:Label=ui.get_control("ingredient_count_"+id)
        check(is_instance_valid(chip) and is_instance_valid(count),"four live chips/counts "+tag+" "+id)
        if not is_instance_valid(chip) or not is_instance_valid(count):continue
        var rect:=chip.get_global_rect()
        rows[roundi(rect.position.y)]=true
        cols[roundi(rect.position.x)]=true
        check(panel.get_global_rect().grow(.7).encloses(rect),"four chips stay inside panel "+tag+" "+id)
        check(not rect.intersects(output.get_global_rect()) and not rect.intersects(action.get_global_rect()),"chip clear of output/action "+tag+" "+id)
        check(rect.grow(.7).encloses(count.get_global_rect()),"count lives inside chip "+tag+" "+id)
        check(count.text=="%d/%d"%[model._state.resources[id],COST[id]],"authoritative count "+tag+" "+id)
        for previous in taken:check(not rect.intersects(previous),"chips disjoint "+tag+" "+id)
        taken.append(rect)
    check(rows.size()==2 and cols.size()==2,"compact 2x2 grid "+tag)
    check(panel.get_global_rect().grow(.7).encloses(output.get_global_rect()),"result inside panel "+tag)
    check(ui.layout_inside_safe_area(),"touch controls inside safe area "+tag)
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(480,1040)
    var model=Model.new("")
    if not model.get_tool_defs().has("legendary"):
        check(false,"approved legendary definition is missing")
        quit(1)
        return
    _set_profile(model)
    var ui=Workshop.new()
    root.add_child(ui)
    await process_frame
    ui.animate_tabs=false
    ui.configure(model)
    check(ui._ordered_tool_ids().size()==10 and ui._ordered_tool_ids().back()=="legendary","legendary occupies tenth (second page last)")
    check(is_instance_valid(ui.get_control("tool_legendary")),"legendary visible on void page")
    ui._select_tool("legendary")
    for mode in ["reference","fallback"]:
        if mode=="fallback":ui._textures[ui.R20_SCENE]=null
        for width in [320,360,480]:
            root.size=Vector2i(width,roundi(width*1040.0/480))
            await process_frame
            var safe:=Rect2(3,8,width-6,root.size.y-16)
            ui.set_safe_area(safe)
            ui._build()
            _recipe(ui,model,mode+" "+str(width))
            check(ui.get_control("craft_action").disabled,"insufficient ingredients disabled")
    ui._textures.erase(ui.R20_SCENE)
    model._state.tools.void.efficiency_rank=5
    ui.refresh()
    check(ui.get_control("craft_action").disabled and is_instance_valid(ui.get_control("craft_lock")) and not is_instance_valid(ui.get_control("recipe_result_icon")) and ui.get_control("secret_title").text=="Неизвестная кирка","predecessor rank conceals Legendary recipe")
    model._state.tools.void.efficiency_rank=6
    var artifact_id:String=Model.Artifacts.ITEMS.keys().back()
    var record:Dictionary=model._state.collection.artifacts[artifact_id]
    model._state.collection.artifacts.erase(artifact_id)
    model._state.worlds.temple=false
    ui.refresh()
    check(ui.get_control("craft_action").disabled and "храм" in ui.get_control("secret_temple").text.to_lower() and ui.get_control("secret_artifacts").text=="Артефакты: 8/9" and not is_instance_valid(ui.get_control("recipe_result_icon")),"Temple access gate visible while mystery remains concealed")
    model._state.collection.artifacts[artifact_id]=record
    model._state.worlds.temple=true
    for id in COST:model._state.resources[id]=COST[id]
    ui.refresh()
    check(not ui.get_control("craft_action").disabled and ui.get_control("craft_action").text=="Создать","real four materials unlock craft")
    check(is_instance_valid(ui.get_control("tool_badge_legendary")),"craftable badge shown")
    var intents:Array=[]
    ui.action_requested.connect(func(a,p):intents.append([a,p]))
    ui.get_control("craft_action").pressed.emit()
    check(intents.size()==1 and intents[0][0]=="craft" and intents[0][1].tool_id=="legendary","actual craft intent to model")
    model._state.tools.legendary.owned=true
    ui.refresh()
    check(not ui.get_control("craft_action").disabled and ui.get_control("craft_action").text=="Экипировать","owned unequipped is separate action")
    ui.get_control("craft_action").pressed.emit()
    check(intents.size()==2 and intents[1][0]=="equip" and intents[1][1].tool_id=="legendary","actual equip intent to model")
    model._state.tools.legendary.owned=true
    model._state.selected_tool="legendary"
    ui.configure(model)
    check(ui.get_control("hero").tool_id=="legendary","equipped hero uses approved ID")
    var legendary_patch=ui.get_control("hero_material")
    check(is_instance_valid(legendary_patch) and legendary_patch.texture!=null,"legendary bespoke tabletop patch exists")
    if is_instance_valid(legendary_patch) and legendary_patch.texture:
        var patch:Image=legendary_patch.texture.get_image()
        check(patch.get_size()==Vector2i(307,210),"actual main tabletop bounds retained")
        var green_ink:=0
        var gold_ink:=0
        for y in range(patch.get_height()):
            for x in range(patch.get_width()):
                var c:=patch.get_pixel(x,y)
                if c.g>c.r+.10 and c.g>c.b-.04 and c.g>.42:green_ink+=1
                if c.r>.66 and c.r>c.b+.34 and c.g>c.b+.22:gold_ink+=1
        check(green_ink>900 and gold_ink>100,"recognisable teal rune and gold inlay in real hero")
    check(ui.get_control("craft_title").text=="Эхо глубин","equipped title")
    check(ui.get_control("craft_durability").text=="Прочность","equipped durability label")
    check(ui.get_control("craft_rank_durability").text=="0/6","equipped rank")
    model._state.tools.legendary.durability_rank=6
    model._state.tools.legendary.efficiency_rank=6
    ui.refresh()
    check(ui.get_control("craft_durability").text=="Прочность" and ui.get_control("craft_efficiency").text=="Эффективность" and ui.get_control("craft_mastery").text=="Мастерство","max stat names retain approved compact labels")
    check(ui.get_control("craft_rank_durability").text=="6/6" and ui.get_control("craft_rank_efficiency").text=="6/6","both rank displays at cap")
    ui._textures[ui.R20_SCENE]=null
    ui._build()
    var fallback_patch=ui.get_control("hero_material")
    check(is_instance_valid(fallback_patch) and fallback_patch.texture.get_size()==Vector2(200,136),"fallback bespoke hero patch exists")
    var pick=Pick.new()
    check(pick.has_method("source_rect"),"texture-specific source region API")
    if pick.has_method("source_rect"):
        pick.texture=load("res://assets/tools/pickaxe_void.png")
        check(pick.source_rect()==Rect2(10,10,108,108),"exact legacy source region")
        check(pick.visible_rect()==Rect2(-34.5,-34.5,69,69),"legacy rendered size")
        pick.texture=load("res://assets/tools/pickaxe_legendary.png")
        check(pick.texture and pick.texture.get_size()==Vector2(256,256),"actual approved native resolution")
        check(pick.source_rect()==Rect2(20,20,216,216),"proportional HD source region")
        check(pick.visible_rect()==Rect2(-34.5,-34.5,69,69),"legendary same rendered size")
    pick.free()
    var front=Front.new()
    var rows:Array=[]
    for i in range(1,5):
        rows.append({"have":0,"need":24})
        check(not front.result_goal_ready(rows) and front.result_goal_height(rows)==49+41*i,"no duplicate deficit row")
        rows[-1].have=24
        check(front.result_goal_ready(rows) and front.result_goal_height(rows)==81+41*i,"room for ready caption")
    front.free()
    print("LEGENDARY UI %d/%d (failures %d)"%[checks-failed,checks,failed])
    quit(1 if failed>0 else 0)
