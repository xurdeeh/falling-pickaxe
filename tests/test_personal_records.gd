extends SceneTree
# Current schema, durable per-start-tool record and one-shot recovery contracts.
const P=preload("res://scripts/progression.gd")
const D=preload("res://scripts/progression_defs.gd")
const B=preload("res://scripts/achievements.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
class Cut extends "res://scripts/progression.gd":
    var cut_point:=""
    func _stage_file(path:String,data:Dictionary)->bool:
        if cut_point=="before_primary" and path==_path+".tmp":return false
        return super._stage_file(path,data)
    func _clear_settlement_file()->void:
        if cut_point!="after_primary":super._clear_settlement_file()
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func put(path:String,v:Dictionary)->void:
    var f:=FileAccess.open(path,FileAccess.WRITE)
    assert(f!=null);f.store_string(JSON.stringify(v));f.close()
func read(path:String)->Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(path))
func zero()->Dictionary:
    var out:Dictionary={}
    for id in D.TOOLS:out[id]=0
    return out
func old13(v:Dictionary)->Dictionary:
    var out:=v.duplicate(true);out.version=13;F.strip_mastery(out);out.erase("tool_records");out.collection.challenges.erase("records");out.erase("unread_achievements");return out
func _run()->void:
    var p=P.new("")
    var d:=p.snapshot()
    ck(P.VERSION==18 and d.get("tool_records",{})==zero(),"fresh exact 10-tool record schema v17")
    var badges:Array=B.list(d)
    ck(badges.size()==60,"all 45 legacy and 15 advanced achievements")
    if bad:
        print("Personal records RED ",checks-bad,"/",checks)
        quit(1);return
    ck(p._normalize(old13(d))==d,"v13 migrates to exact unknown record zeros")
    for value in [-1,0.2,true,"5",null,P.MAX_DEPTH+1]:
        var x:=d.duplicate(true);x.tool_records.wood=value;ck(p._normalize(x).is_empty(),"malformed record rejected "+str(value))
    var x:=d.duplicate(true);x.tool_records.fake=0;ck(p._normalize(x).is_empty(),"unknown tool rejected")
    x=d.duplicate(true);x.tool_records.erase("wood");ck(p._normalize(x).is_empty(),"missing record slot rejected")
    x=old13(d);x.tool_records=zero();ck(p._normalize(x).is_empty(),"old schema rejects injected new field")
    x=d.duplicate(true);x.tool_records.wood=1;ck(p._normalize(x).is_empty(),"record cannot exceed global best")
    var r:=p.begin_run()
    ck(r.tool=="wood" and p.snapshot().tool_records==zero(),"reservation doesn't credit personal record")
    ck(p.record_block("stone",r.token) and not p.finish_run(70,false,r.token+1),"invalid token not settled")
    ck(p.abort_run() and p.snapshot().tool_records==zero(),"abort does not credit")
    r=p.begin_run()
    ck(p.record_block("stone",r.token) and p.finish_run(50,false,r.token),"successful wood settlement")
    ck(p.snapshot().tool_records.wood==50 and p.snapshot().best_depth.ordinary==50 and p.snapshot().last_run_id==1,"one record for start tool")
    ck(not p.finish_run(90,false,r.token) and p.snapshot().tool_records.wood==50,"duplicate finish rejected")
    r=p.begin_run()
    ck(p.finish_run(40,false,r.token,"manual") and p.snapshot().tool_records.wood==50,"lower manual record stays max")
    var old:=old13(p.snapshot())
    var migrated:=p._normalize(old)
    ck(migrated.tool_records==zero() and migrated.best_depth.ordinary==50 and migrated.resources==old.resources and migrated.tools==p.snapshot().tools,"no fabricated legacy backfill")
    var earned:=p.snapshot()
    x=earned.duplicate(true);x.tool_records.stone=1;ck(p._normalize(x).is_empty(),"unowned tool record rejected")
    # Use real sequential craft/upgrade mutations; test-only funding is isolated.
    F.max_existing(p,"wood")
    for id in D.TOOLS.stone.recipe:p._state.resources[id]=D.TOOLS.stone.recipe[id]
    ck(p.craft("stone") and p.equip("stone"),"owned second permanent tool")
    var impossible:=p.snapshot()
    impossible.tool_records.stone=1
    impossible.completed_runs.ordinary=1;impossible.last_run_id=1
    ck(p._normalize(impossible).is_empty(),"two personal records require two completed runs")
    r=p.begin_run();ck(p.finish_run(38,false,r.token),"second tool real settlement")
    ck(p.snapshot().tool_records.stone==38 and p.snapshot().tool_records.wood==50,"personal records independent across tools")
    r=p.begin_run();ck(not p.equip("wood") and p.finish_run(62,false,r.token),"active run prohibits changing start tool")
    ck(p.snapshot().tool_records.stone==62 and p.snapshot().tool_records.wood==50,"higher record updates only captured tool")
    var copy:=p.snapshot();copy.tool_records.stone=0;ck(p.snapshot().tool_records.stone==62,"snapshot can't mutate record")
    var path:="user://records-retry-%d.json"%Time.get_ticks_usec()
    put(path,p.snapshot())
    var cut=Cut.new(path)
    r=cut.begin_run();var reserved:Dictionary=cut.snapshot()
    cut.record_block("stone",r.token)
    cut.cut_point="before_primary"
    ck(not cut.finish_run(77,false,r.token,"manual") and cut.pending_save() and cut.snapshot()==reserved and read(path).tool_records.stone==62,"failed write leaves old record and bank")
    cut.cut_point=""
    ck(cut.finish_run(99,false,r.token) and cut.snapshot().tool_records.stone==77 and cut.snapshot().resources.stone==reserved.resources.stone+1,"retry uses frozen original pending depth/loot")
    ck(P.new(path).snapshot()==cut.snapshot(),"cold reopen exact paid record")
    # Genuine interrupted old v13 shape with known start tool must settle once.
    var oldpath:="user://records-v13-%d.json"%Time.get_ticks_usec()
    put(oldpath,cut.snapshot())
    var prior=Cut.new(oldpath)
    r=prior.begin_run();prior.record_block("stone",r.token);prior.cut_point="before_primary"
    ck(not prior.finish_run(88,false,r.token),"genuine interrupted receipt")
    var original_receipt:=read(oldpath+".settlement")
    var old_receipt:=original_receipt.duplicate(true);old_receipt.pending.erase("burst");old_receipt.pending.erase("healthy");old_receipt.before=old13(old_receipt.before)
    put(oldpath,old_receipt.before);put(oldpath+".settlement",old_receipt)
    var recovered=P.new(oldpath)
    ck(not recovered.profile_blocked() and recovered.snapshot().tool_records.stone==88 and recovered.snapshot().resources.stone==old_receipt.before.resources.stone+1,"v13 pending recovery gets only proved new result")
    ck(not FileAccess.file_exists(oldpath+".settlement") and P.new(oldpath).snapshot()==recovered.snapshot(),"receipt consumed; restart no duplicate")
    # Already committed legacy receipt must not synthesize a record or repay.
    var stale:=old13(recovered.snapshot());put(oldpath,stale);put(oldpath+".settlement",old_receipt)
    var no_backfill=P.new(oldpath)
    ck(not no_backfill.profile_blocked() and no_backfill.snapshot().tool_records==zero() and no_backfill.snapshot().resources==stale.resources,"already committed v13 run remains unknown; no duplicate")
    ck(no_backfill.result_summary().get("depth",-1)==88,"old already-paid exact receipt still recovers result presentation")
    ck(not FileAccess.file_exists(oldpath+".settlement"),"stale legacy receipt retired")
    # Retained current receipt after successful main rename: no second credit.
    var curpath:="user://records-after-primary-%d.json"%Time.get_ticks_usec()
    put(curpath,cut.snapshot());var post=Cut.new(curpath)
    r=post.begin_run();post.record_block("coal_ore",r.token);post.cut_point="after_primary"
    ck(post.finish_run(92,false,r.token) and FileAccess.file_exists(curpath+".settlement"),"post-primary retained receipt")
    var final:=post.snapshot()
    ck(P.new(curpath).snapshot()==final and not FileAccess.file_exists(curpath+".settlement"),"current receipt no duplicate or regression")
    var ids:Dictionary={}
    for b in B.list(P.new("").snapshot()):ck(not ids.has(b[4]),"unique badge ID "+b[4]);ids[b[4]]=b
    ck(ids.has("collector50") and ids.has("endless280") and ids.endless280[3]==280 and ids.collector50[3]==50 and ids.echo_craft[3]==1 and ids.echo_max[3]==18 and ids.restoration40[3]==40,"four approved derived thresholds")
    ck(ids.collector50[2]==0 and ids.echo_craft[2]==0 and ids.echo_max[2]==0 and ids.restoration40[2]==0,"no premature badge credit")
    var late=P.new("")
    late._state=late._normalize(read("res://tests/bottomless-v11-crafted.json"))
    ck(late.snapshot().tools.legendary.owned,"legitimate historical crafted fixture")
    for id in D.resources():late._state.collection.seen[id]=true
    late._state.tools.legendary.durability_rank=6;late._state.tools.legendary.efficiency_rank=6;late._state.tools.legendary.mastery_rank=6
    late._state.base_levels={"forge":10,"storage":10,"lift":10,"repair":10}
    var bmap:Dictionary={}
    for b in B.list(late.snapshot()):bmap[b[4]]=b
    ck(bmap.collector50[2]==50 and bmap.echo_craft[2]==1 and bmap.echo_max[2]==18 and bmap.restoration40[2]==40,"badges derive exact current fields")
    # Late record with independent Endless world and starting Void, not Echo.
    ck(late.equip("void"),"equip permanent Void")
    var run:=late.begin_run("endless");var goal:int=bmap.endless280[3]
    ck(run.tool=="void" and late.finish_run(goal-1,false,run.token) and not late.badge_names.has("За пределами"),"below threshold badge stays locked")
    run=late.begin_run("endless")
    ck(run.tool=="void" and late.finish_run(goal,false,run.token) and late.badge_names.has("За пределами"),"exact threshold one-time badge on settlement")
    ck(late.snapshot().tool_records.void==goal and late.snapshot().tool_records.legendary==0 and late.snapshot().best_depth.endless==goal,"Endless depth belongs to permanent tool")
    # Real Game -> Progression terminal path with a temporary tool change.
    # This controlled manual finish asserts attribution, not attainability.
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await physics_frame
    g.drop();g._activate_buff(g.WORKBENCH)
    ck(g.active_tool=="wood" and g.effective_tool=="stone","actual temporary bench upgrades only effective tier")
    g.deepest_y=(g.RunLayout.SURFACE_ROW+67)*g.CELL
    g._finish(false,"manual")
    ck(g.result_summary().tool=="wood" and g.result_summary().depth==67 and g.progression.snapshot().tool_records.wood==67 and g.progression.snapshot().tool_records.stone==0,"real Game settlement credits permanent start tool, not temporary bench")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    OS.delay_msec(150);await process_frame
    print("Personal records ",checks-bad,"/",checks)
    quit(1 if bad else 0)
