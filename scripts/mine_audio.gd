extends Node
# Two quiet loops and a single foreground voice. No simulation RNG or bus changes.
const TRACKS:={
    "charged":preload("res://assets/mine_audio/charged.wav"),
    "wood":preload("res://assets/mine_audio/fx_wood.wav"),
    "stone":preload("res://assets/mine_audio/fx_stone.wav"),
    "copper":preload("res://assets/mine_audio/fx_copper.wav"),
    "iron":preload("res://assets/mine_audio/fx_iron.wav"),
    "gold":preload("res://assets/mine_audio/fx_gold.wav"),
    "diamond":preload("res://assets/mine_audio/fx_diamond.wav"),
    "netherite":preload("res://assets/mine_audio/fx_netherite.wav"),
    "fire":preload("res://assets/mine_audio/fx_fire.wav"),
    "void":preload("res://assets/mine_audio/fx_void.wav"),
    "legendary":preload("res://assets/mine_audio/fx_legendary.wav"),
    "record":preload("res://assets/mine_audio/record.wav"),
    "award":preload("res://assets/mine_audio/award.wav"),
    "artifact":preload("res://assets/mine_audio/artifact.wav")
}
const SCORES:={
    "ordinary":preload("res://assets/mine_audio/ordinary.ogg"),
    "fire":preload("res://assets/mine_audio/fire.ogg"),
    "void":preload("res://assets/mine_audio/void.ogg"),
    "temple":preload("res://assets/mine_audio/temple.ogg"),
    "endless":preload("res://assets/mine_audio/endless.ogg")
}
const ROOMS:={
    "ordinary":preload("res://assets/mine_audio/cave.ogg"),
    "fire":preload("res://assets/mine_audio/lava.ogg"),
    "void":preload("res://assets/mine_audio/space.ogg"),
    "temple":preload("res://assets/mine_audio/water.ogg"),
    "endless":preload("res://assets/mine_audio/abyss.ogg")
}
const MENU_SCORE:=preload("res://assets/mine_audio/score.ogg")
var fading:=AudioStreamPlayer.new()
var blend:=1.0
var music:=AudioStreamPlayer.new()
var cave:=AudioStreamPlayer.new()
var cue:=AudioStreamPlayer.new()
var queue:Array[String]=[]
var result_id:=-1
var delay:=0.0
var startup:=0.15
var music_db:=0.0
var ambience_db:=0.0
var effects_db:=0.0
const CUE_TRIM:={"award":-5.0,"wood":-4.0,"legendary":-2.5,"artifact":-2.0}

func set_mix(score:float,background:float,effects:float)->void:
    music_db=score
    ambience_db=background
    effects_db=effects
    if effects<=-100.0:
        cue.stop()
        queue.clear()

func _ready()->void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    get_parent().feedback.audio_suspended.connect(suspend_audio)
    for voice in [music,fading,cave,cue]:add_child(voice)
    music.stream=MENU_SCORE
    cave.stream=preload("res://assets/mine_audio/cave.ogg")
    music.volume_db=-17
    cave.volume_db=-9
    cue.volume_db=-8

func _audible()->bool:
    var g=get_parent()
    return g.feedback.sound_enabled and g.feedback.active and not get_tree().paused and not g.manual_paused

func play_event(id:String)->void:
    if not _audible() or effects_db<=-100.0:return
    cue.stop()
    cue.volume_db=-8.0+effects_db+float(CUE_TRIM.get(id,0.0))
    cue.stream=TRACKS[id]
    cue.play()

func suspend_audio()->void:
    fading.stream_paused=true
    music.stream_paused=true
    cave.stream_paused=true
    cue.stop()
    queue.clear()

func _exit_tree()->void:
    for voice in [music,fading,cave,cue]:
        voice.stop()
        voice.stream=null

func _process(dt:float)->void:
    var g=get_parent()
    var enabled:=_audible()
    var run:bool=g.mode==g.FALLING
    var ended:bool=g.mode==g.ENDED and not g.menu_open
    if not ended:
        if result_id>=0:cue.stop()
        result_id=-1
        queue.clear()
    elif result_id<0 and not g.progression.pending_save():
        var result:Dictionary=g.progression.latest_run
        result_id=int(result.get("id",0))
        if enabled and effects_db> -100.0 and result.get("saved",false):
            if result.new_record:queue.append("record")
            if not g.progression.new_artifacts.is_empty():queue.append("artifact")
            if g.progression.new_badges>0:queue.append("award")
            delay=0.36
    if not enabled:
        if not music.stream_paused or not cave.stream_paused or cue.playing:suspend_audio()
        return
    if startup>0:
        startup-=dt
        return
    var room:String=g.active_world if SCORES.has(g.active_world) else "ordinary"
    var score:AudioStream=MENU_SCORE if g.menu_open else SCORES[room]
    if music.stream!=score:
        fading.stop()
        var previous:=music
        music=fading
        fading=previous
        music.stream=score
        blend=0.0 if fading.playing else 1.0
    if music.stream_paused:music.stream_paused=false
    if blend<1.0:
        if fading.stream_paused:fading.stream_paused=false
        blend=minf(1.0,blend+dt/maxf(1,Engine.time_scale)/1.2)
        fading.volume_db=music_db+(-17 if fading.stream==MENU_SCORE else -13)+linear_to_db(maxf(0.001,1.0-blend))
        if blend>=1.0:fading.stop()
    music.volume_db=music_db+(-17 if score==MENU_SCORE else -13)+linear_to_db(maxf(0.001,blend))
    if not music.playing:music.play()
    if run:
        cave.volume_db=ambience_db+(-16 if room=="void" else -12 if room in ["fire","endless"] else -9)
        if cave.stream!=ROOMS[room]:cave.stream=ROOMS[room]
        if cave.stream_paused:cave.stream_paused=false
        if not cave.playing:cave.play()
    elif cave.playing:cave.stop()
    if not queue.is_empty():
        delay-=dt/maxf(1,Engine.time_scale)
        if delay<=0 and not cue.playing:
            play_event(queue.pop_front())
            delay=0.1
