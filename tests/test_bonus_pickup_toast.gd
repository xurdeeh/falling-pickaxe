extends SceneTree
# Independent presentation-only regression; no real user profile.
var checked:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checked+=1
    if not ok:
        bad+=1
        print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    const PATH:="res://scripts/bonus_pickup_toast.gd"
    check(ResourceLoader.exists(PATH),"pickup toast script exists")
    if bad>0:
        print("PICKUP TOAST ",checked-bad,"/",checked);quit(1);return
    var script=load(PATH)
    var toast=script.new()
    root.add_child(toast)
    await process_frame
    var safe:=Rect2(0,0,480,1040)
    var pick:=Vector2(444,548)
    var hp:=Rect2(288,462,192,31)
    var reserved:Array[Rect2]=[Rect2(19,20,172,124),Rect2(392,20,72,124),Rect2(125,942,230,64)]
    var tile:=Image.create(128,128,false,Image.FORMAT_RGBA8)
    tile.fill(Color.GREEN)
    var tex:=ImageTexture.create_from_image(tile)
    check(not toast.snapshot().visible and toast.snapshot().remaining==0.0,"initially hidden")
    check(not toast is Control and not toast.is_processing_input() and not toast.is_processing_unhandled_input(),"never participates in touch input")
    toast.set_context(safe,pick,hp,true,reserved)
    toast.show_pickup(tex,"Рост","Размер +20% · +1 цель · 5 сек")
    var first:Dictionary=toast.snapshot()
    check(first.visible and first.title=="Рост" and first.detail=="Размер +20% · +1 цель · 5 сек" and is_equal_approx(first.remaining,2.0),"accepted pickup immediately selects title, exact detail, lifetime")
    var r:Rect2=first.rect
    check(safe.encloses(r) and is_equal_approx(r.get_center().x,safe.get_center().x) and r.size==Vector2(300,70),"approved native rect centered in safe area")
    check(r.get_center().y>=safe.size.y*.32 and r.get_center().y<=safe.size.y*.49,"middle-screen preferred placement")
    check(not r.intersects(hp.grow(5)) and not r.intersects(Rect2(pick-Vector2(64,64),Vector2(128,128))),"HP and enlarged rotating tool never covered")
    for blocker:Rect2 in reserved:check(not r.intersects(blocker),"other HUD blocker avoided")
    check(first.opacity>=0.0 and first.opacity<1.0,"starts in smooth fade")
    toast.advance(.20)
    check(is_equal_approx(toast.snapshot().remaining,1.8) and toast.snapshot().opacity>.99,"advances on real gameplay delta and reaches full opacity")
    toast.show_pickup(tex,"Наковальня","Восстановлено 47 прочности")
    var second:Dictionary=toast.snapshot()
    check(second.title=="Наковальня" and is_equal_approx(second.remaining,2.0) and toast.get_child_count()==0,"latest replaces previous, no stacked cards")
    toast.show_pickup(null,"","")
    check(toast.snapshot().title=="Наковальня","invalid event cannot replace valid card")
    toast.advance(.45)
    var frozen:float=toast.snapshot().remaining
    toast.set_context(safe,pick,hp,false,reserved)
    toast.advance(1.0)
    check(not toast.snapshot().visible and is_equal_approx(toast.snapshot().remaining,frozen),"pause/background hides and freezes countdown")
    toast.set_context(safe,pick,hp,true,reserved)
    check(toast.snapshot().visible and is_equal_approx(toast.snapshot().remaining,frozen),"foreground retains only remaining lifetime")
    toast.advance(frozen-.12)
    var fading:Dictionary=toast.snapshot()
    check(fading.opacity>0 and fading.opacity<1.0,"smooth final fade")
    toast.advance(.24)
    check(not toast.snapshot().visible and toast.snapshot().title.is_empty() and toast.snapshot().remaining==0.0,"expiry clears event")
    toast.show_pickup(tex,"Верстак","Временное усиление")
    toast.clear()
    check(not toast.snapshot().visible and toast.snapshot().title.is_empty() and toast.snapshot().remaining==0.0,"run reset/finish clears")
    var compact:=Rect2(22,70,348,760)
    var blockers:Array[Rect2]=[Rect2(22,70,348,119),Rect2(22,390,348,67),Rect2(87,740,218,58)]
    var alt:Rect2=script.placement(compact,Vector2(201,500),Rect2(110,461,200,30),blockers)
    check(alt.has_area() and compact.encloses(alt) and is_equal_approx(alt.get_center().x,compact.get_center().x),"compact safe inset centered")
    for blocker:Rect2 in blockers:check(not alt.intersects(blocker),"compact safe layout avoids blockers")
    # Four badges can occupy the row immediately above HP in real gameplay.
    var stack_hp:=Rect2(150,439,180,32)
    var stack_badges:=Rect2(147,404,185,28)
    var stack_pick:=Vector2(240,520)
    var stack_rect:Rect2=script.placement(safe,stack_pick,stack_hp,[stack_badges])
    check(stack_rect.has_area() and safe.encloses(stack_rect) and is_equal_approx(stack_rect.get_center().x,240.0),"all four badges retain a centered free toast slot")
    check(not stack_rect.intersects(stack_badges.grow(5)) and not stack_rect.intersects(stack_hp.grow(5)),"toast never overlaps stacked badge row or HP")
    check(not stack_rect.intersects(Rect2(stack_pick-Vector2(64,64),Vector2(128,128))),"stacked badge fallback still preserves enlarged pick")
    var impossible:Rect2=script.placement(compact,Vector2(201,500),Rect2(110,461,200,30),[compact])
    check(not impossible.has_area(),"hide rather than overlap when no free safe slot")
    toast.queue_free();await process_frame
    print("PICKUP TOAST ",checked-bad,"/",checked)
    quit(1 if bad else 0)
