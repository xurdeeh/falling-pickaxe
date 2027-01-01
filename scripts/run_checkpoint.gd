extends RefCounted
# Optional sidecar. A terminal receipt always wins. The bank is never loaded
# from this file. Only a matching durable reservation can reopen its pause.
const MAX_BYTES:=524288
const LEGACY_VERSION:=4
const OLD_ENERGY_VERSION:=5
const VERSION:=7
const LEGACY_WARP_VERSION:=6
const EnergyBuffs=preload("res://scripts/energy_buffs.gd")
const ToolAbility=preload("res://scripts/tool_ability.gd")
const Layout=preload("res://scripts/run_layout.gd")
const WarpLanding=preload("res://scripts/warp_landing.gd")

static func save(g)->bool:
    var p=g.progression
    if p._path.is_empty() or not p.active() or p.pending_save() or p.profile_blocked() or g._health_units()<=0:return false
    var pending:Dictionary=p._pending_values(p._state,g.active_world,g.active_tool,g.depth_m(),"manual",roundi(g.active_run_seconds*1000))
    pending.blocks=g.destroyed_count
    pending.tnt=g.tnt_count
    pending.burst=g.trial_burst
    pending.healthy=g.trial_healthy
    pending.artifacts=p._artifact_changes.duplicate(true)
    var advanced:Dictionary=g.goals.snapshot()
    var special_rest:int=g.special_removed-g.tnt_count
    if special_rest<0:return false
    var canonical:Dictionary=p.Advanced.canonical_run(advanced,p._run,pending,p._tally,ToolAbility.required_for(g.active_tool,int(p._run.mastery_rank)),special_rest)
    if canonical.is_empty():return false
    pending.advanced=canonical
    var receipt:Dictionary=p._make_settlement_receipt()
    receipt.pending=pending
    # Keep packed damage and destruction entries, including unloaded chunks.
    var changes:=[]
    for index in g.journal.chunks:
        var cells:PackedInt32Array=g.journal.chunks[index]
        for slot in cells.size():
            if cells[slot]!=0:changes.append([index,slot,cells[slot]])
    var body:=g.pick as RigidBody2D
    var pose:=[body.position.x,body.position.y,body.rotation,body.linear_velocity.x,body.linear_velocity.y,body.angular_velocity,g.deepest_y,g.camera_y,g.previous_speed]
    var counters:=[g.row_offset,g._health_units(),g.wear_percent_remainder,g.bench_count,g.anvil_count,g.special_removed,g.mining_tick,g.next_strike_tick]
    var rank:int=p._run.mastery_rank
    var threshold:int=ToolAbility.required_for(g.active_tool,rank)
    var ability:Dictionary=ToolAbility.canonical_snapshot(g.ability.snapshot(),g.active_tool,rank)
    if g.ability.required()!=threshold or g.active_tool!=receipt.run.tool or ability.is_empty() or not _ability_coherent(ability,receipt,p._total,pose,counters,threshold):return false
    if not p.Advanced.ledger_coherent(canonical,pending,p._tally,receipt.get("bonus",{}),receipt.get("warp",{}),special_rest) or not _advanced_coherent(canonical,receipt,g.layout,g.journal.chunks,counters,ability):return false
    # A resumed pre-energy mine keeps its terrain and legacy version; the new
    # lane clock is an optional additive sidecar field.
    var e:Dictionary=EnergyBuffs.canonical_snapshot(g.energy.snapshot())
    if e.is_empty() or g.layout_version not in [1,2,3]:return false
    var ricochet:=[g.edge_lane,g.edge_lane_from,g.edge_next_tick]
    if not _valid_ricochet(p,ricochet,g.mining_tick):return false
    var payload:={"version":LEGACY_VERSION,"receipt":receipt,"seed":g.layout_seed,"pose":pose,"counts":counters,"cells":changes,"rng":str(g.rng.state),"ability":ability,"ricochet":ricochet}
    if g.layout_version>=2:
        payload.version=LEGACY_WARP_VERSION
        if g.layout_version==3 or receipt.version==4:
            payload.version=VERSION
            payload.layout_version=g.layout_version
        if receipt.version>=3:
            if receipt.seed!=g.layout_seed or p._canonical_receipt(receipt).is_empty():return false
            if not _warp_coherent(p,receipt.warp,g.layout,g.journal.chunks,pose,counters):return false
        if not _landing_journal_consistent(p,receipt,g.layout,g.journal.chunks):return false
        payload.energy=e
        payload.grown=g._energy_size>1.0
        if payload.grown and e.growth_ticks==0:return false
    elif e!=EnergyBuffs.new().snapshot() or receipt.version>=3:return false
    var data:=JSON.stringify(payload,"",true,true)
    if data.to_utf8_buffer().size()+65>MAX_BYTES or not p._enter_write():return false
    var ok:=_store(p,data)
    p._leave_write()
    return ok

