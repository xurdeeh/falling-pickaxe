extends SceneTree

# Observe the strings actually submitted by the production CanvasItem draw path;
# call the original renderer, never replace _ability_intro or its logic.
class RecordingFront extends "res://scripts/front.gd":
    var submitted:Array[String]=[]
    func _result_text(text:String,center:Vector2,size:int,max_width:float,tint:Color=CREAM)->void:
        submitted.append(text)
        super._result_text(text,center,size,max_width,tint)

var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var old:Node2D=g.front
    var parent:=old.get_parent()
    old.hide();parent.remove_child(old);old.queue_free()
    var f:=RecordingFront.new()
    f.game=g;g.front=f;parent.add_child(f)
    check(g.mode==g.READY and not g.menu_open,"real Ready scene")
    # Wood's authoritative rank 0/3/6 charges are 45/41/37; test both
    # tutorial and normal Ready plus compact layout using actual draws.
    for i in [0,3,6]:
        g.progression._state.tools.wood.mastery_rank=i
        g.reset_run()
        var expected:int={0:45,3:41,6:37}[i]
        check(g.ability.required()==expected and g.progression.get_ability_charge_required("wood")==expected,"real current threshold rank %d"%i)
        for tutorial in [true,false]:
            g.tutorial_visible=tutorial
            for safe in [Rect2(0,0,480,1040),Rect2(12,65,456,900)]:
                g.mobile.safe_area=safe
                f.submitted.clear();f.queue_redraw()
                await process_frame;await process_frame
                var line:="Разбей киркой %d блоков для заряда"%expected
                var found:Array[String]=f.submitted.filter(func(s):return s.begins_with("Разбей киркой "))
                check(not found.is_empty() and found.all(func(s):return s==line),"actual Ready draw rank %d tutorial=%s safe=%s got=%s"%[i,tutorial,safe,found])
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free()
    await process_frame;OS.delay_msec(150);await process_frame
    print("Ready mastery draw %d/%d"%[checks-failures,checks]);quit(1 if failures else 0)
