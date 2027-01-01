extends "res://tests/test_stage5_workshop_input.gd"
const P=preload("res://scripts/progression.gd")
const C=preload("res://scripts/challenges.gd")

class FailedSave extends "res://scripts/progression.gd":
    func _commit(_next:Dictionary)->bool:return false

func capture(name:String)->void:
    var folder:=OS.get_environment("TRIAL_OUTPUT")
    if folder.is_empty():return
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(folder.path_join(name+".png"))==OK,"capture")

# A v15 journal crossing an old block threshold must grant exactly the same
# claim as a v15 primary which finished saving before the update.
func check_v15_journal(blocks:int)->void:
    var path:="user://trial-legacy-%d-%d.json"%[Time.get_ticks_usec(),blocks]
    var old=P.new(path)
    var run:Dictionary=old.begin_run()
    for i in blocks:old.record_block("stone",run.token)
    var receipt:Dictionary=old._make_settlement_receipt()
    receipt.before.version=15
    Fixtures.strip_mastery(receipt.before)
    receipt.before.collection.challenges.erase("records")
    receipt.pending=old._pending_values(old.snapshot(),"ordinary","wood",40,"natural",30000)
    receipt.pending.merge({"blocks":blocks,"tnt":0,"artifacts":{}})
    for pair in [[path,receipt.before],[path+".settlement",receipt]]:
        var f:=FileAccess.open(pair[0],FileAccess.WRITE)
        f.store_string(JSON.stringify(pair[1]));f.close()
    var recovered=P.new(path)
    var state:Dictionary=recovered.snapshot()
    check(not recovered.profile_blocked() and state.last_run_id==1 and state.resources.stone==blocks,"v15 journal credited once")
    check(state.collection.challenges.records.legacy_blocks==blocks,"v15 journal preserves old block record")
    for id in C.OLD_GOALS:
        var eligible:bool=blocks>=C.OLD_GOALS[id]
        check(recovered.claim_challenge(id)==eligible and not recovered.claim_challenge(id),"v15 journal threshold and single claim "+id)
    var fresh:Dictionary=P.new(path).snapshot()
    check(fresh==recovered.snapshot(),"v15 journal cold idempotence")
    if blocks==249:
        var later:Dictionary=recovered.begin_run()
        for i in 500:recovered.record_block("stone",later.token)
        check(recovered.finish_run(50,false,later.token),"fresh v17 run settles after recovery")
        check(not recovered.claim_challenge("mine") and not recovered.claim_challenge("master"),"v17 run cannot unlock retired block goals")

