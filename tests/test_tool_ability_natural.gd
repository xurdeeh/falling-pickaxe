extends "res://tests/test_buff_rhythm_pairs.gd"
# Run with -- MODE TOOL [SEED]. Baseline works on the previous build.
# Real fixed-tick physics only; no injected contacts, drops, heals, charge or targets.
class SeededGame:
    extends "res://scripts/game.gd"
    var pair_seed:String
    func _create_progression()->RefCounted:
        var p=Progression.new("")
        # Seed the INITIAL READY geometry too; free body RIDs influence the
        # broadphase when that preview is replaced. Fixing only the run seed
        # leaves incidental, random startup geometry in paired native tests.
        p._state.seed_salt=pair_seed.sha256_text().substr(0,32)
        return p
const WORLDS:={"wood":"ordinary","stone":"ordinary","copper":"ordinary","iron":"ordinary","gold":"ordinary","diamond":"ordinary","netherite":"fire","fire":"fire","void":"void","legendary":"temple"}
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()<2 or args[0] not in ["baseline","passive","active"] or not WORLDS.has(args[1]):quit(2);return
    var which:String=args[0];var tool:String=args[1]
    var seed:String=args[2] if args.size()>2 else "ability-natural-A"
    var g=SeededGame.new();g.pair_seed=seed
    g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
    prepare(g,WORLDS[tool],tool,seed)
    g.drop()
    var ticks:=0;var uses:=0;var first_ready:=-1;var charged_peak:=0;var no_target:=0
    var active_ticks:=0
    var first_cap:int=g.max_durability
    var token:int=g.run_token
    var fingerprint:String=g.layout.fingerprint()
    # SHA-256 of cell/power/depth/physical health every accepted contact. Trace also
    # covers pose, RNG, camera and the physical loot ledger at natural settlement.
    var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
    var prev_contact:int=g.contact_count
    while g.mode==g.FALLING and ticks<60000:
        await physics_frame;ticks+=1
        if g.contact_count!=prev_contact:
            prev_contact=g.contact_count
            digest.update(var_to_bytes([ticks,g.last_hit_cell,g.last_hit_power,g._health_units(),g.destroyed_count,g.row_offset,g.pick.position,g.pick.linear_velocity,g.pick.rotation,g.rng.state,g.camera_y]))
        if which=="baseline" or g.mode!=g.FALLING:continue
        var info:Dictionary=g.ability_status()
        charged_peak=maxi(charged_peak,info.charge)
        if info.active:active_ticks+=1
        if info.ready:
            if first_ready<0:first_ready=ticks
            if which=="active":
                if info.usable and g.activate_ability():uses+=1
                elif not info.usable:no_target+=1
    var result:Dictionary=g.result_summary()
    var report:={"mode":which,"tool":tool,"world":WORLDS[tool],"seed":seed,"finger":fingerprint,"ticks":ticks,
        "uses":uses,"first_ready":first_ready,"peak_charge":charged_peak,"no_target_ticks":no_target,"effect_ticks":active_ticks,
        "start_hp":first_cap,"hits":g.contact_count,"depth":g.depth_m(),"physical":g.destroyed_count,
        "final_saved":result.get("saved",false),"earned":result.get("earned",{}),"trace":digest.finish().hex_encode(),
        "max_chunks":g.peak_chunks,"missing_normals":g.partial_missing_normals,"token":token}
    var ok:bool=g.mode==g.ENDED and result.get("saved",false) and (which!="active" or first_ready<0 or no_target>0 or uses>0)
    print("ABILITY_PAIR ",JSON.stringify(report))
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame;OS.delay_msec(350);await process_frame
    quit(0 if ok else 1)
