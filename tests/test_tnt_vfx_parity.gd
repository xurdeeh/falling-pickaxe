extends SceneTree
# Controlled visible TNT chain in the real PhysicsServer, with an independent
# natural descent. The fixture only arranges initial terrain. The production
# resolver applies all contacts, strikes, damage, loot and recoil.
# The current x1 controlled traces are pinned by platform. The unmodified
# 0.5.25 and 0.5.26 Linux Godot 4.8 (6b1d9928d) controlled hashes match the
# historical 0.5.18 fixture exactly; independently verified on both versions.
# Windows uses the separately audited, unmodified 0.5.25 Windows trace.
const P=preload("res://scripts/progression.gd")
const HISTORICAL_FILE:="res://tests/tnt-vfx-0.5.18-parity.json"
const WINDOWS_FILE:="res://tests/tnt-vfx-0.5.25-windows-parity.json"
const WORLDS:=["ordinary","fire","void","temple","endless"]
class Observer:
    extends "res://scripts/game.gd"
    var real_tnt_contacts:=0
    var contacts_ok:=true
    var exploded_cells:Array=[]
    func _resolve_contacts()->void:
        var old:=tnt_count
        var live:=pick.get_colliding_bodies()
        var before:Dictionary={}
        for body in live:
            if is_instance_valid(body) and body.has_meta(&"cell") and colliders.get(body.get_meta(&"cell"))==body:
                before[body.get_meta(&"cell")]=tiles.get(body.get_meta(&"cell"),-1)
        var prior:Dictionary=tiles.duplicate()
        super._resolve_contacts()
        if tnt_count>old:
            real_tnt_contacts+=1
            contacts_ok=contacts_ok and before.get(last_hit_cell,-1)==TNT
            exploded_cells=[]
            for c in prior:
                if prior[c]==TNT and not tiles.has(c):exploded_cells.append(c)
var checks:=0
var failures:=0
var baseline:=false
var results:Dictionary={}
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:failures+=1;printerr("FAIL: ",what)
func _initialize()->void:main.call_deferred()
func _fixture(world:String):
    var g:=Observer.new()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g);await physics_frame
    var p=g.progression
    var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/bottomless-v11-crafted.json"))
    var data:Dictionary=p._normalize(old)
    data.seed_salt="0123456789abcdef0123456789abcdef"
    data.selected_tool="legendary"
    data.selected_world="ordinary" if world=="endless" else world
    if data.version>=13 and world!="endless" and "--max-base" in OS.get_cmdline_user_args():
        data.base_levels={"forge":10,"storage":10,"lift":10,"repair":10}
    p._state=data
    g._run_world_override="endless" if world=="endless" else ""
    g.reset_run();await physics_frame
    ck(g.active_world==world and g.progression.can_enter_endless(),"authentic fixture for "+world)
    ck(g.speed_index==0 and Engine.time_scale==1.0,"canonical x1 timing for "+world)
    return g
func put(g,c:Vector2i,k:int)->void:
    if g.tiles.has(c):g._remove_tile_body(c);g.tiles.erase(c)
    if k>=0:
        g.tiles[c]=k
        var b:StaticBody2D=g._make_tile_body(c,k)
        b.set_meta(&"cell",c);g.colliders[c]=b
func trace(h:HashingContext,g)->void:
    var parts:Array=[]
    for f in g.chips:
        parts.append([f.cell,f.tex.resource_path,f.src,f.p,f.v,f.size,f.t,f.life])
    var state:Array=[g.pick.position,g.pick.rotation,g.pick.linear_velocity,g.pick.angular_velocity,g.durability,g.wear_remainder,g.wear_percent_remainder,
        g.deepest_y,g.depth_m(),g.contact_count,g.destroyed_count,g.special_removed,g.tnt_count,g.anvil_count,g.bench_count,g.scores,g.mining_tick,
        g.last_hit_cell,g.last_hit_tick,g.last_hit_power,g.rng.state,g.fx_rng.state,g.pending,g.block_damage.damaged,g.journal.chunks,
        g.progression.get_run_loot(),g.sfx.requests,g.sfx.last_kind,g.sfx.last_phase,g.sfx.last_slot,g.sfx.contact_play_count,g.feedback.pending_kind,
        g.feedback._last_game_time,g.feedback._last_game_priority,g.row_offset,g.rebases,parts]
    h.update(var_to_bytes(state))
func fx(g)->Array:
    return [] if baseline else g.get("tnt_vfx").bursts
func clean(g)->void:
    if g.manual_paused:g.resume_run()
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    OS.delay_msec(80);await process_frame
func check_centres(g,world:String)->void:
    if baseline:return
    var centres:Array=[]
    for burst in fx(g):centres.append(burst.p)
    ck(centres.size()==g.exploded_cells.size(),"exactly one burst per erased TNT cell: "+world)
    for c in g.exploded_cells:
        ck(centres.has(g.cell_to_local(c)+Vector2.ONE*g.CELL/2),"burst centre matches actual destroyed cell "+world+"/"+str(c))
