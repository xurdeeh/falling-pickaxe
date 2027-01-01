extends RefCounted
const Defs:=preload("res://scripts/progression_defs.gd")
const Layout=preload("res://scripts/run_layout.gd")
const Badges:=preload("res://scripts/achievements.gd")
const Challenges:=preload("res://scripts/challenges.gd")
const Artifacts:=preload("res://scripts/artifacts.gd")
const BaseDefs:=preload("res://scripts/base_defs.gd")
const VERSION:=18
const Advanced:=preload("res://scripts/advanced_goals.gd")
const Ability=preload("res://scripts/tool_ability.gd")
const UPGRADE_KINDS:=["durability","efficiency","mastery"]
const Checkpoint=preload("res://scripts/run_checkpoint.gd")
const ProfileWriteLock:=preload("res://scripts/profile_write_lock.gd")
const SAVE_CONFLICT:="Профиль изменён другим экземпляром. Перезапустите игру. Прогресс не изменён"
const SAVE_BUSY:="Сохранение используется другим экземпляром. Повторите попытку"
const SAVE_OPEN_ERROR:="Не удалось открыть сохранение; повторите попытку"
const SAVE_RECOVERY_RESTART:="Сохранение ожидает восстановления. Перезапустите игру. Прогресс не изменён"
const REVISION_MISSING:="-"
const REVISION_UNCHECKED:="!"
const MAX_RECEIPT_BYTES:=524288
const ENDLESS_WORLD:="endless"
const PRE_ENDLESS_WORLDS:=["ordinary","fire","void","temple"]
var new_artifacts:Array[String]=[]
var _artifact_changes:Dictionary={}
var result_badges:Array[Dictionary]=[]
var badge_names:Array[String]:
    get:
        var names:Array[String]=[]
        for badge in result_badges:names.append(badge.title)
        return names
var new_badges:int:
    get:return result_badges.size()
var _goal_progress:Dictionary={}
var _result_guidance:Dictionary={}
const STAT_LIMIT:=9000000000000000
const MAX_PROFILE_BYTES:=65536
# The old 44m milestone applies only to strict validation of v1/v2 saves.
const MILESTONE_DEPTH:=44
const VOID_GOAL_DEPTH:=160
const GATE_TOOLS:Dictionary={"ordinary":"diamond","fire":"fire","void":"void"}
const OLD_REQUIRES:Dictionary={"wood":"","stone":"wood","copper":"stone","iron":"copper","gold":"iron","diamond":"iron","netherite":"diamond","fire":"netherite","void":"fire"}
const RECENT_LIMIT:=64
const LIMIT:=Challenges.BANK_LIMIT
const MAX_DEPTH:=LIMIT
const MAX_RANK:=6
const MAX_RUN_BLOCKS:=LIMIT
const LEGACY_KEYS:PackedStringArray=["version","resources","tools","selected_tool","selected_world","worlds","best_depth","world_completed","completed_runs","last_run_id"]
const NEW_FIELDS:PackedStringArray=["seed_salt","attempt_serial","recent_layouts"]
const V3_FIELDS:PackedStringArray=["grandfathered","gate_depths"]
var _migration_salt:String
var _preview_cache:Dictionary={}
var _preview_key:String=""
var last_error: String=""
var latest_loot:Dictionary={}
var latest_run:Dictionary={}
var _path:String
var _state:Dictionary
var _run:Dictionary={}
var _tally:Dictionary={}
# Physical blocks remain separate from bonus bank credits. The last record is
# a single-use ticket, never an additional block or artifact/trial event.
const GOLD_BONUS_HITS:=6
var _ability_bonus:Dictionary={}
var _ability_bonus_count:=0
var _bonus_candidate_id:=""
# Warp inventory rewards are separate from physical loot and gold ability.
# Each absolute portal coordinate owns a single evidence ticket.
const MAX_WARP_AWARDS:=1024
const WARP_DISTANCE_SCALE:=1000000
var _warp_awards:Dictionary={}
var _pending:Dictionary={}
var _total:int=0
var _token_seq:int=0
var _version_blocked:=false
var _settlement_conflict:=false
var _profile_notice: String=""
var _writer:=ProfileWriteLock.new()
var _write_depth:=0
var _durable_revision:Dictionary={"primary":REVISION_MISSING,"backup":REVISION_MISSING,"receipt":REVISION_MISSING,"checkpoint":REVISION_MISSING}
var _deferred_load:=false

func _init(path:String="user://progress.json")->void:
    _path=path
    _migration_salt=Crypto.new().generate_random_bytes(16).hex_encode()
    _state=_defaults()
    if not path.is_empty():
        # Load and recover under the same lease as ordinary mutations.
        # If a concurrent writer is briefly busy, allow a read-only snapshot;
        # no mutation/recovery proceeds until its exact revision is rechecked.
        for attempt in range(4):
            if _writer.acquire(_path):
                _write_depth=1
                break
            if _writer.failure!="busy":break
            OS.delay_msec(15)
        var before:=_capture_revision()
        var from_backup:=_load_profile()
        _durable_revision=_capture_revision()
        if _write_depth==0:
            if not profile_blocked():
                if before!=_durable_revision:_write_conflict()
                elif from_backup or _durable_revision.receipt!=REVISION_MISSING or _durable_revision.checkpoint!=REVISION_MISSING:
                    # An ordinary READY/workshop tap must never trigger a
                    # hidden recovery after a busy startup. Cold reopen
                    # routes through the existing recovered-result screen.
                    _settlement_conflict=true
                    _profile_notice=SAVE_RECOVERY_RESTART;last_error=_profile_notice
                else:
                    _deferred_load=true
                    _profile_notice=SAVE_BUSY if _writer.failure=="busy" else SAVE_OPEN_ERROR;last_error=_profile_notice
        else:
            if before!=_durable_revision:_write_conflict()
            elif not _version_blocked:_recover_settlement(from_backup)
            _leave_write()

# Exact bounded byte revisions cover primary, backup and receipt. They are
# not a save field; legacy v1–14 shapes remain strictly recognizable.
func _file_revision(path:String,max_bytes:int)->String:
    if not FileAccess.file_exists(path):return REVISION_MISSING
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>max_bytes:return REVISION_UNCHECKED
    var length:=f.get_length()
    var data:=f.get_buffer(length)
    if data.size()!=length or f.get_error() not in [OK,ERR_FILE_EOF]:return REVISION_UNCHECKED
    var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(data)
    return h.finish().hex_encode()

func _capture_revision()->Dictionary:
    return {"primary":_file_revision(_path,MAX_PROFILE_BYTES),"backup":_file_revision(_path+".bak",MAX_PROFILE_BYTES),"receipt":_file_revision(_path+".settlement",MAX_RECEIPT_BYTES),"checkpoint":_file_revision(_path+".checkpoint",Checkpoint.MAX_BYTES)}

func _write_conflict()->bool:
    _settlement_conflict=true
    _profile_notice=SAVE_CONFLICT
    return _fail(_profile_notice)

func _verify_revision()->bool:
    if _path.is_empty():return true
    if profile_blocked():return _fail(_profile_notice)
    if not _writer.owns():return _write_conflict()
    # Preserve the precise unsupported-schema/oversized-file diagnostics.
    if not _sources_writable(_read_source(_path),_read_source(_path+".bak")):return false
    var current:=_capture_revision()
    if current!=_durable_revision:return _write_conflict()
    return true

func _enter_write()->bool:
    if profile_blocked():return _fail(_profile_notice)
    if _path.is_empty():
        _write_depth+=1;return true
    if _write_depth>0:
        _write_depth+=1;return true
    if not _writer.acquire(_path):
        return _fail(SAVE_BUSY if _writer.failure=="busy" else SAVE_OPEN_ERROR)
    _write_depth=1
    if not _verify_revision():
        _leave_write();return false
    if _deferred_load:
        # Only a plain, stable initial read with no recovery obligation can
        # retry after the lease becomes free. _verify_revision already
        # rejects any intervening primary/backup/receipt change.
        _deferred_load=false
        if _profile_notice in [SAVE_BUSY,SAVE_OPEN_ERROR]:_profile_notice=""
    return true

func _leave_write()->void:
    _write_depth-=1
    if _write_depth<=0:
        _write_depth=0
        _writer.release()

func _collection(resources:Dictionary,legacy_runs:int)->Dictionary:
    var seen:Dictionary={}
    for id in resources:
        if Defs.is_collectible(id) and resources[id]>0:seen[id]=true
    return {"seen":seen,"depth":0,"blocks":0,"tnt":0,"legacy_runs":legacy_runs,"challenges":Challenges.fresh(),"artifacts":{}}

func _defaults()->Dictionary:
    var data:Dictionary={"unread_achievements":{},"advanced_goals":Advanced.fresh_profile(),"tool_records":_fresh_tool_records(),"base_levels":BaseDefs.fresh_levels(),"endless_last_attempt":0,"collection":_collection({},0),"version":VERSION,"resources":{},"tools":{},"selected_tool":"wood","selected_world":"ordinary","worlds":{},"best_depth":{},"world_completed":{},"completed_runs":{},"last_run_id":0,"seed_salt":_migration_salt,"attempt_serial":0,"recent_layouts":{}}
    for id in Defs.NAMES:data.resources[id]=0
    for id in Defs.TOOLS:data.tools[id]={"owned":id=="wood","durability_rank":0,"efficiency_rank":0,"mastery_rank":0}
    data.mastery_legacy_owned=_empty_mastery_flags()
    data.mastery_legacy_maxed=_empty_mastery_flags()
    data.grandfathered=_empty_grandfathered()
    data.gate_depths={}
    for id in Defs.WORLDS:
        data.worlds[id]=id=="ordinary"
        data.best_depth[id]=0
        data.world_completed[id]=false
        data.completed_runs[id]=0
        data.recent_layouts[id]=[]
        data.gate_depths[id]=0
    return data

# The personal record is depth by the equipped permanent tool at reservation.
# Older profiles have no provenance for tool-specific depth; unknown means 0.
func _fresh_tool_records()->Dictionary:
    var records:Dictionary={}
    for id in Defs.TOOLS:records[id]=0
    return records

func _empty_mastery_flags()->Dictionary:
    var flags:Dictionary={}
    for id in Defs.TOOLS:flags[id]=false
    return flags

func _empty_grandfathered()->Dictionary:
    var g:Dictionary={"tools":{},"worlds":{},"void_completed":false}
    for id in Defs.TOOLS:g.tools[id]=false
    for id in Defs.WORLDS:g.worlds[id]=false
    return g

func snapshot()->Dictionary:return _state.duplicate(true)
func get_tool_defs()->Dictionary:return Defs.TOOLS.duplicate(true)
func get_world_defs()->Dictionary:return Defs.WORLDS.duplicate(true)
func get_resource_defs()->Dictionary:return Defs.resources()
func get_run_loot()->Dictionary:return _tally.duplicate(true)
func run_bonus_count()->int:return _ability_bonus_count
func get_run_ability_bonus()->Dictionary:return _ability_bonus.duplicate(true)
func _reset_ability_bonus(bonus:Dictionary={})->void:
    _ability_bonus=bonus.duplicate(true)
    _ability_bonus_count=0
    for qty in _ability_bonus.values():_ability_bonus_count+=int(qty)
    _bonus_candidate_id=""
func _ability_bonus_limit(total:int,threshold:int)->int:
    if threshold<=0:return 0
    return (maxi(0,total-1)/threshold)*GOLD_BONUS_HITS
