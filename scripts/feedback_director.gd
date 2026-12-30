extends Node
signal audio_suspended
## One reusable approved UI audio voice, independent of the four gameplay
## voices. Haptic requests are separate from game/audio simulation and merged
## on the actual physics step. Backend abstraction is also usable on desktop.
const Haptics:=preload("res://scripts/feedback_haptics.gd")
const UI_GAP:=0.08
const ORDINARY_GAP:=0.14
const HEAVY_GAP:=0.22
const ORDINARY_BUDGET:=110
const HEAVY_BUDGET:=180
const TERMINAL_BUDGET:=220
const UI_CLIPS:Dictionary={
    "tap":"tap","tab":"tab","craft":"craft","upgrade":"craft",
    "equip":"tab","world":"tab","open":"tap","close":"tap",
    "mine":"tap","restart":"tap","resume":"tap","settings":"tap"
}
const GAME_EFFECTS:Dictionary={
    "drop":{"priority":1,"ms":14,"amplitude":0.24},
    "soft":{"priority":0,"ms":14,"amplitude":0.25},
    "hard":{"priority":1,"ms":23,"amplitude":0.35},
    "tnt":{"priority":2,"ms":60,"amplitude":0.60},
    "snap":{"priority":3,"ms":36,"amplitude":0.45},
    "floor":{"priority":3,"ms":32,"amplitude":0.42}
}
var backend
var player:AudioStreamPlayer
var streams:Dictionary={}
var effects_db:=0.0
var sound_enabled:=true
var vibration_enabled:=true
var active:=true
# Game time/budget never advances during manual pause. Only accepted UI
# feedback uses an independent clock that may run in the foreground menu.
var clock:=0.0
var _ui_clock:=0.0
var manual_paused:=false
var ui_play_count:=0
var last_ui_kind:=""
var last_ui_time:=-1000.0
var last_ui_priority:=-1
var _ui_until:=0.0
var pending_kind:=""
var _last_game_time:=-1000.0
var _last_game_priority:=-1
var _pulses:Array[Dictionary]=[]

func _ready()->void:
    if backend==null:backend=Haptics.new()
    player=AudioStreamPlayer.new()
    player.name="UiSFX"
    player.max_polyphony=1
    # Manual pause freezes gameplay nodes but this one voice is exclusively
    # an explicitly accepted UI effect. set_active(false) still stops it.
    player.process_mode=Node.PROCESS_MODE_ALWAYS
    add_child(player)
    for key in ["tap","tab","craft"]:
        var path:="res://assets/ui_sfx/%s.wav"%key
        if ResourceLoader.exists(path):
            var stream:=load(path) as AudioStream
            if stream!=null and stream.get_length()>0:streams[key]=stream

func set_preferences(sound:bool,vibration:bool)->void:
    sound_enabled=sound
    if not sound:audio_suspended.emit()
    if not sound and is_instance_valid(player):
        player.stop();_ui_until=0.0
    var disable:=vibration_enabled and not vibration
    vibration_enabled=vibration
    if disable:cancel_gameplay()

func set_active(value:bool)->void:
    if active==value:return
    active=value
    if not active:
        audio_suspended.emit()
        if is_instance_valid(player):player.stop()
        _ui_until=0.0
        cancel_gameplay()

# Manual pause is not app inactivity. Both transitions discard old effect
# requests, without resetting either cooldown or the game rolling budget.
func set_manual_paused(value:bool)->void:
    if manual_paused==value:return
    manual_paused=value
    if value:audio_suspended.emit()
    if is_instance_valid(player):player.stop()
    _ui_until=0.0
    cancel_gameplay()

func cancel_gameplay()->void:
    pending_kind=""
    if backend!=null:backend.cancel()
    # Do NOT clear cooldown/budget: rapid resets must not bypass limits.

func ui(kind:String,play_sound:bool=true)->bool:
    if not active or not UI_CLIPS.has(kind) or (not sound_enabled and not vibration_enabled):return false
    if is_inside_tree() and get_tree().paused and not manual_paused:return false
    var rank:=1 if kind in ["craft","upgrade","equip","world"] else 0
    if _ui_clock-last_ui_time<UI_GAP and rank<=last_ui_priority:return false
    var sent:=false
    if play_sound and sound_enabled and effects_db> -100.0 and is_instance_valid(player):
        var clip:AudioStream=streams.get(UI_CLIPS[kind])
        if clip!=null:
            player.stop()
            player.stream=clip
            player.volume_db=effects_db - (2.0 if UI_CLIPS[kind]=="craft" else 0.0)
            player.play()
            _ui_until=_ui_clock+clip.get_length()
            ui_play_count+=1
            sent=true
    if vibration_enabled and backend!=null:
        sent=backend.play_ui(kind) or sent
    if sent:
        last_ui_time=_ui_clock
        last_ui_priority=rank
        last_ui_kind=kind
    return sent

func queue_game(kind:String)->void:
    if not active or manual_paused or not vibration_enabled or not GAME_EFFECTS.has(kind):return
    if is_inside_tree() and get_tree().paused:return
    if pending_kind.is_empty() or int(GAME_EFFECTS[kind].priority)>int(GAME_EFFECTS[pending_kind].priority):
        pending_kind=kind

func _prune()->void:
    while not _pulses.is_empty() and clock-float(_pulses[0].at)>=1.0:
        _pulses.pop_front()

func _flush_game()->void:
    var kind:=pending_kind
    pending_kind=""
    if kind.is_empty() or not active or manual_paused or not vibration_enabled or backend==null:return
    if is_inside_tree() and get_tree().paused:return
    var effect:Dictionary=GAME_EFFECTS[kind]
    var rank:int=effect.priority
    var d:int=effect.ms
    var elapsed:=clock-_last_game_time
    if rank<2 and elapsed<ORDINARY_GAP:return
    if rank>=2 and elapsed<HEAVY_GAP and rank<=_last_game_priority:return
    var ordinary_ms:=0;var total_ms:=0
    for p in _pulses:
        total_ms+=int(p.ms)
        if int(p.priority)<2:ordinary_ms+=int(p.ms)
    if rank<2 and ordinary_ms+d>ORDINARY_BUDGET:return
    var limit:=TERMINAL_BUDGET if rank==3 else HEAVY_BUDGET
    if total_ms+d>limit:return
    if backend.play_game(kind,d,float(effect.amplitude)):
        _last_game_time=clock
        _last_game_priority=rank
        _pulses.append({"at":clock,"ms":d,"priority":rank})

func _advance_ui(dt:float)->void:
    _ui_clock+=maxf(0.0,dt)
    if _ui_until>0.0 and _ui_until<=_ui_clock:
        if is_instance_valid(player):player.stop()
        _ui_until=0.0

# Called only by the always-processing mobile controller during the manual
# foreground menu. Guards prohibit double advance, background and OS pause.
func advance_paused_ui(dt:float)->void:
    if not active or not manual_paused or not is_inside_tree() or not get_tree().paused:return
    _advance_ui(dt)

func advance(dt:float)->void:
    if not active or manual_paused:return
    if is_inside_tree() and get_tree().paused:return
    clock+=maxf(0.0,dt)
    _advance_ui(dt)
    _prune()
    _flush_game()

func _exit_tree()->void:
    if is_instance_valid(player):
        player.stop()
        player.stream=null
    if backend!=null:backend.cancel()
    streams.clear()
