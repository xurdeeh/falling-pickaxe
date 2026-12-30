extends SceneTree
# Diagnostic only: captures actual active player leases during a real fixed
# physics run, no sound recording and no fabricated event requests.
func _initialize()->void:
    run.call_deferred()

func run()->void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    var sfx:Node=scene.get_node("SoundDirector")
    var last_end:Array[float]=[0.0,0.0,0.0,0.0]
    var events:Array=[]
    for tick in range(480):
        if tick==36:scene.press_action()
        await physics_frame
        for slot in sfx.voices.size():
            var until_time:float=sfx.busy_until[slot]
            var voice:AudioStreamPlayer=sfx.voices[slot]
            if until_time>0 and until_time!=last_end[slot] and voice.stream!=null:
                events.append({"slot":slot,"file":voice.stream.resource_path.get_file(),"start":until_time-voice.stream.get_length(),"end":until_time,"gain_db":voice.volume_db,"priority":sfx.priority[slot]})
            last_end[slot]=until_time
    var written:bool=preload("res://tests/artifact_writer.gd").write_json("res://artifacts/material-audio-events-0.5.0.json",{"source":"Actual Godot fixed-step active voice leases; reconstructive mix, not recorded phone","fps":60,"ticks":480,"seconds":8,"events":events})
    print("Actual active playback leases captured:",events.size())
    sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    quit(0 if written else 1)
