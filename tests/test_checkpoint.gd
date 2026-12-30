extends SceneTree
const P=preload("res://scripts/progression.gd")
const Pref=preload("res://scripts/feedback_preferences.gd")
var path:="user://checkpoint-"+str(Time.get_ticks_usec())
var count:=0
func ck(condition:bool,what:String):
    if not condition:
        printerr("FAIL: ",what)
        quit(1)
    count+=1
func _initialize():run.call_deferred()
func start():
    var g=load("res://game.tscn").instantiate()
    g.progress_path=path
    g.feedback_path=""
    g.start_in_menu=false
    root.add_child(g)
    await process_frame
    return g
func run():
    var a=Pref.new(path+".prefs")
    var b=Pref.new(path+".prefs")
    ck(a.set_enabled("sound",false) and b.set_enabled("vibration",false),"writes")
    ck(Pref.new(path+".prefs").snapshot()=={"sound":false,"vibration":false},"independent preferences")
    a=Pref.new(path+".reverse")
    b=Pref.new(path+".reverse")
    ck(a.set_enabled("vibration",false) and b.set_enabled("sound",false),"reverse writes")
    ck(Pref.new(path+".reverse").snapshot()=={"sound":false,"vibration":false},"reverse independent preferences")
    var g=await start()
    g.drop()
    for i in 1880:await physics_frame
    ck(FileAccess.file_exists(path+".checkpoint"),"periodic")
    g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    var loot=g.progression.get_run_loot()
    var trial_state=[g.trial_healthy,g.trial_burst]
    var hp=g._health_units()
    var pos=g.pick.position
    var prev=g.progression.snapshot()
    var seed=g.layout_seed
    var journal=g.journal.chunks.duplicate(true)
    var data=FileAccess.get_file_as_bytes(path+".checkpoint")
    var partial=FileAccess.open(path+".checkpoint.tmp",FileAccess.WRITE)
    partial.store_buffer(data.slice(0,40))
    partial.close()
    ck(not loot.is_empty() and not journal.is_empty(),"mined")
    g.free()
    paused=false
    g=await start()
    ck(g.manual_paused and g.mode==g.FALLING and g.progression.active(),"paused")
    ck(trial_state==[g.trial_healthy,g.trial_burst],"trial records resume")
    ck(g._health_units()==hp and g.pick.position.is_equal_approx(pos) and g.layout_seed==seed,"pose and health")
    ck(g.progression.get_run_loot()==loot and g.journal.chunks==journal,"ledger")
    ck(g.resume_run(),"resume")
    for i in 120:await physics_frame
    var total=g.progression.get_run_loot()
    g._finish(false,"manual")
    ck(g.result_summary().get("saved",false),"finish")
    for id in total:ck(g.progression.snapshot().resources[id]==prev.resources[id]+total[id],"credit "+id)
    g.free()
    var f=FileAccess.open(path+".checkpoint",FileAccess.WRITE)
    f.store_buffer(data)
    f.close()
    g=await start()
    ck(g.mode==g.READY and g.progression.snapshot().last_run_id==1,"no duplicate")
    g.drop()
    g.save_checkpoint()
    g.free()
    f=FileAccess.open(path+".checkpoint",FileAccess.WRITE)
    f.store_string("corrupt")
    f.close()
    g=await start()
    ck(g.mode==g.READY and g.progression.snapshot().last_run_id==1,"corrupt ignored")
    g.free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    await verify_endless()
    print("Checkpoint checks ",count)
    quit()

func verify_endless():
    path+="-endless"
    var g=await start()
    var model=g.progression
    var late=model._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    late.base_levels.forge=7
    late.base_levels.lift=4
    late.base_levels.repair=3
    late.selected_tool="legendary"
    ck(model._commit(late),"durable late fixture")
    g.reset_run()
    ck(g.open_main_menu(false) and g.menu_endless(),"enter endless")
    g.drop()
    for i in 2100:await physics_frame
    g.save_checkpoint()
    var trial_state=[g.trial_healthy,g.trial_burst]
    var hp=g._health_units()
    var loot=model.get_run_loot()
    var journal=g.journal.chunks.duplicate(true)
    var old=model.snapshot()
    var effective=g.effective_tool
    g.free()
    paused=false
    g=await start()
    ck(g.mode==g.FALLING and g.manual_paused and g.active_world=="endless","endless restore paused")
    ck(g.effective_tool==effective and g._health_units()==hp and g.journal.chunks==journal,"endless exact state")
    ck(g.progression.get_run_loot()==loot and g.progression.snapshot()==old,"no early settlement")
    ck(g.resume_run(),"endless resume")
    for i in 220:await physics_frame
    var p=g.progression
    var end_loot=p.get_run_loot()
    # Simulate termination after the final receipt but before the profile rename.
    var receipt=p._make_settlement_receipt()
    receipt.pending=p._pending_values(p._state,g.active_world,g.active_tool,g.depth_m(),"manual",roundi(g.active_run_seconds*1000))
    receipt.pending.blocks=g.destroyed_count
    receipt.pending.tnt=g.tnt_count
    receipt.pending.burst=g.trial_burst
    receipt.pending.healthy=g.trial_healthy
    receipt.pending.artifacts={}
    var f=FileAccess.open(path+".settlement",FileAccess.WRITE)
    f.store_string(JSON.stringify(receipt))
    f.close()
    g.free()
    g=await start()
    ck(g.mode==g.ENDED and g.result_summary().saved,"receipt wins over checkpoint")
    var settled=g.progression.snapshot()
    for id in end_loot:ck(settled.resources[id]==old.resources[id]+end_loot[id],"final ledger "+id)
    ck(settled.last_run_id==old.last_run_id+1,"one result")
    g.free()
    g=await start()
    ck(g.mode==g.READY and g.progression.snapshot()==settled,"cold reopening idempotent")
    g.free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
