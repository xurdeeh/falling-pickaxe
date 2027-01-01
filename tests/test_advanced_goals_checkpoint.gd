extends SceneTree
# Real generated terrain and native physics, no injected blocks/charge/contact.
const P=preload("res://scripts/progression.gd")
const G=preload("res://scripts/advanced_goals.gd")
var checks:=0
var bad:=0
var file:="user://goals-cold-native.json"
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: "+what)
func _initialize()->void:_run.call_deferred()
func start():
    var g=load("res://game.tscn").instantiate()
    g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    var write:bool=args.has("write")
    if write:
        var p=P.new(file)
        var s:=p.snapshot();s.seed_salt="early-growth-27".sha256_text().substr(0,32)
        ck(p._commit(s),"isolated seed")
        p=null
    var g=await start()
    if write:
        g.drop()
        var ticks:=0
        while g.mode==g.FALLING and ticks<9000:
            await physics_frame;ticks+=1
            if g.ability_status().usable:g.activate_ability()
            if g.goals.s.direct>=20 and g.goals.s.energy_mask>0 and g.goals.s.ability_successes>0 and g._health_units()>50000:break
        ck(g.mode==g.FALLING,"natural pre-terminal proof")
        ck(g.goals.s.direct>=20 and g.goals.s.energy_mask>0 and g.goals.s.ability_successes>0,"real useful energy + ability")
        if g.mode==g.FALLING:
            g.pause_run()
            g.save_checkpoint()
            var d:=P.Checkpoint.read(P.new(file))
            ck(not d.is_empty() and d.receipt.pending.advanced==g.goals.snapshot(),"checkpoint contains exact telemetry")
            var snapshot_file:=FileAccess.open(file+".goal-fixture",FileAccess.WRITE)
            snapshot_file.store_string(JSON.stringify(g.goals.snapshot()));snapshot_file.close()
            # A recomputed outer checksum is not enough to invent energy.
            # Replace only the isolated test sidecar, then restore exact bytes.
            var cp_path:=file+".checkpoint"
            var original:=FileAccess.get_file_as_bytes(cp_path)
            var forged:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(cp_path).substr(65))
            forged.receipt.pending.advanced.energy_mask=int(forged.receipt.pending.advanced.energy_mask)|8
            var body:=JSON.stringify(forged,"",true,true)
            var handle:=FileAccess.open(cp_path,FileAccess.WRITE)
            handle.store_string(body.sha256_text()+"\n"+body);handle.close()
            ck(P.Checkpoint.read(P.new(file)).is_empty(),"invented Warp without committed proof rejected")
            forged=JSON.parse_string(original.get_string_from_utf8().substr(65))
            forged.receipt.pending.advanced.pickups.growth=int(forged.receipt.pending.advanced.pickups.growth)+1
            body=JSON.stringify(forged,"",true,true)
            handle=FileAccess.open(cp_path,FileAccess.WRITE)
            handle.store_string(body.sha256_text()+"\n"+body);handle.close()
            ck(P.Checkpoint.read(P.new(file)).is_empty(),"invented typed pickup cannot fit independent journal")
            forged=JSON.parse_string(original.get_string_from_utf8().substr(65))
            forged.receipt.pending.advanced.growth_cells=[[7,16000000]]
            body=JSON.stringify(forged,"",true,true)
            handle=FileAccess.open(cp_path,FileAccess.WRITE)
            handle.store_string(body.sha256_text()+"\n"+body);handle.close()
            ck(P.Checkpoint.read(P.new(file)).is_empty(),"invented distant contact absent from journal rejected")
            handle=FileAccess.open(cp_path,FileAccess.WRITE);handle.store_buffer(original);handle.close()
            ck(not P.Checkpoint.read(P.new(file)).is_empty(),"original exact checkpoint still readable")
    else:
        var expected:Variant=JSON.parse_string(FileAccess.get_file_as_string(file+".goal-fixture"))
        ck(g.manual_paused and g.mode==g.FALLING,"separate process restored paused run")
        var canonical:=G.canonical_run(expected,g.progression._run,{"depth":g.depth_m(),"tnt":g.tnt_count},g.progression.get_run_loot(),g.ability.required())
        ck(not canonical.is_empty() and g.goals.snapshot()==canonical,"cold evidence canonical exact")
        ck(g.resume_run(),"manual resume")
        var ticks:=0
        while g.mode==g.FALLING and ticks<12000:
            await physics_frame;ticks+=1
            if g.ability_status().usable:g.activate_ability()
        ck(g.mode==g.ENDED and g.result_summary().get("saved",false),"native resumed run settled")
        var after:Dictionary=g.progression.snapshot()
        ck(after.last_run_id==1,"one settlement")
        var m:Dictionary=after.advanced_goals
        ck(m.tactics&1!=0 and m.energy_runs.reduce(func(a,b):return a+b,0)>0,"native ability and energy permanent credit")
        var clone=P.new(file)
        ck(clone.snapshot()==after,"cold settled state exact")
        ck(not clone.finish_run(99,false,1),"no replay")
    print("ADVANCED NATIVE ",checks-bad,"/",checks," mode ",args," depth ",g.depth_m()," telemetry ",g.goals.snapshot())
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame
    quit(1 if bad>0 else 0)
