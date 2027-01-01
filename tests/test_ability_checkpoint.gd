extends SceneTree
const P=preload("res://scripts/progression.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const A=preload("res://scripts/tool_ability.gd")
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func path(tag:String)->String:return "user://ability-cp-%s-%d.json"%[tag,Time.get_ticks_usec()]
func read_blob(file:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
func put(file:String,blob:Dictionary)->void:
    var data=JSON.stringify(blob,"",true,true)
    var f=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
    f.store_string(data.sha256_text()+"\n"+data);f.close()
# Reconstruct the genuine pre-mastery profile bytes for old checkpoint tests.
func downgrade_profile(file:String,blob:Dictionary)->void:
    blob.receipt.before.version=16;F.strip_mastery(blob.receipt.before)
    blob.receipt.pending.erase("advanced")
    for suffix in ["",".bak"]:
        if not FileAccess.file_exists(file+suffix):continue
        var raw:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file+suffix))
        raw.version=16;F.strip_mastery(raw)
        var f=FileAccess.open(file+suffix,FileAccess.WRITE);f.store_string(JSON.stringify(raw));f.close()
func game(file:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g)
    await process_frame
    g.sfx.set_enabled(false)
    g.feedback.set_preferences(false,false)
    return g
func prep(file:String,tool:String)->void:
    var p=P.new(file)
    var s=F.historical_all(p) if tool!="legendary" else p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    s.selected_world="ordinary";s.selected_tool=tool
    ck(p._commit(s),"install valid fixture "+tool)
func gather(g,count:int)->void:
    var chosen:=0
    for cell in g.tiles.keys():
        if g.is_run_buff(g.tiles[cell]) or g.tiles[cell]==g.TNT or g.tiles[cell]==g.RunLayout.RUNE:continue
        var k:int=g.destroyed_count
        g.break_cluster(cell)
        if g.destroyed_count!=k+1:continue
        chosen+=1
        if chosen==count:break
    ck(chosen==count,"actual collectible cells destroyed")
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var file=path("gold");prep(file,"gold")
    var g=await game(file)
    g.drop();gather(g,106)
    var p=g.progression
    var original:Dictionary=p.snapshot()
    var loot:Dictionary=p.get_run_loot()
    var id:String=p._bonus_candidate_id
    ck(p.record_ability_bonus(id,g.run_token),"actual physical record grants one extra")
    var a=A.new();a.reset("gold")
    var active:Dictionary=a.snapshot()
    active.spent=1;active.phase=1;active.hits=5
    ck(g.ability.restore(active,"gold"),"install valid armed snapshot")
    g.save_checkpoint()
    var blob=read_blob(file)
    ck(blob.has("ability"),"checkpoint ability payload present")
    if not blob.has("ability"):quit(1);return
    ck(blob.version==7 and blob.receipt.version==2 and blob.ability.spent==1,"checkpoint v7 and receipt v2")
    ck(P.Checkpoint.read(P.new(file)).ability==active,"canonical active snapshot")
    g.free();await process_frame
    for change in ["charge","spent","tool","hit","extra","bonus"]:
        var bad=blob.duplicate(true)
        match change:
            "charge":bad.ability.charge=1
            "spent":bad.ability.spent=2
            "tool":bad.ability.tool="stone"
            "hit":bad.ability.hits=6
            "extra":bad.ability.extra=true
            "bonus":bad.receipt.bonus[id]=7
        put(file,bad)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"reject checkpoint "+change)
    put(file,blob)
    g=await game(file);p=g.progression
    ck(g.manual_paused and g.mode==g.FALLING and g.ability.snapshot()==active,"cold resume retains armed gold")
    ck(p.get_run_loot()==loot and p.get_run_ability_bonus()=={id:1},"separate ledgers restored")
    ck(not p.record_ability_bonus(id,g.run_token),"no duplicate ticket on restore")
    ck(g.resume_run(),"resume")
    g._finish(false,"manual")
    ck(g.result_summary().saved,"settled after resume")
    ck(p.snapshot().resources[id]==original.resources[id]+loot[id]+1,"gold credited once after cold resume")
    ck(p.snapshot().collection.blocks==original.collection.blocks+106,"physical blocks unchanged")
    var settled:Dictionary=p.snapshot();g.free();await process_frame
    put(file,blob);g=await game(file)
    ck(g.mode==g.READY and g.progression.snapshot()==settled,"stale checkpoint cannot replay")
    g.free();await process_frame
    var legacy=path("legacy");prep(legacy,"wood")
    g=await game(legacy);g.drop();gather(g,12);g.save_checkpoint();blob=read_blob(legacy)
    ck(blob.version==7 and blob.receipt.version==1,"unmodified physical receipt v1")
    blob.version=1;blob.erase("energy");blob.erase("grown");blob.erase("layout_version");blob.erase("ability");g.free();await process_frame
    downgrade_profile(legacy,blob);put(legacy,blob);g=await game(legacy)
    var blank=A.new();blank.reset("wood")
    ck(g.manual_paused and g.ability.snapshot()==blank.snapshot(),"old checkpoint resumes with empty charge")
    g.free();await process_frame
    var echo_path=path("old_echo");prep(echo_path,"legendary")
    g=await game(echo_path);g.drop();gather(g,175);g.save_checkpoint()
    blob=read_blob(echo_path);blob.version=2;blob.erase("energy");blob.erase("grown");blob.erase("layout_version");blob.ability.charge=175
    g.free();await process_frame
    downgrade_profile(echo_path,blob);put(echo_path,blob);g=await game(echo_path)
    ck(g.manual_paused and g.ability.ready() and g.ability.charge==A.COSTS.legendary and g.destroyed_count==175,"legacy Echo keeps charged run")
    g.free();await process_frame
    var distance=A.new();distance.reset("void")
    var timed=distance.snapshot();timed.phase=2;timed.spent=1;timed.ticks=12;timed.x=4;timed.row=5000
    ck(not P.Checkpoint._ability_coherent(timed,{"bonus":{}},500,[240,60],[0]),"reject remote target")
    # Exercise every other legal effect payload through a real Game cold start.
    # Use genuine, separately removed collectible cells to satisfy journal/accounting.
    for tool in ["wood","stone","copper","iron","diamond","netherite","fire","void","legendary"]:
        var name=path(tool);prep(name,tool)
        g=await game(name);g.drop()
        var required:int=A.COSTS[tool]
        gather(g,required+4)
        var instance=A.new();instance.reset(tool)
        var state=instance.snapshot();state.spent=1
        if tool in ["wood","fire"]:state.charge=4
        elif tool in ["void","legendary"]:
            state.phase=2;state.ticks=19 if tool=="void" else 6
            var anchor:Vector2i=g._ability_pick_cell()+Vector2i.DOWN
            state.x=clampi(anchor.x,0,7);state.row=anchor.y
            state.power=0 if tool=="void" else 5
        else:
            state.phase=1;state.hits=A.COUNTS[tool]
            if tool=="iron":state.hits=7;state.iron_rem=4
            if tool=="diamond":state.hits=1;state.window=10
        ck(g.ability.restore(state,tool),"valid state "+tool)
        g.save_checkpoint();blob=read_blob(name)
        ck(not blob.is_empty(),"save "+tool)
        if blob.is_empty():g.free();await process_frame;continue
        g.free();await process_frame
        g=await game(name)
        ck(g.manual_paused and g.ability.snapshot()==state,"cold exact state "+tool)
        g.free();await process_frame
    print("Ability checkpoint ",checks-failures,"/",checks)
    quit(1 if failures else 0)
