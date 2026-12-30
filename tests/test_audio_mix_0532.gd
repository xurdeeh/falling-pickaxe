extends SceneTree
# Deterministic check of the actual audio director in a lightweight parent.
# Drive _process with explicit delta to avoid dependence on headless FPS.
const MineAudio=preload("res://scripts/mine_audio.gd")
class FeedbackStub extends Node:
    signal audio_suspended
    var sound_enabled:=true
    var active:=true
class ProgressStub extends RefCounted:
    var latest_run:Dictionary={}
    var new_artifacts:Array[String]=[]
    var new_badges:=0
    var pending:=false
    func pending_save()->bool:return pending
class Host extends Node:
    const FALLING:=1
    const ENDED:=2
    var mode:=1
    var menu_open:=false
    var manual_paused:=false
    var active_world:="ordinary"
    var feedback:=FeedbackStub.new()
    var progression:=ProgressStub.new()
    func _ready()->void:add_child(feedback)

var checks:=0
var failed:=0
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:
        failed+=1
        printerr("FAIL: ",label)

func _initialize()->void:run.call_deferred()

func run()->void:
    var g:=Host.new()
    root.add_child(g)
    var m=MineAudio.new()
    g.add_child(m)
    m.set_process(false)
    m.startup=0.0
    var world_scores:={"ordinary":-14.0,"fire":-13.0,"void":-14.0,"temple":-14.0,"endless":-13.0}
    var world_rooms:={"ordinary":-10.0,"fire":-21.0,"void":-11.0,"temple":-2.0,"endless":-21.0}
    for world:String in world_scores:
        g.active_world=world
        m._process(1.3)
        m._process(1.3)
        ck(m.music.stream==m.SCORES[world] and m.cave.stream==m.ROOMS[world],"world stream "+world)
        ck(is_equal_approx(m.music.volume_db,world_scores[world]) and is_equal_approx(m.cave.volume_db,world_rooms[world]),"world mix "+world)
    g.active_world="temple"
    m._process(0.6)
    ck(is_equal_approx(m.fading.volume_db,-13.0+linear_to_db(0.5)) and is_equal_approx(m.music.volume_db,-14.0+linear_to_db(0.5)),"separate old/new crossfade gains")
    m._process(1.0)
    m.play_event("charged")
    ck(m.cue.playing and m.cue.stream==m.TRACKS.charged,"ready starts immediately")
    var ready_voice=m.cue
    m.play_event("wood")
    ck(m.cue.playing and m.cue.stream==m.TRACKS.wood,"activation starts immediately")
    ck(ready_voice.playing and ready_voice.stream==m.TRACKS.charged,"ready tail remains uninterrupted")
    m.play_event("charged")
    ck(m.cue.playing and m.cue.stream==m.TRACKS.wood,"ready cannot interrupt cast")
    m._process(0.1)
    ck(is_equal_approx(m.music.volume_db,-17.5) and is_equal_approx(m.cave.volume_db,-5.5),"3.5dB cue duck")
    m.set_mix(0.0,0.0,-100.0)
    ck(not m.cue.playing and not ready_voice.playing,"effects mute stops both voices")
    m._process(0.225)
    ck(is_equal_approx(m.music.volume_db,-15.75),"gradual half release")
    m._process(0.225)
    ck(is_equal_approx(m.music.volume_db,-14.0) and is_equal_approx(m.cave.volume_db,-2.0),"full release")
    m.set_mix(-100.0,-100.0,0.0)
    m._process(0.1)
    ck(m.music.volume_db<=-100.0 and m.cave.volume_db<=-100.0,"zero faders stay mute")
    m.set_mix(0.0,0.0,0.0)
    for speed in [1.0,2.0]:
        Engine.time_scale=speed
        m._process(0.1*speed)
        m.play_event("wood")
        m.play_event("charged")
        ck(m.cue.stream==m.TRACKS.wood and m.cue.playing,"cast priority "+str(speed))
        m._process(0.05*speed)
        ck(is_equal_approx(m.music.volume_db,-15.75),"duck timing "+str(speed))
        m._process(0.05*speed)
        ck(is_equal_approx(m.music.volume_db,-17.5),"duck attack "+str(speed))
        g.manual_paused=true
        m._process(0.01*speed)
        ck(not m.cue.playing and m.music.stream_paused and m.cave.stream_paused,"pause "+str(speed))
        g.manual_paused=false
        m._process(0.1*speed)
        ck(not m.music.stream_paused and not m.cave.stream_paused and is_equal_approx(m.music.volume_db,-14.0),"resume unducked "+str(speed))
    Engine.time_scale=1.0
    for flags:Array in [[true,true,true,"artifact"],[true,false,true,"record"],[false,false,true,"award"],[false,true,false,"artifact"],[false,false,false,""]]:
        g.mode=g.FALLING
        m._process(0.1)
        g.mode=g.ENDED
        g.progression.latest_run={"saved":true,"id":checks,"new_record":flags[0]}
        g.progression.new_artifacts.assign(["one"] if flags[1] else [])
        g.progression.new_badges=int(flags[2])
        m._process(0.01)
        var expect:String=flags[3]
        ck(m.queue==([expect] if not expect.is_empty() else []),"exactly one priority reward "+expect)
        ck(not m.cave.playing,"no room on results")
        Engine.time_scale=2.0
        m._process(0.4)
        ck(not m.cue.playing and m.queue.size()==(0 if expect.is_empty() else 1),"delay wall-clock at x2")
        m._process(0.32)
        ck(m.queue.is_empty() and (not m.cue.playing if expect.is_empty() else m.cue.playing and m.cue.stream==m.TRACKS[expect]),"one reward after delay "+expect)
        m.cue.stop()
        m._process(2.0)
        ck(not m.cue.playing and m.queue.is_empty(),"no result replay")
        Engine.time_scale=1.0
    g.mode=g.FALLING
    m._process(0.1)
    g.mode=g.ENDED
    g.progression.latest_run={"saved":true,"id":checks,"new_record":true}
    m._process(0.01)
    g.feedback.active=false
    g.feedback.audio_suspended.emit()
    m._process(0.5)
    ck(m.queue.is_empty() and m.music.stream_paused and not m.cue.playing,"background clears pending cue")
    g.feedback.active=true
    m._process(1.0)
    ck(not m.cue.playing and not m.music.stream_paused,"no stale cue on resume")
    g.mode=g.FALLING
    m._process(0.1)
    m.play_event("charged")
    m.play_event("wood")
    g.feedback.sound_enabled=false
    g.feedback.audio_suspended.emit()
    m._process(0.1)
    ck(not m.cue.playing and m.music.stream_paused and m.cave.stream_paused,"master mute")
    m.play_event("iron")
    ck(not m.cue.playing,"muted requests ignored")
    g.queue_free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    print("Audio mix 0.5.32 ",checks-failed,"/",checks)
    quit(int(failed>0))
