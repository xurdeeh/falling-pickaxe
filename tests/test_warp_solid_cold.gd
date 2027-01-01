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
    var g=await start(file);g.drop()
    var portal:=Vector2i(-1,-1)
    var portals:Array[Vector2i]=[]
    var deep:=OS.get_cmdline_user_args().has("deep")
    var growth:=OS.get_cmdline_user_args().has("growth")
    if growth:
        var growth_cell:=Vector2i(-1,-1)
        for pair in 100:
            var ov:Dictionary=g.layout.energy_overlay(pair)
            for c:Vector2i in ov:
                if int(ov[c])==53:growth_cell=c;break
            if growth_cell.x>=0:break
        ck(growth_cell.x>=0,"actual Growth host exists")
        g._load_chunk(g.RunLayout.chunk_index(growth_cell.y))
        ck(g._apply_block_strike(growth_cell,g._strike_power(false),5),"real Growth pickup")
        ck(g._energy_size>1.0 and g.energy.growth_ticks>0,"physically enlarged capsules")
        g.speed_limit=2;g.speed_index=2;g.sync_run_speed()
    for pair in range(40 if deep else 0,100):
        for c in g.layout.energy_overlay(pair):
            if g.layout.energy_overlay(pair)[c]==55:
                portals.append(c)
        if portals.size()>=4:break
    if deep and not portals.is_empty():
        for index in g.loaded_chunks.keys():g._unload_chunk(index)
        g.row_offset=(portals[0].y/16)*16-16
        g.camera_y=300.0;g.render_camera_abs=g.absolute_camera_y()
    for c in portals:
        g._load_chunk(g.RunLayout.chunk_index(c.y))
        var center:Vector2=g.cell_to_local(c)+Vector2.ONE*30.0
        g._commit_energy_pose(center,Vector2(0,120))
        var legal:Vector2=g._prepare_energy_warp(c)
        if legal==Vector2.INF:continue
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
    var landing:Dictionary=g.progression.get_run_warp_landing()
    var expected:Dictionary=landing.duplicate(true)
    expected[resource]=int(expected.get(resource,0))+amount
    ck(not landing.is_empty() and g.progression.get_run_warp_bonus()==expected,"actual blocks and measured displacement separately credited")
    ck(g.destroyed_count==blocks+1 and g._health_units()==old_hp and g.ability.charge==charge and g.progression.get_run_loot()==loot,"no skipped cells/charge/loot or portal wear")
    ck(g.progression._artifact_changes.is_empty(),"reward creates no artifact discovery")
    g.save_checkpoint()
    var data:Dictionary=P.Checkpoint.read(P.new(file))
    ck(data.get("version")==7 and data.get("layout_version")==3 and data.get("receipt",{}).get("version")==4,"physical warp creates new checkpoint/receipt")
    # Invalid runtime evidence must not overwrite the last good sidecar.
    var original_sidecar:=FileAccess.get_sha256(file+".checkpoint")
    var key:String=g.progression._warp_key(portal)
    var award:Dictionary=g.progression._warp_awards[key].duplicate(true)
    for landed in award.landing:
        var c:Vector2i=g.progression._warp_cell(landed)
        ck(g.journal.destroyed(c) and not g.tiles.has(c),"claimed block physically removed")
        ck(c in g.layout.warp_landing_cells(portal),"no skipped or unrelated mining")
    g.progression._warp_awards[key].amount=17
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"invalid runtime amount cannot overwrite good checkpoint")
    g.progression._warp_awards[key]=award
    var distant:=award.duplicate(true)
    var exit_x:=int(award.exit[0])
    distant.origin[0]=exit_x-119000 if exit_x<=(portal.x*60000+30000) else exit_x+119000
    g.progression._warp_awards[key]=distant
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"unreachable distant origin rejected even with bounded displacement")
    g.progression._warp_awards[key]=award
    var claims:Dictionary=award.landing
    var landed_key:String=claims.keys()[0]
    var landed_cell:Vector2i=g.progression._warp_cell(landed_key)
    var forged:=award.duplicate(true);forged.landing[landed_key]="diamond_ore"
    g.progression._warp_awards[key]=forged
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"rare/fake material cannot enter landing ledger")
    forged=award.duplicate(true);forged.landing.erase(landed_key)
    g.progression._warp_awards[key]=forged
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"unclaimed carve marker cannot silently migrate to direct ledger")
    # Removing both a declared cell and its marker used to evade the
    # ledger-count coherence check, leaving solid stone at the landing.
    var original_entry:=int(g.journal.value(landed_cell))
    g.journal._set_entry(landed_cell,0)
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"missing whole-footprint cell cannot be restored as solid")
    g.journal.save_damage(landed_cell,{"hp":1,"budget":2.0,"paid":100})
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"cracked whole-footprint cell cannot be restored as solid")
    g.journal._set_entry(landed_cell,original_entry)
    g.progression._warp_awards[key]=award
    # Independent decoder validation on adversarial wire data (not just
    # the runtime save path).
    var original_blob:=FileAccess.get_file_as_bytes(file+".checkpoint")
    var raw:Dictionary=JSON.parse_string(original_blob.get_string_from_utf8().substr(65))
    raw.receipt.warp[key].landing.erase(landed_key)
    var ci:int=g.RunLayout.chunk_index(landed_cell.y)
    var si:int=g.RunLayout.cell_slot(landed_cell)
    var rows:Array=raw.cells.duplicate(true)
    for row in rows:
        if int(row[0])==ci and int(row[1])==si:raw.cells.erase(row)
    for cracked in [false,true]:
        if cracked:raw.cells.append([ci,si,1|(4<<8)|(100<<16)])
        var wire:=JSON.stringify(raw,"",true,true)
        var corrupted=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
        corrupted.store_string(wire.sha256_text()+"\n"+wire);corrupted.close()
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"wire rejects missing or cracked undeclared footprint")
    var restore=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
    restore.store_buffer(original_blob);restore.close()
    g.journal.mark_destroyed(landed_cell)
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"direct destruction marker cannot be recounted as portal loot")
    g.journal.mark_warp_host(landed_cell)
    var journal_before:Dictionary=g.journal.chunks.duplicate(true)
    g.journal.chunks={}
    ck(not P.Checkpoint.save(g) and FileAccess.get_sha256(file+".checkpoint")==original_sidecar,"unconsumed portal evidence cannot overwrite good checkpoint")
    g.journal.chunks=journal_before
    var before:Dictionary=g.progression.snapshot();var pose:Vector2=g.pick.position
    ck(g.warp_vfx.active(),"presentation active immediately after actual warp")
    # Synthetic extra pending card verifies the whole non-persistent queue is
    # discarded after cold restore, not just the first real Warp card.
    g.warp_vfx.defer_notice(g.art[g.EnergyBuffs.SHIELD],"Щит","test-only pending",g.EnergyBuffs.SHIELD)
    ck(g.warp_vfx._pending_notices.size()==2,"multiple transient cards exist at suspend")
    var interrupted_at:float=g.warp_vfx.elapsed()
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    for frame in 4:await process_frame
    ck(g.get_tree().paused and g.warp_vfx.elapsed()==interrupted_at,"OS suspend freezes warp presentation with simulation")
    await stop(g);g=await start(file)
    ck(not g.warp_vfx.active() and not g.warp_vfx.has_pending_notice() and g.pick_face.visible,"cold checkpoint never replays warp presentation")
    ck(is_equal_approx(g.camera.position.y,g.visual_camera_y()),"cold restore retains ordinary camera position")
    ck(g.mode==g.FALLING and g.manual_paused and g.pick.position.is_equal_approx(pose),"resume paused at same pose")
    if growth:ck(g._energy_size>1.0 and g.energy.growth_ticks>0,"enlarged collision shape survives cold resume")
    ck(g.progression.get_run_warp_bonus()==expected and g.ability.charge==charge and g.progression.get_run_loot()==loot,"exact bonus survives cold restart, isolated ledgers")
    g._load_chunk(g.RunLayout.chunk_index(portal.y))
    ck(not g.tiles.has(portal) and g.journal.destroyed(portal),"portal gone after chunk re-stream")
    for claimed in claims:
        var c:Vector2i=g.progression._warp_cell(claimed)
        g._unload_chunk(g.RunLayout.chunk_index(c.y));g._load_chunk(g.RunLayout.chunk_index(c.y))
        ck(not g.tiles.has(c) and g.journal.value(c)==-2,"real landing cell stays removed after re-stream")
    ck(not g.progression.record_warp_bonus(portal,resource,amount,g.run_token,metres),"replayed reward blocked")
    ck(g.resume_run(),"manual resume")
    g.save_checkpoint()
    await stop(g);g=await start(file)
    ck(g.manual_paused and g.progression.get_run_warp_bonus()==expected,"repeat checkpoint does not lose or duplicate bonus")
    ck(g.resume_run(),"second manual resume")
    g._finish(false,"manual")
    ck(g.result_summary().get("saved",false),"settled once")
    for id in expected.keys():
        ck(g.progression.snapshot().resources[id]==before.resources[id]+expected[id],"each host and bonus paid once")
    ck(g.progression.snapshot().collection.blocks==before.collection.blocks+(2 if growth else 1),"separate award never inflates direct block stats")
    ck(g.result_summary().get("warp_bonus")==expected,"result accurately displays warp award")
    var after:Dictionary=g.progression.snapshot()
    await stop(g);g=await start(file)
    ck(g.mode==g.READY and g.progression.get_run_warp_bonus().is_empty() and g.progression.snapshot()==after,"new game has no leaked bonus or replay")
    await stop(g)
    print("Warp cold ",checks-bad,"/",checks)
    quit(1 if bad else 0)
