extends SceneTree
# Saturate every bounded history, bank and progression field with controlled
# fixture values, then exercise actual persistent reservations/reloads.
const P=preload("res://scripts/progression.gd")
var checks:=0
var bad:=0
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",what)
func _initialize()->void:main.call_deferred()
func main()->void:
    var p=P.new("")
    var d:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    d.base_levels={"forge":10,"storage":10,"lift":10,"repair":10}
    for id in d.resources:d.resources[id]=p.LIMIT
    for id in d.tools:
        if d.tools[id].owned:
            d.tools[id].durability_rank=6;d.tools[id].efficiency_rank=6;d.tools[id].mastery_rank=6
    d.last_run_id=5*p.RECENT_LIMIT
    d.attempt_serial=d.last_run_id
    d.endless_last_attempt=d.attempt_serial
    for world in d.worlds:
        d.completed_runs[world]=p.RECENT_LIMIT
        d.best_depth[world]=p.MAX_DEPTH
        d.recent_layouts[world]=[]
        for n in p.RECENT_LIMIT:d.recent_layouts[world].append((world+str(n)).sha256_text())
    for world in ["ordinary","fire","void"]:
        d.gate_depths[world]=p.MAX_DEPTH
        d.world_completed[world]=true
    d.collection.blocks=p.STAT_LIMIT
    d.collection.tnt=p.STAT_LIMIT-1
    d.collection.depth=p.MAX_DEPTH
    for mat in p.get_resource_defs():d.collection.seen[mat]=true
    d.collection.challenges.blocks=p.LIMIT
    d.collection.challenges.tnt=p.LIMIT
    d.collection.challenges.gold_ore=p.LIMIT
    d.collection.challenges.diamond_ore=p.LIMIT
    ck(p._normalize(d)==d,"all legally bounded maxima satisfy schema")
    var encoded:=JSON.stringify(d)
    var size:=encoded.to_utf8_buffer().size()
    ck(size<p.MAX_PROFILE_BYTES,"max bounded history still below 64KiB profile guard")
    var path:="user://capacity-max.json"
    var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(encoded);f.close()
    var live=P.new(path)
    ck(live.snapshot()==d and not live.profile_blocked(),"exact high-counter JSON survives fresh process reader")
    ck(not live.base_exchange("stone","dark_stone",1) and live.snapshot()==d,"integer bank cap prevents exchange overflow")
    # Real reserved layouts with 64 retained fingerprints, then abort. Each
    # stored profile rewrites disk and backup via the real commit path.
    var old_history:Dictionary=d.recent_layouts.duplicate(true)
    for i in range(60):
        var world:String="endless" if i%2==0 else "ordinary"
        if world=="ordinary":ck(live.select_world("ordinary"),"select actual ordinary")
        var prior:Dictionary=live.snapshot()
        var r:Dictionary=live.begin_run("endless" if world=="endless" else "")
        ck(not r.is_empty() and prior.recent_layouts[world].find(r.get("fingerprint",""))<0,"new layout not among retained 64")
        ck(live.abort_run(),"abort actual reserved attempt")
        var after:Dictionary=live.snapshot()
        ck(after.recent_layouts[world].size()==p.RECENT_LIMIT and after.attempt_serial==prior.attempt_serial+1 and after.last_run_id==prior.last_run_id and after.resources==prior.resources,"bounded history, no ghost payout")
        ck(after.recent_layouts["ordinary" if world=="endless" else "endless"]==prior.recent_layouts["ordinary" if world=="endless" else "endless"],"independent history")
    ck(P.new(path).snapshot()==live.snapshot(),"60 durable reservations reload exact at maximum")
    var run:Dictionary=live.begin_run("endless")
    ck(not run.is_empty() and live.record_block("stone",run.token) and live.finish_run(1000000000,false,run.token,"manual",1.25,1,0),"real run at saturated bank settles and discards overflow")
    ck(live.snapshot().resources.stone==p.LIMIT and live.latest_run.overflow.get("stone",0)==1 and live.latest_loot.get("stone",0)==1 and live.snapshot().last_run_id==d.last_run_id+1,"cap retained and exact discarded resource")
    ck(P.new(path).snapshot()==live.snapshot(),"post-overflow save reload exact")
    print("Stage8 saturated persistence ",checks-bad,"/",checks,"; maximal profile ",size," bytes")
    quit(1 if bad>0 else 0)
