extends SceneTree
# Regression: game contact clock remains a 60 Hz simulation, while sound leases
# and Android-equivalent hardware dispatch are paid in foreground wall time.
# No production hook, no user save, no physical vibration. Only backend
# dispatch is substituted; the real router, contact resolver and audio play.
class Recorder extends RefCounted:
    var g
    var events:Array[Dictionary]=[]
    func play_game(kind:String,ms:int,amp:float)->bool:
        events.append({"kind":kind,"ms":ms,"amp":amp,"t":g.active_run_seconds})
        return true
    func play_ui(_kind:String)->bool:return true
    func cancel()->void:pass

const SEED:="audit-final-0525-copper"
const ORDINARY:=["drop","soft","hard"]
var checks:=0
var failures:Array[String]=[]

func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures.append(label)
        print("FAIL: ",label)

func foreground(g)->void:
    g.mobile.focus_lost=false
    g.mobile.app_paused=false
    g.mobile.resume_required=false
    paused=g.manual_paused
    g.feedback.set_active(true)
    g.sync_run_speed()

func fixture(speed:int):
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await physics_frame
    var p=g.progression
    var data:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    data.selected_tool="copper";data.selected_world="ordinary"
    data.tools.copper.durability_rank=6;data.tools.copper.efficiency_rank=6
    data.seed_salt=SEED.sha256_text().substr(0,32)
    p._state=data;g.reset_run()
    g.sfx.set_enabled(false)
    g.feedback.set_preferences(false,true)
    var rec:=Recorder.new();rec.g=g;g.feedback.backend=rec
    foreground(g)
    ck(g.menu_play(),"fixture enters ordinary mine")
    g.drop()
    for i in speed:g.cycle_speed()
    ck(g.mode==g.FALLING and g.speed_index==speed,"actual speed "+str(speed))
    return g

func release(g)->void:
    if g.manual_paused:g.resume_run()
    foreground(g)
    if g.mode==g.FALLING and g.pause_run():
        g.request_end_run();g.confirm_end_run()
    g.feedback.backend.g=null
    g.sfx.stop_all();g.feedback.set_active(false)
    g.queue_free();await process_frame
    OS.delay_msec(150);await process_frame

func budget(events:Array[Dictionary])->Dictionary:
    var largest_ordinary:=0;var largest_total:=0;var min_gap:=100.0
    var budget_ok:=true
    for i in events.size():
        var e:Dictionary=events[i]
        var o:=0;var total:=0
        for j in range(i,-1,-1):
            # Avoid floating point wobble at the half-open one-second boundary.
            if float(e.t)-float(events[j].t)>=1.0-0.000001:break
            total+=int(events[j].ms)
            if events[j].kind in ORDINARY:o+=int(events[j].ms)
        largest_ordinary=maxi(largest_ordinary,o);largest_total=maxi(largest_total,total)
        if e.kind in ORDINARY and i>0:min_gap=minf(min_gap,float(e.t)-float(events[i-1].t))
        var limit:=220 if e.kind in ["snap","floor"] else 180
        budget_ok=budget_ok and total<=limit
    return {"ordinary":largest_ordinary,"total":largest_total,"gap":min_gap,"total_ok":budget_ok,"count":events.size()}

func natural(speed:int)->Dictionary:
    var g=await fixture(speed)
    var first:float=g.feedback.clock
    var sound_first:float=g.sfx.clock
    for i in 2401:
        if g.mode!=g.FALLING:break
        await physics_frame
    ck(g.mode==g.FALLING,"natural still falling at sample")
    var measures:=budget(g.feedback.backend.events)
    print("NATURAL_WALL ",speed," ",JSON.stringify(measures))
    ck(measures.count>30 and measures.ordinary<=110,"nominal ordinary haptic budget at "+str(speed))
    ck(measures.gap>=.14-.000001,"nominal ordinary haptic gap at "+str(speed))
    ck(measures.total_ok,"nominal total haptic budget at "+str(speed))
    ck(absf(g.feedback.clock-first-g.active_run_seconds)<.018,"game feedback wall clock at "+str(speed))
    ck(absf(g.sfx.clock-sound_first-g.active_run_seconds)<.018,"game audio wall clock at "+str(speed))
    var trace:Dictionary={"seed":g.layout_seed,"pick":g.pick.position,"angle":g.pick.rotation,"linear":g.pick.linear_velocity,"angular":g.pick.angular_velocity,"depth":g.depth_m(),"HP":g.durability,"wear":g.wear_remainder,"loot":g.progression.get_run_loot(),"contacts":g.contact_count,"destroyed":g.destroyed_count,"rng":g.rng.state}
    print("NATURAL_TRACE ",speed," ",JSON.stringify(trace))
    await release(g)
    return trace

