extends SceneTree
# Generator, wear, navigation and native gameplay. Test-only, excluded from export.
const L=preload("res://scripts/run_layout.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:
        failures+=1
        if failures<=18:printerr("FAIL: ",msg)
func _initialize()->void:_run.call_deferred()
func family(k:int)->int:
    if k>=45:return 3
    if k in [23,24,25,34,35,36,37,38,39,40,41,42]:return 2
    if k in [16,17,18,19,20,21,22,26,27,28,29,30,31,32,33]:return 1
    return 0
func _legacy_geometry()->void:
    # Computed in isolation from the unmodified 0.5.17 archive. Compare actual
    # bytes, not just quota properties: surface, special overlays and deep tail.
    var expected:={"ordinary":"76144dc5ddd9f0af4d388843d123eb56039daab8d51d038d46ba8c782dd47562",
        "fire":"068b1888fce6570ab61068e0e47d53764945faa24d6ea9cdcbcd25296c29aa31",
        "void":"33290192619d911eadf31d81181448fb170e343664d09f06e71cfa50b2035b7c",
        "temple":"bc40be7fd4e3fcc1bbe520101ca7d3308ece7fa608a47143572273dd7c900296"}
    for world:String in expected:
        var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
        for n in 12:
            var l=L.new(L.attempt_seed("stage-5-regression",n,world),world)
            h.update(l.surface.to_byte_array())
            for index in [-1,0,1,2,7,5000+n]:h.update(l.chunk(index).to_byte_array())
        check(h.finish().hex_encode()==expected[world],"0.5.17 golden geometry: "+world)
func _run()->void:
    _legacy_geometry()
    var fingerprints:={}
    for n in 32:
        var seed:String=L.attempt_seed("bottomless",n,"endless")
        var gen=L.new(seed,"endless")
        var twin=L.new(seed,"endless")
        var fp:String=gen.fingerprint()
        check(not fingerprints.has(fp),"new playable fingerprint")
        fingerprints[fp]=true
        var prefix:PackedInt32Array=gen.chunk(-1)
        var safe_surface:=true
        for y in range(L.chunk_start(-1),L.SURFACE_ROW):
            for x in L.COLS:
                var k:=prefix[(y-L.chunk_start(-1))*L.COLS+x]
                safe_surface=safe_surface and ((k==L.AIR)==(y<gen.surface[x])) and (k==L.AIR or (k!=L.GRASS and k!=L.TNT and L.HP[k]<=10))
        check(safe_surface,"clear safe cave surface")
        for idx in [0,1,2,7,17,255,100000+n]:
            var base:PackedInt32Array=gen.base_chunk(idx)
            var cells:PackedInt32Array=gen.chunk(idx)
            check(base.size()==128 and cells==twin.chunk(idx),"deterministic bounded chunk")
            var groups:=[0,0,0,0];var playable:=[0,0,0,0]
            var counts:={};var same_neighbors:=0;var safe:=true
            for y in 16:
                var soft:=0
                for x in 8:
                    var slot:=y*8+x
                    var mat:=base[slot];var f:=family(mat)
                    groups[f]+=1;counts[mat]=int(counts.get(mat,0))+1
                    if x>=2 and x<=5:
                        if L.HP[cells[slot]]<=10:soft+=1
                        if cells[slot] not in [5,43,44]:playable[family(cells[slot])]+=1
                    if x>0 and family(base[slot-1])==f:same_neighbors+=1
                    if y>0 and family(base[slot-8])==f:same_neighbors+=1
                    if mat!=cells[slot]:
                        safe=safe and mat in gen.replacement_materials() and cells[slot] in [5,43,44]
                safe=safe and soft>=2
            check(groups==[32,32,32,32] and playable.min()>0,"all four worlds in each tunnel and chunk, equal pre-overlay area")
            check(same_neighbors>=178,"layered geology, not noisy multicolor confetti")
            check(counts==gen.quota(idx) and safe,"exact quotas, overlays only common, two soft central cells per row")
    if failures>0:
        print("Bottomless mechanics (generator) ",checks-failures,"/",checks)
        quit(1);return
    await _runtime()
    print("Bottomless mechanics ",checks-failures,"/",checks)
    quit(1 if failures else 0)

func _runtime()->void:
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    var p=g.progression
    check(g.has_method("menu_endless"),"dedicated menu action")
    if not g.has_method("menu_endless"):
        g.queue_free();await process_frame;return
    check(not g.menu_endless() and g.menu_open and g.active_world=="ordinary","gate rejects new profile")
    var data:Dictionary=F.historical_all(p)
    data.seed_salt="0123456789abcdef0123456789abcdef"
    for id in p.Artifacts.ITEMS:
        var art:Dictionary=p.Artifacts.ITEMS[id]
        data.collection.seen[art.block]=true
        data.collection.artifacts[id]={"attempts":1,"depth":art.min}
    data.collection.blocks=100
    data.worlds.temple=true
    data.tools.void.durability_rank=6;data.tools.void.efficiency_rank=6;data.tools.void.mastery_rank=6
    for id in p.Defs.TOOLS.legendary.recipe:data.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
    p._state=data
    check(p.craft("legendary") and p.equip("legendary") and p.select_world("temple"),"legitimate prerequisite crafted")
    g.reset_run()
    check(g.menu_endless() and not g.menu_open and g.active_world=="endless" and g.depth_m()==0 and g.layout.world=="endless","ready surface in special mode")
    check(p.snapshot().selected_world=="temple","special mode doesn't overwrite selected normal world")
    g.run_resistance=9
    for d in [0,63,64,127,128,191,192,255,256,319,320,321,100000]:
        g.deepest_y=(L.SURFACE_ROW+d)*g.CELL
        var expected:int=100+mini(5,d/64)*6
        var sum:=0
        # Exact pay even split across 1-unit strikes and a changing threshold.
        for i in 100:sum+=g._net_wear(100)
        check(sum==91*expected,"wear at "+str(d)+": "+str(sum))
    # Carry basis points across a depth boundary for tiny fractional hits.
    g.wear_percent_remainder=0
    var exact:=0;var actual:=0
    for d in [0,64,127,128,191,192,319,320,500]:
        g.deepest_y=(L.SURFACE_ROW+d)*g.CELL
        for raw in [1,2,17,349,761,33]:
            exact+=raw*91*(100+mini(5,d/64)*6)
            actual+=g._net_wear(raw)
    check(actual==exact/10000 and g.wear_percent_remainder==exact%10000,"no rounding loss on variable-rate fractional strikes")
    g.deepest_y=g.START.y
    check(g.open_main_menu() and g.active_world=="temple" and g.menu_open,"ready back restores selection")
    check(g.menu_play() and g.active_world=="temple","regular Play still launches selected world")
    g.run_resistance=9;g.deepest_y=(L.SURFACE_ROW+999)*g.CELL
    check(g._net_wear(10000)==9100,"deep regular mine unchanged")
    check(g.open_main_menu() and g.menu_endless(),"second special ready")
    var preview_seed:String=g.layout_seed
    g.drop()
    check(g.mode==g.FALLING and g.active_world=="endless" and p.active() and g.layout_seed==preview_seed,"real special attempt reserved")
    var tile:Vector2i;var key:=""
    for c:Vector2i in g.tiles:
        var k:int=g.tiles[c]
        if k not in [5,43,44,51]:
            tile=c;key=g.TERRAIN_ART[k];break
    check(not key.is_empty() and g.break_cluster(tile)==1 and p.get_run_loot().get(key)==1,"one block grants one ordinary resource")
    g.deepest_y=(L.SURFACE_ROW+161)*g.CELL
    g._finish(false,"manual")
    var result:Dictionary=g.result_summary()
    check(result.get("world")=="endless" and result.get("depth")==161 and result.get("earned",{}).get(key)==1,"settlement and exact loot")
    check(p.snapshot().best_depth.endless==161 and p.snapshot().best_depth.temple==data.best_depth.temple and not p.pending_save(),"record independent")
    g.press_action()
    check(g.mode==g.READY and g.active_world=="endless" and g.layout_seed!=preview_seed and g.depth_m()==0,"restart retains mode but fresh surface")
    g.drop()
    check(g.run_best_m==161,"repeat uses endless best")
    g._finish(false,"manual")
    check(g.open_main_menu() and g.active_world=="temple" and p.snapshot().selected_world=="temple","result back restores previous world")
    check(g.menu_endless(),"fresh natural attempt")
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    var initial:Dictionary=p.snapshot()
    g.drop()
    # Real unassisted 60 Hz simulation, no forced depth/hits for this attempt.
    while g.mode==g.FALLING and g.active_run_seconds<600:await physics_frame
    var completed:Dictionary=g.result_summary()
    var credited:=0
    var exact_loot:=true
    for id in initial.resources:
        var gained:int=int(completed.get("earned",{}).get(id,0))
        credited+=gained
        exact_loot=exact_loot and int(p.snapshot().resources[id])-int(initial.resources[id])==gained
    check(g.mode==g.ENDED and completed.get("saved",false) and completed.get("finish_reason")=="natural","actual finite-durability run reached natural result")
    check(completed.get("world")=="endless" and g.depth_m()>0 and g.peak_chunks<=8 and credited>0 and credited==g.destroyed_count-g.special_removed and exact_loot,"real streamed run and exact no-multiplier ledger")
    print("Natural bottomless: m=",g.depth_m()," seconds=",g.active_run_seconds," blocks=",credited," peak_chunks=",g.peak_chunks)
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
