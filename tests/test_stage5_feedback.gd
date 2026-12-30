extends SceneTree

# Actual core/preferences/AudioStreamPlayer, injectable native Android backend
# only: headless tests must not pretend to exercise a physical vibrator.
class RecordingHaptics extends RefCounted:
    var ui_events:Array[String]=[]
    var game_events:Array[Dictionary]=[]
    var cancels:=0
    func play_ui(kind:String)->bool:
        ui_events.append(kind)
        return true
    func play_game(kind:String,ms:int,amplitude:float)->bool:
        game_events.append({"kind":kind,"ms":ms,"amplitude":amplitude})
        return true
    func cancel()->void:cancels+=1

var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func finish()->void:
    print("Stage5 feedback core: %d / %d checks passed"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)

func make_feedback(ScriptClass,backend):
    var node=ScriptClass.new()
    node.backend=backend
    root.add_child(node)
    return node

func wav_pcm(path:String)->PackedByteArray:
    var bytes:=FileAccess.get_file_as_bytes(path)
    if bytes.size()<12:return PackedByteArray()
    var at:=12
    while at+8<=bytes.size():
        var name:=bytes.slice(at,at+4).get_string_from_ascii()
        var length:=bytes.decode_u32(at+4)
        if at+8+length>bytes.size():return PackedByteArray()
        if name=="data":return bytes.slice(at+8,at+8+length)
        at+=8+length+(length%2)
    return PackedByteArray()

