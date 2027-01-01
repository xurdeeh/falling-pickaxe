extends RefCounted
# Test-only fixtures. Synthetic funding/ranks are for UI and persistence tests,
# never for the fresh-profile natural economy route.
static func max_existing(p,id:String)->void:
    assert(p._state.tools[id].owned)
    p._state.tools[id].durability_rank=6
    p._state.tools[id].efficiency_rank=6
    p._state.tools[id].mastery_rank=6

static func through(p,last:String,max_last:=false)->void:
    for id in ["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]:
        p._state.tools[id].owned=true
        if id==last and not max_last:break
        max_existing(p,id)
        if id==last:break

static func record_cost(p,token:int,cost:Dictionary)->bool:
    for id in cost:
        for i in range(int(cost[id])):
            if not p.record_block(id,token):return false
    return true

static func stats_caption(p,id:String)->String:
    var s:Dictionary=p.get_tool_stats(id)
    return "Прочность: %d"%int(s.hp)

# Remove only post-v11 bookkeeping, reconstructing the exact v11 shape.
# Remove v15 notifications and v14 personal records for exact older shapes.
# Expected additive fields for a previously valid v3-v16 profile, useful
# when testing exact migration without normalizing the expected result.
static func expect_migrated_mastery(d:Dictionary)->void:
    d.advanced_goals=preload("res://scripts/advanced_goals.gd").fresh_profile()
    d.mastery_legacy_owned={}
    d.mastery_legacy_maxed={}
    for id in d.tools:
        var t:Dictionary=d.tools[id]
        d.mastery_legacy_owned[id]=id!="wood" and t.owned
        d.mastery_legacy_maxed[id]=t.owned and t.durability_rank==6 and t.efficiency_rank==6
        t.mastery_rank=0

static func strip_mastery(d:Dictionary)->void:
    d.erase("advanced_goals")
    # These stable IDs could not exist in any genuine pre-v18 profile.
    for id in d.get("unread_achievements",{}).keys():
        if String(id).begins_with("adv_"):d.unread_achievements.erase(id)
    var claimed:Dictionary=d.get("collection",{}).get("challenges",{}).get("claimed",{})
    for id in claimed.keys():
        if String(id).begins_with("extra_"):claimed.erase(id)
    d.erase("mastery_legacy_owned")
    d.erase("mastery_legacy_maxed")
    for id in d.tools:d.tools[id].erase("mastery_rank")

static func strip_records(d:Dictionary)->void:
    strip_mastery(d)
    if d.get("collection",{}).has("challenges"):d.collection.challenges.erase("records")
    d.erase("unread_achievements")
    d.erase("tool_records")

# Remove v13 and later bookkeeping, reconstructing an exact v12 shape.
static func strip_base(d:Dictionary)->void:
    strip_records(d)
    d.erase("base_levels")

static func strip_endless(d:Dictionary)->void:
    strip_base(d)
    d.erase("endless_last_attempt")
    for field in ["worlds","best_depth","completed_runs","world_completed","recent_layouts","gate_depths"]:
        if d.has(field):d[field].erase("endless")
    if d.has("grandfathered"):d.grandfathered.worlds.erase("endless")

static func strip_temple(d:Dictionary)->void:
    strip_endless(d)
    d.tools.erase("legendary")
    if d.has("grandfathered"):d.grandfathered.tools.erase("legendary")
    for field in ["worlds","best_depth","completed_runs","world_completed","recent_layouts","gate_depths"]:
        if d.has(field):d[field].erase("temple")
    if d.has("grandfathered"):d.grandfathered.worlds.erase("temple")
    for id in preload("res://scripts/progression_defs.gd").TEMPLE_IDS:d.resources.erase(id)

static func legacy_shape(profile:Dictionary,version:int)->Dictionary:
    var d:Dictionary=profile.duplicate(true);d.version=version
    strip_temple(d)
    d.erase("collection");d.erase("gate_depths");d.erase("grandfathered")
    if version==1:
        for k in ["seed_salt","attempt_serial","recent_layouts"]:d.erase(k)
    return d

# These historical native guard fixtures deliberately exercise rank ZERO for
# all tools, exactly as their v2 source did; a new account cannot reach this
# combination. Validate as v2, then use the real production v2→v3 migration.
static func historical_all(p,runs_per_world:=4)->Dictionary:
    var d:=legacy_shape(p._defaults(),2)
    for id in d.tools:d.tools[id].owned=true
    for w in d.worlds:
        d.worlds[w]=true;d.world_completed[w]=true;d.completed_runs[w]=runs_per_world;d.best_depth[w]=44
    d.last_run_id=3*runs_per_world;d.attempt_serial=d.last_run_id
    return p._normalize(d)
