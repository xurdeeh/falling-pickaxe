extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;printerr("FAIL ",label)
func _initialize()->void:run.call_deferred()
func tap(button:Control)->void:
    var pos:Vector2=button.get_global_transform_with_canvas()*(button.size*0.5)
    for down in [true,false]:
        var e:=InputEventScreenTouch.new();e.position=pos;e.pressed=down;e.index=0
        root.push_input(e,true)
    await process_frame
func arrow_info(ui:Control,tag:String)->void:
    var g:TextureRect=ui.get_control("r20_arrow_tool_next")
    var b:Button=ui.get_control("tool_page")
    print("TOOL ",tag," highlighted=",ui.highlighted_tool," active_tab=",ui.active_tab," compact=",ui._reference_compact," arrow=",g.get_global_rect() if g else Rect2()," local=",g.position if g else Vector2.ZERO," size=",g.size if g else Vector2.ZERO," path=",g.texture.resource_path if g else "NONE"," flip=",g.flip_h if g else false," filter=",g.mouse_filter if g else -1," tool_page=",b.get_global_rect() if b else Rect2()," tooltip=",b.tooltip_text if b else "NONE")
func run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.content_scale_size=Vector2i(880,1787)
    for dim in [Vector2i(880,1787),Vector2i(320,694)]:
        root.size=dim;await process_frame
        var model=load("res://scripts/progression.gd").new("")
        Fixtures.through(model,"iron",true)
        model._state.selected_tool="iron"
        for id in model.get_resource_defs():model._state.resources[id]=20
        model._state.resources.stone=720;model._state.resources.gold_ore=250
        var recipe:Dictionary=model.get_tool_defs().gold.recipe
        for key in recipe:model._state.resources[key]=maxi(int(model._state.resources[key]),int(recipe[key]))
        var ui=load("res://scripts/workshop.gd").new();ui.animate_tabs=false;root.add_child(ui);await process_frame
        ui.set_safe_area(Rect2(Vector2.ZERO,Vector2(dim)));ui.configure(model)
        var baseline:Dictionary=model.snapshot();var events:Array=[];var intents:Array=[]
        ui.ui_feedback.connect(func(kind):events.append(kind));ui.action_requested.connect(func(a,p):intents.append([a,p]))
        await tap(ui.get_control("tool_gold"));arrow_info(ui,"initial "+str(dim))
        var g:TextureRect=ui.get_control("r20_arrow_tool_next");var b:Button=ui.get_control("tool_page")
        ck(ui.highlighted_tool=="gold" and b.tooltip_text=="Кирки 1/2" and not b.disabled and not g.flip_h and g.modulate==Color.WHITE,"first page actual active tool pager and arrow "+str(dim))
        ck(g.texture.resource_path=="res://assets/workshop_r20/glyphs/tool_next.png" and g.mouse_filter==Control.MOUSE_FILTER_IGNORE and b.get_global_rect().encloses(g.get_global_rect()),"arrow source / hit area "+str(dim))
        if dim.x==880:ck(g.get_global_rect()==Rect2(793,476,21,33),"exact ability-card-aware tool arrow rect")
        else:ck(minf(b.get_global_rect().size.x,b.get_global_rect().size.y)>=47.99,"compact pager hit >=48px")
        ck(ui.layout_inside_safe_area(),"tool nav stays inside safe area "+str(dim))
        var p:Button=ui.get_control("inventory_prev");var n:Button=ui.get_control("inventory_next")
        var pg:TextureRect=ui.get_control("r20_arrow_inventory_prev");var ng:TextureRect=ui.get_control("r20_arrow_inventory_next")
        ck(ui.page==0 and p.disabled and not n.disabled and pg.modulate.r<.8 and ng.modulate==Color.WHITE,"first page disabled prev, active next "+str(dim))
        var old_events:=events.size();await tap(p);ck(ui.page==0 and events.size()==old_events,"disabled prev ignores physical tap "+str(dim))
        await tap(ui.get_control("inventory_next"));ck(ui.page==1 and not ui.get_control("inventory_prev").disabled,"actual next moves inventory page "+str(dim))
        var reached:=1
        while reached<16 and not ui.get_control("inventory_next").disabled:
            var prior_page:int=ui.page
            await tap(ui.get_control("inventory_next"))
            if ui.page!=prior_page+1:break
            reached+=1
        n=ui.get_control("inventory_next");ng=ui.get_control("r20_arrow_inventory_next");pg=ui.get_control("r20_arrow_inventory_prev")
        ck(reached<16 and reached>1 and n.disabled and ng.modulate.r<.8 and pg.modulate==Color.WHITE,"last inventory page disables forward truthfully "+str(dim))
        old_events=events.size();var last_page:int=ui.page;await tap(n)
        ck(ui.page==last_page and old_events==events.size(),"disabled next ignores physical tap "+str(dim))
        var returned:=0
        while returned<16 and not ui.get_control("inventory_prev").disabled:
            var prior_page:int=ui.page
            await tap(ui.get_control("inventory_prev"))
            if ui.page!=prior_page-1:break
            returned+=1
        ck(ui.page==0 and returned==last_page and ui.get_control("inventory_prev").disabled,"actual prev across all pages returns first page "+str(dim))
        await tap(ui.get_control("tool_page"));arrow_info(ui,"second "+str(dim))
        g=ui.get_control("r20_arrow_tool_next");b=ui.get_control("tool_page")
        ck(ui.highlighted_tool=="diamond" and b.tooltip_text=="Кирки 2/2" and not b.disabled and g.flip_h and g.modulate==Color.WHITE,"second page real tool preview reversible arrow "+str(dim))
        ck(b.get_global_rect().encloses(g.get_global_rect()),"second arrow in hit plate "+str(dim))
        ck(is_instance_valid(ui.get_control("tool_lock_diamond")),"locked preview remains visibly locked "+str(dim))
        await tap(ui.get_control("tool_page"));arrow_info(ui,"returned "+str(dim))
        g=ui.get_control("r20_arrow_tool_next");b=ui.get_control("tool_page")
        ck(ui.highlighted_tool=="wood" and b.tooltip_text=="Кирки 1/2" and not g.flip_h and not b.disabled,"cycle back on actual tap "+str(dim))
        ck(model.snapshot()==baseline and intents.is_empty(),"navigate/locked preview no craft/equip mutation "+str(dim))
        root.remove_child(ui);ui.free();await process_frame
    print("Tool pager QA ",checks-failed,"/",checks);quit(1 if failed else 0)