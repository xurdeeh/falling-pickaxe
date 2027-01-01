extends SceneTree
# Cold boot uses a fresh Game and Progression every time. Never reads the player profile.
const P=preload("res://scripts/progression.gd")
const EMPTY:={"growth_ticks":0,"rage_hits":0,"shield_hits":0}
var count:=0
var bad:=0
func ck(condition:bool,what:String)->void:
    count+=1
    if not condition:bad+=1;printerr("FAIL: ",what)
func _initialize()->void:_run.call_deferred()
func start(path:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=path;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func stop(g)->void:
    g.free();paused=false;await process_frame
func _run()->void:
    var file:="user://energy-cold-isolated-%d.json"%Time.get_ticks_usec()
    var p=P.new(file)
    var state:Dictionary=p.snapshot();state.seed_salt="00112233445566778899aabbccddeeff"
    ck(p._commit(state),"isolated reservation fixture")
    var g=await start(file)
    ck(g.get("layout_version")==3,"fresh game opts into current layout")
    if bad:await stop(g);quit(1);return
    g.drop()
    var consumed:={}
    for pair in 100:
        if consumed.size()==3:break
        var overlay:Dictionary=g.layout.energy_overlay(pair)
        for c:Vector2i in overlay:
            var kind:int=overlay[c]
            if kind not in [53,54,56] or consumed.has(kind):continue
            g._load_chunk(g.RunLayout.chunk_index(c.y))
            ck(g._apply_block_strike(c,g._strike_power(false),2.0),"real accepted interaction "+str(kind))
            consumed[kind]=c
    ck(consumed.size()==3,"all three energy effects collected")
    var effects:Dictionary=g.energy.snapshot()
    ck(effects.growth_ticks>0 and effects.rage_hits>0 and effects.shield_hits>0,"all effects armed")
    var pose:Vector2=g.pick.position;var health:int=g._health_units()
    var journal:Dictionary=g.journal.chunks.duplicate(true)
    var was_grown:bool=g._energy_size>1.0
    var before:=FileAccess.get_file_as_bytes(file)
    g.save_checkpoint()
    var blob:Dictionary=P.Checkpoint.read(P.new(file))
    ck(blob.get("energy")==effects and blob.get("version")==7,"v7 snapshot exact")
    await stop(g);g=await start(file)
    ck(g.manual_paused and g.layout_version==3,"cold resume to paused current layout")
    ck((g._energy_size>1.0)==was_grown,"applied collider and artwork keep their frozen size")
    ck(g.energy.snapshot()==effects and g.journal.chunks==journal,"cold resume preserves all counters and removed cells")
    ck(g.pick.position.is_equal_approx(pose) and g._health_units()==health,"no move, wear or free repair")
    ck(FileAccess.get_file_as_bytes(file)==before,"profile was not rewritten")
    for kind in consumed:
        var c:Vector2i=consumed[kind]
        g._load_chunk(g.RunLayout.chunk_index(c.y))
        ck(not g.tiles.has(c),"pickup remains absent on re-stream "+str(kind))
    # Same genuine consumed Growth tile, but a snapshot at a contact that
    # had no clearance to expand yet. Reopening must NOT move the tool or
    # force growth through a wall before the next approved physics step.
    await stop(g)
    var pending_size:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
    pending_size.grown=false
    var frozen:=JSON.stringify(pending_size,"",true,true)
    var pf=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
    pf.store_string(frozen.sha256_text()+"\n"+frozen);pf.close()
    g=await start(file)
    ck(g.manual_paused and g.energy.snapshot()==effects and g._energy_size==1.0,"deferred growth stays small on cold pause")
    ck(g.pick.position.is_equal_approx(pose),"pending growth never displaces the saved pose")
    ck(g.resume_run(),"can explicitly resume")
    g._finish(false,"manual")
    ck(g.result_summary().saved,"terminal receipt settles")
    await stop(g);g=await start(file)
    ck(g.mode==g.READY and g.energy.snapshot()==EMPTY,"new game has no leaked buffs or old journal")
    await stop(g)
    # An authentic v4 field set and the reserved v1 seed must stay v4 through
    # a second cold boot even when the new game default is generation 3.
    file+="-legacy";g=await start(file);g.drop();g.save_checkpoint()
    var raw=JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
    raw.version=4;raw.erase("energy");raw.erase("grown");raw.erase("layout_version")
    var data:=JSON.stringify(raw,"",true,true)
    await stop(g)
    var f=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
    f.store_string(data.sha256_text()+"\n"+data);f.close()
    g=await start(file)
    ck(g.manual_paused and g.layout_version==1 and g.layout.energy_overlay(0).is_empty(),"real v4 stays on exact original terrain")
    ck(g.energy.snapshot()==EMPTY and g.resume_run(),"legacy effects stay empty and resume")
    g.save_checkpoint()
    raw=JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
    ck(raw.version==4 and not raw.has("energy"),"re-saved legacy schema unchanged")
    await stop(g);g=await start(file)
    ck(g.manual_paused and g.layout_version==1,"second cold legacy resume remains legacy")
    await stop(g)
    print("Energy checkpoint cold ",count-bad,"/",count)
    quit(1 if bad else 0)
