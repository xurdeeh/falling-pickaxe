extends SceneTree
# Independent mastery QA: actual profile transactions, old checkpoint migration,
# reserved permanent threshold, exact receipt recovery. No real user profile.
const P=preload("res://scripts/progression.gd")
const A=preload("res://scripts/tool_ability.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const TOOLS:=["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]
const BASE:=[45,55,65,85,105,125,145,180,195,140]
const MAXIMUM:=[37,46,54,70,87,103,119,148,160,115]
class Cut extends "res://scripts/progression.gd":
    var failure:=""
    func _stage_file(path:String,data:Dictionary)->bool:
        if failure=="unpaid" and path==_path+".tmp":return false
        return super._stage_file(path,data)
var tests:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    tests+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func path(tag:String)->String:return "user://mastery-independent-%s-%d.json"%[tag,Time.get_ticks_usec()]
func put(file:String,data:Dictionary)->void:
    var f=FileAccess.open(file,FileAccess.WRITE);f.store_string(JSON.stringify(data,"",true,true));f.close()
func old_shape(raw:Dictionary)->Dictionary:
    var d:=raw.duplicate(true);d.version=16;d.erase("advanced_goals");d.erase("mastery_legacy_owned");d.erase("mastery_legacy_maxed")
    for id in d.tools:d.tools[id].erase("mastery_rank")
    return d
func old_owned()->Dictionary:
    var p=P.new("");var raw:Dictionary=p.snapshot()
    for ix in 5:
        var id:String=TOOLS[ix];raw.tools[id].owned=true;raw.tools[id].durability_rank=6;raw.tools[id].efficiency_rank=6
    raw.selected_tool="gold"
    raw.unread_achievements={"master":true,"upgrade":true,"workshop":true}
    for id in p.get_resource_defs():raw.resources[id]=100000
    raw.resources.tnt=37
    return old_shape(raw)
func math_and_charge()->void:
    var p=P.new("")
    for i in TOOLS.size():
        var id:String=TOOLS[i]
        for rank in range(7):
            var expected:int=ceili(float(BASE[i]*(100-3*rank))/100.0)
            ck(A.required_for(id,rank)==expected and p.get_ability_charge_required(id,rank)==expected,"exact independent ceil "+id+" "+str(rank))
            var a=A.new();a.reset(id,rank)
            for k in expected-1:a.earn_block()
            ck(a.required()==expected and a.charge==expected-1 and not a.ready(),"one short "+id+" "+str(rank))
            a.earn_block();a.earn_block()
            ck(a.ready() and a.charge==expected,"exact threshold capped "+id+" "+str(rank))
            var original:Dictionary=a.snapshot();var bad:=original.duplicate(true);bad.charge=expected+1
            ck(A.canonical_snapshot(bad,id,rank).is_empty() and not a.restore(bad,id,rank) and a.snapshot()==original,"reject overcharge without mutation "+id+" "+str(rank))
            ck(a.begin(Vector2i(3,10)) and a.spent==1 and a.required()==expected and a.charge==0,"activation/frozen threshold "+id+" "+str(rank))
        ck(A.required_for(id,6)==MAXIMUM[i],"approved rank6 threshold "+id)
