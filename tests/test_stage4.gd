extends SceneTree
# Real Godot headless scene; no claim of Android audio hardware playback.
var count:=0
var failures:Array[String]=[]

func _initialize()->void:
    run.call_deferred()

func check(ok:bool,label:String)->void:
    count+=1
    if not ok:
        failures.append(label)
        push_error(label)

func run()->void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    var sfx:Node=scene.get_node_or_null("SoundDirector")
    if sfx==null:
        check(false,"bounded reusable sound director exists")
        check(scene.get("chips")!=null,"texture debris present")
        scene.queue_free()
        await process_frame
        quit(1)
        return
    check(sfx.voices.size()==4 and sfx.get_child_count()==4,"exact four reusable audio players")
    var keys:Array[String]=["drop","break","tnt_break","anvil_buff","workbench_buff"]
    for group in ["stone","dirt","gravel","ore","amethyst","hard"]:
        for phase in ["hit_1","hit_2","hit_3","hit_4","break","break_2","break_3"]:keys.append(group+"_"+phase)
    check(sfx.streams.size()==47 and keys.size()==47,"all 47 approved runtime SFX streams load once")
    for key in keys:
        var snd = sfx.streams.get(key)
        check(snd is AudioStreamWAV and snd.get_length()>0.03 and snd.get_length()<=0.55 and snd.mix_rate==44100 and not snd.stereo and snd.format==AudioStreamWAV.FORMAT_16_BITS and snd.loop_mode==AudioStreamWAV.LOOP_DISABLED,"short mono PCM resource "+key)
    scene.drop()
    check(int(sfx.requests.get("drop",0))==1 and sfx.play_count==1,"drop produces one sound")
    scene.drop()
    check(int(sfx.requests.get("drop",0))==1,"duplicate drop emits no new sound")
    await ticks(140)
    check(scene.contact_count>0 and sfx.play_count>1,"real falling contacts triggered impacts")
    check(scene.chips.size()<=scene.MAX_CHIPS and scene.chips.all(func(f):return f.has_all(["tex","src","cell"]) and not f.has("glint")),"real run texture debris bounded without separate glint")
    check(sfx.active_voices()<=4 and sfx.max_active<=4,"real impact voice budget four")
    var timer:float=sfx.clock
    var fx_state:Array=scene.chips.duplicate(true)
    var played:int=sfx.play_count
    scene.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(paused and sfx.active_voices()==0,"foreground loss stops all active voices")
    for voice:AudioStreamPlayer in sfx.voices:
        check(not voice.playing,"voice stopped on pause")
    for i in range(10):await process_frame
    check(sfx.clock==timer and fx_state==scene.chips,"effect timers frozen while paused")
    scene.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(paused and sfx.play_count==played,"foreground recovery does not replay audio")
    var p:=InputEventScreenTouch.new()
    p.index=0;p.position=Vector2(240,480);p.pressed=true
    scene.mobile.handle_event(p,1000)
    p=InputEventScreenTouch.new()
    p.index=0;p.position=Vector2(240,480);p.pressed=false
    scene.mobile.handle_event(p,1050)
    check(paused and sfx.play_count==played,"background resume requires explicit native Continue, arbitrary tap stays paused")
    var continue_pos:Vector2=scene.front.pause_action_rect("continue",scene.mobile.safe_area).get_center()
    p=InputEventScreenTouch.new()
    p.index=0;p.position=continue_pos;p.pressed=true
    scene.mobile.handle_event(p,1200)
    p=InputEventScreenTouch.new()
    p.index=0;p.position=continue_pos;p.pressed=false
    scene.mobile.handle_event(p,1250)
    check(not paused and sfx.play_count==played,"native Continue does not emit drop or replay sound")
    scene.reset_run()
    check(scene.chips.is_empty(),"restart clears all FX")
    check(sfx.active_voices()==0 and sfx.play_count==0 and sfx.clock==0.0,"restart clears voices, counters and audio clock")
    var tnt_cell:=find_cell(scene,scene.TNT)
    var broken:int=scene.break_cluster(tnt_cell)
    check(broken>1 and int(sfx.requests.get("tnt_break",0))==1 and sfx.play_count==1,"TNT cluster triggers one request and one sound, not per neighbour")
    check(scene.chips.size()>=8 and scene.chips.size()<=12 and scene.chips.all(func(f):return not scene.tiles.has(f.cell)),"TNT compact texture burst originates in actual destroyed cells")
    scene.break_cluster(tnt_cell)
    check(int(sfx.requests.get("tnt_break",0))==1 and sfx.play_count==1,"duplicate TNT cell no sound")
    var old_rng:int=scene.rng.state
    var ore_cell:=find_cell(scene,scene.GOLD)
    var ore_tex:Texture2D=scene.terrain_texture(ore_cell)
    scene._spawn_chips(ore_cell,ore_tex,5)
    check(scene.rng.state==old_rng and scene.chips[-1].tex==ore_tex,"presentation particles use separate RNG and actual ore texture")
    for i in range(75):scene._spawn_chips(ore_cell,ore_tex,5)
    check(scene.chips.size()==scene.MAX_CHIPS,"bounded particle stress")
    check(scene.chips.all(func(f):return f.tex==ore_tex and f.size>=4 and f.size<=8 and f.life<=0.45 and Rect2(0,0,64,64).encloses(f.src)),"stress uses valid actual texture crops only")
    scene._update_fx(0.46)
    check(scene.chips.is_empty(),"short visual effects expire fully")

    scene.reset_run()
    scene.drop()
    var c:=find_cell(scene,scene.GOLD)
    check(scene.tiles[c]==scene.GOLD,"fixture contact is ore")
    var score:int=scene.scores
    scene._apply_block_strike(c,3,5)
    check(scene.tiles.has(c) and scene.scores==score and scene.block_crack_stage(c)>=0 and scene.chips.size()==1,"nonfatal ore hit cracks and emits one fragment, no reward")
    sfx.advance(0.15)
    scene._apply_block_strike(c,3,5)
    sfx.advance(0.15)
    scene.chips.clear()
    check(scene._apply_block_strike(c,3,5) and scene.scores-score==10 and scene.chips.size()>=4 and scene.chips.size()<=6 and scene.chips.all(func(f):return f.cell==c),"same ore reward after three accepted strikes without floating numbers")
    check(int(sfx.requests.get("ore_break",0))==1 and int(sfx.requests.get("ore_hit",0))==2,"two partial hits and one fatal ore sound, no duplicate break")
    scene.reset_run()
    sfx.request_break("stone")
    var first:int=sfx.play_count
    for i in range(20):sfx.request_break("stone")
    check(sfx.play_count==first and sfx.rate_dropped>=20,"global impact rate limit suppresses rapid hits")
    for i in range(10):
        sfx.advance(0.081)
        sfx.request_break("hard")
        check(sfx.active_voices()<=4,"voices remain bounded during rapid bursts")
    sfx.reset()
    for i in range(4):
        if i>0:sfx.advance(0.081)
        sfx.request_break("hard")
    check(sfx.active_voices()==4,"four normal impact voices occupied")
    var before_snap:int=sfx.play_count
    check(sfx.request("break") and sfx.play_count==before_snap+1 and sfx.active_voices()==4 and sfx.max_active==4 and sfx.priority.has(3),"priority snap really preempts one lower voice, never exceeds pool")
    var stored = sfx.streams["ore_break"]
    sfx.streams.erase("ore_break")
    sfx.advance(0.1)
    var safe_count:int=sfx.play_count
    check(not sfx.request_break("ore") and sfx.play_count==safe_count,"missing sound skips safely")
    sfx.streams["ore_break"]=stored
    scene.reset_run()
    scene.drop()
    scene.durability=0
    scene._finish(false)
    check(int(sfx.requests.get("break",0))==1 and scene.chips.is_empty(),"depleted tool emits one snap without invented tool fragments")
    scene._finish(false)
    check(int(sfx.requests.get("break",0))==1,"repeated finish does not replay snap")
    scene.reset_run()
    scene.drop()
    scene.pick.position.y=(scene.RunLayout.SURFACE_ROW+44)*scene.CELL
    scene.deepest_y=scene.pick.position.y
    scene._sync_window()
    check(scene.mode==scene.FALLING and scene.depth_m()==44 and int(sfx.requests.get("break",0))==0,"old floor depth is still falling without pickaxe snap")
    scene.reset_run()
    check(scene.chips.is_empty(),"final reset leaves clean staged feedback")
    check(ProjectSettings.get_setting("application/config/version")=="0.5.33","version 0.5.33")
    var cfg:=ConfigFile.new()
    check(cfg.load("res://export_presets.cfg")==OK and cfg.get_value("preset.0.options","version/code")==41 and cfg.get_value("preset.0.options","version/name")=="0.5.33","Android upgrade code 41")
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100) # headless-only audio thread drain
    await process_frame
    if failures.is_empty():print("PASS ",count," stage 4 checks")
    else:print("FAIL ",failures)
    quit(0 if failures.is_empty() else 1)

func ticks(n:int)->void:
    for _i in range(n):await physics_frame

# Select an actual generated tile; never assume the old authored coordinates.
func find_cell(g,kind:int)->Vector2i:
    for c:Vector2i in g.tiles:
        if g.tiles[c]==kind:return c
    assert(false,"required generated material "+str(kind))
    return Vector2i(-1,-1)
