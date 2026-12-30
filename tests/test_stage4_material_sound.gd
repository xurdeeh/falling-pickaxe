extends SceneTree
# New approved per-material palette, actual game scene and audio pool.
var count:=0
var failures:Array[String]=[]

func _initialize()->void:
    run.call_deferred()

func check(ok:bool,label:String)->void:
    count+=1
    if not ok:
        failures.append(label)
        push_error(label)

func active_file(sfx:Node,name:String,db:float)->bool:
    for i in sfx.voices.size():
        var v:AudioStreamPlayer=sfx.voices[i]
        if sfx.busy_until[i]>sfx.clock and v.stream!=null and v.stream.resource_path.get_file()==name and absf(v.volume_db-db)<0.001:
            return true
    return false

func run()->void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    var sfx:Node=scene.get_node("SoundDirector")
    var mapping:Array[String]=["stone","hard","ore","ore","dirt","tnt","ore","ore","ore","ore","ore","ore","amethyst","dirt","gravel","hard"]
    for k in mapping.size():
        check(scene._impact_kind(k)==mapping[k],"actual material id %d routed to %s"%[k,mapping[k]])
    check(sfx.streams.size()==47,"all 47 approved runtime stems")
    check(ProjectSettings.get_setting("application/config/version")=="0.5.33","new version 0.5.33")
    check(sfx.has_method("request_hit") and sfx.has_method("request_break"),"distinct material hit and break API")
    if not sfx.has_method("request_hit"):
        scene.sfx.stop_all()
        scene.queue_free()
        await process_frame
        quit(1)
        return
    var groups:Array[String]=["stone","dirt","gravel","ore","amethyst","hard"]
    for group in groups:
        sfx.reset()
        check(sfx.request_hit(group) and active_file(sfx,group+"_hit_1.wav",-8.0),"hit 1 actual selected stem "+group)
        sfx.advance(0.5)
        check(sfx.request_hit(group) and active_file(sfx,group+"_hit_2.wav",-8.0),"hit 2 actual alternate "+group)
        sfx.advance(0.5)
        check(sfx.request_hit(group) and active_file(sfx,group+"_hit_3.wav",-8.0),"hit 3 actual alternate "+group)
        sfx.advance(0.5)
        check(sfx.request_hit(group) and active_file(sfx,group+"_hit_4.wav",-8.0),"hit 4 actual alternate "+group)
        sfx.advance(0.5)
        check(sfx.request_break(group) and active_file(sfx,group+"_break.wav",-6.0),"actual distinct destruction stem "+group)
        sfx.advance(0.5)
        check(sfx.request_break(group) and active_file(sfx,group+"_break_2.wav",-6.0),"break 2 actual alternate "+group)
        sfx.advance(0.5)
        check(sfx.request_break(group) and active_file(sfx,group+"_break_3.wav",-6.0),"break 3 actual alternate "+group)
        sfx.reset()
        check(sfx.request_hit(group) and sfx.request_break(group) and sfx.active_voices()==1 and active_file(sfx,group+"_break.wav",-6.0),"immediate fatal break replaces held hit "+group)
    sfx.reset()
    var pitches:=[1.0,1.045,0.97,1.025,0.985]
    for i in pitches.size():
        check(sfx.request_hit("stone"),"pitched ordinary hit dispatch "+str(i))
        var voice:AudioStreamPlayer=sfx.voices[sfx.last_slot]
        check(is_equal_approx(voice.pitch_scale,pitches[i]) and absf(sfx.busy_until[sfx.last_slot]-sfx.clock-voice.stream.get_length()/voice.pitch_scale)<0.00001,"pitch-adjusted voice lease "+str(i))
        sfx.advance(0.5)
    sfx.reset()
    check(not sfx.request_hit("tnt") and sfx.requests.is_empty() and sfx.active_voices()==0,"TNT hit silent: no rejected original palette taps")
    check(sfx.request_break("tnt") and active_file(sfx,"tnt_break.wav",-5.0),"TNT approved C only")
    check(not sfx.request_break("tnt") and sfx.play_count==1 and sfx.rate_dropped==1,"TNT repeat gate prevents overlapping boom")
    sfx.reset()
    for i in range(4):
        if i>0:sfx.advance(.081)
        sfx.request_break("hard")
    check(sfx.active_voices()==4,"all four normal destruction voices occupied")
    check(sfx.request_break("tnt") and sfx.priority.has(2) and active_file(sfx,"tnt_break.wav",-5.0) and sfx.active_voices()==4,"approved TNT C preempts lower break without fifth voice")
    check(sfx.request("break") and sfx.priority.has(3) and active_file(sfx,"break.wav",-5.0) and sfx.active_voices()==4,"tool snap priority preserved")
    for k in mapping.size():
        scene.reset_run()
        var cell:=Vector2i(-100,-100)
        for c:Vector2i in scene.tiles:
            if scene.tiles[c]==k:
                cell=c
                break
        check(scene.tiles.has(cell),"sample has material %d"%k)
        if not scene.tiles.has(cell):continue
        var n:int=scene.break_cluster(cell)
        var group:=mapping[k]
        check(n>0 and sfx.requests.size()==1 and sfx.requests.get(group+"_break",0)==1 and sfx.play_count==1 and active_file(sfx,group+"_break.wav",-5.0 if group=="tnt" else -6.0),"real block destroys with one corresponding break, no fabricated hit "+str(k))
        scene.break_cluster(cell)
        check(sfx.play_count==1 and sfx.requests.size()==1,"duplicate removed contact silent "+str(k))
    scene.reset_run()
    scene.drop()
    for i in range(420):await physics_frame
    var hits:=0
    var breaks:=0
    for key in sfx.requests:
        if key.ends_with("_hit"):hits+=sfx.requests[key]
        elif key.ends_with("_break"):breaks+=sfx.requests[key]
    check(scene.contact_count>0 and breaks>0 and hits>0,"actual falling run uses accepted partial hits and fatal break events")
    check(sfx.active_voices()<=4 and sfx.max_active<=4,"real run cap4")
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    if failures.is_empty():print("PASS ",count," material phase checks")
    else:print("FAIL ",failures)
    quit(0 if failures.is_empty() else 1)
