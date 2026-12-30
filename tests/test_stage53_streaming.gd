extends SceneTree
var total:=0
var passed:=0
func ck(ok:bool,label:String)->void:
    total+=1
    if ok:passed+=1
    else:push_error(label)
func _initialize()->void:
    call_deferred("run")
func run()->void:
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false
    g.progress_path=""
    root.add_child(g)
    await process_frame
    ck(g.START.y==80 and g.pick.position.y==80,"starts above actual surface")
    ck(g.has_method("depth_m"),"absolute depth helper")
    ck(g.has_method("_sync_window"),"bounded streaming")
    if g.has_method("_sync_window"):
        ck(g.layout!=null and g.loaded_chunks.size()<=8,"active chunks bounded at start")
        ck(g.depth_m()==0,"true surface depth zero")
    g.free()
    await process_frame
    print("Stage53 stream focused: %d/%d"%[passed,total]);quit(0 if passed==total else 1)
