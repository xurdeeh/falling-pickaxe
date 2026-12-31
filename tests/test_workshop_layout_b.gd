extends SceneTree
# Production workshop layout: all rank combinations of zero/partial/maximum,
# real model, safe bounds and actions, no save IO.
const Progress=preload("res://scripts/progression.gd")
class PhoneWorkshop extends "res://scripts/workshop.gd":
    var density:=2.0
    func _display_density()->float:return density
var checks:=0
var failed:=0
var w:Control
func check(ok:bool,what:String)->void:
    checks+=1
    if not ok:failed+=1;printerr("FAIL "+what)
func label(key:String)->String:
    var n:Control=w.get_control(key)
    return n.text if n is Label or n is Button else ""
func _initialize()->void:_run.call_deferred()
func fixture()->RefCounted:
    var m=Progress.new("")
    for k in ["wood","stone"]:m._state.tools[k]={"owned":true,"durability_rank":6,"efficiency_rank":6,"mastery_rank":6}
    m._state.tools.copper={"owned":true,"durability_rank":0,"efficiency_rank":0,"mastery_rank":0}
    m._state.selected_tool="copper"
    for mat in m._state.resources:m._state.resources[mat]=620
    return m
# Real pixels, not just controls: the lower outline must remain visible
# from one beveled corner to the other at both normal and compact sizes.
func verify_frame_pixels(native:Vector2i)->void:
    if DisplayServer.get_name()=="headless":return
    for i in 3:
        await process_frame
        await RenderingServer.frame_post_draw
    var im:=root.get_texture().get_image()
    var cap:Control=w.get_control("craft_bottom_trim")
    var rect:=cap.get_global_rect()
    var ratio:=Vector2(im.get_size())/root.get_visible_rect().size
    var bounds:=Rect2(rect.position*ratio,rect.size*ratio)
    var pad:=ceilf(30.0*bounds.size.x/842.0)
    var x0:=ceili(bounds.position.x+pad)
    var x1:=floori(bounds.end.x-pad)
    var y0:=floori(bounds.position.y+bounds.size.y*.50)
    var y1:=mini(im.get_height()-1,ceili(bounds.end.y))
    var best:=0
    var complete_rows:=0
    for y in range(y0,y1+1):
        var bright:=0
        for x in range(x0,x1+1):
            var c:=im.get_pixel(x,y)
            if minf(c.r,minf(c.g,c.b))>=110.0/255.0:bright+=1
        best=maxi(best,bright)
        if bright==x1-x0+1:complete_rows+=1
    check(complete_rows>=1,"native continuous metallic edge "+str(native)+" "+str(best)+"/"+str(x1-x0+1))
    print("FRAME PIXELS ",native," ",best,"/",x1-x0+1," rows=",complete_rows)

