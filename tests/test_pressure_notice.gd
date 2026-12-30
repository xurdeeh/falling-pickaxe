extends SceneTree
# Focused native contract. Synthetic isolated profile/high-water boundary cases only.
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func percent(g)->int:return int(g.call("pressure_notice_percent")) if g.has_method("pressure_notice_percent") else 0
func left(g)->float:return float(g.get("_pressure_notice_left")) if g.has_method("pressure_notice_percent") else 0.0
func band(g)->int:return int(g.get("_pressure_notice_band")) if g.has_method("pressure_notice_percent") else 0
func advance(g,dt:float)->void:
    if g.has_method("_advance_pressure_notice"):g.call("_advance_pressure_notice",dt)
func depth(g,m:int)->void:g.deepest_y=(g.RunLayout.SURFACE_ROW+m)*g.CELL
func alpha(g)->float:return float(g.call("pressure_notice_alpha")) if g.has_method("pressure_notice_alpha") else 0.0
func pulse(g)->float:return float(g.call("pressure_notice_scale")) if g.has_method("pressure_notice_scale") else 1.0
func _resume_tap(g)->void:
    var down:=InputEventScreenTouch.new();down.index=0;down.position=g.front.pause_action_rect("continue",g.mobile.safe_area).get_center();down.pressed=true
    g.mobile.handle_event(down,1000)
    var up:=InputEventScreenTouch.new();up.index=0;up.position=down.position;up.pressed=false
    g.mobile.handle_event(up,1080)