static func _valid_ricochet(p,value:Variant,tick:int)->bool:
    return value is Array and value.size()==3 and p._int(value[0],-1,8) and p._int(value[1],0,tick) and p._int(value[2],0,tick+225)

static func _store(p,data:String)->bool:
    var path:String=p._path+".checkpoint"
    var temp:=path+".tmp"
    var f:=FileAccess.open(temp,FileAccess.WRITE)
    if f==null:return false
    var text:=data.sha256_text()+"\n"+data
    f.store_string(text)
    f.flush()
    var ok:=f.get_error()==OK
    f.close()
    if not ok or p._file_revision(temp,MAX_BYTES)!=text.sha256_text() or not p._verify_revision():return false
    if not p._rename(temp,path):return false
    p._durable_revision.checkpoint=text.sha256_text()
    return true

static func read(p)->Dictionary:
    if p._path.is_empty() or p.profile_blocked() or p.active() or p._deferred_load or not p.latest_run.is_empty():return {}
    if p._durable_revision.receipt!=p.REVISION_MISSING:return {}
    var path:String=p._path+".checkpoint"
    if not FileAccess.file_exists(path):return {}
    var f:=FileAccess.open(path,FileAccess.READ)
    if not f or f.get_length()>MAX_BYTES:return {}
    var raw:=f.get_as_text()
    if raw.length()<66 or raw.sha256_text()!=p._durable_revision.checkpoint or raw.left(64)!=raw.substr(65).sha256_text():return {}
    var json:=JSON.new()
    if json.parse(raw.substr(65))!=OK:return {}
    var d:Variant=json.data
    if not d is Dictionary or not p._int(d.get("version"),1,VERSION) or not d.get("seed") is String or not d.get("rng") is String or not d.rng.is_valid_int():return {}
    var fields:=["version","receipt","seed","pose","counts","cells","rng"]
    if d.version>=2:fields.append("ability")
    if d.version>=OLD_ENERGY_VERSION:fields.append_array(["energy","grown"])
    if d.version>=VERSION:fields.append("layout_version")
    # Optional additive motion state; historical v1-v7 payloads are valid.
    if d.has("ricochet"):fields.append("ricochet")
    if not p._keys(d,fields):return {}
    var r:Dictionary=p._canonical_receipt(d.get("receipt"))
    if r.is_empty() or r.before!=p._state or r.pending.finish_reason!="manual":return {}
    if r.version>=3 and (d.version<LEGACY_WARP_VERSION or d.seed!=r.seed):return {}
    if d.version>=VERSION and not p._int(d.layout_version,2,3):return {}
    if r.version==4 and (d.version!=VERSION or r.layout_version!=d.layout_version):return {}
    if r.version==3 and d.get("layout_version",2)!=2:return {}
    var history:Array=p._state.recent_layouts[r.run.world]
    if history.is_empty() or d.seed.length()!=64 or Layout.new(d.seed,r.run.world).fingerprint()!=history.back():return {}
    if not d.get("pose") is Array or d.pose.size()!=9 or not d.get("counts") is Array or d.counts.size()!=8 or not d.get("cells") is Array:return {}
    for value in d.pose:
        if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or absf(value)>1e8:return {}
    for value in d.counts:
        if not p._int(value,0,100000000):return {}
    var c:Array=d.counts
    if d.has("ricochet") and not _valid_ricochet(p,d.ricochet,int(c[6])):return {}
    if c[1]<=0 or c[1]>4000000 or c[2]>=10000000 or c[3]>3 or c[4]>3 or c[5]>r.pending.blocks:return {}
    var chunks:={}
    var removed:=0
    var carved_entries:=0
    for row in d.cells:
        if not row is Array or row.size()!=3 or not p._int(row[0],-1,1000000) or not p._int(row[1],0,127) or not p._int(row[2],-2 if d.version==VERSION and d.layout_version==3 else -1,1000000000):return {}
        var entry:=int(row[2])
        if entry==-1:removed+=1
        elif entry==-2:carved_entries+=1
        elif (entry&255)<1 or (entry&255)>20 or ((entry>>8)&255)<4 or ((entry>>8)&255)>26 or (entry>>16)>13000:return {}
        var index:=int(row[0])
        if not chunks.has(index):
            var packed:=PackedInt32Array()
            packed.resize(128)
            chunks[index]=packed
        if chunks[index][int(row[1])]!=0:return {}
        chunks[index][int(row[1])]=entry
    var credit:=0
    for value in r.tally.values():credit+=int(value)
    var carved:=0
    for entry in r.get("warp",{}).values():carved+=entry.get("landing",{}).size()
    if carved_entries!=carved or removed!=int(r.pending.blocks) or credit+int(c[5])!=removed:return {}
    if int(c[5])<int(r.pending.tnt) or int(c[3])+int(c[4])>int(c[5])-int(r.pending.tnt):return {}
    # The durable seed fingerprint is always the base layout; the sidecar schema
    # decides which overlay to rebuild. Old v1-v4 files have no energy payload.
    if d.version<VERSION:d.layout_version=2 if d.version>=OLD_ENERGY_VERSION else 1
    if d.layout_version>=2:
        var e:Dictionary=EnergyBuffs.canonical_snapshot(d.energy)
        if e.is_empty() or typeof(d.grown)!=TYPE_BOOL or (d.grown and e.growth_ticks==0):return {}
        # v5 predates the increased cap; never let a historical save invent the extra hits.
        if d.version==OLD_ENERGY_VERSION and (e.rage_hits>4 or e.shield_hits>3):return {}
        var terrain=Layout.new(d.seed,r.run.world,r.run.tool,int(d.layout_version))
        var consumed:int=int(c[5])-int(r.pending.tnt)-int(c[3])-int(c[4])
        if not _energy_coherent(e,terrain,chunks,consumed):return {}
        if not _warp_coherent(p,r.get("warp",{}),terrain,chunks,d.pose,c):return {}
        if not _landing_journal_consistent(p,r,terrain,chunks):return {}
        if r.version>=3 and int(r.pending.depth)!=maxi(0,floori((float(d.pose[6])-300.0)/60.0)):return {}
        d.energy=e
    else:
        d.energy=EnergyBuffs.new().snapshot()
        d.grown=false
    var rank:int=r.before.tools[r.run.tool].mastery_rank
    var threshold:int=ToolAbility.required_for(r.run.tool,rank)
    if d.version<4 and rank!=0:return {}
    if d.version==1:
        # An old snapshot cannot contain a bonus receipt or pre-earned charge.
        if r.version!=1:return {}
        var empty=ToolAbility.new()
        empty.reset(r.run.tool)
        d.ability=empty.snapshot()
    else:
        # Legacy Echo used 225 blocks. Validate against that ledger before capping.
        if d.version==2 and r.run.tool=="legendary":
            if not d.ability is Dictionary or not p._int(d.ability.get("charge"),0,225) or not p._int(d.ability.get("spent"),0,ToolAbility.LIMIT/225):return {}
            if int(d.ability.spent)*225+int(d.ability.charge)>credit:return {}
            d.ability.charge=mini(d.ability.charge,ToolAbility.COSTS.legendary)
        var ability:Dictionary=ToolAbility.canonical_snapshot(d.ability,r.run.tool,rank)
        if ability.is_empty() or not _ability_coherent(ability,r,credit,d.pose,c,threshold):return {}
        d.ability=ability
    if r.pending.has("advanced"):
        var goal_terrain=Layout.new(d.seed,r.run.world,r.run.tool,int(d.layout_version))
        if not _advanced_coherent(r.pending.advanced,r,goal_terrain,chunks,c,d.ability):return {}
    d.chunks=chunks
    d.receipt=r
    return d

