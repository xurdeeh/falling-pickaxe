extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Every late-world block really exists in its authored world and its actual
# destruction goes through the existing four-voice material sound director.
var total:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    total+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var model=load("res://scripts/progression.gd").new("")
    var profile:Dictionary=Fixtures.historical_all(model,1)
    var worlds:Dictionary={"fire":[16,17,18,19,20,21,22,26,27,28,29,30,31,32,33],"void":[23,24,25,34,35,36,37,38,39,40,1,21,41,42]}
    for world in worlds:
        profile.selected_world=world
        var path:="user://material-audio-"+String(world)+".json"
        var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(profile));f.close()
        var s=load("res://game.tscn").instantiate();s.start_in_menu=false;s.progress_path=path
        root.add_child(s);await physics_frame
        check(s.active_world==world,"actual selected world "+world)
        for k in worlds[world]:
            s.reset_run()
            var cell:=Vector2i(-1,-1)
            for c:Vector2i in s.tiles:
                if s.tiles[c]==k:cell=c;break
            check(s.tiles.has(cell),"authored material present "+str(k))
            if not s.tiles.has(cell):continue
            var group:String=s._impact_kind(k)
            var n:int=s.break_cluster(cell)
            check(n==1 and s.sfx.requests.get(group+"_break",0)==1 and s.sfx.play_count==1 and s.sfx.active_voices()==1,"one real selected break stream "+str(k)+" "+group)
            check(s.break_cluster(cell)==0 and s.sfx.play_count==1,"removed material no duplicate audio "+str(k))
        s.sfx.stop_all();s.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage5 actual material audio: %d / %d checks passed"%[total-failures.size(),total]);quit(0 if failures.is_empty() else 1)