func audible_lease(speed:int)->void:
    var g=await fixture(speed)
    # A short controlled no-contact window isolates the authored one-shot
    # from valid higher-priority preemptions, still via Game._physics_process.
    g.pick.freeze=true
    g.sfx.stop_all();g.sfx.set_enabled(true)
    await physics_frame
    var clip:AudioStream=g.sfx.streams["tnt_break"]
    var length:float=clip.get_length()
    var start:float=g.active_run_seconds
    ck(g.sfx.request_break("tnt"),"real TNT audio request "+str(speed))
    var slot:int=g.sfx.last_slot
    var player:AudioStreamPlayer=g.sfx.voices[slot]
    ck(player.pitch_scale==1.0 and AudioServer.playback_speed_scale==1.0,"authored pitch unchanged "+str(speed))
    while g.sfx.busy_until[slot]>0.0:await physics_frame
    var elapsed:float=g.active_run_seconds-start
    print("AUDIO_WALL ",speed," length=",length," elapsed=",elapsed)
    ck(elapsed>=length-.00001 and elapsed<=length+.025,"TNT lease covers full authored clip "+str(speed))
    ck(not player.playing,"lease relinquished at complete time")
    g.feedback.set_preferences(true,true)
    var ui_len:float=g.feedback.streams["craft"].get_length()
    start=g.active_run_seconds
    ck(g.feedback.ui("craft"),"UI one-shot starts "+str(speed))
    while g.feedback._ui_until>0.0:await physics_frame
    elapsed=g.active_run_seconds-start
    ck(elapsed>=ui_len-.00001 and elapsed<=ui_len+.025,"UI one-shot full lease "+str(speed))
    await release(g)

func lifecycle()->void:
    var g=await fixture(2)
    g.pick.freeze=true
    await physics_frame
    var before_feedback:float=g.feedback.clock
    var before_sound:float=g.sfx.clock
    var before_ui:float=g.feedback._ui_clock
    ck(g.pause_run(),"actual x2 pause")
    for i in 30:await process_frame
    ck(g.feedback.clock==before_feedback and g.sfx.clock==before_sound,"paused game feedback/audio clocks freeze")
    ck(g.feedback._ui_clock>before_ui,"foreground pause UI clock independent")
    ck(g.resume_run() and Engine.time_scale==2.0,"x2 resume restored")
    var pre:float=g.feedback.clock
    var run_before:float=g.active_run_seconds
    await physics_frame;await physics_frame
    ck(g.active_run_seconds>run_before and absf(g.feedback.clock-pre-(g.active_run_seconds-run_before))<.00001,"resumed clock at 120 real ticks/s")
    # Actual speed cycling while in the active run, not direct field writes.
    g.cycle_speed()
    ck(g.speed_index==0 and Engine.time_scale==1.0,"x2->x1")
    pre=g.feedback.clock;run_before=g.active_run_seconds
    await physics_frame;await physics_frame
    ck(g.active_run_seconds>run_before and absf(g.feedback.clock-pre-(g.active_run_seconds-run_before))<.00001,"x1 clock restored")
    g.cycle_speed();g.cycle_speed()
    ck(g.speed_index==2,"x1->x2")
    # OS lifecycle pause/resume requires explicit user resume; no stale pulse.
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    ck(paused and Engine.time_scale==1.0 and g.feedback.pending_kind.is_empty(),"inactive freezes and cancels")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    ck(g.manual_paused and paused and not g.mobile.resume_required and g.feedback.active and g.feedback.manual_paused,"focus return shows gated manual pause, only UI feedback active")
    ck(g.resume_run(),"explicit Continue from foreground pause")
    ck(Engine.time_scale==2.0,"foreground resumed speed")
    await release(g)
    ck(Engine.time_scale==1.0 and Engine.physics_ticks_per_second==60,"terminal/scene reset normal clock")

    g=await fixture(2)
    # Terminal strike on an actual contact: make the chosen tool near depletion.
    # This exercises the very tick which restores Engine.time_scale internally.
    g.durability=1;g.wear_remainder=0
    var last_feedback:float=g.feedback.clock
    var last_sound:float=g.sfx.clock
    var last_run:float=g.active_run_seconds
    for i in 600:
        last_feedback=g.feedback.clock;last_sound=g.sfx.clock;last_run=g.active_run_seconds
        await physics_frame
        if g.mode==g.ENDED:break
    ck(g.mode==g.ENDED and g.contact_count>0 and g.durability==0,"actual depleted terminal contact")
    ck(absf(g.active_run_seconds-last_run-1.0/120.0)<.00001,"terminal tick wall quantum")
    ck(absf(g.feedback.clock-last_feedback-1.0/120.0)<.00001 and absf(g.sfx.clock-last_sound-1.0/120.0)<.00001,"terminal tick captured pre-restore multiplier")
    await release(g)

func _run()->void:
    AudioServer.set_bus_mute(0,true)
    for speed in 3:
        await natural(speed)
        await audible_lease(speed)
    await lifecycle()
    print("Feedback wall clock ",checks-failures.size(),"/",checks," failures=",failures)
    quit(0 if failures.is_empty() else 1)
