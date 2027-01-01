extends SceneTree
var checks:=0;var passed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if ok:passed+=1
    else:push_error(label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var s=load("res://scripts/sound_director.gd").new();root.add_child(s);await process_frame
    ck(s.has_method("request_contact"),"approved E has distinct optional contact playback API")
    if not s.has_method("request_contact"):
        s.queue_free();await process_frame;print("E contact audio: %d/%d"%[passed,checks]);quit(1);return
    ck(s.streams.size()==47 and s.contact_streams.size()==6 and s.voices.size()==4,"47 material/buff streams, 6 optional contacts and same 4 reused voices")
    for key in ["stone","hard","ore","dirt","gravel","amethyst"]:
        var voice_stream:AudioStream=s.contact_streams[key]
        ck(is_equal_approx(voice_stream.get_length(),1676.0/44100.0),"actual E source duration near 38ms "+key)
        var raw:PackedByteArray=FileAccess.get_file_as_bytes("res://assets/contact_sfx/%s.wav"%key)
        ck(voice_stream is AudioStreamWAV and voice_stream.format==AudioStreamWAV.FORMAT_16_BITS and voice_stream.mix_rate==44100 and not voice_stream.stereo and voice_stream.data==raw.slice(44),"actual decoded PCM exactly matches E approved derivative "+key)
    ck(not s.request_contact("hard",3),"no optional contact before a primary")
    ck(s.request_hit("hard"),"real primary audio")
    s.advance(.05);ck(not s.request_contact("hard",3),"too close to existing primary")
    s.advance(.033333);ck(not s.request_contact("hard",2),"too close to next mining pulse")
    for group in ["tnt","break","bad"]:
        ck(not s.request_contact(group,3),"E material excludes "+group)
    var count:int=s.play_count;var req:Dictionary=s.requests.duplicate(true);var clock:float=s.last_impact;var kind:String=s.last_kind;var phase:String=s.last_phase;var last_slot:int=s.last_slot
    ck(s.request_contact("hard",3) and s.contact_play_count==1 and s.active_voices()<=4,"optional real short clip plays once")
    var slot:int=s.last_contact_slot
    ck(s.priority[slot]==-1 and s.voices[slot].stream.resource_path=="res://assets/contact_sfx/hard.wav" and is_equal_approx(s.voices[slot].volume_db,-11.0),"actual lower-priority quieter correct selected contact clip")
    ck(s.play_count==count and s.requests==req and s.last_impact==clock and s.last_kind==kind and s.last_phase==phase and s.last_slot==last_slot,"no alteration of established primary counters or routing")
    ck(not s.request_contact("stone",3),"same tick/rapid contact cannot chatter")
    ck(s.request_break("hard") and s.play_count==count+1,"primary fatal break is never suppressed by optional cue")
    s.reset()
    for i in range(3):
        if i>0:s.advance(.081)
        ck(s.request_break("hard"),"fill original high-priority pool lease")
    s.advance(.083)
    ck(s.request_contact("stone",3) and s.active_voices()==4,"contact uses only remaining free voice")
    var contact_slot:int=s.last_contact_slot
    ck(s.request_hit("ore") and s.active_voices()==4 and s.voices[contact_slot].stream.resource_path.ends_with("ore_hit_1.wav") and s.priority[contact_slot]==0,"ordinary priority0 primary preempts contact rather than drop or another primary")
    ck(not s.request_contact("hard",3),"never preempt real primary for contact")
    s.reset();s.request_hit("hard");s.advance(.083)
    paused=true;ck(not s.request_contact("hard",3),"manual pause denies contact")
    paused=false;s.set_enabled(false);ck(not s.request_contact("hard",3) and s.active_voices()==0,"sound off stops and denies optional")
    s.set_enabled(true);s.reset();s.request_hit("hard");s.advance(.083);s.request_contact("hard",3)
    var epoch:int=s.contact_epoch;s.stop_all();ck(s.contact_epoch==epoch+1 and s.active_voices()==0 and s.last_contact_slot==-1,"stop cancels old entry epoch and optional audio")
    s.reset();ck(s.contact_play_count==0 and s.play_count==0 and s.active_voices()==0,"reset clears both normal and optional telemetry")
    s.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("E contact audio: %d/%d"%[passed,checks]);quit(0 if passed==checks else 1)
