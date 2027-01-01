extends SceneTree
# Cross-feature proof from generated v3 terrain. A deterministic test selects
# real cells; all landing, direct damage, receipt, save, and claim code is native.
const P=preload("res://scripts/progression.gd")
const G=preload("res://scripts/advanced_goals.gd")
var checks:=0
var bad:=0
var file:="user://warp-goals-combined-%d.json"%Time.get_ticks_usec()
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func start():
    var g=load("res://game.tscn").instantiate()
    g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    g.set_physics_process(false)
    return g
func stop(g)->void:
    g.free();paused=false;await process_frame
func ruin_cp(blob:Dictionary)->void:
    var body:=JSON.stringify(blob,"",true,true)
    var f:=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
    f.store_string(body.sha256_text()+"\n"+body);f.close()
func read_cp()->Dictionary:
    return P.Checkpoint.read(P.new(file))
func gather(g,target:int)->void:
    for c:Vector2i in g.tiles.keys():
        if int(g.goals.s.warp)>=target:break
        if not g._ability_ordinary(c) or abs(c.y-g._ability_pick_cell().y)>6:continue
        for hit in 15:
            if not g.tiles.has(c) or g.mode!=g.FALLING:break
            if g._apply_block_strike(c,g._strike_power(false),5):break
func _run()->void:
    var p=P.new(file);var d:Dictionary=p.snapshot()
    d.seed_salt="00112233445566778899aabbccddeeff"
    ck(p._commit(d),"isolated profile")
    for run in 2:
        var g=await start()
        g.drop()
        ck(g.mode==g.FALLING and g.layout_version==3 and g.goals.s.from_start,"new current profile begins full v3 evidence")
        var portal:=Vector2i(-1,-1)
        for pair in 100:
            for c:Vector2i in g.layout.energy_overlay(pair):
                if int(g.layout.energy_overlay(pair)[c])!=55:continue
                g._load_chunk(g.RunLayout.chunk_index(c.y))
                g._commit_energy_pose(g.cell_to_local(c)+Vector2.ONE*30.,Vector2(0,120))
                if g._prepare_energy_warp(c)!=Vector2.INF:portal=c;break
            if portal.x>=0:break
        ck(portal.x>=0,"actual certified portal")
        if portal.x<0:await stop(g);quit(1);return
        var hosts:Array=g._warp_cells.duplicate()
        ck(not hosts.is_empty(),"solid host footprint")
        ck(g._apply_block_strike(portal,g._strike_power(false),5),"real primary portal strike")
        var key:String=g.progression._warp_key(portal)
        var proof:Dictionary=g.progression._warp_awards.get(key,{})
        ck(not proof.is_empty() and proof.landing.size()==hosts.size(),"exact host receipt")
        ck(g.goals.s.pickups.warp==1 and g.goals.s.energy_mask==8 and g.goals.s.warp==0
            and g.goals.s.physical.is_empty() and g.goals.s.direct==0 and not g.goals.s.flags.has("extra_warp"),"one actual source, zero host/depth goal credit")
        ck(g.destroyed_count==1 and g.special_removed==1 and g.ability.charge==0
            and g.progression.get_run_loot().is_empty(),"landing never contributes to physical/charge/tally")
        for host:Vector2i in hosts:ck(g.journal.value(host)==-2,"only landing sentinel")
        ck(not g._apply_block_strike(portal,g._strike_power(false),5) and g.goals.s.pickups.warp==1,"same source cannot replay")
        g.save_checkpoint()
        var cp:=read_cp()
        ck(not cp.is_empty() and cp.version==7 and cp.layout_version==3 and cp.receipt.version==4
            and cp.receipt.pending.advanced==g.goals.snapshot(),"checkpoint v7 + receipt v4 + exact typed evidence")
        if cp.is_empty():await stop(g);quit(1);return
        var raw:=FileAccess.get_file_as_bytes(file+".checkpoint")
        var forged:Dictionary=JSON.parse_string(raw.get_string_from_utf8().substr(65))
        forged.receipt.pending.advanced.physical[proof.resource]=1
        forged.receipt.pending.advanced.direct=1
        ruin_cp(forged)
        ck(read_cp().is_empty(),"cannot promote depth award to direct/physical goal")
        forged=JSON.parse_string(raw.get_string_from_utf8().substr(65))
        forged.receipt.pending.advanced.pickups.warp=2
        ruin_cp(forged)
        ck(read_cp().is_empty(),"extra source without another erased special rejected")
        forged=JSON.parse_string(raw.get_string_from_utf8().substr(65))
        forged.receipt.pending.blocks+=hosts.size()
        ruin_cp(forged)
        ck(read_cp().is_empty(),"cannot count -2 landing cells as physical blocks")
        var rw:=FileAccess.open(file+".checkpoint",FileAccess.WRITE);rw.store_buffer(raw);rw.close()
        await stop(g)
        g=await start()
        ck(g.manual_paused and g.layout_version==3 and g.goals.s.warp==0 and g.goals.s.pickups.warp==1
            and not g.warp_vfx.active(),"cold genuine warp restored without effect replay")
        ck(g.resume_run(),"manual resume")
        gather(g,7)
        ck(g.goals.s.warp==7 and not g.goals.s.flags.has("extra_warp"),"seven real direct breaks not enough")
        g.save_checkpoint()
        ck(not read_cp().is_empty(),"partial trial persisted")
        await stop(g);g=await start()
        ck(g.manual_paused and g.goals.s.warp==7 and g.resume_run(),"partial exact cold resume")
        gather(g,8)
        ck(g.goals.s.warp==8 and g.goals.s.flags.has("extra_warp") and g.goals.s.direct>=8,
            "eighth real direct break completes actual hard trial")
        g.save_checkpoint()
        var final_cp:=read_cp()
        ck(not final_cp.is_empty() and final_cp.receipt.pending.advanced.flags.has("extra_warp"),"exact terminal proof")
        if final_cp.is_empty():await stop(g);quit(1);return
        var raw_final:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
        g._finish(false,"manual")
        ck(g.result_summary().saved and G.progress(g.progression.snapshot(),"extra_warp")==run+1,"one unit settled")
        var settled:Dictionary=g.progression.snapshot()
        await stop(g)
        # Reproduce already-paid receipt survival after durable primary rename.
        var f:=FileAccess.open(file+".settlement",FileAccess.WRITE)
        f.store_string(JSON.stringify(raw_final.receipt));f.close()
        p=P.new(file)
        ck(p.snapshot()==settled and G.progress(p.snapshot(),"extra_warp")==run+1,"already-paid advanced receipt cannot repay")
        ck(not p.finish_run(99,false,1),"retired token cannot replay")
        p=null
    p=P.new(file)
    var price:Dictionary=p.Challenges.GOALS.extra_warp
    var old:int=p.snapshot().resources[price.reward]
    ck(p.claim_challenge("extra_warp") and p.snapshot().resources[price.reward]==old+price.amount,"real challenge yields exact approved ordinary reward")
    ck(not p.claim_challenge("extra_warp"),"one claim")
    p=P.new(file)
    ck(not p.claim_challenge("extra_warp") and p.snapshot().resources[price.reward]==old+price.amount,"cold claim replay blocked")
    print("WARP GOALS COMBINED ",checks-bad,"/",checks)
    quit(1 if bad else 0)
