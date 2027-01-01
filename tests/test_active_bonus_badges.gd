extends SceneTree
# Approved C active counters only. No user profile and no gameplay simulation change.
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    const PATH:="res://scripts/active_bonus_badges.gd"
    check(ResourceLoader.exists(PATH),"bottom badge layout helper exists")
    if bad>0:
        print("ACTIVE BONUS BADGES ",checks-bad,"/",checks)
        quit(1);return
    var kit=load(PATH)
    var items:Array[Vector2i]=kit.items(300,1.2,4,3,0)
    check(items==[Vector2i(53,5),Vector2i(54,4),Vector2i(56,3)],"active growth/rage/shield order and exact counts")
    check(kit.label(items[0])=="5 с" and kit.label(items[1])=="4 уд." and kit.label(items[2])=="3 уд.","localized labels match approved C")
    check(kit.items(1,1.2,0,0,0)==[Vector2i(53,1)],"growth timer ceilings final partial second")
    check(kit.items(60,1.2,0,0,0)==[Vector2i(53,1)],"growth whole-second boundary")
    check(kit.items(61,1.2,0,0,0)==[Vector2i(53,2)],"growth countdown no skipped second")
    check(kit.items(300,1.0,0,0,0).is_empty(),"delayed collision-safe growth not displayed")
    check(kit.items(0,1.0,0,0,0).is_empty(),"no permanent or zero-state badge")
    var warp:Array[Vector2i]=kit.items(0,1.0,0,0,9)
    check(warp==[Vector2i(55,-1)] and kit.label(warp[0])=="×","preserve honest warp failure transient")
    var safe:=Rect2(0,0,480,1040)
    var ability:=Rect2(125,942,230,64)
    var row:Dictionary=kit.layout(safe,3,ability,ability)
    var r:Rect2=row.rect
    check(safe.encloses(r) and r.size==Vector2(264,38) and r.get_center().x==240.0 and r.end.y==932.0,"three cards nominal C exact size and bottom gap")
    check(row.cards.size()==3 and row.cards[0].size==Vector2(84,38) and row.cards[1].position.x-row.cards[0].end.x==6.0,"individual cards exact preview C dimensions")
    var one:Dictionary=kit.layout(safe,1,ability,ability)
    check(one.rect==Rect2(198,894,84,38),"single badge remains horizontally centered same anchor")
    var wide_hit:=Rect2(95,899,290,122)
    var with_hit:Dictionary=kit.layout(safe,3,ability,wide_hit)
    check(with_hit.rect.has_area() and not with_hit.rect.intersects(wide_hit) and with_hit.rect.end.y<=wide_hit.position.y-6.0,"expanded ability touch envelope reserved")
    var absent:Dictionary=kit.layout(safe,2,Rect2(),Rect2())
    check(absent.rect.has_area() and absent.rect.end.y==1006.0 and absent.rect.get_center().x==240.0,"absent ability anchors to bottom safe margin")
    var blocker:=Rect2(130,865,220,70)
    var moved:Dictionary=kit.layout(safe,3,ability,ability,[blocker])
    check(moved.rect.has_area() and moved.rect.end.y<=blocker.position.y-4.0 and not moved.rect.intersects(blocker),"avoid HP/tool or real other HUD by lifting only as needed")
    var narrow:=Rect2(20,50,300,730)
    var narrow_hit:=Rect2(40,690,260,70)
    var tight:Dictionary=kit.layout(narrow,4,narrow_hit,narrow_hit)
    check(tight.rect.has_area() and narrow.encloses(tight.rect) and tight.rect.get_center().x==narrow.get_center().x and tight.scale<1.0 and not tight.rect.intersects(narrow_hit),"narrow safe inset scales and preserves input")
    for cr:Rect2 in tight.cards:check(narrow.encloses(cr) and not cr.intersects(narrow_hit),"all four compact cards stay inside safe rect")
    var very_narrow:=Rect2(130,80,220,700)
    var wrapped:Dictionary=kit.layout(very_narrow,4,Rect2(),Rect2())
    check(wrapped.rect.has_area() and very_narrow.encloses(wrapped.rect) and wrapped.cards.size()==4 and wrapped.cards[0].position.y<wrapped.cards[2].position.y,"extreme narrow fallback retains legible two-row layout")
    check(not kit.layout(safe,0,ability,ability).rect.has_area(),"zero active effect means no panel")
    check(not kit.layout(safe,3,ability,ability,[safe]).rect.has_area(),"no safe free slot hides instead of overlapping")
    # Actual presentation gate and item snapshot smoke on the production frontend.
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    g.sfx.stop_all()
    g.mobile.focus_lost=false;g.mobile.app_paused=false;g.mobile.resume_required=false
    g.drop()
    g.set_physics_process(false);g.set_process(false);g.pick.freeze=true
    var hp:=Rect2(150,460,180,32)
    var top:=Rect2(19,20,440,124)
    var pos:=Vector2(240,520)
    g.energy.collect(53);g._energy_size=1.2;g.energy.collect(54);g.energy.collect(56)
    var snap:Dictionary=g.front.active_bonus_badges_snapshot(safe,hp,top,pos)
    check(snap.rect.has_area() and snap.items==kit.items(300,1.2,6,6,0) and snap.labels==["5 с","6 уд.","6 уд."],"production frontend uses approved items")
    check(not snap.rect.intersects(g.front.ability_rect(safe)),"production row avoids actual expanded ability hit box")
    g.manual_paused=true
    check(not g.front.active_bonus_badges_snapshot(safe,hp,top,pos).rect.has_area(),"production badge row hidden while paused")
    g.manual_paused=false;g.mobile.app_paused=true
    check(not g.front.active_bonus_badges_snapshot(safe,hp,top,pos).rect.has_area(),"production row hidden in background")
    g.mobile.app_paused=false
    g.mode=g.ENDED
    check(not g.front.active_bonus_badges_snapshot(safe,hp,top,pos).rect.has_area(),"production row hidden on run end")
    g.sfx.stop_all();g.feedback.set_active(false)
    g.queue_free();g=null
    for i in 8:await process_frame
    kit=null
    print("ACTIVE BONUS BADGES ",checks-bad,"/",checks)
    quit(1 if bad else 0)