func migrate_and_purchase()->void:
    var file:=path("legacy-buy");var raw:=old_owned();put(file,raw)
    var bytes:=FileAccess.get_file_as_bytes(file)
    var p=Cut.new(file);var d:Dictionary=p.snapshot()
    ck(P.VERSION==18 and d.version==18 and not p.profile_blocked(),"v16 strictly migrates to v17")
    ck(FileAccess.get_file_as_bytes(file)==bytes,"load alone does not rewrite user profile")
    ck(d.resources==raw.resources and d.selected_tool==raw.selected_tool and d.unread_achievements==raw.unread_achievements,"legacy bank, selection and unread awards preserved")
    for id in TOOLS:
        ck(d.tools[id].owned==raw.tools[id].owned and d.tools[id].durability_rank==raw.tools[id].durability_rank and d.tools[id].efficiency_rank==raw.tools[id].efficiency_rank and int(d.tools[id].mastery_rank)==0,"legacy tool state preserved "+id)
    ck(d.mastery_legacy_owned.gold and d.mastery_legacy_maxed.gold and not d.mastery_legacy_owned.diamond,"only existing ownership/awards exempt")
    ck(p.can_equip("stone") and p.can_equip("gold"),"legacy bought tools remain usable")
    ck(not p.can_craft("diamond") and not p.is_craft_gate_open("diamond") and p.get_craft_requirements("diamond").get("mastery_rank",-1)==0,"new successor remains gated despite old ownership")
    var before:Dictionary=p.snapshot()
    ck(not p.can_upgrade("diamond","mastery") and not p.upgrade("diamond","mastery") and not p.upgrade("gold","fake") and p.snapshot()==before,"unowned/invalid branch cannot debit")
    var stats:Dictionary=p.get_tool_stats("gold")
    for rank in range(6):
        var quote:Dictionary=p.get_upgrade_cost("gold","mastery")
        var b:Dictionary=p.snapshot()
        ck(not quote.is_empty() and quote.keys().all(func(id):return P.Defs.is_collectible(id) and int(quote[id])>0),"legal nonempty mastery recipe rank "+str(rank+1))
        ck(p.can_upgrade("gold","mastery") and p.upgrade("gold","mastery"),"actual paid mastery rank "+str(rank+1))
        var n:Dictionary=p.snapshot();var ns:Dictionary=p.get_tool_stats("gold")
        for id in b.resources:ck(int(n.resources[id])==int(b.resources[id])-int(quote.get(id,0)),"exact one debit "+str(rank+1)+" "+id)
        ck(ns.mastery_rank==rank+1 and ns.hp==stats.hp and ns.resistance==stats.resistance and ns.power==stats.power and n.tools.gold.durability_rank==6 and n.tools.gold.efficiency_rank==6,"mastery affects charge only")
        ck(p.can_craft("diamond")==bool(rank==5),"strict new predecessor rank gate "+str(rank+1))
        ck(P.new(file).snapshot()==n,"cold exact paid rank "+str(rank+1))
    before=p.snapshot();ck(p.get_upgrade_cost("gold","mastery").is_empty() and not p.can_upgrade("gold","mastery") and not p.upgrade("gold","mastery") and p.snapshot()==before,"rank cap no debit")
    var recipe:Dictionary=p.get_tool_defs().diamond.recipe
    ck(p.craft("diamond"),"actual new craft after all 6+6+6")
    d=p.snapshot();ck(d.tools.diamond.owned and d.tools.diamond.mastery_rank==0 and not d.mastery_legacy_owned.diamond,"new craft starts mastery0 without exemption")
    for id in before.resources:ck(int(d.resources[id])==int(before.resources[id])-int(recipe.get(id,0)),"exact new craft debit "+id)
    ck(d.unread_achievements==raw.unread_achievements,"legacy award unread state unchanged by migration/purchase")
    var run:Dictionary=p.begin_run();before=p.snapshot()
    ck(not run.is_empty() and p.get_ability_charge_required("gold")==87,"rank6 reservation")
    ck(not p.upgrade("wood","mastery") and not p.equip("diamond") and p.snapshot()==before,"active run denies paid mutation/equip")
    p.abort_run()
    for value in [-1,7,true,"6",1.25]:
        var bad:=d.duplicate(true);bad.tools.gold.mastery_rank=value
        ck(p._normalize(bad).is_empty(),"reject malformed mastery rank "+str(value))
    var bad:=d.duplicate(true);bad.tools.legendary.mastery_rank=1
    ck(p._normalize(bad).is_empty(),"reject unowned paid rank")
    bad=d.duplicate(true);bad.mastery_legacy_owned.legendary=true
    ck(p._normalize(bad).is_empty(),"reject unowned legacy grant")
    bad=d.duplicate(true);bad.tools.gold.erase("mastery_rank")
    ck(p._normalize(bad).is_empty(),"reject malformed v17 missing rank")
    var future:=path("future");bad=d.duplicate(true);bad.version=P.VERSION+1;put(future,bad);bytes=FileAccess.get_file_as_bytes(future)
    var blocked=P.new(future)
    ck(blocked.profile_blocked() and not blocked.upgrade("wood","mastery") and FileAccess.get_file_as_bytes(future)==bytes,"future profile protected byte-for-byte")