func _cluster(world:String)->void:
    var g=await _fixture(world)
    var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
    var row:int=g.RunLayout.SURFACE_ROW+5
    # Clear the corridor before release; place four adjacent TNT cells with
    # real fitted anvils/workbench on both sides. No manual strike/contact.
    for c:Vector2i in g.tiles.keys():
        if c.y<row:put(g,c,-1)
    for x in g.COLS:
        put(g,Vector2i(x,row),g.TNT if x in [2,3,4,5] else (g.ANVIL if x==1 else (g.WORKBENCH if x==6 else 0)))
        put(g,Vector2i(x,row+1),x%2)
    g.pick.position=Vector2(210,row*g.CELL-120)
    g.pick.force_update_transform()
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,g.pick.global_transform)
    g.deepest_y=g.pick.position.y
    g.drop()
    var ticks:=0
    while g.tnt_count==0 and ticks<360:
        await physics_frame;ticks+=1;trace(h,g)
    ck(g.tnt_count==4 and g.real_tnt_contacts==1 and g.contacts_ok,"four chained TNT from accepted live physical contact: "+world)
    ck(g.tiles.get(Vector2i(1,row),-1)==g.ANVIL and g.tiles.get(Vector2i(6,row),-1)==g.WORKBENCH and g.anvil_count==0 and g.bench_count==0,"TNT does not consume neighbours' buffs: "+world)
    ck(g.destroyed_count==10 and g.progression.get_run_loot().values().reduce(func(a,b):return a+b,0)==6 and g.special_removed==4,"exact six ordinary credits and four erased TNT: "+world)
    check_centres(g,world)
    var old_count:int=g.tnt_count
    var old_bursts:Array=fx(g).duplicate(true)
    var duplicate:=Vector2i(3,row)
    ck(g.break_cluster(duplicate)==0 and not g._apply_block_strike(duplicate,g._strike_power(false),4),"duplicate erased cell cannot trigger again: "+world)
    ck(g.tnt_count==old_count and fx(g)==old_bursts,"duplicate emits nothing: "+world)
    trace(h,g)
    ck(g.pause_run(),"pause active chain: "+world)
    var frozen:Array=fx(g).duplicate(true)
    for i in 12:await process_frame
    ck(fx(g)==frozen,"paused burst age and location unchanged: "+world)
    ck(g.resume_run(),"resume active chain: "+world)
    for i in 4:await physics_frame;trace(h,g)
    if not baseline:
        ck(fx(g).size()==4 and fx(g)[0].age>frozen[0].age,"FX resumes its remaining lifetime: "+world)
    # The pick is rebounding through the cleared corridor, now no contact.
    # Set only its transform to force the actual production origin-shift.
    for i in 8:
        if g.pick.get_colliding_bodies().is_empty():break
        await physics_frame;trace(h,g)
    var before_rebase:Array=fx(g).duplicate(true)
    var previous_offset:int=g.row_offset
    g.pick.position.y+=g.REBASE_ROWS*g.CELL
    g.pick.force_update_transform()
    PhysicsServer2D.body_set_state(g.pick.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,g.pick.global_transform)
    g.pending.clear()
    ck(g._maybe_rebase(),"real origin rebase with live burst: "+world)
    if not baseline:
        ck(fx(g).size()==4 and before_rebase.size()==4,"all active bursts survive rebase: "+world)
        if fx(g).size()==before_rebase.size():
            for i in before_rebase.size():
                ck(fx(g)[i].p+Vector2(0,g.row_offset*g.CELL)==before_rebase[i].p+Vector2(0,previous_offset*g.CELL) and fx(g)[i].age==before_rebase[i].age,"unchanged absolute centre and age after rebase "+world)
    trace(h,g)
    g._finish(false,"manual")
    var old_schema:Dictionary=g.progression.snapshot()
    # The historical digest projects the profile back to its exact v12
    # shape. v17 added independent mastery fields; these are not TNT state.
    var project_mastery:bool=old_schema.version>=17
    if project_mastery:
        ck(old_schema.tools.legendary.mastery_rank==0,"legacy TNT fixture remains base ability threshold")
        old_schema.erase("mastery_legacy_owned")
        old_schema.erase("mastery_legacy_maxed")
        for id in old_schema.tools:old_schema.tools[id].erase("mastery_rank")
    if old_schema.version>=13:
        old_schema.erase("tool_records")
        old_schema.collection.challenges.erase("records");old_schema.erase("unread_achievements")
        var rank:=10 if world!="endless" and "--max-base" in OS.get_cmdline_user_args() else 0
        ck(old_schema.base_levels=={"forge":rank,"storage":rank,"lift":rank,"repair":rank},"unchanged base ranks during historical 0.5.18 trace")
        old_schema.erase("base_levels");old_schema.version=12
    var summary:Dictionary=g.result_summary()
    if project_mastery:
        # Keep the new third rank in the actual game result, while projecting
        # only this one newly approved label back for the frozen v12 trace.
        var legacy_detail:="Прочность 0/6 · Эффективность 0/6"
        var next:Dictionary=summary.next_goal
        ck(next.kind=="upgrade" and next.tool=="legendary" and next.detail==legacy_detail+" · Мастерство 0/6","actual result adds exact mastery rank")
        next.detail=legacy_detail
    h.update(var_to_bytes([summary,old_schema]))
    results[world]={"sha256":h.finish().hex_encode(),"ticks":ticks,"tnt":g.tnt_count,"blocks":g.destroyed_count,"real_contacts":g.real_tnt_contacts}
    if not baseline:ck(fx(g).is_empty(),"terminal result clears TNT bursts: "+world)
    # Restart drops prior visual and gameplay state. Ordinary direct removal
    # exercises old break transaction and must never create a TNT-only burst.
    g.reset_run();await physics_frame;ck(fx(g).is_empty(),"reset clears bursts: "+world)
    g.drop()
    var normal:=Vector2i(-1,-1)
    for c:Vector2i in g.tiles:
        if g.tiles[c]==0:normal=c;break
    if not g.tiles.has(normal):
        for c:Vector2i in g.tiles:
            if not g.is_run_buff(g.tiles[c]) and g.tiles[c] not in [g.TNT,g.RunLayout.RUNE]:normal=c;break
    ck(g.tiles.has(normal) and g.break_cluster(normal)==1 and fx(g).is_empty(),"ordinary removal produces only legacy chips: "+world)
    await clean(g)