# Optional evidence cannot outrun the same durable journal, consumed special
# blocks or spent manual charges. Exact per-strike order is intentionally not
# reconstructed from a final tile state.
static func _advanced_coherent(a:Dictionary,r:Dictionary,terrain,chunks:Dictionary,counts:Array,ability:Dictionary)->bool:
    if int(a.ability_successes)>int(ability.spent) or (a.ability_started and ability.spent<1):return false
    for entry in [["bench",3],["anvil",4]]:
        if a.pickups[entry[0]]>int(counts[entry[1]]) or (a.from_start and a.pickups[entry[0]]!=int(counts[entry[1]])):return false
    if int(a.energy_mask)&8!=0 and r.get("warp",{}).is_empty():return false
    var bonus_count:=0
    for qty in r.get("bonus",{}).values():bonus_count+=int(qty)
    if a.gold_count>bonus_count:return false
    for key in ["growth_cells","diamond_cells","nether_cells","nether_extra_cells"]:
        for xy in a[key]:
            var cell:=Vector2i(int(xy[0]),int(xy[1]))
            var index:=Layout.chunk_index(cell.y)
            if not chunks.has(index) or int(chunks[index][Layout.cell_slot(cell)])==0:return false
    var obtained:={"growth":0,"rage":0,"shield":0,"warp":0}
    var pairs:Dictionary={}
    for index:int in chunks:
        if index>=0:pairs[index>>1]=true
    for pair:int in pairs:
        var overlay:Dictionary=terrain.energy_overlay(pair)
        for cell:Vector2i in overlay:
            var chunk_index:int=Layout.chunk_index(cell.y)
            if not chunks.has(chunk_index) or int(chunks[chunk_index][Layout.cell_slot(cell)])!=-1:continue
            match int(overlay[cell]):
                EnergyBuffs.GROWTH:obtained.growth+=1
                EnergyBuffs.RAGE:obtained.rage+=1
                EnergyBuffs.SHIELD:obtained.shield+=1
                EnergyBuffs.WARP:obtained.warp+=1
    for id in obtained:
        if a.pickups[id]>obtained[id] or (a.from_start and a.pickups[id]!=obtained[id]):return false
    return true

