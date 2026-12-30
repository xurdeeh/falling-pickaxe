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
        for i in [1,2]:
            check(request_and_check(sfx,group,"hit",group+"_hit_%d.wav"%i,-8.0),"material hit imported actual gain "+group+str(i))
        check(request_and_check(sfx,group,"break",group+"_break.wav",-6.0),"material break actual gain "+group)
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
    check(ProjectSettings.get_setting("application/config/version")=="0.5.30","0.5.30 project version")
    var cfg:=ConfigFile.new()
    check(cfg.load("res://export_presets.cfg")==OK and cfg.get_value("preset.0.options","version/code")==38 and cfg.get_value("preset.0.options","version/name")=="0.5.30","Android upgrade code 38")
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
    var ok:=hashes.size()==21
    for f in hashes:
        ok=ok and FileAccess.get_sha256("res://assets/sfx/"+f)==hashes[f]
    check(ok,"21 exact approved material WAV hashes, including two retained sounds")
    check(hashes.get("tnt_break.wav")=="d3ede1d86df1685786bb91cf1454de079cd2db09308ca81232f5325cb253f211" and not hashes.has("tnt_hit_1.wav") and not hashes.has("tnt_hit_2.wav"),"softened TNT exact hash, no rejected 07 taps")
    var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/source/sfx-materials/selected-runtime-manifest.json"))
    var notice:=FileAccess.get_file_as_string("res://assets/licenses/Material-audio.txt")
    check(manifest.effects.size()==21,"per-file provenance for all runtime audio only")
    for e:Dictionary in manifest.effects:
        var stem:String=e.path.get_file().get_basename()
        var loaded:AudioStreamWAV=sfx.streams.get(stem)
        check(loaded!=null and absf(loaded.get_length()-float(e.duration_sec))<=1.0/44100.0,"actual imported selected duration "+stem)
        var correct:bool=e.license in ["https://creativecommons.org/publicdomain/zero/1.0/","https://creativecommons.org/licenses/by/3.0/","https://creativecommons.org/licenses/by-sa/3.0/"] and notice.contains(e.path) and notice.contains(e.license)
        for src in e.source_files:
            var source:Dictionary=manifest.sources[src]
            correct=correct and notice.contains(source.author) and notice.contains(source.license) and notice.contains(source.origin)
        check(correct,"actual per-file and source license credit "+stem)
    check(FileAccess.get_sha256("res://assets/licenses/Material-audio.txt")=="ccaa50b6c981589431c9b71de45ac9da5f7c5b710817a421971aea28d7aeb9dc" and notice.contains("https://creativecommons.org/licenses/by-sa/3.0/") and cfg.get_value("preset.0","include_filter")=="assets/licenses/*.txt","full exact material audio credits retained in Android export")
    var g_hashes:Dictionary={"tap.wav":"8fe29ab1bd051cc6056b53295ef907cc70cc4beaf9cf8c9e885dc58340f5b5b2","tab.wav":"9e1d84469cfc13589c69b0cc965597b3ed17fc0dce5e23d06e02ac6cd984eafc","craft.wav":"54273c08bb3ed6b108682609f548ae0f59407c5ecb72f8b384eae6326b3de35d"}
    var wav_count:=0
    for f in DirAccess.get_files_at("res://assets/sfx"):
        if f.ends_with(".wav"):wav_count+=1
    for f in DirAccess.get_files_at("res://assets/ui_sfx"):
        if f.ends_with(".wav"):wav_count+=1
    check(wav_count==24,"exactly 24 runtime WAV retained")
    for f in g_hashes:check(FileAccess.get_sha256("res://assets/ui_sfx/"+f)==g_hashes[f],"exact approved UI feedback WAV "+f)
    check(FileAccess.get_sha256("res://assets/licenses/ui-feedback-cc0.txt")=="36fa6c525343a7f48b9064637522acb558caac4969fbded36b33f311f50f2c32","exact complete G CC0 attribution bundled")
    scene.close_settings()
    sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    if failures.is_empty():print("PASS ",count," material-audio asset/regression checks")
    else:print("FAIL ",failures)
    quit(0 if failures.is_empty() else 1)