func record_ability_bonus(id:String,token:int)->bool:
    if not active() or token!=active_token() or pending_save() or _run.tool!="gold" or id.is_empty() or id!=_bonus_candidate_id:return false
    if _ability_bonus_count>=_ability_bonus_limit(_total,int(_run.ability_required)) or int(_ability_bonus.get(id,0))>=int(_tally.get(id,0)):return false
    _ability_bonus[id]=int(_ability_bonus.get(id,0))+1
    _ability_bonus_count+=1
    _bonus_candidate_id=""
    return true
const WarpLanding:=preload("res://scripts/warp_landing.gd")
func get_run_warp_bonus()->Dictionary:return _warp_totals(_warp_awards)
func _reset_warp_bonus(awards:Dictionary={})->void:_warp_awards=awards.duplicate(true)
func _warp_totals(awards:Dictionary)->Dictionary:
    var totals:Dictionary={}
    for entry in awards.values():
        var id:String=entry.resource
        if int(entry.amount)>0:totals[id]=int(totals.get(id,0))+int(entry.amount)
    return _with_bonus(totals,_warp_landing_totals(awards))
func _warp_key(cell:Vector2i)->String:return "%d:%d"%[cell.x,cell.y]
func _warp_cell(key:Variant)->Vector2i:
    if not key is String or key.length()>20:return Vector2i(-1,-1)
    var pieces:PackedStringArray=key.split(":",false,2)
    if pieces.size()!=2 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():return Vector2i(-1,-1)
    var x:=pieces[0].to_int();var y:=pieces[1].to_int()
    if x<0 or x>=Layout.COLS or y<Layout.SURFACE_ROW or y>Layout.chunk_start(1000001):return Vector2i(-1,-1)
    var cell:=Vector2i(x,y)
    return cell if _warp_key(cell)==key else Vector2i(-1,-1)
func record_warp_bonus(cell:Vector2i,resource:String,amount:int,token:int,distance:float)->bool:
    if not active() or token!=active_token() or pending_save() or _run.get("layout_version",2)!=2:return false
    if not is_finite(distance) or distance<2.0 or distance>4.0 or amount!=clampi(floori(4.0*distance),8,16):return false
    var key:=_warp_key(cell)
    if _warp_cell(key)!=cell or _warp_awards.has(key) or _warp_awards.size()>=MAX_WARP_AWARDS:return false
    var terrain=Layout.new(String(_run.seed),String(_run.world),String(_run.tool),2)
    if terrain.warp_target(cell).x<0 or resource!=terrain.warp_reward_resource(cell) or not Defs.is_collectible(resource):return false
    # Integer micrometres are stable through the exact JSON write/verify loop.
    # Preserve the exact quarter-metre bucket even on a floating boundary.
    var units:=clampi(floori(distance*WARP_DISTANCE_SCALE),amount*250000,mini(4000000,(amount+1)*250000-1))
    _warp_awards[key]={"resource":resource,"amount":amount,"distance_units":units}
    return true
func get_run_warp_landing()->Dictionary:return _warp_landing_totals(_warp_awards)
func _warp_landing_totals(awards:Dictionary)->Dictionary:
    var totals:Dictionary={}
    for entry in awards.values():
        for id in entry.get("landing",{}).values():totals[id]=int(totals.get(id,0))+1
    return totals

func record_warp_landing(cell:Vector2i,origin:Vector2,target:Vector2,angle:float,grown:bool,cleared:Array[Vector2i],token:int,row_offset:int=0)->bool:
    if not active() or token!=active_token() or pending_save() or _run.get("layout_version",2) not in [2,3]:return false
    var key:=_warp_key(cell)
    if _warp_cell(key)!=cell or _warp_awards.has(key) or _warp_awards.size()>=MAX_WARP_AWARDS:return false
    var version:int=_run.get("layout_version",2)
    var terrain=Layout.new(String(_run.seed),String(_run.world),String(_run.tool),version)
    var pos0:=WarpLanding.pack_position(origin,row_offset)
    var pos1:=WarpLanding.pack_position(target,row_offset)
    var units:=floori((float(target.y)-float(origin.y))*WARP_DISTANCE_SCALE/60.0)
    var landing:Dictionary={}
    for c in cleared:
        var k:int=terrain.cell_at(c)
        if not WarpLanding.MATERIALS.has(k):return false
        landing[_warp_key(c)]=WarpLanding.MATERIALS[k]
    var entry={"resource":terrain.warp_reward_resource(cell),"amount":WarpLanding.dividend(units,version==2),"distance_units":units,"origin":pos0,"exit":pos1,"angle":WarpLanding.pack_angle(angle),"grown":grown,"landing":landing}
    var verified:=_canonical_landing_entry(cell,entry,terrain,version)
    if verified.is_empty():return false
    # The paired exit regions are disjoint by construction. Also reject a
    # reused coordinate explicitly, even if a future layout becomes denser.
    for previous in _warp_awards.values():
        for k in verified.landing:
            if previous.get("landing",{}).has(k):return false
    _warp_awards[key]=verified
    return true

func _canonical_landing_entry(cell:Vector2i,entry:Variant,terrain,version:int)->Dictionary:
    if not _keys(entry,["resource","amount","distance_units","origin","exit","angle","grown","landing"]):return {}
    var start:Vector2i=terrain.warp_target(cell)
    if start.x<0 or not entry.resource is String or entry.resource!=terrain.warp_reward_resource(cell) or not Defs.is_collectible(entry.resource):return {}
    if not _int(entry.angle,-3141593,3141593) or typeof(entry.grown)!=TYPE_BOOL or not entry.landing is Dictionary:return {}
    for p in [entry.origin,entry.exit]:
        if not p is Array or p.size()!=2 or not _int(p[0],0,480000) or not _int(p[1],0,1000000000000):return {}
    var contact:=WarpLanding.unpack_position(entry.origin,cell.y)
    if not WarpLanding.origin_near_portal(contact,cell.x,bool(entry.grown)):return {}
    var target:=WarpLanding.unpack_position(entry.exit,cell.y)
    var local_start:=start-Vector2i(0,cell.y)
    var packed_units:=roundi(float(int(entry.exit[1])-int(entry.origin[1]))*WARP_DISTANCE_SCALE/(60*WarpLanding.POSE_SCALE))
    # v2 reuses the already-air square; rare side/back approaches cannot
    # satisfy the old displacement simultaneously. Keep the actual distance.
    var distance_min:=1 if version==2 else 2000000
    var distance_max:=6000000 if version==2 else 4000000
    if not _int(entry.distance_units,distance_min,distance_max):return {}
    var units:=int(entry.distance_units)
    if absi(packed_units-units)>18:return {}
    if absi(int(entry.exit[0])-int(entry.origin[0]))>(150000 if version==2 else 120000):return {}
    if not _int(entry.amount,0,16) or int(entry.amount)!=WarpLanding.dividend(units,version==2):return {}
    if not WarpLanding.within_fit(target,local_start,2 if version==2 else 3):return {}
    var landing:Dictionary={}
    if version==2:
        if not entry.landing.is_empty():return {}
    else:
        var footprint:=WarpLanding.footprint(target,WarpLanding.unpack_angle(int(entry.angle)),entry.grown,local_start,3)
        if entry.landing.size()>footprint.size():return {}
        for key in entry.landing:
            var c:=_warp_cell(key)
            if c-Vector2i(0,cell.y) not in footprint:return {}
            var material:int=terrain.cell_at(c)
            if material not in terrain.replacement_materials() or not entry.landing[key] is String or WarpLanding.MATERIALS.get(material,"")!=entry.landing[key] or not Defs.is_collectible(entry.landing[key]):return {}
            landing[key]=entry.landing[key]
    return {"resource":String(entry.resource),"amount":int(entry.amount),"distance_units":units,"origin":[int(entry.origin[0]),int(entry.origin[1])],"exit":[int(entry.exit[0]),int(entry.exit[1])],"angle":int(entry.angle),"grown":entry.grown,"landing":landing}


func _canonical_warp_awards(raw:Variant,seed:Variant,before:Dictionary,run:Dictionary,pending:Dictionary,total:int,layout_version:int=2,allow_new:bool=false)->Dictionary:
    if not _hex(seed,64) or not raw is Dictionary or raw.is_empty() or raw.size()>MAX_WARP_AWARDS:return {}
    if raw.size()>int(pending.blocks)-total-int(pending.tnt):return {}
    # Reconstruct the nonce-selected attempt and bind the ledger to its
    # durable, base-map fingerprint; never let a receipt invent another mine.
    var expected_seed:=false
    for nonce in range(RECENT_LIMIT+1):
        if Layout.attempt_seed(before.seed_salt,run.attempt,run.world,nonce)==seed:
            expected_seed=true;break
    if not expected_seed:return {}
    var history:Array=before.recent_layouts[run.world]
    if history.is_empty() or Layout.new(seed,run.world).fingerprint()!=history.back():return {}
    var terrain=Layout.new(seed,run.world,run.tool,layout_version)
    var canonical:Dictionary={}
    var landing_used:Dictionary={}
    for key in raw:
        var cell:=_warp_cell(key)
        if cell.x<0:return {}
        var entry:Variant=raw[key]
        if entry is Dictionary and entry.has("landing"):
            if not allow_new:return {}
            var proof:=_canonical_landing_entry(cell,entry,terrain,layout_version)
            if proof.is_empty():return {}
            if int(pending.depth)<floori(float(proof.exit[1])/(60*WarpLanding.POSE_SCALE))-Layout.SURFACE_ROW:return {}
            for landed in proof.landing:
                if landing_used.has(landed):return {}
                landing_used[landed]=true
            canonical[key]=proof
            continue
        if layout_version!=2 or not _keys(entry,["resource","amount","distance_units"]):return {}
        if not entry.resource is String or not _int(entry.amount,8,16) or not _int(entry.distance_units,2000000,4000000):return {}
        var target:Vector2i=terrain.warp_target(cell)
        if target.x<0 or int(pending.depth)<target.y-Layout.SURFACE_ROW:return {}
        if entry.resource!=terrain.warp_reward_resource(cell) or not Defs.is_collectible(entry.resource):return {}
        if int(entry.amount)!=int(entry.distance_units)/250000:return {}
        canonical[key]={"resource":String(entry.resource),"amount":int(entry.amount),"distance_units":int(entry.distance_units)}
    return canonical
func _with_bonus(tally:Dictionary,bonus:Dictionary)->Dictionary:
    var merged:=tally.duplicate(true)
    for id in bonus:merged[id]=int(merged.get(id,0))+int(bonus[id])
    return merged
func active()->bool:return not _run.is_empty()
func pending_save()->bool:return not _pending.is_empty()
func profile_blocked()->bool:return _version_blocked or _settlement_conflict
func get_profile_notice()->String:return _profile_notice
func active_token()->int:return int(_run.get("token",-1))
# Historical section number remains a diagnostic only; layout uses attempt seed.
func current_section()->int:return int(_state.completed_runs[_state.selected_world])%4
# Special modes are run-local: a normal Play always returns to selected_world.
func can_enter_endless()->bool:return _available() and bool(_state.tools.legendary.owned)
func preview_run(world_override:String="")->Dictionary:
    if int(_state.attempt_serial)>=LIMIT:return {}
    var attempt:int=int(_state.attempt_serial)+1
    var world:String=_state.selected_world if world_override.is_empty() else world_override
    if world==ENDLESS_WORLD:
        if not can_enter_endless():return {}
    elif world!=_state.selected_world:return {}
    var key:String="%s|%d|%s"%[_state.seed_salt,attempt,world]
    if key==_preview_key and not _preview_cache.is_empty():return _preview_cache.duplicate(true)
    for nonce in range(RECENT_LIMIT+1):
        var seed:String=Layout.attempt_seed(_state.seed_salt,attempt,world,nonce)
        var layout=Layout.new(seed,world)
        var fingerprint:String=layout.fingerprint()
        if fingerprint not in _state.recent_layouts[world]:
            _preview_key=key
            _preview_cache={"seed":seed,"fingerprint":fingerprint,"attempt":attempt,"world":world}
            return _preview_cache.duplicate(true)
    return {}
