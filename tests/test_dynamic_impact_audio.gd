extends SceneTree

# Focused verification of actual selected streams, amplitude and real bonus routing.
var tests:=0
var failed:=0
func check(ok:bool,label:String)->void:
    tests+=1
    if not ok:failed+=1;printerr("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func arity(obj:Object,method:String)->int:
    for spec in obj.get_method_list():
        if spec.name==method:return spec.args.size()
    return 0
func voice(g:Node)->AudioStreamPlayer:
    return g.voices[g.last_slot]
func advance(sfx:Node,amount:float=1.0)->void:sfx.advance(amount)
func load_extra_for_test(sfx:Node,key:String,fallback:String)->void:
    # The integrated build imports real new WAVs. The isolated code checkout
    # can exercise the exact same selection path with distinct existing streams.
    if not sfx.streams.has(key):sfx.streams[key]=sfx.streams[fallback]
func get_cells(g:Node,kind:int)->Array[Vector2i]:
    var cells:Array[Vector2i]=[]
    for c:Vector2i in g.tiles:
        if g.tiles[c]==kind:cells.append(c)
    cells.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return a.y<b.y or (a.y==b.y and a.x<b.x))
    return cells
func run()->void:
    var g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await physics_frame
    var sfx:Node=g.sfx
    var supported:=arity(sfx,"request_hit")>=2 and arity(sfx,"request_break")>=2
    check(supported,"actual strength flows into hit and break API")
    check(arity(g,"_apply_block_strike")>=4 and arity(g,"break_cluster")>=5,"contact strength can be passed by actual mining transaction")
    if supported:
        sfx.reset();check(sfx.call("request_hit","stone",14),"weak hit dispatch")
        var weak_gain:=voice(sfx).volume_db;var weak_pitch:=voice(sfx).pitch_scale
        sfx.reset();check(sfx.call("request_hit","stone",99),"strong hit dispatch")
        check(voice(sfx).volume_db>=weak_gain+4.0 and voice(sfx).pitch_scale<weak_pitch,"strength changes both audible gain and pitch")
        sfx.reset();sfx.call("request_break","stone",14);var weak_break:=voice(sfx).volume_db
        sfx.reset();sfx.call("request_break","stone",99)
        check(voice(sfx).volume_db>=weak_break+2.0,"strength distinguishes fatal breaks")
        sfx.reset();sfx.request_hit("stone")
        check(is_equal_approx(voice(sfx).volume_db,-8.0),"legacy optional strength preserves ordinary gain")
    sfx.reset()
    Engine.time_scale=2.0
    check(sfx.request_hit("stone"),"2x first genuine hit")
    advance(sfx,0.075)
    check(sfx.request_hit("stone"),"2x genuine 75 ms impact not discarded")
    advance(sfx,0.03)
    check(not sfx.request_hit("hard"),"2x still rate-limits short stacked impacts")
    Engine.time_scale=1.0;sfx.reset();sfx.request_hit("stone");advance(sfx,0.075)
    check(not sfx.request_hit("hard"),"1x original 80 ms gate retained")
    # Add only to the local in-memory director if the independent asset work
    # has not yet been merged. Check every loaded variant within a cycle.
    for group in sfx.GROUPS:
        if group=="tnt":continue
        load_extra_for_test(sfx,group+"_hit_3","stone_hit_1" if group!="stone" else "hard_hit_1")
        load_extra_for_test(sfx,group+"_hit_4","ore_hit_1" if group!="ore" else "hard_hit_2")
        load_extra_for_test(sfx,group+"_break_2","stone_break" if group!="stone" else "hard_break")
        load_extra_for_test(sfx,group+"_break_3","ore_break" if group!="ore" else "hard_break")
        # Avoid alias duplicates in an isolated checkout for exact counting.
        if sfx.streams[group+"_break_3"]==sfx.streams[group+"_break_2"]:sfx.streams[group+"_break_3"]=sfx.streams["dirt_break"]
        for phase in ["hit","break"]:
            var count:=4 if phase=="hit" else 3
            var method:String="request_"+phase
            sfx.reset()
            var prior:AudioStream=null
            for cycle in range(2):
                var seen:Dictionary={}
                for i in count:
                    advance(sfx)
                    check(bool(sfx.call(method,group)),"variant request accepted: "+group+" "+phase)
                    var played:AudioStream=voice(sfx).stream
                    check(played!=prior,"no immediate repeat: "+group+" "+phase)
                    prior=played;seen[played]=true
                check(seen.size()==count,"all variants used in cycle: "+group+" "+phase)
    # Drive real block transactions, not just direct sound requests. Physical
    # strength changes only the voice, and not the accepted damage or RNG.
    g.reset_run();g.drop()
    var contact_cell:=Vector2i(-1,-1)
    var power:int=g._strike_power(false)
    for c:Vector2i in g.tiles:
        var k:int=g.tiles[c]
        if g.BLOCK_HP[k]>power*2 and not g.is_run_buff(k) and k!=g.TNT:
            contact_cell=c;break
    check(g.tiles.has(contact_cell),"real durable block exists for two partial hits")
    if g.tiles.has(contact_cell):
        var hp:int=g.block_hp_remaining(contact_cell)
        var state:int=g.rng.state
        sfx.reset()
        g._apply_block_strike(contact_cell,power,10,14)
        var soft_gain:=voice(sfx).volume_db
        check(g.block_hp_remaining(contact_cell)==hp-power,"weak real transaction applies original damage")
        sfx.reset()
        g._apply_block_strike(contact_cell,power,10,99)
        check(g.block_hp_remaining(contact_cell)==hp-power*2 and g.rng.state==state,"strong sound applies same damage, no gameplay RNG consumption")
        check(voice(sfx).volume_db>=soft_gain+4.0,"real transaction forwards impact strength to the selected voice")
    load_extra_for_test(sfx,"anvil_buff","drop")
    load_extra_for_test(sfx,"workbench_buff","break")
    g.reset_run();g.drop()
    for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
    var anvils:=get_cells(g,g.ANVIL);var benches:=get_cells(g,g.WORKBENCH)
    check(anvils.size()==3 and benches.size()==3,"authored buff cells discovered")
    if anvils.size()==3 and benches.size()==3:
        sfx.reset();g.durability=200;var p:int=g._strike_power(false)
        check(g._apply_block_strike(anvils[0],p,10),"a real repair is credited")
        check(sfx.play_count==1 and sfx.last_slot>=0 and voice(sfx).stream==sfx.streams["anvil_buff"],"one repair-specific cue replaces ordinary break")
        sfx.reset();g.durability=g.max_durability;g.wear_remainder=0
        check(g._apply_block_strike(anvils[1],p,10),"full HP anvil still consumed")
        check(sfx.last_slot<0 or voice(sfx).stream!=sfx.streams["anvil_buff"],"no false repair reward when already full")
        sfx.reset();var before:String=g.effective_tool
        check(g._apply_block_strike(benches[0],p,10) and g.effective_tool!=before,"real upgrade credited")
        check(sfx.play_count==1 and sfx.last_slot>=0 and voice(sfx).stream==sfx.streams["workbench_buff"],"one upgrade-specific cue replaces stone break")
        check(g.break_cluster(benches[0],true)==0 and sfx.play_count==1,"removed bonus never duplicates audio")
    sfx.reset();sfx.set_enabled(false)
    check(not bool(sfx.call("request_break","stone")) and sfx.active_voices()==0,"mute remains silent")
    sfx.set_enabled(true);sfx.reset();sfx.request_hit("hard");sfx.request_break("hard")
    check(sfx.active_voices()==1,"fatal immediate break supersedes held hit")
    check(sfx.request_break("tnt") and sfx.request("break") and sfx.active_voices()<=4,"TNT and terminal snap remain bounded")
    g.sfx.stop_all();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Dynamic impact audio: %d / %d"%[tests-failed,tests]);quit(0 if failed==0 else 1)