func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await physics_frame
    var p=g.progression
    var raw=JSON.parse_string(FileAccess.get_file_as_string("res://tests/bottomless-v11-crafted.json"))
    var profile:Dictionary=p._normalize(raw)
    profile.seed_salt="0123456789abcdef0123456789abcdef";profile.selected_tool="legendary";profile.selected_world="ordinary"
    p._state=profile;g.reset_run()
    ck(g.menu_endless(),"real dedicated endless entry")
    ck(percent(g)==0,"READY never shows wear notice")
    ck(g.has_method("_advance_pressure_notice") and g.has_method("pressure_notice_alpha") and g.has_method("pressure_notice_scale"),"real native notice controller exists")
    ck(g.front.has_method("pressure_notice_rect"),"native G2 layout exists")
    g.drop();ck(g.mode==g.FALLING,"real drop")
    # The display reads the identical high-water pressure as actual wear.
    g.run_resistance=0.0;g.wear_percent_remainder=0
    for m in [0,63,64,127,128,191,192,255,256,319,320,321,1000]:
        depth(g,m);advance(g,0.0)
        var expected:int=6*mini(5,m/64)
        ck(g._net_wear(1000)==1000+10*expected,"unchanged cumulative wear at "+str(m))
        ck(percent(g)==expected,"notice exact cumulative value at "+str(m))
        ck(band(g)==expected/6,"high-water band at "+str(m))
    ck(is_equal_approx(left(g),2.0) and alpha(g)>0.99 and pulse(g)>1.0,"visible immediate threshold with brief pulse")
    # Capped repeated depth must not restart. Actual durations 120 ticks at x1.
    for i in 119:advance(g,1.0/60.0)
    ck(percent(g)==30 and left(g)>0.0 and alpha(g)<0.2,"still visible on final unpaused tick and fading")
    advance(g,1.0/60.0);ck(percent(g)==0 and left(g)==0.0,"exactly two x1 UI seconds")
    depth(g,2000);advance(g,0.0);ck(percent(g)==0 and band(g)==5,"no repeated notice at capped depth")
    var saved_offset:int=g.row_offset;g.row_offset+=256;advance(g,0.0);g.row_offset=saved_offset
    ck(percent(g)==0 and band(g)==5,"origin change never resets high-water notice")
    g._finish(false,"manual");ck(percent(g)==0 and band(g)==0 and left(g)==0.0,"terminal state clears presentation")
    g.reset_run();ck(percent(g)==0 and band(g)==0,"retry READY clear")
    g.drop();depth(g,64);advance(g,0.0);ck(percent(g)==6 and left(g)>1.99,"next run triggers first threshold again")
    advance(g,0.3);var rem:=left(g)
    ck(g.pause_run(),"actual manual pause")
    advance(g,100.0);ck(percent(g)==0 and is_equal_approx(left(g),rem),"hidden and timer frozen during pause")
    ck(g.resume_run() and percent(g)==6,"fresh resume retains remaining notice")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    advance(g,100.0);ck(percent(g)==0 and is_equal_approx(left(g),rem),"focus lost hides/freezes")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    ck(percent(g)==0 and g.manual_paused and paused and not g.mobile.resume_required,"focus alone cannot redisplay")
    _resume_tap(g);ck(not g.manual_paused and not paused and not g.mobile.resume_required and percent(g)==6 and is_equal_approx(left(g),rem),"explicit resume restores remaining")
    advance(g,2.0);ck(percent(g)==0,"fade completes normally")
    depth(g,256);advance(g,0.0);ck(percent(g)==24 and band(g)==4 and left(g)>1.99,"skipped multiple thresholds coalesce to current cumulative value")
    advance(g,2.0);advance(g,0.0);ck(percent(g)==0,"skipped thresholds not queued/repeated")
    g.cycle_speed();g.cycle_speed();ck(g.speed_index==2,"real accelerated mode")
    depth(g,320);advance(g,0.0);ck(percent(g)==30,"final threshold at x2")
    for i in 239:advance(g,1.0/60.0)
    ck(percent(g)==30 and left(g)>0.0,"239 real accelerated ticks remain visible")
    advance(g,1.0/60.0);ck(percent(g)==0 and left(g)==0.0,"240 ticks still two unpaused wall seconds at x2")
    # Current depth is authoritative high-water, not an instantaneous bounce.
    g.pick.position.y=3000;advance(g,0.0);ck(band(g)==5 and percent(g)==0,"bounce below band cannot retrigger")
    g._finish(false,"manual");g.reset_run()
    # Actual layout API checks safe bounds and avoids pick/HP and original HUD.
    if g.front.has_method("pressure_notice_rect"):
        var f=g.front
        for safe:Rect2 in [Rect2(0,0,480,1040),Rect2(20,40,440,960),Rect2(80,24,320,970)]:
            var card:Rect2=f.depth_layout(safe,128,0).card
            var controls:Rect2=f.pause_visual_rect(safe).merge(f.speed_visual_rect(safe))
            for pct:int in [6,12,18,24,30]:
                var hp:=Rect2(safe.get_center()-Vector2(100,30),Vector2(200,40))
                var pos:=safe.get_center()+Vector2(0,40)
                var rect:Rect2=f.call("pressure_notice_rect",safe,card,controls,hp,pos,pct,1.07)
                ck(rect.has_area() and safe.encloses(rect) and not rect.intersects(card) and not rect.intersects(controls) and not rect.intersects(hp),"safe G2 placement "+str(safe.size)+" "+str(pct))
                var close_hp:=Rect2(safe.get_center().x-100,card.end.y+8,200,40)
                var close_pos:=Vector2(safe.get_center().x,card.end.y+60)
                var fallback:Rect2=f.call("pressure_notice_rect",safe,card,controls,close_hp,close_pos,pct,1.07)
                ck(not fallback.has_area() or (safe.encloses(fallback) and not fallback.intersects(close_hp) and not fallback.intersects(Rect2(close_pos-Vector2(50,50),Vector2(100,100)))),"fallback avoids unusual upper pick/HP")
        var normal_safe:=Rect2(0,0,480,1040)
        var normal_card:Rect2=f.depth_layout(normal_safe,128,0).card
        var normal_controls:Rect2=f.pause_visual_rect(normal_safe).merge(f.speed_visual_rect(normal_safe))
        var normal:Rect2=f.call("pressure_notice_rect",normal_safe,normal_card,normal_controls,Rect2(120,468,210,40),Vector2(240,560),12,1.0)
        ck(is_equal_approx(normal.get_center().x,240.0) and is_equal_approx(normal.get_center().y,198.0),"approved G2 native anchor")
        g.record_crossed_at=0.0;g.active_run_seconds=.5
        var record_rect:Rect2=f.call("pressure_notice_rect",normal_safe,normal_card,normal_controls,Rect2(120,468,210,40),Vector2(240,560),12,1.0)
        ck(record_rect.has_area() and record_rect.position.y>normal_card.end.y+30,"actual record flash clearance")
        g.record_crossed_at=-1.0
    ck(g.open_main_menu() and g.menu_play(),"return to normal world")
    g.drop();depth(g,320);advance(g,0.0);g.run_resistance=0.0;g.wear_percent_remainder=0
    ck(g.active_world=="ordinary" and percent(g)==0 and band(g)==0 and g._net_wear(1000)==1000,"ordinary deep run unaffected")
    g._finish(false,"manual")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame
    OS.delay_msec(300)
    await process_frame
    print("Pressure notice G2 ",checks-failures,"/",checks," failures=",failures)
    quit(1 if failures else 0)