func get_tool_stats(id:String)->Dictionary:
    if not Defs.TOOLS.has(id):return {}
    var rank:Dictionary=_state.tools[id]
    return ranked_stats(id,rank.durability_rank,rank.efficiency_rank,rank.mastery_rank)

func get_ability_charge_required(id:String,rank:int=-1)->int:
    if not Defs.TOOLS.has(id):return 0
    return Ability.required_for(id,int(_state.tools[id].mastery_rank) if rank==-1 else rank)

# Resistance is expressed in percentage points of wear saved per strike.
static func ranked_stats(id:String,durability_rank:int,efficiency_rank:int,mastery_rank:int=0)->Dictionary:
    var t:Dictionary=Defs.TOOLS[id]
    return {"hp":floori(float(int(t.hp)*(100+durability_rank))/100.0),
        "resistance":int(t.resistance)+efficiency_rank,"power":int(t.power),
        "durability_rank":durability_rank,"efficiency_rank":efficiency_rank,"mastery_rank":mastery_rank}

func get_upgrade_cost(id:String,kind:String)->Dictionary:
    if not Defs.UPGRADES.has(id) or kind not in UPGRADE_KINDS:return {}
    var level:int=int(_state.tools[id][kind+"_rank"])+1
    if level>MAX_RANK:return {}
    var levels:Array=Defs.MASTERY_UPGRADES[id] if kind=="mastery" else Defs.UPGRADES[id][kind]
    return levels[level-1].duplicate(true) if level<=levels.size() else {}

func _available()->bool:return not active() and not profile_blocked()

# Restoration is derived from the permanent legendary craft, not a second
# unlock field. Read-only data remains available to a running mine/renderer.
func base_unlocked()->bool:return bool(_state.tools.legendary.owned)
func base_levels()->Dictionary:return _state.base_levels.duplicate(true)
func base_next_cost(id:String)->Dictionary:
    if not base_unlocked() or not BaseDefs.MODULES.has(id):return {}
    var rank:int=_state.base_levels[id]
    if rank>=BaseDefs.MAX_LEVEL:return {}
    return BaseDefs.RECIPES[id][rank].duplicate(true)
func _base_mutable()->bool:return base_unlocked() and _available() and not pending_save()
func base_can_upgrade(id:String)->bool:
    if not _base_mutable():return false
    var cost:=base_next_cost(id)
    return not cost.is_empty() and _affords(cost)
func base_upgrade(id:String)->bool:
    if not base_can_upgrade(id):return _fail("Улучшение базы недоступно или не хватает ресурсов")
    var next:=snapshot()
    _debit(next,base_next_cost(id))
    next.base_levels[id]+=1
    return _commit(next)
# Read-only exact quote for the entire requested receive quantity. The
# single-item cost stays available to older callers but is not a batch ratio.
func base_exchange_cost(quantity:Variant)->int:
    return BaseDefs.exchange_cost(_state.base_levels.storage,quantity) if base_unlocked() else 0
func base_exchange_rate()->int:return base_exchange_cost(1)
func base_exchange_options()->Dictionary:
    return BaseDefs.COMMON_GROUPS.duplicate(true) if base_exchange_cost(1)>0 else {}
# quantity means units received. The same integer quote drives validation
# and commit: there is no fractional balance or per-item rounding.
func base_can_exchange(from:String,to:String,quantity:Variant)->bool:
    if not _base_mutable():return false
    var debit:=base_exchange_cost(quantity)
    if debit==0 or not BaseDefs.exchange_pair(from,to):return false
    return int(_state.resources[from])>=debit and int(_state.resources[to])<=LIMIT-int(quantity)
func base_exchange(from:String,to:String,quantity:Variant)->bool:
    if not base_can_exchange(from,to,quantity):return _fail("Обмен недоступен: проверьте количество, материалы и запас")
    var next:=snapshot()
    next.resources[from]-=base_exchange_cost(quantity)
    next.resources[to]+=int(quantity)
    return _commit(next)

func claim_challenge(id:String)->bool:
    if not _available() or not Challenges.available(_state,id):return false
    var goal:Dictionary=Challenges.GOALS[id]
    if Challenges.missing_space(_state,id)>0:return _fail("Инвентарь заполнен")
    var next:=snapshot()
    next.resources[goal.reward]+=goal.amount
    next.collection.challenges.claimed[id]=true
    return _commit(next)

# Stable achievement IDs, never names or page positions. Derived earned state
# remains the source of truth; notification flags grant no reward/progress.
func _earned_achievement_ids(profile:Dictionary)->Dictionary:
    var earned:Dictionary={}
    for badge in Badges.list(profile):
        if badge[2]>=badge[3]:earned[badge[4]]=true
    return earned

func _add_unread_achievements(before:Dictionary,next:Dictionary,include_advanced:bool=true)->void:
    var previous:=_earned_achievement_ids(before)
    for id in _earned_achievement_ids(next):
        if not previous.has(id) and (include_advanced or not String(id).begins_with("adv_")):next.unread_achievements[id]=true

func collection_notifications()->Dictionary:
    var achievements:Array[String]=[]
    var trials:Array[String]=[]
    for id:String in _state.unread_achievements:achievements.append(id)
    achievements.sort()
    for id:String in Challenges.GOALS:
        if Challenges.claimable(_state,id):trials.append(id)
    return {"achievements":achievements,"trials":trials}

# Only viewed, earned IDs can be cleared; invalid mixed sets are rejected
# atomically. Repeated reads of a known earned ID never rewrite the profile.
func mark_achievements_seen(ids:Array)->bool:
    if not _available() or pending_save():return false
    var earned:=_earned_achievement_ids(_state)
    for id:Variant in ids:
        if typeof(id)!=TYPE_STRING or not earned.has(id):return false
    var next:=snapshot()
    for id:String in ids:next.unread_achievements.erase(id)
    if next.unread_achievements==_state.unread_achievements:return true
    return _commit(next)

func _affords(cost:Dictionary)->bool:
    for mat in cost:
        if int(_state.resources.get(mat,-1))<int(cost[mat]):return false
    return true
func _debit(next:Dictionary,cost:Dictionary)->void:
    for mat in cost:next.resources[mat]=int(next.resources[mat])-int(cost[mat])
func _fail(reason:String)->bool:
    # A rejected tap/action must never obscure a sticky profile conflict
    # or the precise incompatible/oversized schema diagnostic.
    last_error=_profile_notice if profile_blocked() and not _profile_notice.is_empty() else reason
    return false
# The UI uses the same requirement evaluation as the authoritative craft.
func get_craft_requirements(id:String)->Dictionary:
    if not Defs.TOOLS.has(id):return {}
    var d:Dictionary=Defs.TOOLS[id]
    var pred:String=d.requires
    var previous:Dictionary=_state.tools.get(pred,{})
    return {"predecessor":pred,"owned":bool(previous.get("owned",false)),"durability_rank":int(previous.get("durability_rank",0)),"efficiency_rank":int(previous.get("efficiency_rank",0)),"mastery_rank":int(previous.get("mastery_rank",0)),"max_rank":MAX_RANK,"world_open":bool(_state.worlds[d.world])}

func is_craft_gate_open(id:String)->bool:
    var r:Dictionary=get_craft_requirements(id)
    return not r.is_empty() and not String(r.predecessor).is_empty() and r.owned and r.durability_rank==MAX_RANK and r.efficiency_rank==MAX_RANK and r.mastery_rank==MAX_RANK and r.world_open

func can_craft(id:String)->bool:
    if not _available() or not Defs.TOOLS.has(id) or _state.tools[id].owned:return false
    return is_craft_gate_open(id) and _affords(Defs.TOOLS[id].recipe)
func craft(id:String)->bool:
    if not can_craft(id):return _fail("Кирка недоступна или не хватает ресурсов")
    var next:Dictionary=snapshot()
    _debit(next,Defs.TOOLS[id].recipe)
    next.tools[id].owned=true
    return _commit(next)
func can_upgrade(id:String,kind:String)->bool:
    if not _available() or not _state.tools.has(id) or not _state.tools[id].owned:return false
    var cost:Dictionary=get_upgrade_cost(id,kind)
    return not cost.is_empty() and _affords(cost)
func upgrade(id:String,kind:String)->bool:
    if not can_upgrade(id,kind):return _fail("Улучшение недоступно или не хватает ресурсов")
    var next:Dictionary=snapshot()
    _debit(next,get_upgrade_cost(id,kind))
    next.tools[id][kind+"_rank"]+=1
    return _commit(next)
func can_equip(id:String)->bool:return _available() and _state.tools.has(id) and _state.tools[id].owned
func equip(id:String)->bool:
    if not can_equip(id):return _fail("Кирка недоступна")
    if _state.selected_tool==id:last_error="";return true
    var next:Dictionary=snapshot();next.selected_tool=id
    return _commit(next)
func can_select_world(id:String)->bool:return id!=ENDLESS_WORLD and _available() and _state.worlds.has(id) and _state.worlds[id]
func select_world(id:String)->bool:
    if not can_select_world(id):return _fail("Мир ещё закрыт")
    if _state.selected_world==id:last_error="";return true
    var next:Dictionary=snapshot();next.selected_world=id
    return _commit(next)

# Pure projection of the reservation. Recovery may use it only to prove
# an exact, single ordinary transition from a surviving committed backup.
func _reserved_state(preview:Dictionary)->Dictionary:
    var next:Dictionary=snapshot()
    next.attempt_serial=preview.attempt
    if preview.world==ENDLESS_WORLD:next.endless_last_attempt=preview.attempt
    var history:Array=next.recent_layouts[preview.world]
    history.append(preview.fingerprint)
    if history.size()>RECENT_LIMIT:history.pop_front()
    return next

func begin_run(world_override:String="")->Dictionary:
    if _version_blocked:
        _fail(_profile_notice);return {}
    if _settlement_conflict:
        _fail("Не удалось проверить сохранённый результат забега");return {}
    if not _available() or int(_state.last_run_id)>=LIMIT:
        _fail("Сначала завершите сохранение прогресса");return {}
    var preview:Dictionary=preview_run(world_override)
    if preview.is_empty():
        _fail("Не удалось подготовить новую шахту");return {}
    var next:Dictionary=_reserved_state(preview)
    # Reserve the actual attempt atomically before spawning physics. Aborts
    # consume a layout, never award resources or advance completed run IDs.
    if not _commit(next):return {}
    var stats:Dictionary=get_tool_stats(_state.selected_tool)
    _token_seq+=1
    _run={"token":_token_seq,"id":int(_state.last_run_id)+1,"world":preview.world,"tool":_state.selected_tool,"section":int(_state.completed_runs[preview.world])%4,"hp":stats.hp,"resistance":stats.resistance,"power":stats.power,"durability_rank":stats.durability_rank,"efficiency_rank":stats.efficiency_rank,"mastery_rank":stats.mastery_rank,"ability_required":get_ability_charge_required(_state.selected_tool),"seed":preview.seed,"fingerprint":preview.fingerprint,"attempt":preview.attempt}
    result_badges.clear()
    new_artifacts.clear()
    _artifact_changes={}
    _reset_ability_bonus();_reset_warp_bonus();_tally={};_pending={};_total=0;last_error=""
    return _run.duplicate(true)
