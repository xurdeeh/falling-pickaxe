extends Node
# Two quiet loops plus two bounded cue voices. No simulation RNG or bus changes.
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
# Source RMS (dBFS) measured on each full decoded OGG. Keep music within
# 1dB across runs and room tone about 12-16dB under it at default faders.
# Temple water has unusually sparse peaks; cap its gain at -2dB rather
# than making its rare transient as loud as a foreground effect.
const SCORE_GAIN:={"ordinary":-14.0,"fire":-13.0,"void":-14.0,"temple":-14.0,"endless":-13.0}
const ROOM_GAIN:={"ordinary":-10.0,"fire":-21.0,"void":-11.0,"temple":-2.0,"endless":-21.0}
const MENU_GAIN:=-17.0
const RESULT_CUES:=["artifact","record","award"]
const CUE_TRIM:={"award":-5.0,"wood":-4.0,"legendary":-2.5,"artifact":-2.0}
const CHARGE_TAIL_TRIM:=-5.0
const DUCK_DB:=3.5
const DUCK_ATTACK:=0.1
const DUCK_RELEASE:=0.45
var fading:=AudioStreamPlayer.new()
var blend:=1.0
var music:=AudioStreamPlayer.new()
var music_gain:=MENU_GAIN
var fading_gain:=MENU_GAIN
var cave:=AudioStreamPlayer.new()
var cue:=AudioStreamPlayer.new()
# Independent short ready-signal tail. The activation always starts on
# time, without restarting/cutting the ready sample or delaying the cast.
var charge_tail:=AudioStreamPlayer.new()
var cue_kind:=""
var duck:=0.0
var queue:Array[String]=[]
var result_id:=-1
var delay:=0.0
var startup:=0.15
var music_db:=0.0
var ambience_db:=0.0
var effects_db:=0.0

func set_mix(score:float,background:float,effects:float)->void:
    music_db=score
    ambience_db=background
    effects_db=effects
    if effects<=-100.0:
        _stop_cues()
        queue.clear()
    else:
        if cue.playing:cue.volume_db=_cue_gain(cue_kind)
        if charge_tail.playing:charge_tail.volume_db=_cue_gain("charged")+CHARGE_TAIL_TRIM

func _ready()->void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    get_parent().feedback.audio_suspended.connect(suspend_audio)
    for voice in [music,fading,cave,cue,charge_tail]:add_child(voice)
    music.stream=MENU_SCORE
    cave.stream=ROOMS.ordinary
    music.volume_db=MENU_GAIN
    cave.volume_db=ROOM_GAIN.ordinary
    cue.volume_db=-8.0

func _audible()->bool:
    var g=get_parent()
    return g.feedback.sound_enabled and g.feedback.active and not get_tree().paused and not g.manual_paused

func _cue_gain(id:String)->float:
    return -8.0+effects_db+float(CUE_TRIM.get(id,0.0))

func _start_voice(voice:AudioStreamPlayer,id:String,extra_trim:float=0.0)->void:
    voice.stop()
    voice.volume_db=_cue_gain(id)+extra_trim
    voice.stream=TRACKS[id]
    voice.play()

func _stop_cues()->void:
    cue.stop()
    charge_tail.stop()
    cue_kind=""

func play_event(id:String)->void:
    if not TRACKS.has(id) or not _audible() or effects_db<=-100.0:return
    if id=="charged":
        # A duplicate ready event is redundant, and a ready notification
        # must never interrupt a cast or a result cue.
        if charge_tail.playing or (cue.playing and (cue_kind=="charged" or cue_kind in RESULT_CUES)):return
        if cue.playing:
            _start_voice(charge_tail,id,CHARGE_TAIL_TRIM)
            return
    elif id in RESULT_CUES:
        # A result supersedes run cues; only the chosen reward is played.
        _stop_cues()
    elif cue.playing and cue_kind=="charged":
        # Swap players, not streams/positions, to retain the ready onset.
        var old_ready:=cue
        cue=charge_tail
        charge_tail=old_ready
        charge_tail.volume_db=_cue_gain("charged")+CHARGE_TAIL_TRIM
    _start_voice(cue,id)
    cue_kind=id

func suspend_audio()->void:
    fading.stream_paused=true
    music.stream_paused=true
    cave.stream_paused=true
    _stop_cues()
    queue.clear()
    duck=0.0

func _exit_tree()->void:
    for voice in [music,fading,cave,cue,charge_tail]:
        voice.stop()
        voice.stream=null

func _process(dt:float)->void:
    var g=get_parent()
    var enabled:=_audible()
    var real_dt:=dt/maxf(1.0,Engine.time_scale)
    var run:bool=g.mode==g.FALLING
    var ended:bool=g.mode==g.ENDED and not g.menu_open
    if not ended:
        if result_id>=0:_stop_cues()
        result_id=-1
        queue.clear()
    elif result_id<0 and not g.progression.pending_save():
        var result:Dictionary=g.progression.latest_run
        result_id=int(result.get("id",0))
        if enabled and effects_db> -100.0 and result.get("saved",false):
            if not g.progression.new_artifacts.is_empty():queue.append("artifact")
            elif result.get("new_record",false):queue.append("record")
            elif g.progression.new_badges>0:queue.append("award")
            delay=0.36
    if not enabled:
        if not music.stream_paused or not cave.stream_paused or cue.playing or charge_tail.playing:suspend_audio()
        return
    if startup>0:
        startup-=real_dt
        return
    if not queue.is_empty():
        delay-=real_dt
        if delay<=0.0:play_event(queue.pop_front())
    # Wall-clock ducking under foreground cues only, not ordinary mining.
    var has_cue:=cue.playing or charge_tail.playing
    duck=move_toward(duck,DUCK_DB if has_cue else 0.0,DUCK_DB*real_dt/(DUCK_ATTACK if has_cue else DUCK_RELEASE))
    var room:String=g.active_world if SCORES.has(g.active_world) else "ordinary"
    var score:AudioStream=MENU_SCORE if g.menu_open else SCORES[room]
    if music.stream!=score:
        fading.stop()
        var previous:=music
        music=fading
        fading=previous
        music.stream=score
        fading_gain=music_gain
        music_gain=MENU_GAIN if g.menu_open else float(SCORE_GAIN[room])
        blend=0.0 if fading.playing else 1.0
    if music.stream_paused:music.stream_paused=false
    if blend<1.0:
        if fading.stream_paused:fading.stream_paused=false
        blend=minf(1.0,blend+real_dt/1.2)
        fading.volume_db=music_db+fading_gain-duck+linear_to_db(maxf(0.001,1.0-blend))
        if blend>=1.0:fading.stop()
    music.volume_db=music_db+music_gain-duck+linear_to_db(maxf(0.001,blend))
    if not music.playing:music.play()
    if run:
        cave.volume_db=ambience_db+float(ROOM_GAIN[room])-duck
        if cave.stream!=ROOMS[room]:cave.stream=ROOMS[room]
        if cave.stream_paused:cave.stream_paused=false
        if not cave.playing:cave.play()
    elif cave.playing:cave.stop()
