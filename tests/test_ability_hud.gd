extends SceneTree
# Real game + gesture router; RAM-only profile. No Android device is required.
const Layout=preload("res://scripts/mobile_layout.gd")
var checks:=0
var failures:=0
var clock_ms:=200
var g
func check(truth:bool,label:String)->bool:
    checks+=1
    if not truth:
        failures+=1
        print("FAIL ",label)
    return truth
func touch(p:Vector2,down:bool,id:int=0,cancelled:bool=false,delay:int=10)->void:
    clock_ms+=delay
    var e:=InputEventScreenTouch.new()
    e.position=p;e.index=id;e.pressed=down;e.canceled=cancelled
    g.mobile.handle_event(e,clock_ms)
func mouse(p:Vector2,down:bool,cancelled:bool=false)->void:
    clock_ms+=10
    var e:=InputEventMouseButton.new()
    e.position=p;e.global_position=p;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.canceled=cancelled
    g.mobile.handle_event(e,clock_ms)
func charge_to(n:int)->void:
    for i in maxi(0,n-int(g.ability_status().charge)):g.ability.earn_block()
func finish()->void:
    if is_instance_valid(g):
        g.sfx.stop_all();g.feedback.set_active(false);g.queue_free()
    await process_frame;OS.delay_msec(150);await process_frame
    print("Ability HUD/input: %d/%d"%[checks-failures,checks])
    quit(1 if failures else 0)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var f=g.front
    var core:bool=check(f.has_method("ability_visual_rect") and f.has_method("ability_rect") and f.has_method("ability_target"),"centered ability art + safe touch target are present")
    if not core:await finish();return
    var seen:={}
    for id in ["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]:
        var texture:Texture2D=f.ability_icon(id)
        check(texture!=null and texture==f.ability_icon(id) and not seen.has(texture),"distinct cached icon: "+id)
        seen[texture]=true
        if id=="wood":check(texture==preload("res://assets/heart.png"),"approved existing heart asset")
    g.ability.reset("iron")
    g.ability.hits=12
    var iron_detail:String=g.ability_detail()
    check(iron_detail.contains("30%") and iron_detail.ends_with("12"),"Iron guarded wear label formats both literal percent and remaining hits")
    g.ability.reset("wood")
    var normal:Rect2=Layout.LOGICAL
    check(f.ability_visual_rect(normal)==Rect2(125,942,230,64),"approved exact centered wood button")
    var compact:Dictionary=Layout.presentation(Rect2(0,0,640,1136),Rect2(0,32,640,1048),3.0,false)
    for safe in [normal,Rect2(18,65,444,915),Rect2(5,130,470,800),compact.safe,Rect2(55,160,370,700),Rect2(40,70,200,600)]:
        g.mobile.safe_area=safe
        g.mobile.min_hit=compact.min_hit if safe==compact.safe else 72.0
        var vis:Rect2=f.ability_visual_rect(safe)
        var hit:Rect2=f.ability_rect(safe)
        check(vis.has_area() and safe.encloses(hit) and hit.encloses(vis),"visual and enlarged tap target inside "+str(safe))
        check(hit.size.y>=g.mobile.min_hit and not hit.intersects(f.pause_rect(safe)) and not hit.intersects(f.speed_rect(safe)),"reachable without intercepting pause/speed "+str(safe))
        check(is_equal_approx(vis.get_center().x,safe.get_center().x),"visual centered in physical safe area "+str(safe))
        check(""==f.ability_target(vis.get_center()),"READY/tap to start untouched "+str(safe))
    g.mobile.safe_area=normal;g.mobile.min_hit=72.0
    var center:Vector2=f.ability_visual_rect(normal).get_center()
    if not check(g.has_method("ability_status") and g.has_method("activate_ability"),"live gameplay owns ability state & activation"):await finish();return
    g.drop()
    if not check(g.mode==g.FALLING and g.progression.active(),"real first run starts"):await finish();return
    g.set_physics_process(false);g.pick.freeze=true
    var need:=int(g.ability_status().required)
    if not check(need>1,"real charging threshold"):await finish();return
    g._set_health_units(g._health_units()-16000)
    check(g.tap_target(center)=="blocked","charging target cannot act as generic play or activation")
    var hp:int=g._health_units()
    charge_to(need-1);touch(center,true);charge_to(need);touch(center,false)
    check(g.ability_status().ready and g.tap_target(center)=="ability" and hp==g._health_units(),"charging down and ready up never fires")
    touch(center,true);touch(center,false,0,true)
    mouse(center,true);mouse(center,false,true)
    touch(center,true);touch(center,true,1);touch(center,false,1);touch(center,false)
    touch(center,true);touch(center,false,0,false,700)
    touch(center,true);g.mobile._on_window_size_changed();touch(center,false)
    touch(center,true);touch(center+Vector2(35,0),false)
    check(hp==g._health_units() and g.ability_status().ready,"cancel, multitouch, held, resize and drag are inert")
    touch(center,true);g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN);touch(center,false)
    check(g.manual_paused and paused and not g.mobile.resume_required and ""==f.ability_target(center),"focus loss enters ordinary pause and does not commit held gesture")
    touch(center,true);touch(center,false)
    check(paused and hp==g._health_units() and g.ability_status().ready,"hidden ability tap neither resumes nor activates")
    var resume:Vector2=f.pause_action_rect("continue",normal).get_center()
    touch(resume,true);touch(resume,false)
    check(not g.manual_paused and not paused and hp==g._health_units() and g.ability_status().ready,"Continue resumes only, never activates")
    touch(center,true);g.pause_run();touch(center,false)
    check(g.manual_paused and ""==f.ability_target(center),"pause hiding ability invalidates held release")
    g.open_settings();check(""==f.ability_target(center),"settings hides button")
    g.close_settings();g.resume_run()
    g._set_health_units(g.max_durability*1000)
    check(g.ability_status().ready and not g.ability_status().usable and g.tap_target(center)=="blocked","full health does not offer misleading activation")
    g._set_health_units(hp)
    mouse(center,true);mouse(center,false)
    check(int(g.ability_status().charge)==0 and g._health_units()>hp,"fresh ready tap activates exactly once")
    var healed:int=g._health_units();touch(center,true);touch(center,false)
    check(g._health_units()==healed,"immediate second tap cannot reuse ability")
    g.pause_run();g.request_end_run();g.confirm_end_run()
    check(g.mode==g.ENDED and ""==f.ability_target(center),"results keep their own targets")
    await finish()