func record_block(id:String,token:int,depth:int=-1)->bool:
    if not active() or token!=active_token() or pending_save() or not Defs.is_collectible(id) or _total>=MAX_RUN_BLOCKS:return false
    _tally[id]=int(_tally.get(id,0))+1;_total+=1;_bonus_candidate_id=id
    if depth>=0 and _run.world!=ENDLESS_WORLD:Artifacts.record(_state,_artifact_changes,id,mini(depth,MAX_DEPTH))
    return true
func abort_run()->bool:
    if pending_save():return false
    _artifact_changes={}
    _reset_ability_bonus();_reset_warp_bonus();_run={};_tally={};_total=0
    return true
# Stage 5.5 terminal metadata is not a new progression-schema field. The
# v3 earned values are still settled with exactly the original rules.
func _pending_values(before:Dictionary,world:String,tool:String,depth:int,reason:String,duration_ms:int)->Dictionary:
    var safe_depth:=clampi(depth,0,MAX_DEPTH)
    var qualifies:bool=GATE_TOOLS.get(world,"")==tool
    return {"depth":safe_depth,"gate_depth":safe_depth if qualifies else 0,"milestone":qualifies and safe_depth>=gate_threshold(world),"previous_best_depth":int(before.best_depth[world]),"finish_reason":reason,"duration_ms":clampi(duration_ms,0,LIMIT)}

func _settlement_next(before:Dictionary,run:Dictionary,pending:Dictionary,tally:Dictionary,bonus:Dictionary={},warp:Dictionary={})->Dictionary:
    var next:Dictionary=before.duplicate(true)
    var world:String=run.world
    var overflow:Dictionary={}
    for id in tally:
        var amount:int=int(next.resources[id])+int(tally[id])
        if amount>LIMIT:overflow[id]=amount-LIMIT
        next.resources[id]=mini(LIMIT,amount)
        next.collection.seen[id]=true
    # Bonus copies go only to inventory after ordinary credits. Physical
    # counters, discoveries, artifacts and trial inputs keep their old ledger.
    var extras:=_with_bonus(bonus,_warp_totals(warp))
    for id in extras:
        var amount:int=int(next.resources[id])+int(extras[id])
        if amount>LIMIT:overflow[id]=int(overflow.get(id,0))+amount-LIMIT
        next.resources[id]=mini(LIMIT,amount)
    for stat in ["depth","blocks","tnt"]:
        next.collection[stat]=mini(STAT_LIMIT,int(next.collection[stat])+int(pending[stat]))
    Challenges.record(next.collection.challenges,pending,tally,world)
    next.collection.artifacts.merge(pending.artifacts.duplicate(true),true)
    next.last_run_id=run.id
    next.completed_runs[world]+=1
    next.best_depth[world]=maxi(int(next.best_depth[world]),int(pending.depth))
    # Settlement is the only award path, including exact receipt recovery.
    # A temporary workbench can never change the reserved permanent tool.
    var start_tool:String=run.tool
    next.tool_records[start_tool]=maxi(int(next.tool_records[start_tool]),int(pending.depth))
    next.gate_depths[world]=maxi(int(next.gate_depths[world]),int(pending.gate_depth))
    next.world_completed=_derived_completion(next)
    next.worlds=_derived_worlds(next)
    if pending.has("advanced"):Advanced.apply(next,pending.advanced,run,int(pending.depth))
    _add_unread_achievements(before,next,pending.has("advanced"))
    return {"state":next,"overflow":overflow}

func _terminal_result(run:Dictionary,pending:Dictionary,tally:Dictionary,overflow:Dictionary,saved:bool,bonus:Dictionary={},warp:Dictionary={})->Dictionary:
    var warp_totals:=_warp_totals(warp)
    var earned:Dictionary={}
    if saved:
        earned=_with_bonus(_with_bonus(tally,bonus),warp_totals)
        for id in overflow:earned[id]=maxi(0,int(earned[id])-int(overflow[id]))
    var result:={"id":int(run.id),"world":String(run.world),"tool":String(run.tool),"depth":int(pending.depth),"floor":false,"milestone":bool(pending.milestone),"overflow":overflow.duplicate(true),"previous_best_depth":int(pending.previous_best_depth),"new_record":int(pending.depth)>int(pending.previous_best_depth),"finish_reason":String(pending.finish_reason),"duration":int(pending.duration_ms)/1000.0,"earned":earned,"saved":saved}
    if not bonus.is_empty():
        var credited:Dictionary={}
        if saved:
            for id in bonus:
                var amount:=maxi(0,int(bonus[id])-maxi(0,int(overflow.get(id,0))-int(warp_totals.get(id,0))))
                if amount>0:credited[id]=amount
        result.ability_bonus=credited
    if not warp_totals.is_empty():
        var credited_warp:Dictionary={}
        if saved:
            for id in warp_totals:
                var amount:=maxi(0,int(warp_totals[id])-int(overflow.get(id,0)))
                if amount>0:credited_warp[id]=amount
        result.warp_bonus=credited_warp
        var actual:=_warp_landing_totals(warp)
        if not actual.is_empty():
            var landed:Dictionary={}
            if saved:
                for id in actual:
                    var count:=maxi(0,int(actual[id])-int(overflow.get(id,0)))
                    if count>0:landed[id]=count
            result.warp_landing=landed
    return result

func _publish_settlement(run:Dictionary,pending:Dictionary,tally:Dictionary,overflow:Dictionary,before:Dictionary,bonus:Dictionary={},warp:Dictionary={})->void:
    _result_guidance={}
    new_artifacts.clear()
    for id in pending.artifacts:
        if Artifacts.found(pending.artifacts,id):new_artifacts.append(id)
    var prior:Dictionary={}
    for b in Badges.list(before):
        if b[2]>=b[3]:prior[b[4]]=true
    result_badges.clear()
    for b in Badges.list(_state):
        if b[2]>=b[3] and not prior.has(b[4]) and (pending.has("advanced") or not String(b[4]).begins_with("adv_")):
            result_badges.append({"id":b[4],"title":b[0]})
    latest_loot=_with_bonus(_with_bonus(tally,bonus),_warp_totals(warp))
    latest_run=_terminal_result(run,pending,tally,overflow,true,bonus,warp)

func result_summary()->Dictionary:
    var result:Dictionary={}
    if pending_save() and active():result=_terminal_result(_run,_pending,_tally,{},false,_ability_bonus,_warp_awards)
    else:result=latest_run.duplicate(true)
    if not result.is_empty():result.next_goal=next_goal()
    return result

# No decorative or guessed goal: every label derives from the exact profile,
# identical branch caps, permanent tool requirements and recipe costs.
func _tool_accusative(id:String)->String:
    var name_:String=String(Defs.TOOLS[id].name).to_lower()
    return name_.trim_suffix("ая")+"ую" if name_.ends_with("ая") else name_

func _tool_goal_object(id:String)->String:
    if id=="legendary":return "кирку «%s»"%String(Defs.TOOLS[id].name)
    return _tool_accusative(id)+" кирку"

# Cache until the next bank or workshop transaction. The results view
# queries its geometry several times per frame, including for touch targets.
func goal_progress()->Dictionary:
    if not _goal_progress.is_empty():return _goal_progress
    var goal:=next_goal()
    if goal.kind not in ["craft","upgrade"]:return {}
    var tool:String=goal.tool
    var best:=-1.0
    var options:=["craft"] if goal.kind=="craft" else UPGRADE_KINDS
    for kind in options:
        var cost:Dictionary=Defs.TOOLS[tool].recipe if kind=="craft" else get_upgrade_cost(tool,kind)
        if cost.is_empty():continue
        var rows:Array=[]
        var score:=0.0
        for id in cost:
            var required:int=cost[id]
            var have:=mini(required,int(_state.resources[id]))
            rows.append({"id":id,"have":have,"need":required})
            score+=float(have)/required
        score/=rows.size()
        if score<=best:continue
        best=score
        var title:String=goal.text
        if kind=="durability":title="Улучшение прочности"
        elif kind=="efficiency":title="Улучшение эффективности"
        elif kind=="mastery":title="Мастерство способности"
        _goal_progress={"title":title,"kind":kind,"tool":tool,"rows":rows}
    return _goal_progress

# Result guidance is a read-only projection of the durable bank, never a
# purchase. Recompute after settlement or any successful profile transaction.
# Only recommend the next progression action, not an arbitrary obsolete tool.
func result_guidance()->Dictionary:
    if pending_save() or active() or profile_blocked() or not bool(latest_run.get("saved",false)):return {}
    if not _result_guidance.is_empty():return _result_guidance
    var endless:=String(latest_run.get("world",""))==ENDLESS_WORLD
    var guide:Dictionary={"primary":"restart","secondary":["menu"] if endless else ["workshop","menu"],"workshop":{},"base":{},"trial":{}}
    if endless:
        if base_unlocked():guide.secondary=["base","menu"]
        var best:=-1.0
        for module:String in BaseDefs.MODULES:
            var cost:=base_next_cost(module)
            if cost.is_empty():continue
            var rows:Array=[]
            var score:=0.0
            for id:String in cost:
                var need:int=cost[id]
                var have:=mini(need,int(_state.resources[id]))
                rows.append({"id":id,"have":have,"need":need,"missing":need-have,"earned":int(latest_run.get("earned",{}).get(id,0))})
                score+=float(have)/need
            score/=rows.size()
            var ready:=base_can_upgrade(module)
            # Stable module order breaks ties; an affordable module always
            # takes priority over a merely close one.
            if not guide.base.is_empty() and (guide.base.ready or (not ready and score<=best)):continue
            best=score
            guide.base={"module":module,"title":String(BaseDefs.MODULES[module]),"rank":int(_state.base_levels[module]),"rows":rows,"ready":ready}
        if not guide.base.is_empty():
            guide.secondary=["base","menu"]
            if guide.base.ready:
                guide.primary="base"
                guide.secondary=["restart","menu"]
    else:
        var goal:=next_goal()
        var progress:=goal_progress()
        if goal.kind in ["craft","upgrade"] and not progress.is_empty():
            var kind:String=progress.kind
            var tool:String=progress.tool
            var ready:=can_craft(tool) if kind=="craft" else can_upgrade(tool,kind)
            guide.workshop={"tab":"craft" if kind=="craft" else "upgrades","tool":tool,"branch":kind,"ready":ready}
            if ready:
                guide.primary="workshop"
                guide.secondary=["restart","menu"]
        elif goal.kind=="world":guide.workshop={"tab":"worlds","tool":"","branch":"","ready":false}
    # A claim is an ordinary explicit action, never an automatic credit.
    # Prioritize the ready progression or base action, otherwise the first
    # currently claimable trial (including the existing inventory cap).
    for id:String in Challenges.GOALS:
        var trial:Dictionary=Challenges.GOALS[id]
        if Challenges.claimable(_state,id):
            guide.trial={"id":id,"title":String(trial.title),"reward":String(trial.reward),"amount":int(trial.amount)}
            break
    if guide.primary=="restart" and not guide.trial.is_empty():
        guide.primary="claim"
        guide.secondary=["restart","base","menu"] if endless and base_unlocked() else (["restart","menu"] if endless else ["restart","workshop","menu"])
    _result_guidance=guide
    return _result_guidance