func gold_recovery()->void:
    var file:=path("gold-receipt");put(file,old_owned());var p=Cut.new(file)
    for rank in 6:ck(p.upgrade("gold","mastery"),"paid Gold rank "+str(rank+1))
    var before:Dictionary=p.snapshot();var run:Dictionary=p.begin_run();var token:int=run.token
    var need:=87
    for i in need:ck(p.record_block("stone",token),"physical charge block "+str(i+1))
    ck(not p.record_ability_bonus("stone",token),"first paid block required after full charge")
    for i in 7:
        ck(p.record_block("gold_ore",token),"actual gold block "+str(i+1))
        ck(p.record_ability_bonus("gold_ore",token)==bool(i<6),"six actual bonuses only at reduced threshold "+str(i+1))
        ck(not p.record_ability_bonus("gold_ore",token),"cannot duplicate bonus ticket "+str(i+1))
    ck(p.get_run_loot()=={"stone":87,"gold_ore":7} and p.get_run_ability_bonus()=={"gold_ore":6},"separate physical and bonus ledgers")
    p.failure="unpaid"
    ck(not p.finish_run(23,false,token,"manual",36.0,94) and p.pending_save() and FileAccess.file_exists(file+".settlement"),"fault after durable receipt leaves pending result")
    var receipt:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file+".settlement"))
    ck(not p._canonical_receipt(receipt).is_empty(),"reduced threshold receipt canonical")
    var invalid:=receipt.duplicate(true);invalid.before=old_shape(receipt.before)
    ck(p._canonical_receipt(invalid).is_empty(),"legacy base105 cannot accept a rank6 forged reduced-threshold bonus")
    invalid=receipt.duplicate(true);invalid.bonus.gold_ore=7
    ck(p._canonical_receipt(invalid).is_empty(),"reject seventh Gold bonus")
    var cold=P.new(file);var s:Dictionary=cold.snapshot()
    ck(s.resources.stone==before.resources.stone+87 and s.resources.gold_ore==before.resources.gold_ore+13 and s.collection.blocks==before.collection.blocks+94,"cold recovery credits reduced-charge bonus exactly once, physical ledger unchanged")
    ck(cold.result_summary().ability_bonus=={"gold_ore":6} and not FileAccess.file_exists(file+".settlement"),"recovered ability attribution and retired receipt")
    ck(P.new(file).snapshot()==s,"double cold recovery is idempotent")
    p.failure="";ck(not p.finish_run(23,false,token),"stale writer cannot award twice")
func game(file:String):
    var g=load("res://game.tscn").instantiate();g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame;g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func gather(g,count:int)->void:
    var n:=0
    for c in g.tiles.keys():
        if g.is_run_buff(g.tiles[c]) or g.tiles[c]==g.TNT or g.tiles[c]==g.RunLayout.RUNE:continue
        var k:int=g.destroyed_count;g.break_cluster(c,false,true,false)
        if g.destroyed_count==k+1:n+=1
        if n==count:break
    ck(n==count,"actual collectible cells destroyed "+str(count))