func run()->void:
    for threshold in [249,250,499,500]:check_v15_journal(threshold)
    var path:="user://trials-%d.json"%Time.get_ticks_usec()
    var model=P.new(path)
    for i in 2:
        var token:int=model.begin_run().token
        for j in 8:model.record_block("diamond_ore",token)
        check(model.finish_run(47,false,token,"natural",60,117,2),"finish")
    var state=model.snapshot()
    check(C.completed_count(state)==0,"no cumulative completions")
    for id in C.GOALS:check(not model.claim_challenge(id),"no cumulative award "+id)
    check(C.progress(state,"gems")==8 and C.progress(state,"breaker")==117,"best of two")
    var old=state.duplicate(true)
    Fixtures.strip_temple(old)
    old.version=7
    old.collection.erase("challenges");old.collection.erase("artifacts")
    old.best_depth.ordinary=51
    var migrated=model._normalize(old)
    check(C.available(migrated,"depth") and C.progress(migrated,"blast")==0 and migrated.resources==state.resources,"v7 record only")
    var bad=state.duplicate(true)
    bad.collection.challenges.claimed.blast=true
    check(model._normalize(bad).is_empty(),"invalid claim")
    var token:int=model.begin_run().token
    check(model.finish_run(46,false,token,"manual",70,129,3),"earn")
    var broken=FailedSave.new(path)
    var before=broken.snapshot()
    check(not broken.claim_challenge("blast") and broken.snapshot()==before,"atomic failure")
    var g=load("res://game.tscn").instantiate()
    g.progress_path=path
    g.feedback_path=""
    g.start_in_menu=true
    root.add_child(g)
    await process_frame
    var book=g.front.collection
    tap(g.front.menu_action_rect("collection",g.mobile.safe_area).get_center())
    tap(book._hits().tab3.get_center())
    check(book.opened and book.tab==3 and book._hits().has("claim_blast"),"open via touch")
    check(C.completed_count(book.profile)==1,"unclaimed challenge counts")
    await capture("challenges")
    tap(Vector2(360,328))
    tap(Vector2(360,328))
    check(not book._hits().has("claim_blast") and book.profile.resources.copper_ore==6,"double tap")
    check(C.completed_count(book.profile)==1,"claim does not change completed count")
    await capture("challenges-claimed")
    for i in [1,2,3,4,5,6,7,8,9,0]:
        tap(Vector2(370,865))
        check(book.trial_page==i,"navigation")
        if i>0:await capture("challenges-page"+str(i+1))
    tap(Vector2(107,865))
    check(book.trial_page==9,"previous")
    tap(Vector2(46,45))
    check(not book.opened,"close")
    g.queue_free()
    await process_frame
    model=P.new(path)
    check(model.snapshot().resources.copper_ore==6 and not model.claim_challenge("blast"),"persisted")
    check(model.snapshot().collection.seen==before.collection.seen,"no fake discoveries")
    model=P.new("")
    model._state=Fixtures.historical_all(model)
    for world in ["ordinary","fire","void"]:
        model._state.selected_world=world
        token=model.begin_run().token
        for j in 15:
            model.record_block("diamond_ore",token)
            model.record_block("gold_ore",token)
        for key in ["stone","dirt","coal_ore","copper_ore","iron_ore","red_ore"]:
            for j in 15:model.record_block(key,token)
        check(not model.claim_challenge("depth"),"active")
        check(model.finish_run(250,false,token,"natural",150,500,4,5,250),"world "+world)
    for id in C.GOALS:
        if String(id).begins_with("extra_"):
            check(not model.claim_challenge(id),"no retroactive new award "+id)
            continue
        if id in ["guardian","abyss"]:
            check(not model.claim_challenge(id),"no late award outside its world")
            continue
        var goal=C.GOALS[id]
        var start:int=model.snapshot().resources[goal.reward]
        check(model.claim_challenge(id) and not model.claim_challenge(id) and model.snapshot().resources[goal.reward]==start+goal.amount,"single "+id)
    var late=P.new("")
    late._state=late._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    check(late.select_world("temple"),"open temple")
    for pair in [[10,19],[9,20],[10,20]]:
        token=late.begin_run().token
        for n in pair[0]:late.record_block("rune",token)
        for n in pair[1]:late.record_block("tide_crystal",token)
        check(late.finish_run(120,false,token),"temple settlement")
        check(C.available(late.snapshot(),"guardian")== (pair==[10,20]),"one run only "+str(pair))
    for meters in [255,256]:
        token=late.begin_run("endless").token
        check(late.finish_run(meters,false,token),"endless settlement")
        check(C.available(late.snapshot(),"abyss")== (meters==256),"threshold "+str(meters))
    for id in ["guardian","abyss"]:
        var goal=C.GOALS[id]
        var start:int=late.snapshot().resources[goal.reward]
        check(late.claim_challenge(id) and not late.claim_challenge(id) and late.snapshot().resources[goal.reward]==start+goal.amount,"late reward once "+id)
    check(late._normalize(late.snapshot())==late.snapshot(),"late records round trip")
    var legacy=model.snapshot()
    legacy.version=15
    Fixtures.strip_mastery(legacy)
    legacy.collection.challenges.erase("records")
    legacy.collection.challenges.claimed.erase("master")
    legacy.collection.challenges.claimed.erase("sturdy")
    var upgraded=model._normalize(legacy)
    check(C.completed_count(upgraded)==9,"legacy paid and pending goals count once")
    check(not upgraded.is_empty() and not C.available(upgraded,"mine") and C.available(upgraded,"master"),"legacy paid and pending rewards")
    var near=P.new("")
    token=near.begin_run().token
    for key in ["stone","dirt","coal_ore","copper_ore","iron_ore","red_ore","gold_ore","diamond_ore"]:
        for j in (14 if key=="stone" else 15):near.record_block(key,token)
    check(near.finish_run(250,false,token,"natural",60,150,3,4,249),"near thresholds")
    for id in ["mine","master","sturdy"]:check(not C.available(near.snapshot(),id),"one short "+id)
    OS.delay_msec(200)
    await process_frame
    print("Challenges ",tests-failures,"/",tests)
    quit(int(failures>0))