func _ranks_maxed(rank:Dictionary)->bool:
    return int(rank.durability_rank)==MAX_RANK and int(rank.efficiency_rank)==MAX_RANK and int(rank.mastery_rank)==MAX_RANK

func _rank_detail(rank:Dictionary)->String:
    return "Прочность %d/%d · Эффективность %d/%d · Мастерство %d/%d"%[int(rank.durability_rank),MAX_RANK,int(rank.efficiency_rank),MAX_RANK,int(rank.mastery_rank),MAX_RANK]

func next_goal()->Dictionary:
    for target in Defs.TOOLS:
        if _state.tools[target].owned:continue
        var def:Dictionary=Defs.TOOLS[target]
        var predecessor:String=def.requires
        var rank:Dictionary=_state.tools[predecessor]
        if not rank.owned or not _ranks_maxed(rank):
            return {"kind":"upgrade","tool":predecessor,"text":("Прокачайте " if rank.owned else "Создайте ")+_tool_accusative(predecessor)+" кирку","detail":_rank_detail(rank)}
        var world:String=def.world
        if not _state.worlds[world]:
            if world=="temple":
                return {"kind":"world","world":world,"tool":"void","text":"Откройте "+String(Defs.WORLDS.temple.name),"detail":"Артефакты: %d / %d"%[Artifacts.count(_state.collection.artifacts),Artifacts.ITEMS.size()]}
            var gate:Dictionary=Defs.WORLDS[world]
            return {"kind":"world","world":world,"tool":String(gate.requires_tool),"text":"Откройте "+("Пустоту" if world=="void" else String(gate.name)),"detail":"%s · %s · %d/%d м"%[String(Defs.WORLDS[gate.requires_world].name),String(Defs.TOOLS[gate.requires_tool].name),int(_state.gate_depths[gate.requires_world]),int(gate.depth_required)]}
        var missing:Dictionary={}
        for id in def.recipe:
            if int(_state.resources[id])<int(def.recipe[id]):missing[id]=int(def.recipe[id])-int(_state.resources[id])
        var detail:="Ресурсов достаточно"
        if not missing.is_empty():
            var mat:String=missing.keys()[0]
            detail="%s · %d/%d"%[String(Defs.NAMES[mat]),int(_state.resources[mat]),int(def.recipe[mat])]
        return {"kind":"craft","tool":target,"missing":missing,"text":"Создайте "+_tool_goal_object(target),"detail":detail}
    if not _state.world_completed.void and not (can_upgrade("legendary","durability") or can_upgrade("legendary","efficiency") or can_upgrade("legendary","mastery")):
        return {"kind":"world","world":"void","tool":"void","text":"Рубеж Пустоты","detail":"Пустотная · %d/%d м"%[int(_state.gate_depths.void),VOID_GOAL_DEPTH]}
    # A legacy already-owned chain may have unbought mastery on earlier tiers.
    # Complete the current ultimate tool first, then guide to the remaining ranks.
    var order:Array=["legendary"]
    order.append_array(Defs.LEGACY_TOOL_IDS)
    for id:String in order:
        var rank:Dictionary=_state.tools[id]
        if rank.owned and not _ranks_maxed(rank):
            return {"kind":"upgrade","tool":id,"text":"Прокачайте "+_tool_goal_object(id),"detail":_rank_detail(rank)}
    var world:String=_state.selected_world
    return {"kind":"record","world":world,"text":"Новый рекорд","detail":"%s · %d м"%[String(Defs.WORLDS[world].name),int(_state.best_depth[world])]}

# Durable write-ahead receipt lives alongside, never inside, the strict versioned
# profile. It is an isolated transaction recovery record, not another bank.
# Full exact before-state identity prevents stale or foreign receipt replay.
func _make_settlement_receipt()->Dictionary:
    var receipt:={"version":1,"before":snapshot(),"run":{"id":int(_run.id),"attempt":int(_run.attempt),"world":String(_run.world),"tool":String(_run.tool)},"pending":_pending.duplicate(true),"tally":_tally.duplicate(true)}
    if not _ability_bonus.is_empty():
        receipt.version=2
        receipt.bonus=_ability_bonus.duplicate(true)
    if not _warp_awards.is_empty():
        receipt.version=3
        receipt.bonus=_ability_bonus.duplicate(true)
        receipt.seed=String(_run.seed)
        receipt.warp=_warp_awards.duplicate(true)
        for entry in _warp_awards.values():
            if entry.has("landing"):
                receipt.version=4
                receipt.layout_version=int(_run.get("layout_version",2))
                break
    return receipt

func _canonical_receipt(raw:Variant)->Dictionary:
    if not raw is Dictionary or not _int(raw.get("version"),1,4):return {}
    var fields_top:=["version","before","run","pending","tally"]
    if raw.version>=2:fields_top.append("bonus")
    if raw.version>=3:fields_top.append_array(["seed","warp"])
    if raw.version==4:fields_top.append("layout_version")
    if not _keys(raw,fields_top):return {}
    if not raw.before is Dictionary or not raw.before.has("version") or not _int(raw.before.version,3,VERSION):return {}
    var fields:=["depth","gate_depth","milestone","previous_best_depth","finish_reason","duration_ms"]
    if raw.before.version>=4:fields.append_array(["blocks","tnt"])
    if raw.before.version>=9:fields.append("artifacts")
    if raw.before.version>=16:fields.append_array(["burst","healthy"])
    if raw.before.version>=18 and raw.pending is Dictionary and raw.pending.has("advanced"):fields.append("advanced")
    var before:Dictionary=_normalize(raw.before)
    if before.is_empty() or not _keys(raw.run,["id","attempt","world","tool"]) or not _keys(raw.pending,fields) or not raw.tally is Dictionary:return {}
    var run:Dictionary=raw.run.duplicate(true)
    if not _int(run.id,1,LIMIT) or not _int(run.attempt,1,LIMIT) or int(run.id)!=int(before.last_run_id)+1 or int(run.attempt)!=int(before.attempt_serial) or int(run.attempt)<int(run.id):return {}
    # The receipt is bound to the committed reservation, not simply the
    # last-selected regular world. Old receipts migrate with an empty marker.
    var reserved_world:String=ENDLESS_WORLD if before.endless_last_attempt==int(run.attempt) else before.selected_world
    if typeof(run.world)!=TYPE_STRING or typeof(run.tool)!=TYPE_STRING or run.world!=reserved_world or run.tool!=before.selected_tool or not before.worlds.get(run.world,false) or not before.tools.get(run.tool,{}).get("owned",false):return {}
    run.id=int(run.id);run.attempt=int(run.attempt)
    var pending:Dictionary=raw.pending
    if not _int(pending.depth,0,MAX_DEPTH) or not _int(pending.duration_ms,0,LIMIT) or typeof(pending.finish_reason)!=TYPE_STRING or pending.finish_reason not in ["natural","manual"] or typeof(pending.milestone)!=TYPE_BOOL:return {}
    var expected:Dictionary=_pending_values(before,run.world,run.tool,int(pending.depth),String(pending.finish_reason),int(pending.duration_ms))
    if not _int(pending.gate_depth,0,MAX_DEPTH) or not _int(pending.previous_best_depth,0,MAX_DEPTH) or int(pending.gate_depth)!=int(expected.gate_depth) or int(pending.previous_best_depth)!=int(expected.previous_best_depth) or bool(pending.milestone)!=bool(expected.milestone):return {}
    var tally:Dictionary={};var total:=0
    for id in raw.tally:
        if typeof(id)!=TYPE_STRING or not Defs.is_collectible(id) or not _int(raw.tally[id],1,MAX_RUN_BLOCKS):return {}
        tally[id]=int(raw.tally[id]);total+=int(tally[id])
        if total>MAX_RUN_BLOCKS:return {}
    if not _int(pending.get("blocks",total),total,LIMIT):return {}
    expected.blocks=int(pending.get("blocks",total))
    if not _int(pending.get("tnt",0),0,expected.blocks-total):return {}
    expected.tnt=int(pending.get("tnt",0))
    if not _int(pending.get("burst",0),0,tally.size() if expected.tnt>0 else 0):return {}
    if not _int(pending.get("healthy",0),0,expected.depth):return {}
    expected.burst=int(pending.get("burst",0))
    expected.healthy=int(pending.get("healthy",0))
    expected.artifacts=pending.get("artifacts",{})
    if not _valid_artifacts(expected.artifacts):return {}
    for id in expected.artifacts:
        var a:Dictionary=Artifacts.ITEMS[id]
        var previous:Dictionary=before.collection.artifacts.get(id,{})
        var added:int=expected.artifacts[id].attempts-previous.get("attempts",0)
        if a.world!=run.world or previous.get("depth",0)>0 or added<1 or added>tally.get(a.block,0):return {}
    # Only ordinary journal -1 (tally) and physically erased specials are
    # represented by pending.blocks. Warp -2 landing cells are awards, not
    # physical mining or special pickup budget.
    var special_rest:int=expected.blocks-total-expected.tnt
    if fields.has("advanced"):
        var advanced:=Advanced.canonical_run(pending.advanced,run,expected,tally,Ability.required_for(run.tool,int(before.tools[run.tool].mastery_rank)),special_rest)
        if advanced.is_empty():return {}
        expected.advanced=advanced
    var receipt:={"version":int(raw.version),"before":before,"run":run,"pending":expected,"tally":tally}
    if raw.version>=2:
        if raw.before.version<16 or not raw.bonus is Dictionary:return {}
        if raw.bonus.is_empty():
            if raw.version==2:return {}
        elif run.tool!="gold":return {}
        var bonus:Dictionary={}
        var extra:=0
        for id in raw.bonus:
            if typeof(id)!=TYPE_STRING or not tally.has(id) or not _int(raw.bonus[id],1,int(tally[id])):return {}
            bonus[id]=int(raw.bonus[id]);extra+=int(bonus[id])
            if extra>_ability_bonus_limit(total,Ability.required_for(run.tool,int(before.tools[run.tool].mastery_rank))):return {}
        receipt.bonus=bonus
    if raw.version>=3:
        if raw.before.version<17:return {}
        if raw.version==4 and not _int(raw.layout_version,2,3):return {}
        var ver:int=raw.get("layout_version",2)
        var awards:=_canonical_warp_awards(raw.warp,raw.seed,before,run,expected,total,ver,raw.version==4)
        if awards.is_empty():return {}
        if raw.version==4 and not awards.values().any(func(a):return a.has("landing")):return {}
        receipt.warp=awards
        receipt.seed=String(raw.seed)
        if raw.version==4:receipt.layout_version=ver
    if expected.has("advanced") and not Advanced.ledger_coherent(expected.advanced,expected,tally,receipt.get("bonus",{}),receipt.get("warp",{}),special_rest):return {}
    return receipt

func _read_settlement(path:String,for_recovery:bool=false)->Dictionary:
    if not FileAccess.file_exists(path):return {}
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>MAX_RECEIPT_BYTES:return {}
    var j:=JSON.new()
    if j.parse(f.get_as_text())!=OK:return {}
    var receipt:=_canonical_receipt(j.data)
    # This provenance is needed only for displaying a proved already-paid
    # historical receipt. Canonical write verification keeps its old shape.
    if for_recovery and not receipt.is_empty():
        receipt.legacy_before=int(j.data.before.version)<14
        receipt.legacy_trials=int(j.data.before.version)<16
        # Only a validated, unpaid journal from the old block-goal era can
        # carry this in-memory marker. It is not serialized into new receipts.
        if receipt.legacy_trials and int(j.data.before.version)>=8:
            receipt.run.legacy_block_goals=true
        receipt.legacy_notifications=int(j.data.before.version)<15
    return receipt

