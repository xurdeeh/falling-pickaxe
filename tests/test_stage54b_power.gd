extends SceneTree
const P=preload("res://scripts/progression.gd")
const B=preload("res://scripts/block_durability.gd")
const Journal=preload("res://scripts/chunk_journal.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var p=P.new("")
    var defs:Dictionary=p.get_tool_defs()
    var wood:Dictionary=p.get_tool_stats("wood")
    var void_stats:Dictionary=p.get_tool_stats("void")
    ck(wood.get("power",-1)==2 and void_stats.get("power",-1)==5,"permanent material damage power differs")
    for id in defs:
        var base:Dictionary=p.get_tool_stats(id)
        ck(base.get("power",0)>=2 and base.get("power",0)<=5,"tool damage range "+id)
        p._state.tools[id].efficiency_rank=1
        ck(p.get_tool_stats(id).resistance==base.resistance+1,"first paid efficiency upgrade is meaningful "+id)
        p._state.tools[id].durability_rank=4
        p._state.tools[id].efficiency_rank=4
        var ranked:Dictionary=p.get_tool_stats(id)
        ck(ranked.hp==floori(float(base.hp*104)/100.0) and ranked.resistance==base.resistance+4,"rank four "+id)
        p._state.tools[id].durability_rank=6;p._state.tools[id].efficiency_rank=6
        ranked=p.get_tool_stats(id)
        ck(ranked.hp==floori(float(base.hp*106)/100.0) and ranked.resistance==base.resistance+6,"max 6% /6 "+id)
    var b=B.new()
    var c:=Vector2i(0,0)
    var result:Dictionary=b.strike(c,0,6,6)
    ck(not result.is_empty() and not result.get("broken",true) and int(result.remaining)>0,"strongest healthy stone first hit causes cracks, not instant destruction")
    if result.has("broken") and not result.broken:
        var next:Dictionary=b.strike(c,0,6,4)
        ck(next.broken and int(result.wear)+int(next.wear)==6000,"exact original wear budget despite more powerful finishing hit")
    else:ck(false,"second stroke preserves first-hit locked wear total")
    var half:=Vector2i(1,16);var whole:=Vector2i(2,16)
    var journal=Journal.new()
    var first:Dictionary=b.strike(half,15,2,7.5)
    journal.save_damage(half,b.damaged[half])
    var saved:Dictionary=journal.damage(half)
    ck(saved==b.damaged[half] and saved.get("budget",0)==7.5,"fractional budget survives transient chunk journal packing")
    var resumed=B.new();resumed.damaged[half]=saved
    var half_total:=int(first.wear)
    for i in range(7):
        var hit:Dictionary=resumed.strike(half,15,2,4.0)
        half_total+=int(hit.wear)
    var whole_total:=0
    for i in range(8):
        whole_total+=int(b.strike(whole,15,2,8).wear)
    ck(half_total==7500 and whole_total==8000 and whole_total-half_total==500,"first half-unit efficiency step saves exact 0.5 full-block HP including reload and locked budget")
    ck(b.strike(Vector2i(3,16),15,2,7.25).is_empty(),"quarter-unit invalid wear budget refused")
    var strong:=Vector2i(1,0);var weak:=Vector2i(2,0)
    var count_strong:=0;var count_weak:=0
    for i in range(16):
        var d:Dictionary=b.strike(strong,15,5,10);count_strong+=1
        if d.get("broken",false):break
    for i in range(16):
        var d:Dictionary=b.strike(weak,15,2,10);count_weak+=1
        if d.get("broken",false):break
    ck(count_weak==8 and count_strong==4,"obsidian 16HP takes 8 wood hits vs 4 void hits")
    # Readiness/run and workbench integration use a native scene, not a mock.
    var scene=load("res://game.tscn")
    var g=scene.instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    g.demo_delay=-1;g.drop()
    ck(g.get("run_power")==2 and g.get("original_power")==2,"run power snapshot")
    if g.has_method("_strike_power"):
        ck(g._strike_power(false)==2 and g._strike_power(true)==3,"ordinary and strong startup damage")
        if g.has_method("_strike_budget"):
            var plain:float=g._strike_budget(15,50)
            g.run_resistance=6
            ck(g._strike_budget(15,50)==plain,"journal budget remains independent of tool")
            ck(g._net_wear(333)+g._net_wear(667)==940,"split hits save exactly six percent")
            g.run_resistance=0.0
        else:ck(false,"real strike-budget contract method")
        var units:int=g._health_units()
        g._activate_buff(g.WORKBENCH)
        ck(g._health_units()==units and g.effective_tool=="stone","workbench never restores health")
        g._activate_buff(g.ANVIL)
        ck(g._health_units()>=units and g._health_units()<=g.max_durability*B.WEAR_SCALE,"anvil only repair bounded")
        # Bench transitions preserve absolute health.
        g.effective_tool="iron";g.bench_count=0
        g.original_durability_rank=0;g.original_efficiency_rank=0
        g.max_durability=int(defs.iron.hp);g.run_power=int(defs.iron.power);g.run_resistance=float(defs.iron.resistance)
        g._set_health_units(218123)
        var iron_capacity:int=g.max_durability;var iron_hp:int=g._health_units()
        var velocity:Vector2=g.pick.linear_velocity
        var angular:float=g.pick.angular_velocity
        var before_profile:Dictionary=g.progression.snapshot()
        g._activate_buff(g.WORKBENCH)
        ck(g.effective_tool=="gold" and g.max_durability>=iron_capacity and g._health_units()==iron_hp,"iron bench advances exactly one tier to gold without downgrade/repair")
        var gold_capacity:int=g.max_durability
        g._activate_buff(g.WORKBENCH)
        ck(g.effective_tool=="diamond" and g.max_durability>=gold_capacity and g._health_units()==iron_hp,"second bench advances from gold to diamond")
        ck(g.pick.linear_velocity==velocity and g.pick.angular_velocity==angular and g.progression.snapshot()==before_profile and g.progression._run.tool=="wood","bench leaves motion, permanent tool and profile unchanged")
        g.run_power=5
        ck(g._strike_power(false)==5 and g._strike_power(true)==6,"standard damage cap")
        g.effective_tool="void";g.bench_count=0;g.void_overcharge=0
        var before_void:int=g._health_units()
        for level in range(1,4):
            g._activate_buff(g.WORKBENCH)
            ck(g._strike_power(false)==5+level and g._strike_power(true)==6+level and g._health_units()==before_void,"each void bench grants temporary strength only")
        g._activate_buff(g.WORKBENCH)
        ck(g._strike_power(true)==9 and g.void_overcharge==3,"void overcharge cap three; damage cap nine")
    else:ck(false,"run power contract method")
    g.sfx.stop_all();g.feedback.set_active(false);g.progression.abort_run();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("5.4B power: %d/%d"%[checks-failed,checks])
    quit(0 if failed==0 else 1)