func _natural()->void:
    var g=await _fixture("endless")
    var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
    g.drop()
    var ticks:=0
    while g.mode==g.FALLING and g.tnt_count==0 and ticks<18000:
        await physics_frame;ticks+=1
        if ticks%60==0:trace(h,g)
    trace(h,g)
    ck(g.tnt_count>0 and g.real_tnt_contacts>0 and g.contacts_ok,"unassisted mixed mine actually hits generated TNT")
    var loot:Dictionary=g.progression.get_run_loot()
    ck(loot.values().reduce(func(a,b):return a+b,0)+g.special_removed==g.destroyed_count and not loot.has("tnt"),"natural ledger remains exact without explosive item")
    var tnt:int=g.tnt_count
    if not baseline:
        ck(fx(g).size()>0,"generated TNT gets effect")
    for i in 60:
        await physics_frame
        if i%10==0:trace(h,g)
    if not baseline and g.tnt_count==tnt:ck(fx(g).is_empty(),"smoke expires within 0.85 simulated seconds")
    # Multi-chunk natural physics varied in two identical source 0.5.18
    # executions (2206 versus 2071 ticks to first TNT); report it independently.
    print("Natural TNT: ticks=",ticks," blocks=",g.destroyed_count," tnt=",g.tnt_count," trace=",h.finish().hex_encode())
    await clean(g)
func main()->void:
    baseline="--baseline" in OS.get_cmdline_user_args()
    ck((ProjectSettings.get_setting("application/config/version")=="0.5.18")==baseline,"golden generation only on delivered prior version")
    if not baseline:
        var names:Array=load("res://scripts/game.gd").get_script_property_list().map(func(p):return str(p.name))
        ck(names.has("tnt_vfx"),"dedicated renderer present")
        if not names.has("tnt_vfx"):quit(1);return
    for world in WORLDS:await _cluster(world)
    await _natural()
    if baseline:
        var f:=FileAccess.open("user://tnt-vfx-parity.json",FileAccess.WRITE)
        f.store_string(JSON.stringify(results,"  "));f.close()
    else:
        ck(FileAccess.get_sha256(HISTORICAL_FILE)=="52b2e2d2ba693c00028ed21aacd37bb01ea590fd09d1c37852934adcf7586e12","preserve historical 0.5.18 trace")
        ck(FileAccess.get_sha256(WINDOWS_FILE)=="c4bec8cf2fa8a73030ba568230ecc2739a94162479ce485426ba34f13891276f","pinned reproducible 0.5.25 Windows controlled trace")
        var platform:=OS.get_name()
        ck(platform in ["Windows","Linux"],"pinned controlled trace exists for "+platform)
        if platform not in ["Windows","Linux"]:
            quit(1);return
        var golden_file:=WINDOWS_FILE if platform=="Windows" else HISTORICAL_FILE
        var golden=JSON.parse_string(FileAccess.get_file_as_string(golden_file))
        ck(golden is Dictionary and golden.size()==results.size(),"all five baseline worlds present")
        for key in results:
            # JSON stores integral numbers as floats in Godot; compare their
            # exact values without narrowing/truncating, and pin the digest.
            var want:Dictionary=golden.get(key,{})
            var got:Dictionary=results[key]
            var same:bool=want.size()==got.size() and want.get("sha256","")==got.sha256
            for field in ["ticks","tnt","blocks","real_contacts"]:
                same=same and want.has(field) and float(want[field])==float(got[field])
            ck(same,"exact 0.5.25 "+platform+" x1 controlled trace for "+key)
    print("PARITY: ",JSON.stringify(results))
    print("TNT parity ",checks-failures,"/",checks)
    quit(1 if failures else 0)