# Only a directly struck energy tile can be removed. Validate claimed effects
# against their physical, per-kind origin in the real deterministic layout.
# Portal air cannot be damaged or looted; none of these cells carry resources.
static func _energy_coherent(e:Dictionary,terrain,chunks:Dictionary,expected:int)->bool:
    if expected<0:return false
    var pairs:={}
    for index:int in chunks:
        if index>=0:pairs[index>>1]=true
    var types:={}
    var found:=0
    for pair:int in pairs:
        var overlay:Dictionary=terrain.energy_overlay(pair)
        for cell:Vector2i in overlay:
            var chunk_index:int=Layout.chunk_index(cell.y)
            if not chunks.has(chunk_index):continue
            var entry:int=chunks[chunk_index][Layout.cell_slot(cell)]
            if entry==0:continue
            var kind:int=overlay[cell]
            if entry!=-1 or not EnergyBuffs.is_energy(kind):return false
            types[kind]=true;found+=1
            if found>expected:return false
    return found==expected and (e.growth_ticks==0 or types.has(EnergyBuffs.GROWTH)) and (e.rage_hits==0 or types.has(EnergyBuffs.RAGE)) and (e.shield_hits==0 or types.has(EnergyBuffs.SHIELD))

# A warp reward must refer to a genuinely consumed portal in the journal,
# in a mine reached by the pick. Raw receipt depth alone is insufficient.
static func _warp_coherent(p,awards:Dictionary,terrain,chunks:Dictionary,pose:Array,_counts:Array)->bool:
    for key in awards:
        var cell:Vector2i=p._warp_cell(key)
        var index:=Layout.chunk_index(cell.y)
        if not chunks.has(index) or chunks[index][Layout.cell_slot(cell)]!=-1:return false
        var target:Vector2i=terrain.warp_target(cell)
        if target.x<0:return false
        # The deepest absolute position is monotonic. A later rebound is
        # legal, but a portal that has never been reached cannot grant loot.
        var minimum_y:float=float(awards[key].exit[1])/1000.0 if awards[key].has("exit") else (float(target.y)+0.5)*60.0
        if float(pose[6])+0.1<minimum_y:return false
    return true