func checkpoint_data(file:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
func put_checkpoint(file:String,blob:Dictionary)->void:
    var data=JSON.stringify(blob,"",true,true);var f=FileAccess.open(file+".checkpoint",FileAccess.WRITE);f.store_string(data.sha256_text()+"\n"+data);f.close()
func checkpoint_cases()->void:
    var file:=path("current-cp");var p=P.new(file)
    F.through(p,"diamond",true);p._state.selected_tool="wood"
    ck(p._commit(p.snapshot()),"valid synthetic current rank6 profile with speed gates")
    var g=await game(file);g.drop();var required:int=g.ability.required()
    ck(required==37,"actual permanent wood rank6 threshold")
    g.cycle_speed();ck(g.ability.required()==required and g.speed_index==1,"x1.5 threshold unchanged")
    g.cycle_speed();ck(g.ability.required()==required and g.speed_index==2,"x2 threshold unchanged")
    g.cycle_speed();ck(g.ability.required()==required and g.speed_index==0,"x1 threshold unchanged")
    for c:Vector2i in g.layout.specials:g._load_chunk(g.RunLayout.chunk_index(c.y))
    var bench:=Vector2i(-1,-1)
    for c:Vector2i in g.tiles:
        if g.tiles[c]==g.WORKBENCH:bench=c;break
    ck(g.tiles.has(bench) and g._apply_block_strike(bench,g._strike_power(false),2.0) and g.effective_tool=="stone" and g.ability.required()==37,"actual workbench buff never changes permanent charge")
    gather(g,36);ck(g.ability.charge==36 and not g.ability.ready(),"actual rank6 one-short charge")
    g.save_checkpoint();ck(FileAccess.file_exists(file+".checkpoint"),"rank6 checkpoint saved")
    if not FileAccess.file_exists(file+".checkpoint"):g.free();await process_frame;return
    var blob:=checkpoint_data(file);var snapshot:Dictionary=g.ability.snapshot()
    ck(blob.version==7 and not P.Checkpoint.read(P.new(file)).is_empty(),"current rank6 checkpoint version7 valid")
    g.free();await process_frame
    for change in ["schema","charge","spent","extra"]:
        var bad:=blob.duplicate(true)
        match change:
            "schema":bad.version=3;bad.erase("energy");bad.erase("grown");bad.erase("layout_version")
            "charge":bad.ability.charge=38
            "spent":bad.ability.spent=1
            "extra":bad.ability.mastery_rank=6
        put_checkpoint(file,bad)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"reject invalid rank6 checkpoint "+change)
    put_checkpoint(file,blob);g=await game(file)
    ck(g.mode==g.FALLING and g.manual_paused and g.active_tool=="wood" and g.effective_tool=="stone" and g.ability.snapshot()==snapshot and g.ability.required()==37,"cold resume retains exact frozen rank6 + temp buff")
    ck(g.resume_run(),"explicit resume")
    gather(g,1);ck(g.ability.ready() and g.ability.charge==37,"resumed rank6 reaches exact threshold")
    g._finish(false,"manual");ck(g.result_summary().saved,"new checkpoint settled")
    g.free();await process_frame
    file=path("legacy-cp");g=await game(file);g.drop();gather(g,44);g.save_checkpoint()
    ck(FileAccess.file_exists(file+".checkpoint"),"generate exact current rank0 source for v16/v3 fixture")
    if not FileAccess.file_exists(file+".checkpoint"):g.free();await process_frame;return
    blob=checkpoint_data(file);snapshot=g.ability.snapshot();g.free();await process_frame
    blob.version=3;blob.erase("energy");blob.erase("grown");blob.erase("layout_version");blob.receipt.before=old_shape(blob.receipt.before);blob.receipt.pending.erase("advanced")
    for suffix in ["",".bak"]:
        if FileAccess.file_exists(file+suffix):put(file+suffix,old_shape(JSON.parse_string(FileAccess.get_file_as_string(file+suffix))))
    put_checkpoint(file,blob);g=await game(file)
    ck(g.mode==g.FALLING and g.manual_paused and g.ability.snapshot()==snapshot and g.ability.required()==45 and g.ability.charge==44,"v16/v3 cold active checkpoint continues original base charge")
    ck(g.resume_run(),"legacy explicit resume")
    gather(g,1);ck(g.ability.ready() and g.ability.required()==45,"legacy reaches original threshold, not lower mastery")
    g._finish(false,"manual");ck(g.result_summary().saved,"legacy checkpoint settlement")
    g.free();await process_frame
func _initialize()->void:_run.call_deferred()
func _run()->void:
    math_and_charge();migrate_and_purchase();gold_recovery();await checkpoint_cases()
    print("Independent mastery QA ",tests-failures,"/",tests)
    quit(1 if failures else 0)
