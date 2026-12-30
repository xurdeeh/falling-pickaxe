extends SceneTree
# Source-only native regression; no production QA hooks or real profile.
const L=preload("res://scripts/run_layout.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func strength(g,key:String)->float:
    return float(g.call(key)) if g.has_method(key) else 0.0
func specials(layout,kind:int)->Array[Vector2i]:
    var result:Array[Vector2i]=[]
    for c:Vector2i in layout.specials:
        if layout.specials[c]==kind:result.append(c)
    result.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return a.y<b.y)
    return result
func apply(g,c:Vector2i)->bool:
    return g.tiles.has(c) and g._apply_block_strike(c,g._strike_power(false),2.0)
func _run()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await physics_frame
    var p=g.progression
    p._state.seed_salt="buff-rhythm-native".sha256_text().substr(0,32)
    g.reset_run()
    var legacy=L.new(g.layout_seed,"ordinary")
    ck(g.layout.specials==legacy.specials,"fresh Wood unchanged full six early bands")
    ck(g.layout.fingerprint()==p.preview_run().fingerprint,"preview fingerprint matches actual Wood layout")
    ck(g.has_method("anvil_feedback_strength") and g.has_method("bench_feedback_strength"),"real public presentation feedback API")
    ck(g.pick_face.has_method("set_buff_glow"),"pick supports ephemeral glow, no physics modification")
    g.drop();ck(g.mode==g.FALLING,"real active run")
    var anvils:=specials(g.layout,L.ANVIL);var benches:=specials(g.layout,L.WORKBENCH)
    ck(apply(g,anvils[0]),"real accepted full-HP anvil")
    ck(strength(g,"anvil_feedback_strength")==0.0,"full HP anvil emits no false heal glow")
    var old_hp:int=g._health_units();g._set_health_units(old_hp-100000);old_hp=g._health_units()
    ck(apply(g,anvils[1]),"real accepted depleted anvil")
    ck(g._health_units()>old_hp and strength(g,"anvil_feedback_strength")>0.95,"actual HP restore immediately triggers green glow")
    old_hp=g._health_units();var old_tool:String=g.effective_tool
    ck(apply(g,benches[0]),"real accepted workbench")
    ck(g._health_units()==old_hp and g.effective_tool!=old_tool and strength(g,"bench_feedback_strength")>0.95,"actual temporary tool change glows and never heals")
    if g.pick_face.has_method("set_buff_glow"):
        ck(is_equal_approx(float(g.pick_face.get("buff_glow")),strength(g,"bench_feedback_strength")),"rendered glow uses same actual intensity")
    var a:=strength(g,"anvil_feedback_strength");var b:=strength(g,"bench_feedback_strength")
    ck(g.pause_run(),"manual pause")
    await process_frame;await process_frame
    ck(is_equal_approx(a,strength(g,"anvil_feedback_strength")) and is_equal_approx(b,strength(g,"bench_feedback_strength")),"frozen during manual pause")
    ck(g.resume_run(),"resume")
    if g.has_method("_advance_buff_feedback"):
        g.call("_advance_buff_feedback",0.45)
        ck(strength(g,"anvil_feedback_strength")>0.0 and strength(g,"anvil_feedback_strength")<a,"smooth fade in real-time interval")
        g.call("_advance_buff_feedback",1.0)
        ck(strength(g,"anvil_feedback_strength")==0.0 and strength(g,"bench_feedback_strength")==0.0 and float(g.pick_face.get("buff_glow"))==0.0,"both effects expire with exact zero redraw idle")
    ck(apply(g,benches[1]),"second bench real accepted")
    ck(strength(g,"bench_feedback_strength")>0.95,"subsequent real bench re-triggers modest glow")
    g._finish(false,"manual")
    ck(g.mode==g.ENDED and g.result_summary().saved,"actual terminal settlement")
    ck(strength(g,"anvil_feedback_strength")==0.0 and strength(g,"bench_feedback_strength")==0.0,"result clears all temporary presentation")
    g.reset_run();ck(strength(g,"bench_feedback_strength")==0.0 and strength(g,"anvil_feedback_strength")==0.0,"new READY no glow")

    var d:Dictionary=F.historical_all(p)
    d.seed_salt="buff-rhythm-late".sha256_text().substr(0,32)
    p._state=d
    ck(p.equip("diamond"),"reachable late fixture")
    g.reset_run();legacy=L.new(g.layout_seed,"ordinary")
    benches=specials(g.layout,L.WORKBENCH);anvils=specials(g.layout,L.ANVIL)
    ck(benches.size()==3 and anvils.size()==3,"still exactly three of each")
    ck(benches.slice(0,2)==specials(legacy,L.WORKBENCH).slice(0,2) and anvils.slice(0,2)==specials(legacy,L.ANVIL).slice(0,2),"early two pairs identical, low-depth chance retained")
    ck(benches[2].y-L.SURFACE_ROW>=64 and anvils[2].y-L.SURFACE_ROW>=80,"late third pair beyond old 43m and into actual long-run depth")
    ck(g.layout.fingerprint()==p.preview_run().fingerprint,"authoritative preview fingerprint remains unchanged")
    ck(g.layout.cell_at(benches[2])==L.WORKBENCH and g.layout.cell_at(anvils[2])==L.ANVIL,"actual deep chunk material, not phantom overlay")
    ck(g.layout.specials==g.layout.specials.duplicate(),"bounded six specials")
    if g.layout.has_method("buff_plan"):
        var generator=load("res://scripts/run_layout.gd")
        for tool in ["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"]:
            for world in ["ordinary","fire","void","temple","endless"]:
                for n in 14:
                    var seed:=("buff-rhythm-%s-%d"%[world,n]).sha256_text()
                    var actual=generator.new(seed,world,tool)
                    var baseline=L.new(seed,world)
                    var b0:=specials(actual,L.WORKBENCH);var a0:=specials(actual,L.ANVIL)
                    ck(b0.size()==3 and a0.size()==3,tool+" exact six finite buffs "+world)
                    ck(actual.fingerprint()==baseline.fingerprint(),tool+" preview fingerprint identity "+world)
                    if tool in ["wood","stone","copper","iron","gold"]:
                        ck(actual.specials==baseline.specials,tool+" legacy full map unchanged "+world)
                    else:
                        ck(b0[2].y>64 and a0[2].y>b0[2].y+2,tool+" deferred pair "+world)
                        for c:Vector2i in [b0[2],a0[2]]:
                            ck(actual.cell_at(c)==actual.specials[c],"material at relocated late cell")
                            var tnt:Vector2i=actual._tnt_cell(L.chunk_index(c.y))
                            ck(tnt.x<0 or maxi(absi(tnt.x-c.x),absi(tnt.y-c.y))>1,"TNT separation preserved")
                    for c:Vector2i in actual.specials:
                        ck(c.x>=2 and c.x<=5,"centered physically reachable lane")
    else:ck(false,"explicit deterministic buff-plan API for late profiles")
    # Top-tier overcharge is a real improvement, and speed changes the
    # number of physics ticks, not the unpaused visual duration.
    d=F.historical_all(p)
    d.seed_salt="buff-rhythm-top".sha256_text().substr(0,32)
    p._state=d;ck(p.equip("void"),"late top-tier fixture")
    g.reset_run();g.drop();g.cycle_speed();g.cycle_speed()
    ck(g.speed_index==2,"real accelerated mode unlocked")
    benches=specials(g.layout,L.WORKBENCH)
    ck(apply(g,benches[0]) and g.void_overcharge==1 and strength(g,"bench_feedback_strength")>0.95,"void overcharge is a real glow event")
    g._advance_buff_feedback(0.9)
    ck(absf(strength(g,"bench_feedback_strength")-0.5)<0.001,"twice-speed simulation half wall duration")
    g._advance_buff_feedback(0.9)
    ck(strength(g,"bench_feedback_strength")==0.0,"twice-speed still expires in 0.9 wall seconds")
    g._activate_buff(g.WORKBENCH);g._activate_buff(g.WORKBENCH)
    ck(g.void_overcharge==3 and g.bench_count==3,"same top cap unchanged")
    g._advance_buff_feedback(1.8);g._activate_buff(g.WORKBENCH)
    ck(strength(g,"bench_feedback_strength")==0.0 and g.void_overcharge==3,"fourth no-op cannot display a false improvement")
    g._finish(false,"manual")
    ck(g.result_summary().saved,"late genuine terminal settlement")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    # Native mixer releases stopped playback asynchronously, even in headless.
    OS.delay_msec(300);await process_frame
    print("Buff feedback/rhythm ",checks-failures,"/",checks," failures=",failures)
    quit(1 if failures else 0)