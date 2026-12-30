extends SceneTree
var failed:=0
var checks:=0
func ck(value:bool,label:String):
    checks+=1
    if not value:
        failed+=1
        printerr("FAIL: ",label)
func _initialize():run.call_deferred()
func tap(ui,key:String):
    var at:Vector2=ui.get_control(key).get_global_rect().get_center()
    for down in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.position=at
        event.pressed=down
        ui._input(event)
func run():
    const Pref=preload("res://scripts/feedback_preferences.gd")
    var path:="user://mix-test-%d.json"%Time.get_ticks_usec()
    var file:=FileAccess.open(path,FileAccess.WRITE)
    file.store_string('{"version":1,"sound":true,"vibration":false}')
    file.close()
    var pref=Pref.new(path)
    ck(not pref.snapshot().vibration and pref.levels()==Pref.LEVELS,"old profile")
    ck(not pref.set_level("music",101) and not pref.set_level("other",50),"limits")
    var g=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=path
    root.add_child(g)
    await process_frame
    ck(g.open_settings(),"open")
    var ui=g.settings
    tap(ui,"music_down")
    ck(Pref.new(path).levels().music==90 and not Pref.new(path).snapshot().vibration,"migrate preferences")
    ck(pref.set_enabled("vibration",true) and pref.levels().music==90,"merge from disk")
    for i in 10:tap(ui,"ambience_down")
    ck(g.mine_audio.ambience_db<=-100 and g.sfx.enabled,"mute only room")
    tap(ui,"effects_down")
    ck(is_equal_approx(g.feedback.effects_db,linear_to_db(0.9)) and is_equal_approx(g.sfx.effects_db,g.mine_audio.effects_db),"shared effects")
    tap(ui,"sound")
    tap(ui,"sound")
    ck(g.feedback_preferences.levels()=={"effects":90,"ambience":0,"music":90},"master keeps levels")
    tap(ui,"close")
    g.menu_play()
    g.drop()
    for i in 16:await process_frame
    ck(g.mine_audio.cave.volume_db<=-100 and g.mine_audio.music.volume_db> -80,"room muted during play")
    g.pause_run()
    ck(g.open_settings(),"pause menu")
    for i in 9:tap(ui,"effects_down")
    tap(ui,"ambience_up")
    ck(not g.sfx.enabled and g.feedback.effects_db<=-100 and Pref.new(path).levels().ambience==10,"paused changes persisted")
    tap(ui,"close")
    g.resume_run()
    await process_frame
    g.mine_audio.play_event("wood")
    ck(not g.mine_audio.cue.playing and g.mine_audio.cave.volume_db> -80,"resume with effects off")
    g.sfx.set_enabled(true)
    g.sfx.effects_db=0
    g.sfx.reset()
    Engine.time_scale=2
    g.sfx.request_hit("stone")
    ck(is_equal_approx(g.sfx.voices[g.sfx.last_slot].volume_db,-8.0),"first hit unchanged")
    g.sfx.advance(.12)
    g.sfx.request_hit("stone")
    ck(is_equal_approx(g.sfx.voices[g.sfx.last_slot].volume_db,-11.0),"rapid hit quieter")
    Engine.time_scale=1
    g.queue_free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    print("Audio levels ",checks-failed,"/",checks)
    quit(int(failed>0))
