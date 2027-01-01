extends SceneTree
# Cross-revision handoff: run make against authentic release 001de462, then
# open against the v3 candidate with the same isolated user directory.
# Do not synthesize checksum/receipt files.
const P=preload("res://scripts/progression.gd")
var checks:=0
var bad:=0
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func start(file:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func stop(g)->void:
    g.free();paused=false;await process_frame
func hashes(layout)->Array:
    var values:=[]
    for i in [0,1,2,7,21]:
        var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
        h.update(layout.chunk(i).to_byte_array());values.append(h.finish().hex_encode())
    return values
func equal_counts(a:Dictionary,b:Dictionary)->bool:
    if a.size()!=b.size():return false
    for key in a:
        if not b.has(key) or a[key]!=b[key]:return false
    return true
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=2 or not args[0] in ["make","open"] or not args[1].is_valid_int():
        printerr("invalid fixture args");quit(2);return
    var file:="user://warp-public-v6-handoff-"+String(args[1])
    if args[0]=="make":
        if FileAccess.file_exists(file):printerr("fixture id already used");quit(2);return
        var p=P.new(file);var d:Dictionary=p.snapshot()
        d.seed_salt="00112233445566778899aabbccddeeff"
        ck(p._commit(d),"isolated release profile")
        var g=await start(file);g.drop();g.set_physics_process(false)
        ck(g.layout_version==2,"authentic release default v2")
        var portal:=Vector2i(-1,-1)
        for pair in 100:
            for c:Vector2i in g.layout.energy_overlay(pair):
                if g.layout.energy_overlay(pair)[c]!=55:continue
                g._load_chunk(g.RunLayout.chunk_index(c.y))
                g._commit_energy_pose(g.cell_to_local(c)+Vector2.ONE*30.,Vector2(0,120))
                if g._prepare_energy_warp(c)!=Vector2.INF:portal=c;break
            if portal.x>=0:break
        ck(portal.x>=0,"actual legal release portal")
        if bad:await stop(g);quit(1);return
        ck(g._apply_block_strike(portal,g._strike_power(false),5),"real release-specific strike")
        var reward:Dictionary=g.progression.get_run_warp_bonus()
        ck(reward.size()==1 and int(reward.values()[0])>=8 and g.ability.charge==0 and g.destroyed_count==1,
            "old receipt reward without host loot or ability charge")
        g.save_checkpoint()
        var cp:Dictionary=P.Checkpoint.read(P.new(file))
        ck(cp.get("version")==6 and cp.get("receipt",{}).get("version")==3,"public release emitted exact v6/receipt3")
        var data:={"profile":FileAccess.get_sha256(file),"checkpoint":FileAccess.get_sha256(file+".checkpoint"),
            "map":hashes(g.layout),"seed":g.layout_seed,"portal":[portal.x,portal.y],
            "x":g.pick.position.x,"y":g.pick.position.y,"hp":g._health_units(),
            "charge":g.ability.charge,"blocks":g.destroyed_count,"loot":g.progression.get_run_loot(),"reward":reward}
        var f:=FileAccess.open(file+".expected",FileAccess.WRITE);f.store_string(JSON.stringify(data));f.close()
        await stop(g)
    else:
        var data=JSON.parse_string(FileAccess.get_file_as_string(file+".expected"))
        if not data is Dictionary:printerr("missing fixture");quit(2);return
        var g=await start(file);g.set_physics_process(false)
        ck(g.mode==g.FALLING and g.manual_paused and g.layout_version==2,"release active layout stays v2")
        ck(g.layout_seed==data.seed and hashes(g.layout)==data.map,"exact five generated chunk hashes unchanged")
        ck(FileAccess.get_sha256(file)==data.profile and FileAccess.get_sha256(file+".checkpoint")==data.checkpoint,
            "paused recovery preserves original profile and sidecar bytes")
        ck(g.pick.position.is_equal_approx(Vector2(data.x,data.y)) and g._health_units()==int(data.hp)
            and g.ability.charge==int(data.charge) and g.destroyed_count==int(data.blocks),"same pose, wear, charge and physical count")
        ck(equal_counts(g.progression.get_run_warp_bonus(),data.reward) and equal_counts(g.progression.get_run_loot(),data.loot),
            "old bonus does not gain v3 hosts retroactively")
        var portal:=Vector2i(int(data.portal[0]),int(data.portal[1]))
        g._load_chunk(g.RunLayout.chunk_index(portal.y))
        ck(not g.tiles.has(portal) and g.journal.destroyed(portal),"already used portal stays gone")
        ck(not g.warp_vfx.active() and not g.warp_vfx.has_pending_notice() and g.pick_face.visible,"no old visual replay")
        var before:Dictionary=g.progression.snapshot()
        ck(g.resume_run(),"manual resume")
        g._finish(false,"manual")
        ck(g.result_summary().saved and equal_counts(g.result_summary().warp_bonus,data.reward),"old receipt settled once")
        var after:Dictionary=g.progression.snapshot()
        for id in data.reward:
            ck(int(after.resources[id])==int(before.resources[id])+int(data.reward[id]),"exact old reward settled")
        await stop(g);g=await start(file)
        ck(g.mode==g.READY and g.progression.snapshot()==after and g.progression.get_run_warp_bonus().is_empty(),"second cold launch cannot double pay")
        await stop(g)
    print("Release v6 handoff ",args[0]," ",checks-bad,"/",checks)
    quit(1 if bad else 0)
