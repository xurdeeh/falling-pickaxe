extends SceneTree
var failures:=0
func expect(ok:bool,label:String)->void:
    if not ok:failures+=1;printerr("FAIL ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var s=load("res://scripts/sound_director.gd").new();root.add_child(s)
    for speed in [1.0,1.5,2.0]:
        Engine.time_scale=speed
        for group in ["stone","hard","ore","amethyst","dirt","gravel"]:
            s.reset()
            s.request_hit("stone")
            s.advance((5.0/60.0)/speed)
            expect(s.request_contact(group,4),"strong new "+group+" contact audible at x"+str(speed))
            expect(not s.request_contact(group,4),"no repeated scrape")
        s.reset();s.request_hit("ore");s.advance(.02/speed)
        expect(not s.request_contact("ore",6),"do not double the primary")
        s.advance(.1);expect(not s.request_contact("ore",1),"do not mask imminent hit")
    Engine.time_scale=1.;s.reset()
    var g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await physics_frame;g.drop();g.set_physics_process(false)
    var c:=Vector2i(-1,-1)
    for p:Vector2i in g.tiles:
        if g.tiles[p]==g.STONE:c=p;break
    expect(g.tiles.has(c),"durable actual cell exists")
    g.sfx.reset()
    g.sfx.request_break("ore");g.sfx.advance(.033)
    var hp:int=g.block_hp_remaining(c)
    var count:int=g.sfx.play_count;var tick:=Engine.get_physics_frames()
    g._apply_block_strike(c,g._strike_power(false),5,50)
    expect(g.block_hp_remaining(c)<hp and g.sfx.play_count==count+1 and g.sfx.last_kind=="stone" and g.sfx.last_phase=="hit" and Engine.get_physics_frames()==tick,"secondary ore audio cannot mute real primary strike on the same physics tick")
    var held:int=g.sfx.last_slot;var was:AudioStream=g.sfx.voices[held].stream
    expect(not g.sfx.request_break("stone") and g.sfx.voices[held].stream==was,"same-material collateral never cuts off primary attack")
    g.sfx.stop_all();s.stop_all();g.queue_free();s.queue_free();await process_frame;await process_frame;OS.delay_msec(80)
    print("PRIMARY IMPACT REGRESSION failures=",failures);quit(1 if failures>0 else 0)
