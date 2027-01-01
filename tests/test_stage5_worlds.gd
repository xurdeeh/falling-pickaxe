extends SceneTree
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var scena=load("res://game.tscn").instantiate();scena.start_in_menu=false
    check(scena.get("progression")!=null or scena.get("progress_path")!=null,"game exposes progression integration")
    if not scena.get("progress_path") is String:scena.free();quit(1);return
    scena.progress_path=""

    root.add_child(scena);await physics_frame
    check(scena.TERRAIN_ART.size()==57 and scena.TERRAIN_ART.slice(45,53)==["temple_stone","temple_brick","sun_ore","moss_stone","tide_crystal","abyss_stone","rune","gilded_brick"] and scena.HARDNESS.size()==57 and scena.REWARD.size()==57 and scena.VARIANT_COUNTS.size()==57,"45 stable material definitions followed by eight Temple rows in all tables")
    check(scena.active_world=="ordinary" and scena.section==0 and scena.max_durability==400,"initial approved world/tool")
    scena.progression._state.seed_salt="53b01a5edb625f4931c348e0cf09d341"
    scena.reset_run();await physics_frame
    var first:Dictionary=scena.tiles.duplicate()
    var first_fingerprint:String=scena.layout.fingerprint()
    check(scena.START.y==80 and scena.pick.position==scena.START and scena.depth_m()==0,"true upper free surface")
    check(first.keys().all(func(c):return c.y>=scena.layout.surface_heights[c.x]) and first.size()>128 and scena.loaded_chunks.size()<=8,"actual bounded contiguous populated window")
    for i in range(4):
        scena.reset_run();await physics_frame
        check(scena.tiles==first and scena.layout.fingerprint()==first_fingerprint,"READY never rerolls on reopening "+str(i))
    var Layout=load("res://scripts/run_layout.gd")
    for world in ["fire","void"]:
        var presence:Dictionary={}
        var layout=Layout.new(Layout.attempt_seed("53b01a5edb625f4931c348e0cf09d341",1,world),world)
        for chunk in range(4):
            for id in layout.chunk(chunk):presence[id]=true
        var mats:Array=[16,17,18,19,20,21,22,26,27,28,29,30,31,32,33] if world=="fire" else [23,24,25,scena.OBSIDIAN,34,35,36,37,38,39,40,1,21,41,42]
        check(mats.all(func(m):return presence.has(m)),"all new world strata represented "+world)
    check(scena._impact_kind(16)=="stone" and scena._impact_kind(17)=="hard" and scena._impact_kind(18)=="hard" and scena._impact_kind(19)=="dirt" and scena._impact_kind(20)=="ore" and scena._impact_kind(21)=="ore" and scena._impact_kind(22)=="ore" and scena._impact_kind(23)=="hard" and scena._impact_kind(24)=="hard" and scena._impact_kind(25)=="ore","new material families reuse approved sounds")
    if scena.TERRAIN_ART.size()==57:
        var kinds:Array=["stone","hard","hard","dirt","dirt","dirt","ore","stone","hard","hard","dirt","dirt","hard","amethyst","stone","hard","hard"]
        for k in kinds.size():check(scena._impact_kind(26+k)==kinds[k],"new late-world material sound "+str(26+k))
    for world in ["ordinary","fire","void"]:
        var expected:int=20 if world=="fire" else (19 if world=="void" else 18)
        var fingerprints:Dictionary={}
        for attempt in range(1,5):
            var layout=Layout.new(Layout.attempt_seed("53b01a5edb625f4931c348e0cf09d341",attempt,world),world)
            var types:Dictionary={}
            for index in range(-1,4):
                for id in layout.chunk(index):
                    if id>=0:types[id]=true
            check(types.size()==expected,"parity exact %s attempt %d: %d"%[world,attempt,types.size()])
            var fp:String=layout.fingerprint();check(not fingerprints.has(fp),"new seed distinct "+world);fingerprints[fp]=true
    # Same actual real contact path as canonical. No fixture grants inventory.
    scena.drop()
    for i in range(36000):
        if scena.mode==scena.ENDED:break
        await physics_frame
    check(scena.mode==scena.ENDED and (not scena.ended_at_floor and scena.durability==0),"starter normal terminal run")
    var state:Dictionary=scena.progression.snapshot()
    var loot:Dictionary=scena.progression.latest_loot
    check(loot.values().reduce(func(a,b):return a+b,0)+scena.special_removed==scena.destroyed_count and not loot.has("tnt") and state.completed_runs.ordinary==1,"physical removed tiles exactly credited")
    check(loot.get("stone",0)>=25 and loot.get("iron_ore",0)>=1,"starter accessible core resources")
    scena._finish(false)
    check(scena.progression.snapshot()==state,"duplicate finish idempotent on real game")
    scena.reset_run();await physics_frame
    check(scena.mode==scena.READY and scena.section==1 and scena.max_durability==400 and scena.durability==400 and scena.layout.fingerprint()!=first_fingerprint,"next distinct seed and full HP")
    scena.drop()
    var tnt_cell:=Vector2i(-1,-1)
    for c in scena.tiles:
        if scena.tiles[c]==scena.TNT:tnt_cell=c;break
    var n:int=scena.break_cluster(tnt_cell)
    check(n>1 and scena.progression.get_run_loot().values().reduce(func(a,b):return a+b,0)+scena.special_removed==n,"each TNT cluster erased cell tallied")
    check(scena.break_cluster(tnt_cell)==0,"duplicate TNT no credit")
    scena.reset_run();await physics_frame
    var after_abort:Dictionary=scena.progression.snapshot()
    check(after_abort.resources==state.resources and after_abort.completed_runs==state.completed_runs and after_abort.last_run_id==state.last_run_id and after_abort.attempt_serial==state.attempt_serial+1,"abandoned run consumes seed but TNT not banked")
    scena.sfx.stop_all();scena.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage5 worlds: %d / %d checks passed"%[checks-failures.size(),checks]);quit(0 if failures.is_empty() else 1)
