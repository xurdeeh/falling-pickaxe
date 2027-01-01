extends SceneTree
# Cold restart with a genuinely accepted portal. Run on a fresh isolated APPDATA.
const P=preload("res://scripts/progression.gd")
var checks:=0
var bad:=0
func ck(condition:bool,label:String)->void:
    checks+=1
    if not condition:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func start(file:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func stop(g)->void:
    g.free();paused=false;await process_frame
func _run()->void:
    var file:="user://warp-cold-fresh-%d.json"%Time.get_ticks_usec()
    var p=P.new(file)
    var state:Dictionary=p.snapshot();state.seed_salt="00112233445566778899aabbccddeeff"
    ck(p._commit(state),"isolated seed fixture")
    var g=await start(file);g._build_ready_preview("",2);g.drop()
    var fallback:=OS.get_cmdline_user_args().has("fallback")
    var portal:=Vector2i(-1,-1)
    var portals:Array[Vector2i]=[]
    for pair in 100:
        for c in g.layout.energy_overlay(pair):
            if g.layout.energy_overlay(pair)[c]==55:
                portals.append(c)
        if portals.size()>=4:break
    for c in portals:
        g._load_chunk(g.RunLayout.chunk_index(c.y))
        var center:Vector2=g.cell_to_local(c)+Vector2.ONE*30.0
        if fallback:
            var left:Vector2i=g.layout.warp_target(c)
            center.x+=-60.0 if left.x==c.x else 60.0
        g._commit_energy_pose(center,Vector2(0,120))
        var legal:Vector2=g._prepare_energy_warp(c)
        if legal==Vector2.INF or (fallback and absf(legal.x-center.x)<=60.0):continue
        portal=c;break
    ck(portal.x>=0,"actual safe warp found")
    if bad:await stop(g);quit(1);return
    var resource:String=g.layout.warp_reward_resource(portal)
    var old_y:float=g.absolute_pick_y()
    var old_hp:int=g._health_units()
    var blocks:int=g.destroyed_count
    var charge:int=g.ability.charge
    var loot:Dictionary=g.progression.get_run_loot()
    ck(g._apply_block_strike(portal,g._strike_power(false),5),"actual accepted direct warp")
    var metres:float=(g.absolute_pick_y()-old_y)/g.CELL
    var amount:int=clampi(floori(4.0*metres),8,16)
    ck(metres>=2.0 and metres<=4.0,"actual safe vertical travel")
    ck(g.progression.get_run_warp_bonus()=={resource:amount},"one reward matches actual measured displacement")
    ck(g.destroyed_count==blocks+1 and g._health_units()==old_hp and g.ability.charge==charge and g.progression.get_run_loot()==loot,"no skipped cells/charge/loot or portal wear")
    ck(g.progression._artifact_changes.is_empty(),"reward creates no artifact discovery")
    g.save_checkpoint()
    var data:Dictionary=P.Checkpoint.read(P.new(file))
    ck(data.get("version")== (7 if fallback else 6) and data.get("receipt",{}).get("version")== (4 if fallback else 3),"physical warp creates compatible checkpoint/receipt")
    # Invalid runtime evidence must not overwrite the last good sidecar.
    var original_sidecar:=FileAccess.get_sha256(file+".checkpoint")
    var key:String=g.progression._warp_key(portal)
    var award:Dictionary=g.progression._warp_awards[key].duplicate(true)
    g.progression._warp_awards[key].amount=17
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"invalid runtime amount cannot overwrite good checkpoint")
    g.progression._warp_awards[key]=award
    var journal_before:Dictionary=g.journal.chunks.duplicate(true)
    g.journal.chunks={}
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"unconsumed portal evidence cannot overwrite good checkpoint")
    g.journal.chunks=journal_before
    var before:Dictionary=g.progression.snapshot();var pose:Vector2=g.pick.position
    await stop(g);g=await start(file)
    ck(g.mode==g.FALLING and g.manual_paused and g.pick.position.is_equal_approx(pose),"resume paused at same pose")
    ck(g.progression.get_run_warp_bonus()=={resource:amount} and g.ability.charge==charge and g.progression.get_run_loot()==loot,"exact bonus survives cold restart, isolated ledgers")
    g._load_chunk(g.RunLayout.chunk_index(portal.y))
    ck(not g.tiles.has(portal) and g.journal.destroyed(portal),"portal gone after chunk re-stream")
    ck(not g.progression.record_warp_bonus(portal,resource,amount,g.run_token,metres),"replayed reward blocked")
    ck(g.resume_run(),"manual resume")
    g.save_checkpoint()
    await stop(g);g=await start(file)
    ck(g.manual_paused and g.progression.get_run_warp_bonus()=={resource:amount},"repeat checkpoint does not lose or duplicate bonus")
    ck(g.resume_run(),"second manual resume")
    g._finish(false,"manual")
    ck(g.result_summary().get("saved",false),"settled once")
    ck(g.progression.snapshot().resources[resource]==before.resources[resource]+amount and g.progression.snapshot().collection.blocks==before.collection.blocks+1,"only inventory award, one physical block")
    ck(g.result_summary().get("warp_bonus")=={resource:amount},"result accurately displays warp award")
    var after:Dictionary=g.progression.snapshot()
    await stop(g);g=await start(file)
    ck(g.mode==g.READY and g.progression.get_run_warp_bonus().is_empty() and g.progression.snapshot()==after,"new game has no leaked bonus or replay")
    await stop(g)
    print("Warp cold ",checks-bad,"/",checks)
    quit(1 if bad else 0)
