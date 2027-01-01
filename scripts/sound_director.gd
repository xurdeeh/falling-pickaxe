extends Node
# Four reused monophonic voices. Only real dispatched events reach playback.
const MAX_VOICES := 4
const HIT_GAP := 0.08
# At x2 the real primary cooldown is 9/120 = 75 ms. Preserve a small
# physical-clock margin without opening the gate to stacked collateral.
const FAST_HIT_GAP := 0.074
const TNT_GAP := 0.12
const CONTACT_GAP := 8.0/60.0
const CONTACT_START_GAP := 0.066
const CONTACT_MIN_REMAINING := 3
const CONTACT_GAIN_DB := -11.0
const CONTACT_GROUPS := ["stone","hard","dirt","gravel","ore","amethyst"]
const GROUPS := ["stone","dirt","gravel","ore","amethyst","hard","tnt"]
var streams:Dictionary={}
# Optional contact cues are a separate stream map and never occupy the
# original request/cooldown counters or hit alternation.
var contact_streams:Dictionary={}
var last_contact:float=-1000.0
var last_contact_slot:int=-1
var last_contact_group:String=""
var contact_play_count:=0
var contact_epoch:=0
var voices:Array[AudioStreamPlayer]=[]
var busy_until:Array[float]=[]
var priority:Array[int]=[]
var clock:=0.0
var last_impact:=-1000.0
var last_tnt:=-1000.0
var last_kind:=""
var last_phase:=""
var last_material_primary:=false
var last_slot:=-1
var hit_cursor:Dictionary={}
var break_cursor:Dictionary={}
var requests:Dictionary={}
var play_count:=0
var rate_dropped:=0
var max_active:=0
var effects_db:=0.0
var enabled:=true

func _ready()->void:
    var clips:Array[String]=["drop","break","anvil_buff","workbench_buff"]
    for group in GROUPS:
        if group=="tnt":
            clips.append("tnt_break")
        else:
            for phase in ["hit_1","hit_2","hit_3","hit_4","break","break_2","break_3"]:
                clips.append(group+"_"+phase)
    for key in clips:
        var path:="res://assets/sfx/%s.wav"%key
        if ResourceLoader.exists(path):
            var stream:=load(path) as AudioStream
            if stream!=null and stream.get_length()>0:
                streams[key]=stream
    for group in CONTACT_GROUPS:
        var clip:=load("res://assets/contact_sfx/%s.wav"%group) as AudioStream
        if clip!=null and clip.get_length()>0:contact_streams[group]=clip
    for i in MAX_VOICES:
        var player:=AudioStreamPlayer.new()
        player.name="SFX%d"%i
        player.max_polyphony=1
        add_child(player)
        voices.append(player)
        busy_until.append(0)
        priority.append(0)

func active_voices()->int:
    var n:=0
    for until_time in busy_until:
        if until_time>clock:n+=1
    return n

func advance(dt:float)->void:
    clock+=maxf(0,dt)
    for i in voices.size():
        if busy_until[i]>0 and busy_until[i]<=clock:
            voices[i].stop()
            busy_until[i]=0
            priority[i]=0

func stop_all()->void:
    contact_epoch+=1
    last_contact=-1000.0
    last_contact_slot=-1
    last_contact_group=""
    for i in voices.size():
        voices[i].stop()
        busy_until[i]=0
        priority[i]=0
    last_slot=-1
    last_kind=""
    last_phase=""
    last_material_primary=false

func set_enabled(value:bool)->void:
    enabled=value
    if not enabled:stop_all()

func reset()->void:
    stop_all()
    clock=0
    last_impact=-1000
    last_tnt=-1000
    hit_cursor.clear()
    break_cursor.clear()
    requests.clear()
    play_count=0
    contact_play_count=0
    rate_dropped=0
    max_active=0

func request(kind:String)->bool:
    # Only the existing drop/tool-snap are category-independent.
    if kind not in ["drop","break"]:return false
    return _dispatch(kind,"special",kind,3 if kind=="break" else 0)

# Strength is the accepted physical impact (14..99), not block HP or tool
# wear. -1 retains the old nominal sound for direct callers / collateral.
# Independent per-material/phase cycles never consume simulation RNG. Every
# available variant is used once per cycle; failed requests do not advance it.
func _request_material(group:String,phase:String,rank:int,strength:int,physical:bool=false)->bool:
    var first:=group+("_hit_1" if phase=="hit" else "_break")
    if not streams.has(first):return false
    var keys:Array[String]=[first]
    for i in range(2,5 if phase=="hit" else 4):
        var key:=group+"_"+phase+"_%d"%i
        if streams.has(key):keys.append(key)
    var cursors:=hit_cursor if phase=="hit" else break_cursor
    var cursor:=int(cursors.get(group,0))
    var index:=cursor%keys.size()
    # Alternate cycle ordering so repeated sets are less predictable, with
    # no adjacent duplicate at the wrap. Two-stem fallback remains A/B.
    if keys.size()>=3 and (cursor/keys.size())%2==1:
        if index==0:index=1
        elif index==1:index=0
    var played:=_dispatch(group,phase,keys[index],rank,strength,physical)
    if played:cursors[group]=(cursor+1)%(keys.size()*2)
    return played

func request_hit(group:String,strength:int=-1,physical:bool=false)->bool:
    if group not in GROUPS or group=="tnt":return false
    return _request_material(group,"hit",0,strength,physical)

func request_break(group:String,strength:int=-1,physical:bool=false)->bool:
    if group not in GROUPS:return false
    if group=="tnt":return _dispatch(group,"break","tnt_break",2)
    return _request_material(group,"break",1,strength,physical)

