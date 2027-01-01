extends SceneTree
# Diagnostic only: reads the isolated, real mixer bus before a muted Master.
# Do not use a fixed FPS here. Driver latency excludes Android hardware/speakers.
func _initialize()->void:_run.call_deferred()
func _run()->void:
    AudioServer.set_bus_mute(0,true)
    var bus:=AudioServer.bus_count
    AudioServer.add_bus(bus);AudioServer.set_bus_name(bus,"ImpactProbe")
    var cap:=AudioEffectCapture.new();cap.buffer_length=.50
    AudioServer.add_bus_effect(bus,cap)
    var s=load("res://scripts/sound_director.gd").new();root.add_child(s)
    for v in s.voices:v.bus="ImpactProbe"
    var failures:=0
    await create_timer(.15).timeout
    for group in ["stone","hard","ore","dirt","gravel","amethyst"]:
        s.reset()
        for kind in ["hit","tap"]:
            s.advance(.40)
            cap.clear_buffer()
            var ok:bool=s.request_hit(group,48) if kind=="hit" else s.request_contact(group,4)
            await create_timer(.22).timeout
            var audio:=cap.get_buffer(cap.get_frames_available())
            var first:=-1;var peak:=0.;var squares:=0.
            for i in audio.size():
                var val:=maxf(absf(audio[i].x),absf(audio[i].y))
                if val>.0005 and first<0:first=i
                peak=maxf(peak,val);squares+=val*val
            print("MIXER ",group," ",kind," dispatched=",ok," frames=",audio.size()," onset_ms=",1000.*first/AudioServer.get_mix_rate()," peak_db=",linear_to_db(peak)," rms_db=",linear_to_db(sqrt(squares/maxi(1,audio.size()))))
            if not ok or first<0 or peak>=1.:failures+=1
    s.stop_all();s.queue_free();await process_frame
    print("MIXER_DRIVER ",AudioServer.get_driver_name()," fails=",failures)
    quit(1 if failures>0 else 0)
