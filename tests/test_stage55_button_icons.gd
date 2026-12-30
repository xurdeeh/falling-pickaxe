extends SceneTree
# Native Stage 5.5 O-unified button icon contract; no real user profile.
var total:=0
var failed:=0
func check(ok:bool,msg:String)->void:
    total+=1
    if not ok:
        failed+=1
        push_error(msg)
func _initialize()->void:
    call_deferred("_main")

func verify_group(content:Dictionary,expected_hit:Rect2,safe:Rect2,label:String,texture_path:String,expected_fs:int)->void:
    check(not content.is_empty(),label+": content exists")
    if content.is_empty():return
    var hit:Rect2=content.hit
    var visual:Rect2=content.visual
    var icon:Rect2=content.icon
    var text_rect:Rect2=content.text_rect
    check(hit==expected_hit and minf(hit.size.x,hit.size.y)>=71.9 and safe.encloses(hit),label+": original >=48dp at 320 hit remains safe")
    check(hit.grow(.01).encloses(visual),label+": unchanged painted frame is inside hit (subpixel float tolerance)")
    check(icon.has_area() and minf(icon.size.x,icon.size.y)>16 and visual.encloses(icon),label+": icon has readable compact ink, no clipping")
    check(text_rect.has_area() and visual.encloses(text_rect) and not icon.intersects(text_rect),label+": real font fits separately from icon")
    check(text_rect.position.x-icon.end.x>=6.0 and absf(icon.get_center().y-visual.get_center().y)<.05,label+": icon/text gap and central baseline")
    check(absf((icon.position.x+text_rect.end.x)*.5-visual.get_center().x)<.05,label+": centered icon+text group")
    check(content.caption==label.get_slice("|",0) and content.font_size==expected_fs,label+": approved caption and original font size")
    var tex:Texture2D=content.texture
    check(tex!=null and tex.resource_path==texture_path,label+": exact approved texture, no substitute")
    if tex:
        var src:Rect2=content.source
        check(src.has_area() and Rect2(Vector2.ZERO,tex.get_size()).encloses(src),label+": actual source rect within texture")
        check(absf(src.size.aspect()-icon.size.aspect())<.001,label+": source aspect preserved (no stretched glyph)")

func _main()->void:
    var g:Node=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=""
    root.add_child(g)
    await process_frame
    var f=g.front
    var available:=true
    for method in ["menu_button_content","pause_button_content","confirm_button_content"]:
        check(f.has_method(method),"Approved button icon geometry API "+method)
        if not f.has_method(method):available=false
    if available:
        var gold:="res://assets/workshop_tool_glyphs/gold.png"
        var sign:="res://assets/menu_button_icons/wooden-sign.png"
        var door:="res://assets/menu_button_icons/acacia-door.png"
        # Standard portrait, system-inset tall phone, narrow safe and shorter view.
        var safe_areas:=[Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(24,60,432,920),Rect2(5,130,470,800)]
        for safe:Rect2 in safe_areas:
            var m:Dictionary=f.main_menu_layout(safe)
            var k:=str(safe)
            var menu:Dictionary=f.menu_button_content("play",safe)
            verify_group(menu,f.menu_action_rect("play",safe),safe,"Играть|"+k,gold,maxi(1,floori(49.0*m.fit)))
            check(menu.visual==m.visuals.play,"Menu Play visual unchanged "+k)
            var panel:Rect2=f.pause_panel(safe)
            var pf:=minf(panel.size.x/416.0,panel.size.y/358.0)
            var cont:Dictionary=f.pause_button_content("continue",safe)
            var end:Dictionary=f.pause_button_content("finish",safe)
            verify_group(cont,f.pause_action_rect("continue",safe),safe,"Продолжить|"+k,sign,maxi(1,floori(28*pf)))
            verify_group(end,f.pause_action_rect("finish",safe),safe,"Завершить забег|"+k,door,maxi(1,floori(24*pf)))
            for content:Dictionary in [cont,end]:
                var h:Rect2=content.hit
                check(content.visual==Rect2(h.position+Vector2(0,4),Vector2(h.size.x,h.size.y-8)),"Pause frame unchanged "+k)
            var conf:Rect2=f.confirm_panel(safe)
            var cf:=minf(conf.size.x/412.0,conf.size.y/338.0)
            verify_group(f.confirm_button_content("cancel",safe),f.confirm_action_rect("cancel",safe),safe,"Продолжить|confirm "+k,sign,maxi(1,floori(25*cf)))
            verify_group(f.confirm_button_content("finish",safe),f.confirm_action_rect("finish",safe),safe,"Завершить|confirm "+k,door,maxi(1,floori(24*cf)))
        # Approved exact icon bytes retained, pre-existing gold not re-encoded.
        check(FileAccess.get_sha256(sign)=="0f2c1d2af199ad835736f4c3262288d14abc948445fecb68cdc128dd6181382c","Exact user-approved sign PNG")
        check(FileAccess.get_sha256(door)=="c753e3a8fe0bf74354072abb48185d903c76418751a78504295a4c9fc79d1b9a","Exact user-approved acacia door PNG")
        check(FileAccess.get_sha256(gold)=="b4ac2992dabefa5b133b94d7e013116ebaa869937ddd95b2813c77104588f0cb","Original project gold unchanged")
        check(f.menu_button_content("wrong",safe_areas[0]).is_empty() and f.pause_button_content("wrong",safe_areas[0]).is_empty() and f.confirm_button_content("wrong",safe_areas[0]).is_empty(),"No invented button controls")
        check(f.pause_button_content("settings",safe_areas[0]).texture.resource_path=="res://assets/workshop_ui_glyphs/settings_metal.png","Settings icon unchanged")
        g.progression._version_blocked=true
        check(not f.menu_button_content("play",safe_areas[0]).hit.has_area(),"Blocked profile still has no Play hit")
        g.progression._version_blocked=false
    g.sfx.stop_all()
    g.queue_free()
    await process_frame
    print("Stage 5.5 approved button icons: %d/%d"%[total-failed,total])
    quit(1 if failed>0 else 0)