# Carved ordinary blocks live in the separate award ledger: every cell
# must have a genuine journal destruction and may never also appear in
# the ordinary material tally. This keeps direct trials/charges separate.
static func _landing_journal_consistent(p,r:Dictionary,terrain,chunks:Dictionary)->bool:
    if terrain.version<3:return true
    var claims:Dictionary={}
    for portal_key in r.get("warp",{}):
        var entry:Dictionary=r.warp[portal_key]
        if not entry.has_all(["landing","exit","angle","grown"]):return false
        var portal:Vector2i=p._warp_cell(portal_key)
        var absolute_start:Vector2i=terrain.warp_target(portal)
        if absolute_start.x<0:return false
        var local_start:=absolute_start-Vector2i(0,portal.y)
        var target:=WarpLanding.unpack_position(entry.exit,portal.y)
        var angle:=WarpLanding.unpack_angle(int(entry.angle))
        # Verify the complete physical footprint, including cells omitted
        # from a forged claim list. Ordinary prior mining (-1) and this
        # Warp's own actual host removal (-2) are the only legal terrain
        # states in a v3 landing. A merely cracked/untouched cell is solid.
        var footprint:=WarpLanding.footprint(target,angle,bool(entry.grown),local_start,3)
        if footprint.is_empty():return false
        for relative:Vector2i in footprint:
            var cell:=relative+Vector2i(0,portal.y)
            var index:=Layout.chunk_index(cell.y)
            if int(terrain.cell_at(cell)) not in terrain.replacement_materials():return false
            if not chunks.has(index):return false
            var mark:int=chunks[index][Layout.cell_slot(cell)]
            if mark==-1:continue
            if mark!=-2 or not entry.landing.has(p._warp_key(cell)):return false
        for key in entry.get("landing",{}):
            var c:Vector2i=p._warp_cell(key)
            var index:=Layout.chunk_index(c.y)
            if claims.has(c) or not chunks.has(index) or chunks[index][Layout.cell_slot(c)]!=-2:return false
            claims[c]=true
    var actual:Dictionary={}
    for index:int in chunks:
        var cells:PackedInt32Array=terrain.chunk(index)
        for slot in 128:
            var c:=Vector2i(slot%Layout.COLS,Layout.chunk_start(index)+slot/Layout.COLS)
            var entry:int=chunks[index][slot]
            if entry==-2:
                if not claims.has(c):return false
                continue
            if entry!=-1:continue
            if claims.has(c):return false
            var mat:int=cells[slot]
            if mat<0:return false
            if mat in [5,43,44,53,54,55,56]:continue
            # IDs are already immutable save keys in game, including rare ores.
            var id:String=load("res://scripts/game.gd").TERRAIN_ART[mat]
            actual[id]=int(actual.get(id,0))+1
    return actual==r.tally

# Cross-check the primitive ability state against the remaining physical
# ledger, reserved tool and actual position. A distant timed target cannot
# resurrect an unloaded mine cell or trigger a delayed effect in a new run.
static func _ability_coherent(a:Dictionary,r:Dictionary,credit:int,pose:Array,counts:Array,threshold:int=0)->bool:
    var required:int=threshold if threshold>0 else ToolAbility.required_for(a.tool)
    if required<=0 or int(a.spent)*required+int(a.charge)>credit:return false
    var bonus_count:=0
    for qty in r.get("bonus",{}).values():bonus_count+=int(qty)
    if a.tool=="gold":
        if bonus_count>int(a.spent)*6-(int(a.hits) if int(a.phase)==1 else 0):return false
    elif bonus_count!=0:return false
    if int(a.phase)==2:
        var pick_y:=float(pose[1])/60.0+float(counts[0])
        var pick_x:=float(pose[0])/60.0
        var max_rows:=24.0 if a.tool=="void" else 8.0
        if absf(float(a.row)+0.5-pick_y)>max_rows or absf(float(a.x)+0.5-pick_x)>8.0:return false
    return true