func request_buff(kind:String,strength:int=-1)->bool:
    if kind not in ["anvil","workbench"]:return false
    var key:=kind+"_buff"
    # A missing optional asset in a legacy checkout must not silence an
    # otherwise valid effect. Only one request reaches the actual voice pool.
    if not streams.has(key):return request_break("hard" if kind=="anvil" else "stone",strength)
    return _dispatch(kind,"buff",key,1)

func can_request_contact(remaining_ticks:int)->bool:
    return enabled and not get_tree().paused and remaining_ticks>=CONTACT_MIN_REMAINING and last_impact>=0 and clock-last_impact>=CONTACT_START_GAP/maxf(1.0,Engine.time_scale) and clock-last_contact+0.000001>=CONTACT_GAP

func request_contact(group:String,remaining_ticks:int)->bool:
    if group not in CONTACT_GROUPS or not can_request_contact(remaining_ticks):return false
    var snd:AudioStream=contact_streams.get(group)
    if snd==null:return false
    # Optional E never preempts genuine audio or changes its throttle. Four
    # original pooled voices; only a genuinely free lease can play the cue.
    for i in voices.size():
        if busy_until[i]>clock:continue
        var voice:=voices[i]
        voice.stop();voice.stream=snd;voice.pitch_scale=1.0;voice.volume_db=CONTACT_GAIN_DB+effects_db;voice.play()
        busy_until[i]=clock+snd.get_length();priority[i]=-1
        last_contact=clock;last_contact_slot=i;last_contact_group=group;contact_play_count+=1
        max_active=maxi(max_active,active_voices())
        return true
    return false

func _dispatch(group:String,phase:String,key:String,rank:int,strength:int=-1,physical:bool=false)->bool:
    if not enabled or get_tree().paused:return false
    var material:=phase!="special"
    var event_name:=group+"_"+phase if material else group
    requests[event_name]=int(requests.get(event_name,0))+1
    var explosion:=group=="tnt" and phase=="break"
    var buff:=phase=="buff"
    var ordinary:=material and not explosion and not buff
    var gap:=FAST_HIT_GAP if Engine.time_scale>1.5 else HIT_GAP
    # If a genuinely nonfatal hit is immediately followed by the same
    # material's fatal break, choose the break, not two stacked effects.
    var supersede:=(physical or not last_material_primary) and phase=="break" and last_kind==group and last_phase=="hit" and clock-last_impact<gap
    # Mining already validates and debounces direct damage. A recent ability or
    # collateral break is not a reason to drop that real impact. Conversely,
    # secondary audio must not replace the onset of a direct hit.
    var throttled:=ordinary and clock-last_impact<gap and not supersede
    if (throttled and (not physical or (last_material_primary and is_equal_approx(clock,last_impact)))) or (explosion and clock-last_tnt<TNT_GAP):
        rate_dropped+=1
        return false
    var snd:AudioStream=streams.get(key)
    if snd==null:return false
    var slot:=-1
    if supersede and last_slot>=0 and busy_until[last_slot]>clock and priority[last_slot]==0:
        var held:AudioStream=voices[last_slot].stream
        if held!=null and held.resource_path.get_file().begins_with(group+"_hit_"):
            slot=last_slot
    if slot<0:
        for i in voices.size():
            if busy_until[i]<=clock:
                slot=i
                break
    if slot<0:
        # Every genuine event (including rank0 hit) may replace an optional
        # contact rather than lose an original playback opportunity.
        for i in voices.size():
            if priority[i]<0:
                slot=i;break
    if slot<0 and rank>0:
        # Hit < ordinary break < TNT < tool snap.
        for i in voices.size():
            if (priority[i]<rank or (buff and priority[i]==1)) and (slot<0 or priority[i]<priority[slot] or (priority[i]==priority[slot] and busy_until[i]<busy_until[slot])):
                slot=i
    if slot<0:return false
    var rapid:=ordinary and Engine.time_scale>1.0 and clock-last_impact<0.20
    if material:
        last_impact=clock
        last_kind=group
        last_material_primary=physical
        last_phase=phase
        last_slot=slot
    if explosion:last_tnt=clock
    var voice:=voices[slot]
    voice.stop()
    voice.stream=snd
    # Local variations keep repeated hits softer without disturbing physics RNG.
    voice.pitch_scale=[1.0,1.045,0.97,1.025,0.985][play_count%5] if ordinary else 1.0
    voice.volume_db=(-8.0 if phase=="hit" else -6.0) if ordinary else (-8.0 if buff else (-4.0 if group=="drop" else -5.0))
    # Small, bounded pitch shift is lighter for weak contacts and lower for
    # heavy ones. Dynamics distinguish impacts without a new sound layer.
    if ordinary and strength>=0:
        var force:=clampf((float(strength)-14.0)/85.0,0.0,1.0)
        voice.volume_db+=lerpf(-4.0,2.0,force) if phase=="hit" else lerpf(-2.0,1.0,force)
        voice.pitch_scale=clampf(voice.pitch_scale*lerpf(1.04,0.955,force),0.90,1.10)
    voice.volume_db+=effects_db
    if rapid:voice.volume_db-=3.0 if phase=="hit" else 1.5
    voice.play()
    busy_until[slot]=clock+snd.get_length()/voice.pitch_scale
    priority[slot]=rank
    play_count+=1
    max_active=maxi(max_active,active_voices())
    return true

func _exit_tree()->void:
    # Explicitly release live playback references on scene teardown.
    for voice in voices:
        if is_instance_valid(voice):
            voice.stop()
            voice.stream=null
    streams.clear()
    contact_streams.clear()
