extends SceneTree
# Adversarial event evidence must agree with physical/special ledgers
# and with the historical world/record that can actually earn each row.
const P=preload("res://scripts/progression.gd")
const G=preload("res://scripts/advanced_goals.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var n:=0
var bad:=0
func ck(ok:bool,what:String)->void:
    n+=1
    if not ok:bad+=1;printerr("FAIL: "+what)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g=G.new()
    var run:={"tool":"wood","world":"ordinary"}
    var pending:={"depth":80,"tnt":0,"blocks":45}
    var physical:={"stone":45}
    g.s.wood_at=10
    ck(G.canonical_run(g.snapshot(),run,pending,physical,45).is_empty(),"wood repair cannot exist without successful manual ability")
    g.reset();g.s.physical={"stone":12};g.s.direct=12;g.s.bench=12
    pending.blocks=12;physical={"stone":12}
    ck(not G.ledger_coherent(g.snapshot(),pending,physical,{},{}),"bench marker demands physical special pickup")
    g.reset();g.s.anvil_at=20
    ck(not G.ledger_coherent(g.snapshot(),pending,physical,{},{}),"anvil marker demands physical special pickup")
    g.reset();g.s.bench=0;g.s.anvil_at=20;g.s.energy_mask=1
    pending.blocks=13
    ck(not G.ledger_coherent(g.snapshot(),pending,physical,{},{}),"three claimed special sources cannot fit one real special")
    g.reset();g.s.energy_mask=4
    ck(G.canonical_run(g.snapshot(),run,pending,physical,45).is_empty(),"typed shield effect requires actual shield pickup proof")
    # Current proof includes exact per-kind accepted pickups and cannot
    # exchange one source for another just because their aggregate fits.
    g.reset();g.pickup("bench");g.bench()
    for i in 12:g.credit_resource("stone",Vector2i(i%8,8),true,1,0)
    pending.blocks=13
    var canonical:=G.canonical_run(g.snapshot(),run,pending,physical,45)
    ck(not canonical.is_empty() and G.ledger_coherent(canonical,pending,physical,{},{}),"genuine bench evidence")
    var forgery:=canonical.duplicate(true);forgery.pickups.bench=0;forgery.pickups.anvil=1
    ck(G.canonical_run(forgery,run,pending,physical,45).is_empty(),"cannot swap a claimed bench for an anvil")
    forgery=canonical.duplicate(true);forgery.pickups.growth=1
    ck(not G.ledger_coherent(forgery,pending,physical,{},{}),"exact current run special count")
    g.reset();g.resume_legacy()
    g.growth(Vector2i(1,10));g.rage();g.shield();g.warp_success()
    ck(g.s.energy_mask==0 and g.s.pickups.growth==0,"legacy active effects cannot invent pre-update pickup")
    g.pickup("growth");g.energy_begin(0);g.growth(Vector2i(1,10))
    pending.blocks=20
    canonical=G.canonical_run(g.snapshot(),run,pending,physical,45)
    ck(not canonical.is_empty() and G.ledger_coherent(canonical,pending,physical,{},{}),"partial old run accepts only new independently proved pickup")
    g.reset();g.ability_begin();g.wood_repair(400,480,1000,10,0)
    pending.blocks=45;physical={"stone":45}
    canonical=G.canonical_run(g.snapshot(),run,pending,physical,45)
    ck(not canonical.is_empty() and G.ledger_coherent(canonical,pending,physical,{},{}),"legitimate successful wooden repair")
    var p=P.new("")
    var profile:Dictionary=F.historical_all(p)
    var a:Dictionary=G.fresh_profile()
    a.counts.extra_fire_loot=1
    ck(G.canonical_profile(a,profile).is_empty(),"150m Fire goal not earned by 44m profile")
    a=G.fresh_profile();a.counts.extra_rune=1
    ck(G.canonical_profile(a,profile).is_empty(),"Temple goal cannot exist with no completed Temple run")
    a=G.fresh_profile();a.counts.extra_tri=1
    ck(G.canonical_profile(a,profile).is_empty(),"ordinary 60m required for three veins")
    a=G.fresh_profile();a.counts.extra_fire_loot=2
    profile.best_depth.fire=150;profile.completed_runs.fire=1
    ck(G.canonical_profile(a,profile).is_empty(),"world-specific counter bounded by completed runs there")
    a.counts.extra_fire_loot=1
    ck(not G.canonical_profile(a,profile).is_empty(),"legitimate one qualifying Fire run retained")
    profile=F.historical_all(p)
    for id in ["wood","stone","copper"]:
        profile.tools[id].durability_rank=6;profile.tools[id].efficiency_rank=6;profile.tools[id].mastery_rank=6
    var legacy:=profile.duplicate(true);legacy.version=17;legacy.erase("advanced_goals")
    legacy.unread_achievements={}
    ck(not p._normalize(legacy).is_empty(),"valid historical v17 rank profile")
    legacy.unread_achievements.adv_balanced=true
    ck(p._normalize(legacy).is_empty(),"historical source cannot invent unread new achievement")
    legacy.unread_achievements={"start":true}
    ck(not p._normalize(legacy).is_empty(),"valid old unread identity retained")
    print("ADVANCED PERSISTENCE INVARIANTS ",n-bad,"/",n)
    quit(1 if bad>0 else 0)
