extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
class DensityFixture extends "res://scripts/workshop.gd":
    func _display_density()->float:return 2.0

var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func _initialize()->void:call_deferred("_main")
func mine_geometry(ui:Control,tag:String)->void:
    var pair:TextureRect=ui.get_control("mine_icon_pair")
    var label:Label=ui.get_control("mine_label")
    var play:Button=ui.get_control("play")
    check(pair.position==Vector2(176,1628) and pair.size==Vector2(99,75) and label.position.x+label.size.x*.5==524.5,"approved centered Mine group "+tag)
    var font:=label.get_theme_font("font")
    var width:=font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
    var content_center:=(pair.position.x+label.position.x+label.size.x*.5+width*.5)*.5
    check(absf(content_center-play.get_rect().get_center().x)<=5.0 and pair.position.x+pair.size.x<label.position.x+label.size.x*.5-width*.5,"Mine icon plus label ink horizontally centered without overlap "+tag+" center="+str(content_center))
    check(play.get_rect()==Rect2(79,1586,720,161) and pair.mouse_filter==Control.MOUSE_FILTER_IGNORE and label.mouse_filter==Control.MOUSE_FILTER_IGNORE,"same native Mine hit target and inert decoration "+tag)
func _main()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(880,1787)
    var model=load("res://scripts/progression.gd").new("")
    model._state=Fixtures.historical_all(model)
    var raw_ids:Array=model.snapshot().resources.keys()
    var expected_ids:=raw_ids.duplicate()
    expected_ids.erase("tnt")
    for id in expected_ids:model._state.resources[id]=42
    # Deliberately retain real legacy TNT stock; it must never become a visible slot.
    model._state.resources.tnt=37
    # The art/geometry matrix covers genuinely reachable, owned tools. Do not select hidden
    # Legendary on the legacy rank-zero fixture: reveal requires 9 artifacts and max Void.
    var reveal_profile:Dictionary=model.snapshot()
    reveal_profile.tools.void.durability_rank=6
    reveal_profile.tools.void.efficiency_rank=6
    reveal_profile.tools.void.mastery_rank=6
    for artifact_id in model.Artifacts.ITEMS:
        var artifact:Dictionary=model.Artifacts.ITEMS[artifact_id]
        reveal_profile.collection.seen[artifact.block]=true
        reveal_profile.collection.artifacts[artifact_id]={"attempts":1,"depth":artifact.min}
    reveal_profile.collection.blocks=maxi(100,int(reveal_profile.collection.blocks))
    check(model._commit(reveal_profile) and model.snapshot().worlds.temple,"legitimate synthetic reveal fixture: real validated Temple + max Void")
    check(model.can_craft("legendary") and model.craft("legendary") and model.snapshot().tools.legendary.owned,"actually craft the tenth material using the funded inventory")
    check(raw_ids.size()==51 and raw_ids.slice(43)==["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"] and raw_ids.slice(0,43).has("tnt") and model.get_resource_defs().keys()==expected_ids,"original 43 entries incl legacy TNT; 8 Temple entries appended to the exact visible order")
    var ui=load("res://scripts/workshop.gd").new()
    root.add_child(ui)
    await process_frame
    ui.set_safe_area(Rect2(0,0,880,1787))
    ui.configure(model)
    for id in ["craft","upgrades","worlds"]:
        ui.get_control("tab_"+id).pressed.emit()
        mine_geometry(ui,"wide "+id)
    ui.get_control("tab_craft").pressed.emit()
    var patch_hashes:Dictionary={}
    for id in model.get_tool_defs():
        check(model.equip(id),"production equip accepts every actually owned tool "+id)
        ui.refresh()
        var hero:Control=ui.get_control("hero")
        check(hero.tool_id==id and hero.source_texture.resource_path==model.get_tool_defs()[id].texture and ui.get_node("SafeCanvas").size==Vector2(880,1787),"literal exact actual equipped "+id)
        if id=="iron":check(hero.material_texture==null,"iron raw identity")
        else:
            check(hero.material_rect==Rect2(300,255,307,210) and hero.material_texture!=null,"actual patch "+id)
            if hero.material_texture:patch_hashes[hero.material_texture.get_image().get_data().hex_encode().sha256_text()]=true
        ui._select_tool(id)
        var icon:TextureRect=ui.get_control("tool_icon_"+id)
        check(icon.texture.resource_path=="res://assets/workshop_tool_glyphs/"+id+".png" and icon.get_meta("source_texture").resource_path==model.get_tool_defs()[id].texture,"actual equipped tool graphical ID "+id)
    check(patch_hashes.size()==9,"eight original distinct patches plus distinct Legendary material")
    check(ui._reference_materials.cached_count()==9,"nine cached material outputs")
    var seen:Dictionary={}
    var alpha:=PackedByteArray()
    check(ui._inventory_keys()==expected_ids and not ui._inventory_keys().has("tnt"),"all actual visible inventory IDs, no hidden legacy TNT")
    for page in range(4):
        ui.page=page
        ui.refresh()
        var keys:Array=ui._inventory_keys()
        var label:Label=ui.get_control("inventory_page_label")
        check(label!=null and label.text=="%d/4"%[page+1] and ui.page==page,"actual visible pager %d/4"%(page+1))
        for i in range(14):
            if page*14+i>=keys.size():continue
            var id:String=keys[page*14+i]
            var cube:Control
            for child in ui.get_control("inventory_slot_"+str(i)).get_children():
                if "display_texture" in child:cube=child
            check(cube!=null and cube.size==Vector2(57,57) and cube.display_texture.resource_path=="res://assets/collection_glyphs/small/"+id+".png" and cube.tex.resource_path==model.get_resource_defs()[id].texture,"all actual stock UI key "+id)
            var raw:PackedByteArray=cube.display_texture.get_image().get_data()
            var mask:=PackedByteArray()
            for k in range(3,raw.size(),4):mask.append(raw[k])
            if alpha.is_empty():alpha=mask
            check(alpha==mask,"uniform alpha "+id)
            seen[id]=true
    check(seen.size()==50 and not seen.has("tnt") and seen.keys()==expected_ids and seen.keys().slice(42)==["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"],"all original 42 and eight Temple items visible, four actual pages")
    check(ui.get_control("inventory_next").disabled and model.snapshot().resources.tnt==37,"last page clamps and hidden legacy TNT remains unchanged")
    var legacy_only=load("res://scripts/progression.gd").new("")
    legacy_only._state.resources.tnt=9
    ui.configure(legacy_only)
    check(ui._inventory_keys().is_empty() and ui.get_control("inventory_next")==null and legacy_only.snapshot().resources.tnt==9,"legacy TNT-only stock renders empty, no pager or data loss")
    ui.configure(model)
    var before:Dictionary=model.snapshot()
    ui.get_control("tab_worlds").pressed.emit()
    check(ui.get_control("hero")==null and ui.get_node("SafeCanvas").size==Vector2(880,1787),"world never displays hero")
    ui.get_control("tab_upgrades").pressed.emit()
    check(ui.get_control("hero").tool_id==model._state.selected_tool and model.snapshot()==before,"tab switching preserves real equipped material and state")
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.size=Vector2i(320,694)
    await process_frame
    ui.set_safe_area(Rect2(0,0,480,1040))
    check(ui._reference_compact,"actual scaled Android 320px root compact pager")
    for id in ["craft","upgrades","worlds"]:
        ui.get_control("tab_"+id).pressed.emit()
        mine_geometry(ui,"compact "+id)
    ui.get_control("tab_upgrades").pressed.emit()
    for key in ["inventory_prev","inventory_next"]:
        var hit:Control=ui.get_control(key)
        check(hit.size==Vector2(132,132) and not hit.get_global_rect().intersects(ui.get_control("inventory_slot_0").get_global_rect()),"Android compact safe geometry "+key)
    root.size=Vector2i(480,1040)
    await process_frame
    ui.set_safe_area(Rect2(24,60,432,920))
    check(ui.layout_inside_safe_area(),"real portrait inset controls fit")
    # Physical Android root size can change while its authored logical
    # viewport stays fixed; open workshop must adapt with no tab rebuild.
    root.size=Vector2i(720,1560)
    await process_frame
    ui.set_safe_area(Rect2(0,0,480,1040))
    check(not ui._reference_compact,"wide visible reference initially normal")
    var old_page:int=ui.page
    var old_tab:String=ui.active_tab
    var old_state:Dictionary=model.snapshot()
    var position:Vector2=ui.get_control("tab_craft").get_global_rect().get_center()
    var hold:=InputEventScreenTouch.new()
    hold.index=0; hold.position=position; hold.pressed=true
    ui._input(hold)
    root.size=Vector2i(320,694)
    await process_frame
    await process_frame
    check(ui._reference_compact,"live wide→320 automatic compact with same viewport")
    ui.set_safe_area(Rect2(0,0,480,1040))
    check(ui._reference_compact and ui.get_control("inventory_next").size==Vector2(132,132),"same logical safe area detects compact transition")
    var second:=InputEventScreenTouch.new()
    second.index=1; second.position=ui.get_control("tab_craft").get_global_rect().get_center(); second.pressed=true
    ui._input(second);second.pressed=false;ui._input(second)
    hold.pressed=false;ui._input(hold)
    check(ui.page==old_page and ui.active_tab==old_tab and model.snapshot()==old_state,"held contacts quarantined across physical resize")
    root.size=Vector2i(720,1560)
    await process_frame
    await process_frame
    check(not ui._reference_compact,"live 320→wide automatically restores normal reference")
    ui.set_safe_area(Rect2(0,0,480,1040))
    check(not ui._reference_compact and ui.get_control("inventory_next").size==Vector2(115,113),"same logical safe area returns normal pager")
    position=ui.get_control("tab_craft").get_global_rect().get_center()
    hold.position=position;hold.pressed=true;ui._input(hold);hold.pressed=false;ui._input(hold)
    check(ui.active_tab=="craft" and model.snapshot()==old_state,"fresh tap after release still works")
    hold.position=ui.get_control("tab_upgrades").get_global_rect().get_center()
    hold.pressed=true;ui._input(hold)
    ui.set_safe_area(Rect2(0,0,480,1040))
    hold.pressed=false;ui._input(hold)
    check(ui.active_tab=="upgrades" and model.snapshot()==old_state,"unchanged logical safe area and density do not cancel valid touch")
    ui.queue_free()
    await process_frame
    root.size=Vector2i(640,1388)
    await process_frame
    var dense:=DensityFixture.new()
    root.add_child(dense)
    await process_frame
    dense.set_safe_area(Rect2(0,30,480,980))
    dense.configure(model)
    check(dense._reference_compact,"R22 high density 640px @2x effective 320dp compact pager")
    for key in ["inventory_prev","inventory_next"]:
        var hit:Button=dense.get_control(key)
        var dp:=hit.get_global_rect().size*Vector2(root.size)/dense.get_viewport_rect().size/2.0
        check(dp.x>=47.99 and dp.y>=47.99,"R22 48dp high density actual pager "+key)
    print("R22 full literal reference coverage %d/%d"%[total-failed,total])
    quit(1 if failed>0 else 0)
