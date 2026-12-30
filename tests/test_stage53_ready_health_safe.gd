extends SceneTree
const Layout=preload("res://scripts/mobile_layout.gd")
const Face=preload("res://assets/DejaVuSans-Bold.ttf")
var checks:=0
var passed:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if ok:passed+=1
    else:print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func bounds(origin:Vector2,w:float,fs:int)->Rect2:
    var top:=maxf(23,Face.get_ascent(fs)+4)
    var bottom:=maxf(2,Face.get_descent(fs)+4)
    return Rect2(origin-Vector2(4,top),Vector2(w+38,top+bottom))
func origin(g:Node,p:Vector2,w:float,fs:int,safe:Rect2)->Vector2:
    if g.front.has_method("health_display_origin"):return g.front.health_display_origin(p,w,fs,safe)
    return Layout.health_origin(p,w,safe)
func run()->void:
    var g:Node=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
    var pos:Vector2=g.pick.position-Vector2(0,roundf(g.camera_y));var visible:Rect2=g.pick_face.visible_rect()
    var sprite:=Rect2(pos+visible.position,visible.size)
    var body_id:int=g.pick.get_instance_id();var transform_before:Transform2D=g.pick.transform
    var cases:Array=[Layout.LOGICAL,
        Layout.safe_logical(Rect2(0,0,1080,2400),Rect2(0,128,1080,2200)),
        Rect2(24,60,432,920),Rect2(32,96,416,864),
        Layout.safe_logical(Rect2(0,0,720,1560),Rect2(18,96,684,1370)),
        Layout.safe_logical(Rect2(0,0,640,1388),Rect2(24,112,592,1180))]
    for safe:Rect2 in cases:
        for label in ["400/400","1200/1200","2088/2088"]:
            g.mode=g.READY;g.progression._profile_notice=""
            var fs:int=g.front._fitting_size(Face,label,26,maxf(1,safe.size.x-48))
            var w:float=Face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
            var old:=Layout.health_origin(pos,w,safe);var new:=origin(g,pos,w,fs,safe);var ink:=bounds(new,w,fs)
            check(not ink.grow(4).intersects(sprite),"READY HP and actual 69px pick bounds separate "+str(safe)+" "+label)
            check(safe.encloses(ink),"READY HP conservative font/heart/outline fully within safe "+str(safe)+" "+label)
            check(not ink.grow(4).intersects(g.front.settings_visual_rect(safe)),"READY HP not on gear "+str(safe)+" "+label)
            if not bounds(old,w,fs).grow(4).intersects(sprite):
                check(old==new,"unoccluded prior READY placement exact "+str(safe))
            if safe!=Layout.LOGICAL:
                g.progression._profile_notice="Восстановлено предыдущее сохранение"
                var warning:Rect2=g.front.profile_notice_rect(safe)
                check(not bounds(origin(g,pos,w,fs,safe),w,fs).grow(4).intersects(warning),"READY HP avoids actual recovery notice "+str(safe))
                g.progression._profile_notice=""
            g.mode=g.FALLING;check(origin(g,pos,w,fs,safe)==old,"FALLING visual placement unchanged")
            g.mode=g.ENDED;check(origin(g,pos,w,fs,safe)==old,"ENDED visual placement unchanged")
    g.mode=g.READY
    check(g.pick.get_instance_id()==body_id and g.pick.transform==transform_before and g.absolute_pick_y()==80.0 and g.depth_m()==0,"physical body/start/depth unchanged by all HUD layout calls")
    print("READY safe-area health: %d/%d"%[passed,checks])
    g.sfx.stop_all();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit(0 if passed==checks else 1)