func run()->void:
    var prefs_path:="res://scripts/feedback_preferences.gd"
    var director_path:="res://scripts/feedback_director.gd"
    check(ResourceLoader.exists(prefs_path),"separate local feedback preferences exist")
    check(ResourceLoader.exists(director_path),"feedback director exists")
    if not failures.is_empty():finish();return
    var Prefs=load(prefs_path)
    var Director=load(director_path)
    var fpath:="user://feedback-core-fixture.json"
    # XDG isolated per script. Nothing accesses a user's actual save.
    DirAccess.remove_absolute(ProjectSettings.globalize_path(fpath))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(fpath+".tmp"))
    var p=Prefs.new(fpath)
    check(p.snapshot()=={"sound":true,"vibration":true},"missing prefs default both enabled")
    check(p.set_enabled("sound",false) and p.snapshot()=={"sound":false,"vibration":true},"sound preference independent")
    check(Prefs.new(fpath).snapshot()==p.snapshot(),"sound off persists in fresh instance")
    check(p.set_enabled("vibration",false) and Prefs.new(fpath).snapshot()=={"sound":false,"vibration":false},"both independent toggles persist")
    check(not p.set_enabled("other",true) and p.snapshot()=={"sound":false,"vibration":false},"unknown pref rejected without mutation")
    var bytes:=FileAccess.get_file_as_bytes(fpath)
    check(p.set_enabled("sound",false) and FileAccess.get_file_as_bytes(fpath)==bytes,"idempotent toggle leaves bytes unchanged")
    var invalid=Prefs.new("user://no-such-feedback-parent/prefs.json")
    check(not invalid.set_enabled("sound",false) and invalid.snapshot()=={"sound":true,"vibration":true},"failed persistence keeps old setting")
    var bad:=FileAccess.open(fpath,FileAccess.WRITE);bad.store_string('{"version":1,"sound":0,"vibration":true}');bad.close()
    check(Prefs.new(fpath).snapshot()=={"sound":true,"vibration":true},"ill-typed saved booleans rejected")
    var transient=Prefs.new("")
    check(transient.set_enabled("vibration",false) and transient.snapshot()=={"sound":true,"vibration":false},"explicit in-memory prefs supported for isolated scenes")

    var h:=RecordingHaptics.new();var d=make_feedback(Director,h)
    check(d.player is AudioStreamPlayer and d.player.max_polyphony==1,"one reused UI audio player only")
    check(d.streams.size()==3 and d.streams.has("tap") and d.streams.has("tab") and d.streams.has("craft"),"exact three approved A UI streams loaded")
    const APPROVED_SHA:Dictionary={
        "tap":"61183db533c0e4642fc668a68ff273498a34dd588a6ee56e6a1803cf376ff103",
        "tab":"af71c268005e388c6a3d5073d5c8b0cd569d716fb8e4e2f9c890bff31878009e",
        "craft":"7669c93372c89ed4d7b616075d0c70a035d14a2ace5b8e65eb89d6b6f8c6c8dd"
    }
    for key in APPROVED_SHA:
        var path:="res://assets/ui_sfx/%s.wav"%key
        check(FileAccess.get_sha256(path)==APPROVED_SHA[key],"exact approved A source SHA "+key)
        var sample:AudioStreamWAV=d.streams.get(key)
        check(sample!=null and sample.format==AudioStreamWAV.FORMAT_16_BITS and not sample.stereo and sample.mix_rate==44100 and sample.data==wav_pcm(path),"actual imported A PCM exact, no lossy runtime compression "+key)
    check(FileAccess.get_sha256("res://assets/licenses/ui-feedback-cc0.txt")=="11c6a3254e10e0641ad5b52ed6e4fa40fb0b24d449c6ce9701be0a9ed7eea440","exact approved A CC0 attribution present")
    var provenance:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/source/ui-feedback/approved-palette-a-0533.json"))
    check(provenance.files.size()==3 and provenance.license=="https://creativecommons.org/publicdomain/zero/1.0/" and provenance.notice_sha256==FileAccess.get_sha256("res://assets/licenses/ui-feedback-cc0.txt"),"three selected A files and exact CC0 notice provenance")
    for row:Dictionary in provenance.files:
        var selected_key:String=row.path.get_file().get_basename()
        check(APPROVED_SHA.has(selected_key) and row.sha256==APPROVED_SHA[selected_key] and FileAccess.get_sha256("res://"+str(row.path))==row.sha256 and FileAccess.get_file_as_bytes("res://"+str(row.path)).size()==int(row.bytes) and absf(d.streams[selected_key].get_length()*1000.0-float(row.duration_ms))<0.03,"selected A source provenance matches actual playback "+selected_key)
    var preset:=ConfigFile.new()
    check(preset.load("res://export_presets.cfg")==OK,"actual Android export preset loads")
    var permissions:Array[String]=[]
    for key in preset.get_section_keys("preset.0.options"):
        if key.begins_with("permissions/") and typeof(preset.get_value("preset.0.options",key))==TYPE_BOOL and bool(preset.get_value("preset.0.options",key)):permissions.append(key)
    check(permissions.has("permissions/vibrate") and permissions.has("permissions/internet") and permissions.size()==2 and preset.get_value("preset.0.options","permissions/custom_permissions")==PackedStringArray(["android.permission.REQUEST_INSTALL_PACKAGES"]),"only VIBRATE, INTERNET and REQUEST_INSTALL_PACKAGES enabled")
    check(not ProjectSettings.get_setting("application/config/quit_on_go_back"),"system Back delegated instead of automatic quit inside dialog")
    check(d.ui("tap") and d.player.stream.resource_path=="res://assets/ui_sfx/tap.wav" and d.player.volume_db==0.0,"accepted tap plays approved waveform unchanged")
    check(d.ui_play_count==1 and h.ui_events==["tap"],"one audio and one tactile tap request")
    check(not d.ui("tab") and d.ui_play_count==1 and h.ui_events.size()==1,"rapid duplicate view feedback throttled")
    d.advance(0.081)
    check(d.ui("tab") and d.player.stream.resource_path.ends_with("/tab.wav") and h.ui_events.back()=="tab","tab uses approved second sound")
    check(d.ui("craft") and d.player.stream.resource_path.ends_with("/craft.wav") and h.ui_events.back()=="craft","confirmed craft priority supersedes immediate view feedback")
    d.advance(0.081)
    check(d.ui("upgrade") and d.player.stream.resource_path.ends_with("/craft.wav"),"confirmed upgrade uses approved success sound")
    check(not d.ui("unknown"),"invalid UI event rejected")
    d.advance(0.081);d.set_preferences(false,true)
    var played:int=d.ui_play_count;var hit_count:=h.ui_events.size()
    check(not d.player.playing,"sound off stops active UI voice")
    check(d.ui("tap") and d.ui_play_count==played and h.ui_events.size()==hit_count+1,"sound off leaves independent haptic active")
    d.advance(0.081);d.set_preferences(true,false);hit_count=h.ui_events.size()
    check(d.ui("tap") and d.ui_play_count==played+1 and h.ui_events.size()==hit_count,"vibration off leaves independent UI sound active")
    d.set_preferences(false,false);d.advance(0.081)
    check(not d.ui("tap") and not d.player.playing,"both disabled no feedback")
    d.set_preferences(true,true);d.advance(0.1);d.set_active(false)
    played=d.ui_play_count;hit_count=h.ui_events.size()
    check(not d.ui("tap") and h.ui_events.size()==hit_count and d.ui_play_count==played,"inactive feedback rejected")
    d.queue_game("tnt");d.advance(1.0);d.set_active(true);d.advance(0.1)
    check(h.game_events.is_empty(),"inactive impact never replays on resume")
    d.queue_free();await process_frame

    h=RecordingHaptics.new();d=make_feedback(Director,h)
    d.queue_game("soft");d.queue_game("hard");d.queue_game("tnt");d.queue_game("snap");d.advance(1.0/60)
    check(h.game_events.size()==1 and h.game_events[0].kind=="snap","highest-priority terminal feedback coalesces same physics tick")
    check(h.game_events[0].ms<=40 and h.game_events[0].amplitude<=0.5,"terminal duration/intensity bounded")
    d.queue_game("soft");d.advance(0.05)
    check(h.game_events.size()==1,"small impact after terminal suppressed by cooldown")
    d.advance(0.3);d.queue_game("tnt");d.queue_game("tnt");d.advance(1.0/60)
    check(h.game_events.size()==2 and h.game_events.back().kind=="tnt" and h.game_events.back().ms in range(50,66),"unique TNT request coalesced, one bounded pulse")
    d.queue_game("floor");d.advance(1.0/60)
    check(h.game_events.size()==3 and h.game_events.back().kind=="floor","higher-priority terminal may supersede recent explosion")
    d.advance(1.0);var start:=h.game_events.size()
    for i in range(60):
        d.queue_game("soft");d.advance(1.0/60)
    var pulses:=h.game_events.slice(start)
    var pulse_ms: int=0
    for e in pulses:pulse_ms+=e.ms
    check(pulses.size()<=8 and pulse_ms<=110 and pulse_ms>0,"one-second ordinary pulse budget/cooldown bounded under 60 contacts")
    d.queue_game("tnt");d.cancel_gameplay();start=h.game_events.size();d.advance(1.0/60)
    check(h.game_events.size()==start and h.cancels>0,"reset cancels pending game pulse")
    d.queue_game("tnt");d.set_preferences(true,false);start=h.game_events.size();d.advance(0.5)
    check(h.game_events.size()==start,"switch off deletes pending game pulse")
    d.set_preferences(true,true);d.queue_game("tnt");d.set_active(false);d.advance(1.0);d.set_active(true);d.advance(0.1)
    check(h.game_events.size()==start,"focus loss deletes queued pulse, no stale replay")
    d.queue_free();await process_frame

    var Sfx=load("res://scripts/sound_director.gd")
    var s=Sfx.new();root.add_child(s)
    check(s.streams.size()==47 and s.voices.size()==4,"gameplay four-voice and expanded 47-sample contract")
    check(s.request_break("stone"),"existing gameplay sound dispatches initially")
    check(s.has_method("set_enabled"),"gameplay independent sound toggle implemented")
    if s.has_method("set_enabled"):
        s.set_enabled(false)
        check(s.active_voices()==0 and not s.request_break("tnt"),"mute immediately stops existing gameplay audio and blocks requests")
        s.reset()
        check(not s.request("drop"),"reset does not override sound preference")
        s.set_enabled(true)
        check(s.request("drop"),"reenabling sound restores approved gameplay stream")
    s.queue_free();await process_frame
    OS.delay_msec(100);await process_frame
    finish.call_deferred()