func _clear_settlement_file()->void:
    if not _path.is_empty() and FileAccess.file_exists(_path+".settlement"):
        if not _verify_revision():return
        if DirAccess.remove_absolute(ProjectSettings.globalize_path(_path+".settlement"))==OK:
            _durable_revision.receipt=REVISION_MISSING

func _write_settlement(receipt:Dictionary)->bool:
    if _path.is_empty():return true
    var path:=_path+".settlement"
    if FileAccess.file_exists(path):
        var previous:=_read_settlement(path)
        if previous==receipt:return true
        # Never overwrite an unrecognized/uncommitted foreign receipt. A
        # stale proven earlier committed receipt may be retired safely.
        if previous.is_empty() or previous.before.seed_salt!=_state.seed_salt or int(previous.run.id)>int(_state.last_run_id):return false
        _clear_settlement_file()
        if FileAccess.file_exists(path):return false
    var tmp:=path+".tmp"
    var file:=FileAccess.open(tmp,FileAccess.WRITE)
    if file==null:return false
    file.store_string(JSON.stringify(receipt));file.flush()
    var ok:=file.get_error()==OK
    file.close()
    if not ok or _read_settlement(tmp)!=receipt or not _verify_revision():return false
    var staged:=_file_revision(tmp,MAX_RECEIPT_BYTES)
    if staged in [REVISION_MISSING,REVISION_UNCHECKED] or not _rename(tmp,path):return false
    _durable_revision.receipt=staged
    return true

func _recover_settlement(from_backup:bool)->void:
    var path:=_path+".settlement"
    if not FileAccess.file_exists(path):
        # The missing primary may have reserved another layout. Without a
        # receipt there is no proof of that attempt; preserve old anti-repeat.
        if from_backup:_state.seed_salt=_migration_salt
        return
    var receipt:=_read_settlement(path,true)
    if receipt.is_empty() or receipt.before.seed_salt!=_state.seed_salt:
        _settlement_conflict=true;_profile_notice="Не удалось проверить сохранённый результат забега";last_error=_profile_notice;return
    var settled:Dictionary=_settlement_next(receipt.before,receipt.run,receipt.pending,receipt.tally,receipt.get("bonus",{}),receipt.get("warp",{}))
    # The receipt may survive a successful main-file atomic rename. Never
    # credit an already committed id again, even if later UI purchases occur.
    if int(_state.last_run_id)>=int(receipt.run.id):
        # No tool identity was recorded in an already-paid v13 (or older)
        # primary. Preserve its unknown records, but still recover the exact
        # result presentation when the remaining historical fields match.
        # Prefer exact current projection (including a legacy receipt that
        # was newly recovered in v15 before a crash after the primary rename).
        var exact:bool=_state==settled.state
        if not exact and receipt.legacy_trials:
            # A pre-v16 paid run has only the old block record, no new trial stats.
            var old_trials:Dictionary=settled.state.collection.challenges
            old_trials.records=Challenges.extra()
            old_trials.records.legacy_blocks=old_trials.blocks
            exact=_state==settled.state
        if not exact and receipt.legacy_before:
            settled.state.tool_records=receipt.before.tool_records.duplicate(true)
            exact=_state==settled.state
        if not exact and receipt.legacy_notifications:
            # Older already-paid results had no unread notification ledger.
            # Never retroactively mark them or rewrite the actual profile.
            settled.state.unread_achievements=receipt.before.unread_achievements.duplicate(true)
            exact=_state==settled.state
        if exact:_publish_settlement(receipt.run,receipt.pending,receipt.tally,settled.overflow,receipt.before,receipt.get("bonus",{}),receipt.get("warp",{}))
        # No pending credit. A fallback can still predate a later unfinished
        # attempt, so retain backup salt rotation in this branch too.
        if from_backup:_state.seed_salt=_migration_salt
        _clear_settlement_file();return
    if _state!=receipt.before:
        # A failed primary stage leaves .bak just BEFORE begin_run's durable
        # reservation. Never trust the receipt to supply a bank, salt, history
        # or unlock: independently reproduce exactly one ordinary reservation
        # from the real backup and require full equality with receipt.before.
        var proved:Dictionary={}
        if from_backup and int(_state.attempt_serial)+1==int(receipt.run.attempt) and int(_state.last_run_id)==int(receipt.before.last_run_id):
            var preview:=preview_run(String(receipt.run.world))
            if not preview.is_empty():proved=_reserved_state(preview)
        if proved!=receipt.before:
            _settlement_conflict=true;_profile_notice="Не удалось проверить сохранённый результат забега";last_error=_profile_notice;return
        _state=proved
    _token_seq+=1
    _run=receipt.run.duplicate(true);_run.token=_token_seq
    _pending=receipt.pending.duplicate(true);_tally=receipt.tally.duplicate(true);_reset_ability_bonus(receipt.get("bonus",{}))
    _reset_warp_bonus(receipt.get("warp",{}))
    if not _warp_awards.is_empty():
        _run.seed=receipt.seed
        _run.layout_version=int(receipt.get("layout_version",2))
    _total=0
    for id in _tally:_total+=int(_tally[id])
    if finish_run(int(_pending.depth),false,_token_seq):_profile_notice="Результат забега восстановлен"
    else:_profile_notice=last_error

func finish_run(depth:int,_floor_reached:bool,token:int,reason:String="natural",duration:float=0.0,blocks:int=-1,tnt:int=0,burst:int=0,healthy:int=0,advanced:Dictionary={})->bool:
    if not active() or token!=active_token():return false
    if not pending_save():
        if reason not in ["manual","natural"] or not is_finite(duration) or duration<0.0:return false
        _pending=_pending_values(_state,String(_run.world),String(_run.tool),depth,reason,roundi(minf(duration,LIMIT/1000.0)*1000.0))
        _pending.blocks=clampi(blocks,_total,LIMIT)
        _pending.tnt=clampi(tnt,0,_pending.blocks-_total)
        _pending.burst=clampi(burst,0,_tally.size() if _pending.tnt>0 else 0)
        _pending.healthy=clampi(healthy,0,_pending.depth)
        _pending.artifacts=_artifact_changes.duplicate(true)
        if not advanced.is_empty():
            var special_rest:int=_pending.blocks-_total-_pending.tnt
            var checked:=Advanced.canonical_run(advanced,_run,_pending,_tally,Ability.required_for(_run.tool,int(_state.tools[_run.tool].mastery_rank)),special_rest)
            if checked.is_empty() or not Advanced.ledger_coherent(checked,_pending,_tally,_ability_bonus,_warp_awards,special_rest):
                _pending={}
                return _fail("Не удалось проверить результат испытаний")
            _pending.advanced=checked
    # Hold the profile lease through receipt, backup, primary and cleanup.
    # A failed lock/revision check leaves the original pending result frozen.
    if not _enter_write():return false
    var ok:=_finish_locked()
    _leave_write()
    return ok

func _finish_locked()->bool:
    if not _verify_revision():return false
    var receipt:Dictionary=_make_settlement_receipt()
    if ((not _warp_awards.is_empty() or _pending.has("advanced")) and _canonical_receipt(receipt).is_empty()) or not _write_settlement(receipt):
        return false if profile_blocked() else _fail("Не удалось сохранить результат; повторите попытку")
    var settled:Dictionary=_settlement_next(_state,_run,_pending,_tally,_ability_bonus,_warp_awards)
    if _run.get("legacy_block_goals",false):
        # Match migrating the already-paid old primary, including prior claims.
        var old_trials:Dictionary=settled.state.collection.challenges
        old_trials.records=Challenges.extra()
        old_trials.records.legacy_blocks=old_trials.blocks
    if not _commit(settled.state):return false
    _publish_settlement(_run,_pending,_tally,settled.overflow,receipt.before,_ability_bonus,_warp_awards)
    if not settled.overflow.is_empty():last_error="Достигнут предел ресурсов; лишние единицы не добавлены"
    _reset_ability_bonus();_reset_warp_bonus();_run={};_pending={};_tally={};_total=0
    _clear_settlement_file()
    return true

func gate_threshold(world:String)->int:
    match world:
        "ordinary":return int(Defs.WORLDS.fire.depth_required)
        "fire":return int(Defs.WORLDS.void.depth_required)
        "void":return VOID_GOAL_DEPTH
    return 0

func _derived_completion(data:Dictionary)->Dictionary:
    # Old opened worlds are permanent; new unlocks rely on qualifying depth
    # rather than a record reached using the wrong pickaxe.
    return {"ordinary":bool(data.grandfathered.worlds.fire) or int(data.gate_depths.ordinary)>=gate_threshold("ordinary"),"fire":bool(data.grandfathered.worlds.void) or int(data.gate_depths.fire)>=gate_threshold("fire"),"void":bool(data.grandfathered.void_completed) or int(data.gate_depths.void)>=gate_threshold("void"),"temple":false,ENDLESS_WORLD:false}

func _derived_worlds(data:Dictionary)->Dictionary:
    return {"ordinary":true,"fire":bool(data.world_completed.ordinary) and bool(data.tools.diamond.owned),"void":bool(data.world_completed.fire) and bool(data.tools.fire.owned),"temple":Artifacts.complete(data.get("collection",{}).get("artifacts",{})),ENDLESS_WORLD:bool(data.tools.legendary.owned)}

func _validate_grandfathered(data:Dictionary)->bool:
    var g:Variant=data.grandfathered
    if not _keys(g,["tools","worlds","void_completed"]) or typeof(g.void_completed)!=TYPE_BOOL:return false
    if not _keys(g.tools,Defs.TOOLS) or not _keys(g.worlds,Defs.WORLDS):return false
    # A legacy mark cannot claim an unowned tool or a world that wasn't
    # reachable with the original progression rules. No gameplay action
    # may enlarge this record. It is not a cryptographic anti-cheat system.
    for id in Defs.TOOLS:
        if typeof(g.tools[id])!=TYPE_BOOL:return false
    for id in Defs.WORLDS:
        if typeof(g.worlds[id])!=TYPE_BOOL:return false
    if g.tools.wood!=g.worlds.ordinary or g.worlds.temple or g.worlds[ENDLESS_WORLD] or g.tools.legendary:return false
    for id in Defs.TOOLS:
        if not g.tools[id]:continue
        if not data.tools[id].owned or not g.worlds[Defs.TOOLS[id].world]:return false
        if id!="wood" and not g.tools[OLD_REQUIRES[id]]:return false
    if g.worlds.fire and (not g.tools.diamond or not g.worlds.ordinary or int(data.best_depth.ordinary)<MILESTONE_DEPTH):return false
    if g.worlds.void and (not g.tools.fire or not g.worlds.fire or int(data.best_depth.fire)<MILESTONE_DEPTH):return false
    if g.void_completed and (not g.worlds.void or int(data.best_depth.void)<MILESTONE_DEPTH):return false
    return true

func _keys(value:Variant,expected:Variant)->bool:
    if not value is Dictionary or value.size()!=expected.size():return false
    for k in expected:
        if not value.has(k):return false
    return true
func _int(value:Variant,lo:int,hi:int)->bool:
    if typeof(value)==TYPE_INT:return value>=lo and value<=hi
    # JSON's number representation is float; only exact integral values in a
    # bounded safe range are accepted, never bool, text, NaN or fractional.
    return typeof(value)==TYPE_FLOAT and is_finite(value) and value==floor(value) and value>=lo and value<=hi
