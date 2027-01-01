extends SceneTree
# Actual scene contract; no persistent user profile.
const EXPECTED_HP=[6,8,9,7,4,1,6,10,8,8,11,12,6,4,4,16,5,8,9,4,7,5,14,9,8,13,6,9,9,4,5,5,4,7,10,9,3,4,17,3,6,20,18]
var checks:=0
var bad:=0
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:bad+=1;print("FAIL ",msg)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false
    g.progress_path=""
    root.add_child(g)
    await physics_frame
    check(g.has_method("block_hp_remaining") and g.has_method("block_crack_stage") and g.has_method("_apply_block_strike"),"approved incremental mining API")
    if bad==0:
        check(g.BLOCK_HP.slice(0,43)==EXPECTED_HP and g.BLOCK_HP.slice(43,45)==[1,1] and g.BLOCK_HP.slice(45,53)==[9,10,12,6,15,12,8,11] and g.BLOCK_HP.size()==g.TERRAIN_ART.size(),"43 original HP entries, two original HP1 specials and eight approved Temple entries")
        var cell:=find_cell(g,g.GOLD)
        check(g.tiles[cell]==g.GOLD and g.block_hp_remaining(cell)==9 and g.block_crack_stage(cell)==-1,"gold intact initially")
        g.drop()
        var token:int=g.run_token
        var starting_hp:int=g.durability
        var loot_before:Dictionary=g.progression.get_run_loot()
        var damage:=2
        g._apply_block_strike(cell,damage,5)
        check(g.tiles.has(cell) and g.block_hp_remaining(cell)==7 and g.block_crack_stage(cell)==2,"ordinary strike retains tile and exact visible stage")
        check(g.progression.get_run_loot()==loot_before and g.destroyed_count==0 and g.durability==399 and g.wear_remainder==111,"partial damage no reward and proportional whole/fractional budget")
        var untouched:=find_cell(g,g.STONE)
        check(g.block_hp_remaining(untouched)==g.BLOCK_HP[g.tiles[untouched]] and g.block_crack_stage(untouched)==-1,"independent other block intact")
        g._apply_block_strike(cell,3,12)
        check(g.block_hp_remaining(cell)==4 and g.block_crack_stage(cell)==5,"strong strike with immutable first-hit wear budget")
        g._apply_block_strike(cell,2,12)
        check(g.tiles.has(cell) and g.block_hp_remaining(cell)==2 and g.block_crack_stage(cell)==7,"third hit retains crack progress")
        var destroyed:bool=g._apply_block_strike(cell,2,12)
        check(destroyed and not g.tiles.has(cell) and g.block_hp_remaining(cell)==0 and g.block_crack_stage(cell)==-1,"last hit removes block")
        check(g.progression.get_run_loot().get("gold_ore",0)==1 and g.destroyed_count==1 and g.durability==starting_hp-5 and g.wear_remainder==0,"exactly one resource and original total 5 wear regardless of count")
        check(not g._apply_block_strike(cell,2,5) and g.destroyed_count==1 and g.run_token==token,"removed block cannot damage/credit twice")
        g.reset_run();cell=find_cell(g,g.GOLD);check(g.block_hp_remaining(cell)==9 and g.block_crack_stage(cell)==-1 and g.wear_remainder==0,"restart clears all temporary damage")
        # Fully verify all actual material HP and the ten fraction bands,
        # not merely the one gold fixture above.
        var model=g.block_damage
        for id in range(EXPECTED_HP.size()):
            var full:int=EXPECTED_HP[id]
            for hp in range(1,full):
                var stage:int=ceili(10.0*(full-hp)/full)-1
                check(model.crack_stage(full,hp)==stage,"all nonfatal damage fractions "+str(id)+":"+str(hp))
            # Include every reachable base/strong/temporary Void power. A
            # healthy HP>=6 material must survive its first contact.
            for power in range(2,10):
                for budget in [2.0,2.5,6.5,7.0,12.5,13.0]:
                    model.clear()
                    var due:=0
                    var strikes:=0
                    var remain:=full
                    while remain>0:
                        var r:Dictionary=model.strike(Vector2i.ZERO,id,power,budget)
                        if r.is_empty():break
                        strikes+=1
                        due+=int(r.wear)
                        remain=int(r.remaining)
                    check(remain==0 and strikes==maxi(2 if full>=6 else 1,ceili(float(full)/power)) and due==roundi(budget*1000),"total exact first-contact wear for every material/power/budget "+str(id)+":"+str(power)+":"+str(budget))
                    check(model.strike(Vector2i.ZERO,id,power,budget).is_empty(),"fatal cell state cannot debit twice")
        model.clear()
        # Real exact approved mask texture cache, no modification/copy of tile face.
        var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/source/cracks_057/manifest.json"))
        var previous:=0
        check(g.crack_art.size()==10,"exact ten cached fracture masks")
        for stage in range(10):
            var tex:Texture2D=g.crack_art[stage]
            var path:="res://assets/cracks/crack_stage_%02d.png"%(stage+1)
            var image:=tex.get_image()
            var coverage:=0
            for y in range(128):
                for x in range(128):
                    if image.get_pixel(x,y).a>0:coverage+=1
            check(tex.resource_path==path and image.get_size()==Vector2i(128,128) and FileAccess.get_sha256(path)==manifest.stages[stage].sha256 and coverage>previous,"unique exact cumulative source mask "+str(stage))
            var raw:=Image.new();raw.load_png_from_buffer(FileAccess.get_file_as_bytes(path));raw.convert(Image.FORMAT_RGBA8)
            image.convert(Image.FORMAT_RGBA8)
            var pixel_exact:=true
            for y in range(128):
                for x in range(128):
                    var a:=raw.get_pixel(x,y);var b:=image.get_pixel(x,y)
                    if a.a!=b.a or (a.a>0 and a!=b):pixel_exact=false
            check(pixel_exact,"imported visible approved mask exact RGBA "+str(stage))
            previous=coverage
        # Damage partial neighbors before the old TNT effect; collateral
        # does not charge their still-unpaid wear or leave ghost cracks.
        g.reset_run();g.drop()
        var tnt:=find_cell(g,g.TNT);var neighbor:=tnt+Vector2i(1,0)
        for shift in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
            var candidate:Vector2i=tnt+shift
            if g.tiles.has(candidate) and g.BLOCK_HP[g.tiles[candidate]]>2:neighbor=candidate;break
        var old_neighbor_hp:int=g.block_hp_remaining(neighbor)
        g._apply_block_strike(neighbor,2,7)
        var charged:int=(400-g.durability)*1000+g.wear_remainder
        check(g.tiles.has(neighbor) and g.block_hp_remaining(neighbor)==old_neighbor_hp-2 and charged>0,"neighbor actually partially damaged before blast")
        var count_before:int=g.destroyed_count
        check(g._apply_block_strike(tnt,2,3),"old first-hit TNT explodes")
        check(not g.tiles.has(neighbor) and g.block_crack_stage(neighbor)==-1 and not g.block_damage.damaged.has(neighbor),"TNT clears collateral damage without ghost")
        check((400-g.durability)*1000+g.wear_remainder==charged+3000 and g.destroyed_count>count_before+1 and not g.progression.get_run_loot().has("tnt") and g.special_removed==1,"TNT collectible collateral only and primary wear")
        # A nonfatal strike at the last durability yields no invented loot.
        g.reset_run();cell=find_cell(g,g.GOLD);g.drop();g.durability=1
        check(not g._apply_block_strike(cell,2,5) and g.mode==g.ENDED and g.tiles.has(cell) and g.destroyed_count==0 and g.progression.latest_loot.is_empty(),"nonfatal exhausted tool cannot credit block")
        # Fatal strike still commits earned resource exactly once before end.
        g.reset_run();cell=find_cell(g,g.GOLD);g.drop()
        g._apply_block_strike(cell,3,6)
        g._apply_block_strike(cell,3,6)
        g.durability=1
        check(g._apply_block_strike(cell,3,6) and g.mode==g.ENDED and g.progression.latest_loot.get("gold_ore",0)==1 and g.destroyed_count==1 and not g.progression.pending_save(),"last fatal hit commits one resource before terminal save")
        # Actual physical entrypoint: observe real signals + sustained contact.
        g.reset_run();g.drop()
        for i in range(3):await physics_frame
        check(g.contact_count==0 and g.block_damage.damaged.is_empty() and g.durability==400,"airborne before any actual impact, no fake damage")
        var observed_hits:=0
        var saw_partial:=false
        var saw_repeat:=false
        var all_pulses:=true
        var seen_cells:Dictionary={}
        var last_tick:=-1000
        var checked_pause:=false
        for i in range(950):
            await physics_frame
            if g.contact_count>observed_hits:
                all_pulses=all_pulses and g.contact_count==observed_hits+1 and g.last_hit_tick-last_tick>=g.STRIKE_TICKS
                last_tick=g.last_hit_tick
                observed_hits=g.contact_count
                var at:Vector2i=g.last_hit_cell
                if g.tiles.has(at):
                    saw_partial=saw_partial or g.block_crack_stage(at)>=0
                    if seen_cells.has(at):saw_repeat=true
                    seen_cells[at]=true
                    if not checked_pause:
                        var snap:Dictionary={"damage":g.block_damage.damaged.duplicate(true),"tick":g.mining_tick,"hp":g.durability,"wear":g.wear_remainder,"stage":g.block_crack_stage(at),"chips":g.chips.duplicate(true)}
                        check(g.pause_run(),"manual pause actual partially cracked block")
                        for n in range(6):await process_frame
                        check(g.block_damage.damaged==snap.damage and g.mining_tick==snap.tick and g.durability==snap.hp and g.wear_remainder==snap.wear and g.block_crack_stage(at)==snap.stage and g.chips==snap.chips,"manual pause freezes cracks, wear, tick and FX")
                        check(not g._apply_block_strike(at,2,5),"paused actual transaction rejects damage")
                        check(g.resume_run(),"manual resume exact ongoing run")
                        g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
                        check(paused and g.manual_paused and g.mobile.resume_required,"actual cracked block foreground loss pauses")
                        for n in range(6):await process_frame
                        check(g.block_damage.damaged==snap.damage and g.mining_tick==snap.tick and g.durability==snap.hp and g.wear_remainder==snap.wear,"background freezes damage and fractional wear")
                        g.mobile.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
                        check(paused and g.manual_paused and not g.mobile.resume_required,"foreground still awaits explicit pause Continue")
                        var down:=InputEventScreenTouch.new()
                        down.index=0;down.position=g.front.pause_action_rect("continue",g.mobile.safe_area).get_center();down.pressed=true
                        g.mobile.handle_event(down,1000)
                        var up:=InputEventScreenTouch.new()
                        up.index=0;up.position=down.position;up.pressed=false
                        g.mobile.handle_event(up,1050)
                        check(not paused and not g.manual_paused and not g.mobile.resume_required and g.block_damage.damaged==snap.damage and g.mining_tick==snap.tick,"explicit foreground resume preserves same crack state")
                        checked_pause=true
            if g.mode==g.ENDED:break
        var earned:Dictionary=g.progression.get_run_loot() if g.mode==g.FALLING else g.progression.latest_loot
        check(saw_partial and saw_repeat and observed_hits>g.destroyed_count and checked_pause,"real falling, persistent crack and repeat hit, not one-hit deletion")
        check(all_pulses and observed_hits>5 and earned.values().reduce(func(a,b):return a+b,0)+g.special_removed==g.destroyed_count and not earned.has("tnt"),"actual single pulse cadence and exact material ledger")
        check(g.chips.size()<=g.MAX_CHIPS and g.sfx.max_active<=4,"partial/break particle and voice limits")
        g.reset_run();check(g.block_damage.damaged.is_empty() and g.wear_remainder==0 and g.mining_tick==0 and g.last_hit_tick==-1,"fresh run clears contact, crack and fractional states")
        # Real two-cell contact chamber in this isolated test scene. Same
        # actual collision capsules/static tiles, no fake pending injection.
        for child in g.collider_root.get_children():
            g.collider_root.remove_child(child);child.queue_free()
        g.tiles.clear();g.colliders.clear() # preserve loaded chunk identities to hold controlled chamber
        for cell2 in [Vector2i(3,12),Vector2i(4,12)]:
            g.tiles[cell2]=g.STONE
            var body=g._make_static(g.collider_root,Vector2(cell2)*g.CELL+Vector2.ONE*(g.CELL*0.5),g.tile_shape)
            body.set_meta(&"cell",cell2);g.colliders[cell2]=body
        g.pick.position=Vector2(240,12*60-19)
        g.pick.rotation=-0.28
        await physics_frame
        g.drop();g.pick.linear_velocity=Vector2(0,40);g.pick.angular_velocity=0.0
        var saw_simultaneous:=false
        var per_tick_limit:=true
        var previous_count:=0
        var prev_hit:=-1000
        for n in range(80):
            await physics_frame
            var actual:Dictionary={}
            for body in g.pick.get_colliding_bodies():
                if body.has_meta(&"cell"):actual[body.get_meta(&"cell")]=true
            if actual.size()>=2:saw_simultaneous=true
            if g.contact_count>previous_count:
                per_tick_limit=per_tick_limit and g.contact_count==previous_count+1 and g.last_hit_tick-prev_hit>=g.STRIKE_TICKS
                prev_hit=g.last_hit_tick;previous_count=g.contact_count
        check(saw_simultaneous and previous_count>0 and per_tick_limit,"actual simultaneous two-cell collision allows one accepted strike per cooldown")

    g.sfx.stop_all()
    g.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    print("Stage5.1 block durability: %d / %d checks passed"%[checks-bad,checks])
    quit(1 if bad else 0)

# Select an actual generated tile; never assume the old authored coordinates.
func find_cell(g,kind:int)->Vector2i:
    for c:Vector2i in g.tiles:
        if g.tiles[c]==kind:return c
    assert(false,"required generated material "+str(kind))
    return Vector2i(-1,-1)
