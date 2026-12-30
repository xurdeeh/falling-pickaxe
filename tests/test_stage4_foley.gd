extends SceneTree
# Per-material licensed-source fixture, runtime import/gain and lifecycle regression
# (evolves the previous 0.4.1 Foley tests; no Android acoustic claim).
var count:=0
var failures:Array[String]=[]
func _initialize()->void:
    run.call_deferred()

func check(ok:bool,label:String)->void:
    count+=1
    if not ok:
        failures.append(label)
        push_error(label)

func request_and_check(sfx:Node,kind:String,phase:String,filename:String,db:float)->bool:
    sfx.advance(0.5)
    var ok:bool=sfx.request_hit(kind) if phase=="hit" else (sfx.request_break(kind) if phase=="break" else sfx.request(kind))
    if not ok:return false
    for i in sfx.voices.size():
        var voice:AudioStreamPlayer=sfx.voices[i]
        if sfx.busy_until[i]>sfx.clock and voice.stream!=null and voice.stream.resource_path.get_file()==filename and absf(voice.volume_db-db)<0.001:
            return true
    return false

func run()->void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    var sfx:Node=scene.get_node("SoundDirector")
    check(sfx.voices.size()==4 and sfx.get_child_count()==4,"four voice pool unchanged")
    check(sfx.HIT_GAP==0.08 and sfx.TNT_GAP==0.12,"ordinary/TNT rate limits unchanged")
    check(request_and_check(sfx,"drop","special","drop.wav",-4.0),"retained release actual file and gain")
    for group in ["stone","dirt","gravel","ore","amethyst","hard"]:
        for i in [1,2,3,4]:
            check(request_and_check(sfx,group,"hit",group+"_hit_%d.wav"%i,-8.0),"material hit imported actual nominal gain "+group+str(i))
        for i in [1,2,3]:
            var file:String=group+"_break.wav" if i==1 else group+"_break_%d.wav"%i
            check(request_and_check(sfx,group,"break",file,-6.0),"material break imported actual nominal gain "+group+str(i))
    check(not sfx.request_hit("tnt"),"no rejected 07 TNT tap")
    check(request_and_check(sfx,"tnt","break","tnt_break.wav",-5.0),"softened TNT exact runtime file and gain")
    check(request_and_check(sfx,"break","special","break.wav",-5.0),"retained tool snap actual file and gain")
    sfx.reset()
    check(sfx.request_hit("stone"),"first ordinary hit plays")
    check(not sfx.request_hit("hard") and sfx.rate_dropped==1,"all material impacts share throttle")
    sfx.advance(0.081)
    check(sfx.request_break("hard") and sfx.active_voices()<=4,"hard break after gate bounded pool")
    scene.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(paused and sfx.active_voices()==0 and not sfx.request_break("ore"),"audio stopped and no replay/request on focus loss")
    scene.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(not paused and sfx.active_voices()==0,"READY recovery leaves silence")
    check(ProjectSettings.get_setting("application/config/version")=="0.5.33","0.5.33 project version")
    var cfg:=ConfigFile.new()
    check(cfg.load("res://export_presets.cfg")==OK and cfg.get_value("preset.0.options","version/code")==41 and cfg.get_value("preset.0.options","version/name")=="0.5.33","Android upgrade code 41")
    check(cfg.get_value("preset.0.options","permissions/internet") and not cfg.get_value("preset.0.options","permissions/access_network_state") and cfg.get_value("preset.0.options","permissions/custom_permissions")==PackedStringArray(["android.permission.REQUEST_INSTALL_PACKAGES"]),"network permission confined to release updater, no network state")
    check(ProjectSettings.get_setting("application/run/max_fps")==60 and ProjectSettings.get_setting("physics/common/physics_ticks_per_second")==60,"60 FPS cap and physics unchanged")
    check(FileAccess.file_exists("res://assets/licenses/Material-audio.txt"),"audio-specific distributed CC provenance credit")
    # Private 0.5.5 test build: no visible About or inline credits;
    # all exact distributed source/license files remain bundled.
    var credit_text:=FileAccess.get_file_as_string("res://scripts/front.gd")
    var opened:bool=scene.open_settings()
    var ui:Control=scene.settings
    var refi:=FileAccess.get_file_as_string("res://assets/licenses/REFI-pickaxe.txt")
    check(opened and not is_instance_valid(ui.get_control("about")) and not ui.has_method("about_open") and FileAccess.get_sha256("res://assets/licenses/REFI-pickaxe.txt")=="2a2a4a098027635184ac7d7382c5a1ef5bec76a574733adc5e21cf27f5e22319" and "REFI Textures" in refi and "CC BY-SA 4.0" in refi and not "CC BY-SA 3.0" in credit_text and not "REFI Textures" in credit_text,"exact distributed REFI full notice, no About or inline result credit")
    var hashes:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/approved_foley_assets.json"))
    var ok:=hashes.size()==47
    for f in hashes:
        ok=ok and FileAccess.get_sha256("res://assets/sfx/"+f)==hashes[f]
    check(ok,"47 exact approved material/buff WAV hashes, including retained sounds")
    check(hashes.get("tnt_break.wav")=="d3ede1d86df1685786bb91cf1454de079cd2db09308ca81232f5325cb253f211" and not hashes.has("tnt_hit_1.wav") and not hashes.has("tnt_hit_2.wav"),"softened TNT exact hash, no rejected 07 taps")
    var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/source/sfx-materials/selected-runtime-manifest.json"))
    var notice:=FileAccess.get_file_as_string("res://assets/licenses/Material-audio.txt")
    check(manifest.effects.size()==47,"per-file provenance for all runtime audio only")
    for e:Dictionary in manifest.effects:
        var stem:String=e.path.get_file().get_basename()
        var loaded:AudioStreamWAV=sfx.streams.get(stem)
        check(loaded!=null and absf(loaded.get_length()-float(e.duration_sec))<=1.0/44100.0,"actual imported selected duration "+stem)
        var correct:bool=e.license in ["https://creativecommons.org/publicdomain/zero/1.0/","https://creativecommons.org/licenses/by/3.0/","https://creativecommons.org/licenses/by-sa/3.0/"] and notice.contains(e.path) and notice.contains(e.license)
        for src in e.source_files:
            var source:Dictionary=manifest.sources[src]
            correct=correct and notice.contains(source.author) and notice.contains(source.license) and notice.contains(source.origin)
        check(correct,"actual per-file and source license credit "+stem)
    check(FileAccess.get_sha256("res://assets/licenses/Material-audio.txt")=="5a7aeabdd28704430fc80d704761dc3bbbff0994cf5120bb95cb32f53beb7514" and notice.contains("https://creativecommons.org/licenses/by-sa/3.0/") and cfg.get_value("preset.0","include_filter")=="assets/licenses/*.txt","full exact material audio credits retained in Android export")
    var g_hashes:Dictionary={"tap.wav":"61183db533c0e4642fc668a68ff273498a34dd588a6ee56e6a1803cf376ff103","tab.wav":"af71c268005e388c6a3d5073d5c8b0cd569d716fb8e4e2f9c890bff31878009e","craft.wav":"7669c93372c89ed4d7b616075d0c70a035d14a2ace5b8e65eb89d6b6f8c6c8dd"}
    var wav_count:=0
    for f in DirAccess.get_files_at("res://assets/sfx"):
        if f.ends_with(".wav"):wav_count+=1
    for f in DirAccess.get_files_at("res://assets/ui_sfx"):
        if f.ends_with(".wav"):wav_count+=1
    check(wav_count==50,"exactly 50 runtime material/buff/UI WAV")
    for f in g_hashes:check(FileAccess.get_sha256("res://assets/ui_sfx/"+f)==g_hashes[f],"exact approved UI feedback WAV "+f)
    check(FileAccess.get_sha256("res://assets/licenses/ui-feedback-cc0.txt")=="11c6a3254e10e0641ad5b52ed6e4fa40fb0b24d449c6ce9701be0a9ed7eea440","exact complete approved A CC0 attribution bundled")
    scene.close_settings()
    sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    if failures.is_empty():print("PASS ",count," material-audio asset/regression checks")
    else:print("FAIL ",failures)
    quit(0 if failures.is_empty() else 1)