static func restore(g,d:Dictionary)->void:
    var p=g.progression
    var r:Dictionary=d.receipt
    var v:Array=d.pose
    var c:Array=d.counts
    p._token_seq+=1
    p._run=r.run.duplicate(true)
    p._run.token=p._token_seq
    p._run.seed=d.seed
    p._run.layout_version=int(d.layout_version)
    p._run.mastery_rank=int(r.before.tools[r.run.tool].mastery_rank)
    p._run.ability_required=ToolAbility.required_for(r.run.tool,p._run.mastery_rank)
    p._tally=r.tally
    p._artifact_changes=r.pending.artifacts
    p._reset_ability_bonus(r.get("bonus",{}))
    p._reset_warp_bonus(r.get("warp",{}))
    p._total=0
    for amount in r.tally.values():p._total+=amount
    g._run_world_override="endless" if r.run.world=="endless" else ""
    g.menu_open=false
    g._build_ready_preview(d.seed,int(d.layout_version))
    g.run_token=p.active_token()
    g.run_best_m=int(r.pending.previous_best_depth)
    g.active_run_seconds=r.pending.duration_ms/1000.0
    g.row_offset=int(c[0])
    g.journal.chunks=d.chunks
    for index in g.loaded_chunks.keys():g._unload_chunk(index)
    g.pick.position=Vector2(v[0],v[1])
    g.pick.rotation=v[2]
    g.pick.freeze=false
    g.pick.sleeping=false
    g.pick.linear_velocity=Vector2(v[3],v[4])
    g.pick.angular_velocity=v[5]
    g.deepest_y=v[6]
    g.camera_y=v[7]
    g.previous_speed=v[8]
    g.render_camera_abs=g.absolute_camera_y()
    g.camera.position.y=g.visual_camera_y()
    g._sync_window()
    for i in int(c[3]):g._activate_buff(g.WORKBENCH)
    g._set_health_units(int(c[1]))
    g.wear_percent_remainder=int(c[2])
    g.anvil_count=int(c[4])
    g.special_removed=int(c[5])
    g.mining_tick=int(c[6])
    g.next_strike_tick=int(c[7])
    var ricochet:Array=d.get("ricochet",[clampi(floori(float(v[0])/g.CELL),-1,g.COLS),g.mining_tick,g.mining_tick])
    g.edge_lane=int(ricochet[0]);g.edge_lane_from=int(ricochet[1]);g.edge_next_tick=int(ricochet[2])
    g.destroyed_count=int(r.pending.blocks)
    g.tnt_count=int(r.pending.tnt)
    g.trial_burst=r.pending.burst
    g.trial_healthy=r.pending.healthy
    g._start_trial_notices(p.snapshot())
    g.ability.restore(d.ability,r.run.tool,p._run.mastery_rank)
    g.energy.restore(d.energy)
    if r.pending.has("advanced"):g.goals.restore(r.pending.advanced)
    else:g.goals.resume_legacy()
    # An active timer may be waiting for enough physical clearance. Only
    # restore a collider that was already enlarged; retry otherwise next tick.
    if d.grown:g._sync_energy_size()
    g.rng.state=int(d.rng)
    g._pressure_notice_band=g._endless_pressure_band()
    g.speed_limit=2 if p._state.tools.diamond.owned else (1 if p._state.tools.iron.owned else 0)
    g.speed_index=mini(g.speed_limit,g.speed_index)
    g.mode=g.FALLING
    g.mobile.refresh_safe_area()
    g.restored_pause=true
    g._enter_run_pause(false)
    g.front.queue_redraw()
