extends SceneTree
const P=preload("res://scripts/progression.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
const B=preload("res://scripts/block_durability.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    if not P.Defs.TOOLS.has("legendary"):
        check(false,"legendary runtime definition")
        quit(1);return
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false
    var path:="user://legendary-natural-%d.json"%Time.get_ticks_usec()
    g.progress_path=path
    g.feedback_path=""
    root.add_child(g)
    await physics_frame
    g.sfx.set_enabled(false)
    g.feedback.set_preferences(false,false)
    var p=g.progression
    var data:Dictionary=F.historical_all(p)
    data.seed_salt="0123456789abcdef0123456789abcdef"
    for id in p.Artifacts.ITEMS:
        var a:Dictionary=p.Artifacts.ITEMS[id]
        data.collection.seen[a.block]=true
        data.collection.artifacts[id]={"attempts":1,"depth":a.min}
    data.collection.blocks=100
    data.worlds.temple=true
    data.tools.void.durability_rank=6
    data.tools.void.efficiency_rank=6
    data.tools.void.mastery_rank=6
    for id in P.Defs.TOOLS.legendary.recipe:data.resources[id]=P.Defs.TOOLS.legendary.recipe[id]
    p._state=data
    check(p.equip("void"),"equip existing void")
    g.reset_run()
    await physics_frame
    var before:Dictionary=p.snapshot()
    var units:int=g._health_units()
    for i in 4:
        g._activate_buff(g.WORKBENCH)
        var level:=mini(3,i+1)
        check(g.effective_tool=="void" and g._health_units()==units and g._strike_power(false)==5+level and g._strike_power(true)==6+level and p.snapshot()==before,"void terminal bench "+str(i))
    check(P.Defs.TOOLS.legendary.recipe.size()==4 and p.craft("legendary") and p.equip("legendary") and p.select_world("temple"),"legitimate craft, equip, world")
    g.reset_run()
    await physics_frame
    check(g.mode==g.READY and g.active_tool=="legendary" and g.effective_tool=="legendary" and g.max_durability==2980 and g.run_resistance==9.0,"fresh legendary base ready")
    check(g._strike_power(false)==5 and g._strike_power(true)==6,"strong strike differs")
    before=p.snapshot()
    units=g._health_units()
    for i in 4:
        g._activate_buff(g.WORKBENCH)
        var level:=mini(3,i+1)
        check(g.effective_tool=="legendary" and g._health_units()==units and g._strike_power(false)==5+level and g._strike_power(true)==6+level and p.snapshot()==before,"legendary terminal bench "+str(i))
    # Start a distinct natural attempt, without the direct controlled bench
    # injections above. No direct resource grants or virtual mining during play.
    g.reset_run()
    await physics_frame
    g.drop()
    check(g.mode==g.FALLING and g.void_overcharge==0,"natural run starts with no injected bonus")
    while g.mode==g.FALLING and g.active_run_seconds<500:await physics_frame
    print("Legendary natural trace mode=",g.mode," seconds=",g.active_run_seconds," hp=",g.durability," depth=",g.depth_m()," run=",p.latest_run," last_error=",p.last_error," pending=",p.pending_save())
    check(g.mode==g.ENDED and not p.pending_save() and p.snapshot().completed_runs.temple==1 and p.latest_run.get("tool","")=="legendary","real natural legendary run settles")
    check(p.latest_run.get("depth",0)>0 and not p.latest_loot.is_empty() and g.void_overcharge==0,"real depth loot and temporary charge cleared")
    check(P.new(path).snapshot()==p.snapshot(),"real natural run settles durably and reloads exact state")
    check(p._pending_values(p.snapshot(),"void","legendary",200,"natural",0).gate_depth==0 and p._pending_values(p.snapshot(),"void","void",160,"natural",0).milestone,"historic 160m gate remains qualified by void alone")
    g.sfx.stop_all()
    g.feedback.set_active(false)
    g.queue_free()
    await process_frame
    OS.delay_msec(150)
    await process_frame
    print("Legendary runtime ",checks-failures,"/",checks)
    quit(1 if failures else 0)