func _hex(value:Variant,length:int)->bool:
    if typeof(value)!=TYPE_STRING or value.length()!=length:return false
    for c in value:
        if c not in "0123456789abcdef":return false
    return true
func _valid_artifacts(records:Variant)->bool:
    if not records is Dictionary:return false
    for id in records:
        var entry:Variant=records[id]
        if not Artifacts.ITEMS.has(id) or not _keys(entry,["attempts","depth"]):return false
        var a:Dictionary=Artifacts.ITEMS[id]
        if not _int(entry.attempts,1,a.cap) or not _int(entry.depth,0,MAX_DEPTH):return false
        entry.depth=int(entry.depth)
        entry.attempts=int(entry.attempts)
        if entry.depth==0 and entry.attempts==a.cap:return false
        if entry.depth!=0 and entry.depth<a.min:return false
    return true

func _extend_pre_temple(data:Dictionary,version:int)->bool:
    const OLD_WORLDS:=["ordinary","fire","void"]
    var defaults:={"worlds":false,"best_depth":0,"completed_runs":0,"world_completed":false}
    if version>=2:defaults.recent_layouts=[]
    if version>=3:
        defaults.gate_depths=0
        if not data.grandfathered is Dictionary or not _keys(data.grandfathered.get("worlds"),OLD_WORLDS):return false
        data.grandfathered.worlds.temple=false
    for field in defaults:
        if not _keys(data[field],OLD_WORLDS):return false
        data[field].temple=defaults[field]
    if not data.resources is Dictionary:return false
    for id in Defs.TEMPLE_IDS:
        if data.resources.has(id):return false
        data.resources[id]=0
    return true

func _extend_pre_legendary(data:Dictionary,version:int)->bool:
    # v1..10 have exactly nine tools, not an arbitrary partial or injected v11 shape.
    if not _keys(data.tools,Defs.LEGACY_TOOL_IDS):return false
    if version>=3:
        if not data.grandfathered is Dictionary or not _keys(data.grandfathered.get("tools"),Defs.LEGACY_TOOL_IDS):return false
        data.grandfathered.tools.legendary=false
    data.tools.legendary={"owned":false,"durability_rank":0,"efficiency_rank":0}
    return true

# The new mode has its own ledger. Migrate only the exact old four-world
# shape, never accept a v12 field smuggled into a v1–v11 profile.
func _extend_pre_endless(data:Dictionary,version:int)->bool:
    var defaults:={"worlds":bool(data.tools.legendary.owned),"best_depth":0,"completed_runs":0,"world_completed":false}
    if version>=2:defaults.recent_layouts=[]
    if version>=3:
        defaults.gate_depths=0
        if not data.grandfathered is Dictionary or not _keys(data.grandfathered.get("worlds"),PRE_ENDLESS_WORLDS):return false
        data.grandfathered.worlds[ENDLESS_WORLD]=false
    for field in defaults:
        if not _keys(data[field],PRE_ENDLESS_WORLDS):return false
        data[field][ENDLESS_WORLD]=defaults[field]
    data.endless_last_attempt=0
    return true

func _normalize(raw:Variant)->Dictionary:
    if not raw is Dictionary or not raw.has("version") or not _int(raw.version,1,VERSION):return {}
    var source_version:int=int(raw.version)
    var legacy:bool=source_version==1
    var old_schema:bool=source_version<3
    var expected:PackedStringArray=LEGACY_KEYS.duplicate()
    if not legacy:expected.append_array(NEW_FIELDS)
    if not old_schema:expected.append_array(V3_FIELDS)
    if source_version>=4:expected.append("collection")
    if source_version>=12:expected.append("endless_last_attempt")
    if source_version>=13:expected.append("base_levels")
    if source_version>=14:expected.append("tool_records")
    if source_version>=15:expected.append("unread_achievements")
    if source_version>=17:expected.append_array(["mastery_legacy_owned","mastery_legacy_maxed"])
    if source_version>=18:expected.append("advanced_goals")
    if source_version in [5,6]:expected.append("cosmetics")
    if not _keys(raw,expected):return {}
    var data:Dictionary=raw.duplicate(true)
    if source_version<18:data.advanced_goals=Advanced.fresh_profile()
    # Unreleased stage5 v1 contained exactly 26, then 41 resource keys.
    # Migrate that exact historical shape; never accept arbitrary missing keys.
    if legacy and (_keys(data.resources,Defs.LEGACY_RESOURCE_IDS) or _keys(data.resources,Defs.LEGACY41_RESOURCE_IDS)):
        for id in Defs.NAMES:
            if id not in Defs.TEMPLE_IDS and not data.resources.has(id):data.resources[id]=0
    if source_version<11 and not _extend_pre_legendary(data,source_version):return {}
    if source_version<10 and not _extend_pre_temple(data,source_version):return {}
    if source_version>=4 and not data.collection is Dictionary:return {}
    if source_version>=9:
        if not _valid_artifacts(data.collection.get("artifacts")):return {}
        if source_version==9:data.worlds.temple=Artifacts.complete(data.collection.artifacts)
    elif source_version>=4 and data.collection.has("artifacts"):return {}
    if not _keys(data.resources,Defs.NAMES) or not _keys(data.tools,Defs.TOOLS):return {}
    for id in Defs.NAMES:
        if not _int(data.resources[id],0,LIMIT):return {}
        data.resources[id]=int(data.resources[id])
    var tool_fields:=["owned","durability_rank","efficiency_rank"]
    if source_version>=17:tool_fields.append("mastery_rank")
    else:
        data.mastery_legacy_owned=_empty_mastery_flags()
        data.mastery_legacy_maxed=_empty_mastery_flags()
    for id in Defs.TOOLS:
        var t:Variant=data.tools[id]
        if not _keys(t,tool_fields) or typeof(t.owned)!=TYPE_BOOL:return {}
        for rank in tool_fields:
            if rank=="owned":continue
            if not _int(t[rank],0,2 if old_schema else MAX_RANK) or (not t.owned and t[rank]!=0):return {}
            t[rank]=int(t[rank])
        if source_version<17:
            # Never grant a new rank. Retain only ownership and already earned
            # completion badges, not future craft eligibility.
            t.mastery_rank=0
            data.mastery_legacy_owned[id]=id!="wood" and t.owned
            data.mastery_legacy_maxed[id]=t.owned and t.durability_rank==MAX_RANK and t.efficiency_rank==MAX_RANK
    if not _keys(data.mastery_legacy_owned,Defs.TOOLS) or not _keys(data.mastery_legacy_maxed,Defs.TOOLS):return {}
    for id in Defs.TOOLS:
        var t:Dictionary=data.tools[id]
        if typeof(data.mastery_legacy_owned[id])!=TYPE_BOOL or typeof(data.mastery_legacy_maxed[id])!=TYPE_BOOL:return {}
        if data.mastery_legacy_owned[id] and (id=="wood" or not t.owned):return {}
        if data.mastery_legacy_maxed[id] and (not t.owned or t.durability_rank!=MAX_RANK or t.efficiency_rank!=MAX_RANK):return {}
    if not data.tools.wood.owned:return {}
    if source_version<13:data.base_levels=BaseDefs.fresh_levels()
    if source_version<14:data.tool_records=_fresh_tool_records()
    # Already earned legacy achievements are not new notifications.
    if source_version<15:data.unread_achievements={}
    elif not data.unread_achievements is Dictionary:return {}
    # JSON may represent exact integral quantities as doubles. Validate
    # precisely as other persistence counters; reject bool/fractional/string.
    if not _keys(data.base_levels,BaseDefs.MODULES):return {}
    for id in BaseDefs.MODULES:
        if not _int(data.base_levels[id],0,BaseDefs.MAX_LEVEL):return {}
        if data.base_levels[id]>0 and not data.tools.legendary.owned:return {}
        data.base_levels[id]=int(data.base_levels[id])
    if source_version<12 and not _extend_pre_endless(data,source_version):return {}
    # Use the exact historical dependency graph before any conversion.
    if old_schema:
        for id in Defs.TOOLS:
            if data.tools[id].owned and id!="wood" and not data.tools[OLD_REQUIRES[id]].owned:return {}
    for field in ["worlds","world_completed","best_depth","completed_runs"]:
        if not _keys(data[field],Defs.WORLDS):return {}
    var count:int=0
    for id in Defs.WORLDS:
        if typeof(data.worlds[id])!=TYPE_BOOL or typeof(data.world_completed[id])!=TYPE_BOOL:return {}
        if not _int(data.best_depth[id],0,MILESTONE_DEPTH if legacy else MAX_DEPTH) or not _int(data.completed_runs[id],0,LIMIT):return {}
        data.best_depth[id]=int(data.best_depth[id]);data.completed_runs[id]=int(data.completed_runs[id]);count+=data.completed_runs[id]
        if data.completed_runs[id]==0 and (data.best_depth[id]>0 or data.world_completed[id]):return {}
        if old_schema:
            if data.world_completed[id] and data.best_depth[id]<MILESTONE_DEPTH:return {}
            # Only the historical exact 44m/false combination was permitted
            # from v1; a v2 completed deeper attempt necessarily earned it.
            if not legacy and not data.world_completed[id] and data.best_depth[id]>MILESTONE_DEPTH:return {}
    if not _int(data.last_run_id,0,LIMIT) or int(data.last_run_id)!=count:return {}
    data.last_run_id=int(data.last_run_id)
    var advanced_profile:=Advanced.canonical_profile(data.advanced_goals,data)
    if advanced_profile.is_empty():return {}
    data.advanced_goals=advanced_profile
    # Records cannot invent another tool or exceed any world record. A
    # positive record must come from at least one completed run and an
    # owned tool; zero is intentionally valid for unknown historical runs.
    if not _keys(data.tool_records,Defs.TOOLS):return {}
    var recorded_tools:=0
    var best:int=data.best_depth.values().max()
    for id in Defs.TOOLS:
        if not _int(data.tool_records[id],0,best):return {}
        if data.tool_records[id]>0:
            if not data.tools[id].owned:return {}
            recorded_tools+=1
        data.tool_records[id]=int(data.tool_records[id])
    if recorded_tools>count:return {}
    if legacy:
        # Validate all original fields before accepting the migration; retain
        # old flags, depth, TNT counts and permanent progress exactly.
        data.seed_salt=_migration_salt
        data.attempt_serial=data.last_run_id
        data.recent_layouts={}
        for id in Defs.WORLDS:data.recent_layouts[id]=[]
    elif not _hex(data.seed_salt,32) or not _int(data.attempt_serial,data.last_run_id,LIMIT) or not _keys(data.recent_layouts,Defs.WORLDS):return {}
    if not legacy:
        var recorded:int=0
        for id in Defs.WORLDS:
            var history:Variant=data.recent_layouts[id]
            if not history is Array or history.size()>RECENT_LIMIT:return {}
            var seen:Dictionary={}
            for fingerprint in history:
                if not _hex(fingerprint,64) or seen.has(fingerprint):return {}
                seen[fingerprint]=true
            recorded+=history.size()
        if recorded>int(data.attempt_serial):return {}
        data.attempt_serial=int(data.attempt_serial)
    # A history entry is written atomically with its reservation marker.
    # This makes a mixed receipt and a regular receipt unambiguous even
    # when the selected pickaxe and all other bank values match.
    if not _int(data.endless_last_attempt,0,int(data.attempt_serial)):return {}
    data.endless_last_attempt=int(data.endless_last_attempt)
    if (data.endless_last_attempt==0)!=data.recent_layouts[ENDLESS_WORLD].is_empty():return {}
    if data.endless_last_attempt>0 and not data.tools.legendary.owned:return {}
    if data.completed_runs[ENDLESS_WORLD]>data.endless_last_attempt:return {}
    if data.worlds!=_derived_worlds(data):return {}
    for id in Defs.WORLDS:
        if not data.worlds[id] and data.completed_runs[id]!=0:return {}
    for id in Defs.TOOLS:
        if data.tools[id].owned and not data.worlds[Defs.TOOLS[id].world]:return {}
    if typeof(data.selected_tool)!=TYPE_STRING or not data.tools.has(data.selected_tool) or not data.tools[data.selected_tool].owned:return {}
    if typeof(data.selected_world)!=TYPE_STRING or data.selected_world==ENDLESS_WORLD or not data.worlds.has(data.selected_world) or not data.worlds[data.selected_world]:return {}
    if old_schema:
        # Valid legacy original: preserve all earned values/ownership and
        # stamp only access that was actually granted in the older schema.
        data.grandfathered=_empty_grandfathered()
        data.gate_depths={}
        for id in Defs.TOOLS:
            data.grandfathered.tools[id]=data.tools[id].owned
            data.tools[id].durability_rank*=2
            data.tools[id].efficiency_rank*=2
        for id in Defs.WORLDS:
            data.grandfathered.worlds[id]=data.worlds[id]
            data.gate_depths[id]=0
        data.grandfathered.void_completed=data.world_completed.void
        data.world_completed=_derived_completion(data)
        data.collection=_collection(data.resources,data.last_run_id)
        data.version=VERSION
        return _normalize(data)
    if not _validate_grandfathered(data) or not _keys(data.gate_depths,Defs.WORLDS):return {}
    for id in Defs.WORLDS:
        if not _int(data.gate_depths[id],0,int(data.best_depth[id])):return {}
        data.gate_depths[id]=int(data.gate_depths[id])
        if data.gate_depths[id]>0 and (not GATE_TOOLS.has(id) or data.completed_runs[id]==0 or not data.tools[GATE_TOOLS[id]].owned):return {}
    if data.world_completed!=_derived_completion(data):return {}
    for id in Defs.TOOLS:
        if id=="wood" or not data.tools[id].owned or data.grandfathered.tools[id]:continue
        var pred:Dictionary=data.tools[Defs.TOOLS[id].requires]
        if not pred.owned or pred.durability_rank!=MAX_RANK or pred.efficiency_rank!=MAX_RANK:return {}
        if not data.mastery_legacy_owned[id] and pred.mastery_rank!=MAX_RANK:return {}
    if source_version<4:
        data.collection=_collection(data.resources,data.last_run_id)
    else:
        var c:Variant=data.collection
        var fields:=["seen","depth","blocks","tnt","legacy_runs"]
        if source_version>=8:fields.append("challenges")
        if source_version>=9:fields.append("artifacts")
        if not _keys(c,fields) or not c.seen is Dictionary:return {}
        for id in c.seen:
            if typeof(id)!=TYPE_STRING or not Defs.is_collectible(id) or not is_same(c.seen[id],true):return {}
        for stat in ["depth","blocks","tnt","legacy_runs"]:
            if not _int(c[stat],0,STAT_LIMIT):return {}
            c[stat]=int(c[stat])
        if c.tnt>c.blocks or c.legacy_runs>data.last_run_id:return {}
        if source_version<8:c.challenges=Challenges.fresh()
        if source_version<9:c.artifacts={}
        for id in c.artifacts:
            var artifact:Dictionary=Artifacts.ITEMS[id]
            if not data.worlds[artifact.world] or not c.seen.has(artifact.block) or c.artifacts[id].attempts>c.blocks:return {}
        var trials:Variant=c.challenges
        if source_version>=8 and source_version<16:
            if not _keys(trials,["blocks","tnt","gold_ore","diamond_ore","claimed"]):return {}
            trials.records=Challenges.extra()
            trials.records.legacy_blocks=trials.blocks
        if not _keys(trials,Challenges.fresh()) or not trials.claimed is Dictionary:return {}
        for key in ["blocks","tnt","gold_ore","diamond_ore"]:
            if not _int(trials[key],0,mini(LIMIT,c.blocks)):return {}
            trials[key]=int(trials[key])
        if trials.tnt>c.tnt or maxi(trials.tnt,maxi(trials.gold_ore,trials.diamond_ore))>trials.blocks:return {}
        if not _keys(trials.records,Challenges.extra()):return {}
        var r:Dictionary=trials.records
        var limits:={"burst":mini(c.seen.size(),trials.blocks) if trials.tnt>0 else 0,
            "variety":mini(c.seen.size(),trials.blocks/Challenges.BATCH),
            "runes":mini(Challenges.RUNES,trials.blocks),"crystals":mini(Challenges.CRYSTALS,trials.blocks),
            "healthy":data.best_depth.values().max(),"legacy_blocks":trials.blocks}
        for key in limits:
            if not _int(r[key],0,limits[key]):return {}
            r[key]=int(r[key])
        if r.runes+r.crystals>trials.blocks:return {}
        if r.runes>0 and not c.seen.has("rune"):return {}
        if r.crystals>0 and not c.seen.has("tide_crystal"):return {}
        for id in trials.claimed:
            if source_version<18 and String(id).begins_with("extra_"):return {}
            if source_version<16 and id in ["guardian","abyss","sturdy"]:return {}
            if not Challenges.GOALS.has(id) or not is_same(trials.claimed[id],true):return {}
            if Challenges.progress(data,id)<Challenges.GOALS[id].goal:return {}
    if source_version in [5,6]:
        var fields:=["aura","trail"]
        if source_version==5:fields.append("skin")
        if not _keys(data.cosmetics,fields):return {}
        for field in fields:
            if not _int(data.cosmetics[field],0,3):return {}
        data.erase("cosmetics")
    if not data.unread_achievements.is_empty():
        var earned:=_earned_achievement_ids(data)
        for id:Variant in data.unread_achievements:
            if typeof(id)!=TYPE_STRING or not earned.has(id) or not is_same(data.unread_achievements[id],true):return {}
            if source_version<18 and String(id).begins_with("adv_"):return {}
    data.version=VERSION
    return data

