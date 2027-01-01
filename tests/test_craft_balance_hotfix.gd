extends SceneTree
# Current-model and native Craft UI regression. Synthetic funds/ranks here
# verify payment boundaries, not real-world economy pacing.
const P=preload("res://scripts/progression.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const ORDER=["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]
const PRICE={
    "stone":{"stone":70,"gravel":8},
    "copper":{"stone":170,"copper_ore":90},
    "iron":{"stone":230,"iron_ore":145,"coal_ore":110},
    "gold":{"stone":280,"gold_ore":180,"red_ore":85},
    "diamond":{"dark_stone":170,"diamond_ore":330,"emerald_ore":80},
    "netherite":{"fire_stone":335,"fire_ore":40,"quartz_ore":135},
    "fire":{"fire_stone":475,"obsidian":170,"fire_ore":145},
    "void":{"end_stone":705,"purpur":305,"void_crystal":150},
    "legendary":{"diamond_ore":24,"fire_ore":16,"void_crystal":20,"rune":24}
}
var checks:=0
var bad:=0

func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:
        bad+=1
        printerr("FAIL: ",what)

func _initialize()->void:_run.call_deferred()

func check_prices(ui,p,id:String,mode:String)->void:
    for mat in PRICE[id]:
        var label:Label=ui.get_control("ingredient_count_"+mat)
        check(is_instance_valid(label) and label.text=="%d/%d"%[p.snapshot().resources[mat],PRICE[id][mat]],mode+" exact price "+id+" "+mat)
        var slot:Control=ui.get_control("ingredient_"+mat)
        check(is_instance_valid(slot) and slot.tooltip_text.ends_with(": %d / %d"%[p.snapshot().resources[mat],PRICE[id][mat]]),mode+" truthful tooltip "+id+" "+mat)
    var button:Button=ui.get_control("craft_action")
    check(is_instance_valid(button) and button.disabled==not p.can_craft(id),mode+" actual affordability state "+id)

func finish_depth(p,depth:int)->bool:
    var run:Dictionary=p.begin_run()
    return not run.is_empty() and p.finish_run(depth,false,run.token)

# Godot's JSON parser represents every number as float; normalization restores
# integer save fields. Compare values, not the parser's temporary numeric tags.
func same_value(a:Variant,b:Variant)->bool:
    if a is Dictionary and b is Dictionary:
        if a.size()!=b.size():return false
        for key in a:
            if not b.has(key) or not same_value(a[key],b[key]):return false
        return true
    if a is Array and b is Array:
        if a.size()!=b.size():return false
        for i in a.size():
            if not same_value(a[i],b[i]):return false
        return true
    if (typeof(a)==TYPE_INT or typeof(a)==TYPE_FLOAT) and (typeof(b)==TYPE_INT or typeof(b)==TYPE_FLOAT):
        return a==b
    return typeof(a)==typeof(b) and a==b

func check_old_qa_profiles(p)->void:
    # Optional explicit, authorized historical QA traces (never user saves).
    for path in OS.get_cmdline_user_args():
        var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
        check(raw is Dictionary,"historical trace JSON")
        if not raw is Dictionary:continue
        for report in raw.get("reports",[]):
            for name in ["void_craft_profile","void_max_profile","legendary_craft_profile","final_profile"]:
                var before:Dictionary=report[name]
                var normalized:Dictionary=p._normalize(before)
                check(not normalized.is_empty() and normalized.version==18 and normalized.advanced_goals==p.Advanced.fresh_profile() and same_value(normalized.resources,before.resources) and same_value(normalized.tools,before.tools) and same_value(normalized.base_levels,before.base_levels) and normalized.worlds==before.worlds,"existing v17 stocks/ranks/base/worlds unchanged "+name)