func _run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
    for spec in [[938,2032,2.0],[640,1136,2.0],[320,694,1.0]]:
        var native:=Vector2i(spec[0],spec[1]);root.size=native
        await process_frame;await process_frame
        w=PhoneWorkshop.new();w.density=spec[2];w.animate_tabs=false
        root.add_child(w);await process_frame
        w.set_presentation(root.get_visible_rect(),native==Vector2i(640,1136),72.0)
        var m=fixture()
        var kinds:=["durability","efficiency","mastery"]
        var titles:=["Прочность","Эффективность","Мастерство"]
        for d in [0,5,6]:
            for e in [0,5,6]:
                for a in [0,5,6]:
                    var ranks:=[d,e,a]
                    var tag:=str(native)+" "+str(ranks)
                    for i in 3:m._state.tools.copper[kinds[i]+"_rank"]=ranks[i]
                    var before:Dictionary=m.snapshot()
                    w.configure(m,{},{"tab":"craft","tool":"copper"})
                    var panel:Control=w.get_control("craft_panel")
                    check(w.layout_inside_safe_area(),"craft safe "+tag)
                    var frame:Control=w.get_control("craft_bottom_trim")
                    check(is_instance_valid(frame) and frame.mouse_filter==Control.MOUSE_FILTER_IGNORE and panel.get_global_rect().grow(.01).encloses(frame.get_global_rect()) and absf(frame.get_global_rect().end.y-panel.get_global_rect().end.y)<.1,"equipped metallic frame exactly anchored "+tag)
                    var last:=Rect2()
                    for i in 3:
                        var k:String=kinds[i]
                        var name:Control=w.get_control("craft_"+k)
                        var gauge:Control=w.get_control("craft_gauge_"+k)
                        var rank:Control=w.get_control("craft_rank_"+k)
                        var gb:Rect2=gauge.get_global_rect()
                        check(label("craft_"+k)==titles[i] and label("craft_rank_"+k)=="%d/6"%ranks[i] and gauge.rank==ranks[i],"craft precise names/rank "+tag)
                        check(panel.get_global_rect().grow(.5).encloses(gb) and not gb.intersects(name.get_global_rect()) and not gb.intersects(rank.get_global_rect()),"gauge separate "+tag)
                        check(absf(gb.get_center().y-name.get_global_rect().get_center().y)<.7 and absf(gb.get_center().y-rank.get_global_rect().get_center().y)<.7,"three items center aligned "+tag)
                        check(i==0 or last.end.y<gb.position.y,"craft rows separate "+tag);last=gb
                        var inner:=w.get_control("equipped_stats") as Control
                        var content_rect:=inner.get_global_transform() * Rect2(28,28,inner.size.x-56,inner.size.y-56)
                        check(content_rect.encloses(name.get_global_rect()) and content_rect.encloses(gb) and content_rect.encloses(rank.get_global_rect()),"content stays out of decorative bevel "+tag)
                        for z in 6:check(gauge.filled(z)==(z<ranks[i]),"rank fill "+tag)
                    check(is_instance_valid(w.get_control("ability_description")),"approved ability description retained "+tag)
                    w.configure(m,{},{"tab":"upgrades","tool":"copper"})
                    panel=w.get_control("upgrade_panel")
                    check(w.layout_inside_safe_area(),"upgrades safe "+tag)
                    check(not is_instance_valid(w.get_control("craft_bottom_trim")),"no trim on unrelated upgrades "+tag)
                    var allmax:bool=d==6 and e==6 and a==6
                    check(is_instance_valid(w.get_control("max_upgrade_next"))==allmax,"successor only after all ranks max "+tag)
                    var prev:=Rect2()
                    for i in 3:
                        var k:String=kinds[i]
                        var action:Button=w.get_control("upgrade_"+k)
                        var rect:=action.get_global_rect()
                        check(panel.get_global_rect().grow(.5).encloses(rect) and (i==0 or prev.end.y<=rect.position.y+.1),"disjoint actions "+tag);prev=rect
                        if ranks[i]==6:
                            check(action.disabled and action.text=="Максимум" and action.mouse_filter==Control.MOUSE_FILTER_IGNORE and action.focus_mode==Control.FOCUS_NONE,"noninteractive max status "+tag)
                        else:
                            var ratio:=minf(native.x/root.get_visible_rect().size.x,native.y/root.get_visible_rect().size.y)
                            check(action.text=="Улучшить" and rect.size.y*ratio/w.density>=47.5,"actual 48dp active upgrade "+tag)
                            for mat in m.get_upgrade_cost("copper",k):
                                var chip:Control=w.get_control("upgrade_cost_chip_"+k+"_"+mat)
                                check(is_instance_valid(chip) and panel.get_global_rect().grow(.5).encloses(chip.get_global_rect()) and not chip.get_global_rect().intersects(rect),"cost chip safe "+tag)
                    check(m.snapshot()==before,"render does not mutate profile "+tag)
        w.configure(m,{},{"tab":"craft","tool":"copper"})
        await verify_frame_pixels(native)
        m._state.tools.copper.owned=false;m._state.selected_tool="stone"
        w.configure(m,{},{"tab":"upgrades","tool":"copper"})
        check(not is_instance_valid(w.get_control("upgrade_mastery")) and is_instance_valid(w.get_control("locked_upgrade_craft")) and w.layout_inside_safe_area(),"locked only recipe route "+str(native))
        root.remove_child(w);w.free()
    print("Approved workshop B ",checks-failed,"/",checks)
    quit(1 if failed>0 else 0)