# Distinguish invalid bounded JSON (recover from a known-good backup) from an
# existing file we could not inspect without exceeding this version's limit.
func _read_source(path:String)->Dictionary:
    var result:={"raw":null,"unchecked":false}
    if not FileAccess.file_exists(path):return result
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>MAX_PROFILE_BYTES:
        result.unchecked=true;return result
    var payload:=f.get_as_text()
    if f.get_error() not in [OK,ERR_FILE_EOF]:result.unchecked=true;return result
    var json:=JSON.new()
    if json.parse(payload)==OK:result.raw=json.data
    return result
func _read_raw(path:String)->Variant:
    return _read_source(path).raw
func _unsupported_version(raw:Variant)->bool:
    if not raw is Dictionary or not raw.has("version"):return false
    var v:Variant=raw.version
    # Recognizable integral versions are fail-closed even beyond LIMIT.
    # The resource counter's safe bound is not a schema version bound.
    var integral:bool=typeof(v)==TYPE_INT or (typeof(v)==TYPE_FLOAT and is_finite(v) and v==floor(v))
    return integral and (v<1 or v>VERSION)
func _sources_writable(primary:Dictionary,backup:Dictionary)->bool:
    if primary.unchecked or backup.unchecked:
        _profile_notice="Не удалось проверить файл сохранения. Прогресс не изменён"
    elif _unsupported_version(primary.raw) or _unsupported_version(backup.raw):
        _profile_notice="Эта версия игры не может изменить более новый профиль"
    else:return true
    _version_blocked=true
    last_error=_profile_notice
    return false

func _load_profile()->bool:
    var primary_source:=_read_source(_path)
    var backup_source:=_read_source(_path+".bak")
    var primary:Dictionary=_normalize(primary_source.raw)
    var from_backup:=false
    if not primary.is_empty():
        _state=primary
    else:
        var backup:Dictionary=_normalize(backup_source.raw)
        if not backup.is_empty():
            _state=backup;from_backup=true
            last_error="Восстановлено предыдущее сохранение"
        elif FileAccess.file_exists(_path):last_error="Сохранение повреждено; начат новый профиль"
    _profile_notice=last_error
    _sources_writable(primary_source,backup_source)
    return from_backup

func _stage_file(path:String,data:Dictionary)->bool:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    if file==null:return false
    file.store_string(JSON.stringify(data));file.flush()
    var ok:bool=file.get_error()==OK
    file.close()
    return ok and _normalize(_read_raw(path))==data
func _rename(from:String,to:String)->bool:
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(from),ProjectSettings.globalize_path(to))==OK
func _commit(next:Dictionary)->bool:
    if not _enter_write():return false
    var ok:=_commit_locked(next)
    _leave_write()
    return ok

func _commit_locked(next:Dictionary)->bool:
    if profile_blocked():return _fail(_profile_notice)
    next.worlds=_derived_worlds(next)
    if _normalize(next).is_empty():return _fail("Не удалось проверить прогресс")
    _add_unread_achievements(_state,next)
    if not _path.is_empty():
        # The lease serializes cooperating processes; re-check the exact
        # durable bytes before each destructive boundary to catch an external
        # same-schema restore as well as future/oversized profile replacement.
        if not _verify_revision():return false
        var primary_source:=_read_source(_path)
        var tmp:String=_path+".tmp"
        if not _stage_file(tmp,next):return _fail("Не удалось сохранить прогресс; повторите попытку")
        var staged_primary:=_file_revision(tmp,MAX_PROFILE_BYTES)
        if staged_primary in [REVISION_MISSING,REVISION_UNCHECKED]:return _fail("Не удалось проверить сохранение")
        var old:Dictionary=_normalize(primary_source.raw)
        if not old.is_empty():
            var backup_tmp:String=_path+".bak.tmp"
            if not _stage_file(backup_tmp,old):return _fail("Не удалось создать резервную копию")
            var staged_backup:=_file_revision(backup_tmp,MAX_PROFILE_BYTES)
            if staged_backup in [REVISION_MISSING,REVISION_UNCHECKED]:return _fail("Не удалось проверить резервную копию")
            if not _verify_revision():return false
            if not _rename(backup_tmp,_path+".bak"):return _fail("Не удалось создать резервную копию")
            _durable_revision.backup=staged_backup
        elif FileAccess.file_exists(_path) and not FileAccess.file_exists(_path+".corrupt"):
            # Keep the first corrupt source bytes for recovery rather than
            # silently replacing them. The valid backup (if any) remains.
            if not _verify_revision():return false
            if not _rename(_path,_path+".corrupt"):return _fail("Не удалось сохранить повреждённую копию")
            _durable_revision.primary=REVISION_MISSING
        # Same-directory rename replaces the primary atomically. Until then
        # old primary/backup are valid, and in-memory state is unchanged.
        if not _verify_revision():return false
        if not _rename(tmp,_path):return _fail("Не удалось завершить сохранение; повторите попытку")
        _durable_revision.primary=staged_primary
    _goal_progress={}
    _result_guidance={}
    if not _path.is_empty() and _durable_revision.checkpoint!=REVISION_MISSING:
        # After the durable bank changes a snapshot of the old reservation is stale.
        if DirAccess.remove_absolute(ProjectSettings.globalize_path(_path+".checkpoint"))==OK:
            _durable_revision.checkpoint=REVISION_MISSING
    if not profile_blocked():_profile_notice=""
    _state=next;last_error=""
    return true
