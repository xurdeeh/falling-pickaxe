extends SceneTree
# Run this script twice with separate --path values: published .36 source,
# then the energy candidate. Pass -- make|open <unique-id>; isolate APPDATA.
var count:=0
var bad:=0
func ck(value:bool,label:String)->void:
    count+=1
    if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func start(file:String):
    var g=load("res://game.tscn").instantiate()
    g.progress_path=file;g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await process_frame
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    return g
func geometries(layout)->Array:
    var r:=[]
    for i in [0,1,2,7,21]:
        var h=HashingContext.new();h.start(HashingContext.HASH_SHA256)
        h.update(layout.chunk(i).to_byte_array());r.append(h.finish().hex_encode())
    return r
func same_values(a:Dictionary,b:Dictionary)->bool:
    # Godot dictionary equality is type-sensitive; JSON parses each number as
    # a float. Compare the same primitive keys numerically after wire decoding.
    if a.size()!=b.size():return false
    for k in a:
        if not b.has(k) or a[k]!=b[k]:return false
    return true
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=2 or not args[0] in ["make","open"] or not args[1].is_valid_int():printerr("invalid fixture args");quit(2);return
    var file:="user://energy-version-handoff-"+String(args[1])
    if args[0]=="make":
        if FileAccess.file_exists(file):printerr("fixture id already used");quit(2);return
        var g=await start(file);g.drop()
        for i in 350:await physics_frame
        g.save_checkpoint()
        var cp=JSON.parse_string(FileAccess.get_file_as_string(file+".checkpoint").substr(65))
        ck(cp is Dictionary and cp.version==4 and not cp.has("energy"),"genuine legacy v4 from old code")
        ck(g.mode==g.FALLING and g.destroyed_count>0,"natural nontrivial old run")
        var data:={"seed":g.layout_seed,"map":geometries(g.layout),"depth":g.depth_m(),"hp":g._health_units(),"loot":g.progression.get_run_loot(),"blocks":g.destroyed_count,"ability":g.ability.snapshot(),"profile":FileAccess.get_sha256(file),"checkpoint":FileAccess.get_sha256(file+".checkpoint")}
        var f=FileAccess.open(file+".expected",FileAccess.WRITE);f.store_string(JSON.stringify(data));f.close();g.free()
    else:
        var e=JSON.parse_string(FileAccess.get_file_as_string(file+".expected"))
        if not e is Dictionary:printerr("missing fixture");quit(2);return
        var g=await start(file)
        ck(g.mode==g.FALLING and g.manual_paused and g.layout_version==1,"new code restored legacy run, paused")
        ck(g.layout_seed==e.seed and geometries(g.layout)==e.map,"real old seed and five chunk geometries preserved")
        ck(g.depth_m()==e.depth and g._health_units()==e.hp and g.destroyed_count==e.blocks,"health depth and journal totals")
        ck(same_values(g.progression.get_run_loot(),e.loot),"loot quantities exact")
        ck(same_values(g.ability.snapshot(),e.ability),"earned ability charge exact")
        ck(g.energy.snapshot()=={"growth_ticks":0,"rage_hits":0,"shield_hits":0},"no unearned energy")
        ck(FileAccess.get_sha256(file)==e.profile and FileAccess.get_sha256(file+".checkpoint")==e.checkpoint,"existing .36 profile and checkpoint unmodified while paused")
        ck(g.resume_run(),"manual resume old mine")
        g._finish(false,"manual");ck(g.result_summary().get("saved",false),"old run settles under candidate")
        g.free();paused=false;await process_frame
        g=await start(file)
        ck(g.mode==g.READY and g.layout_version==3,"following run opts into energy layout")
        g.free()
    print("Physical handoff ",args[0]," ",count-bad,"/",count)
    quit(1 if bad else 0)