func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    root.size=Vector2i(880,1787)
    var p:=P.new("")
    check(P.VERSION==18,"only approved goals profile schema v18")
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    var scene_path:String=ui.R20_SCENE
    var exact_scene:Texture2D=ui._texture(scene_path)
    check(exact_scene!=null,"native reference resource loaded")
    F.max_existing(p,"wood")
    for i in range(1,ORDER.size()):
        var id:String=ORDER[i]
        var pred:String=ORDER[i-1]
        var price:Dictionary=PRICE[id]
        for mat in p._state.resources:p._state.resources[mat]=0
        p._state.resources.amethyst_ore=17 # unrelated sentinel stock
        for mat in price:p._state.resources[mat]=price[mat]
        check(not p._normalize(p.snapshot()).is_empty(),"valid isolated before craft "+id)
        check(p.get_tool_defs()[id].recipe==price,"model exact recipe "+id)
        check(p.can_craft(id),"exact funds eligible "+id)
        ui.configure(p,{},{"tab":"craft","tool":id})
        check_prices(ui,p,id,"reference")
        ui._textures[scene_path]=null
        ui.refresh()
        check_prices(ui,p,id,"fallback")
        ui._textures[scene_path]=exact_scene
        ui.refresh()
        for kind in ["durability","efficiency","mastery"]:
            p._state.tools[pred][kind+"_rank"]=5
            var locked:Dictionary=p.snapshot()
            check(not p.can_craft(id) and not p.craft(id) and p.snapshot()==locked,"predecessor "+kind+" gate "+id)
            p._state.tools[pred][kind+"_rank"]=6
        var world:String=p.get_tool_defs()[id].world
        if world!="ordinary":
            p._state.worlds[world]=false
            var locked:Dictionary=p.snapshot()
            check(not p.can_craft(id) and not p.craft(id) and p.snapshot()==locked,"world gate "+id)
            p._state.worlds[world]=true
        for mat in price:
            p._state.resources[mat]=price[mat]-1
            var before:Dictionary=p.snapshot()
            check(not p.can_craft(id) and not p.craft(id) and p.snapshot()==before,"one missing unit never debits "+id+" "+mat)
            ui.refresh()
            check_prices(ui,p,id,"shortage")
            p._state.resources[mat]=price[mat]
        var before:Dictionary=p.snapshot()
        var success:=p.craft(id)
        check(success,"exact-price craft "+id)
        if not success:break
        var after:Dictionary=p.snapshot()
        var expected_bank:Dictionary=before.resources.duplicate(true)
        for mat in price:expected_bank[mat]-=price[mat]
        check(after.resources==expected_bank and after.tools[id].owned and after.selected_tool==pred,"exact debit and no silent equip "+id)
        check(not p.craft(id) and p.snapshot()==after,"no double craft "+id)
        ui.refresh()
        for mat in price:check(not is_instance_valid(ui.get_control("ingredient_count_"+mat)),"owned price hidden "+id+" "+mat)
        check(p.equip(id),"explicit equip "+id)
        check(p.snapshot().resources==expected_bank,"equip does not charge "+id)
        F.max_existing(p,id)
        if id=="diamond":
            check(p.select_world("ordinary") and finish_depth(p,96) and p.snapshot().worlds.fire,"unchanged Fire world depth gate")
        if id=="fire":
            check(p.select_world("fire") and finish_depth(p,128) and p.snapshot().worlds.void,"unchanged Void world depth gate")
        if id=="void":
            check(p.select_world("void") and finish_depth(p,160),"isolated Void milestone")
            # Populate the approved, valid artifact-complete test fixture to
            # exercise the unchanged hidden legendary craft screen.
            for artifact_id in p.Artifacts.ITEMS:
                var a:Dictionary=p.Artifacts.ITEMS[artifact_id]
                p._state.collection.seen[a.block]=true
                p._state.collection.artifacts[artifact_id]={"attempts":1,"depth":a.min}
            p._state.collection.blocks=maxi(p._state.collection.blocks,100)
            p._state.worlds.temple=true
    check(p.snapshot().tools.legendary.owned,"all nine crafts completed")
    check_old_qa_profiles(p)
    print("Craft price UI, gates, debit and save compatibility ",checks-bad,"/",checks)
    quit(1 if bad else 0)
