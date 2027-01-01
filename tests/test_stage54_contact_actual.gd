extends SceneTree
const G=preload("res://tests/stage54_contact_observer.gd")
var checks:=0;var passed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if ok:passed+=1
    else:push_error(label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=G.new();g.start_in_menu=false;g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    # Probe the exact dispatch role. v3 may encounter Growth/Rage, so raw
    # play_count includes intentionally quiet or audible collateral hits.
    var old:Node=g.sfx;g.remove_child(old);old.free();g.sfx=G.TracedSound.new();g.add_child(g.sfx);g._apply_feedback_preferences()
    g.demo_delay=-1;g.progression._state.seed_salt="sound-sync-2".sha256_text().substr(0,32);g.reset_run();g.drop()
    # Sample the same deterministic natural mine through depletion; early 32m
    # bands may contain no qualifying strong contact within the first 1000 ticks.
    for i in range(36000):
        if g.mode==g.ENDED:break
        await physics_frame
    ck(g.expected.size()>0,"actual natural run contains meaningful real material cooldown entries")
    var want:Array=[];var got:Array=[]
    for e in g.expected:want.append([e.tick,e.group])
    for e in g.actual:got.append([e.tick,e.group])
    ck(got==want,"optional sounds exist exactly on selected real strong contact events, expected %s got %s"%[str(want),str(got)])
    ck(g.violations.is_empty(),"cooldown cue cannot alter damage, particles, haptics, velocity, loot, RNG or primary audio")
    var primary_ok:=true
    for e in g.accepted:
        # Exactly one accepted direct dispatch on the actual physics tick,
        # regardless of optional collateral or the separate terminal snap.
        var direct:Array=e[11]
        if direct.size()!=1 or not bool(direct[0][0]) or int(direct[0][1])!=0:primary_ok=false
    ck(g.mode==g.ENDED and g.durability==0 and g.sfx.requests.get("break",0)==1,"full natural fall ends with exactly one pick snap")
    ck(primary_ok and g.unexpected_rate_drops==0 and g.deliberate_secondary_drops==g.sfx.rate_dropped and g.sfx.max_active<=4,
        "every accepted primary plays once on the same tick; only secondary material may be rate-suppressed")
    print("Direct dispatch rows=",g.accepted.size()," intentional secondary suppressions=",g.deliberate_secondary_drops,
        " primary/special suppressions=",g.unexpected_rate_drops)
    var doc:Dictionary={"seed":g.layout_seed,"expected":g.expected,"actual":g.actual,"frames":g.frames,"accepted":g.accepted,"violations":g.violations}
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/stage54-contact-actual.json",doc):ck(false,"write actual contact report")
    print("actual real contact trace ",g.expected.size()," expected, ",g.actual.size()," played; ",g.accepted.size()," originals")
    # Falsify a stale/forged collision cue: existing far collider is real
    # but not touching the pick. Only matching PhysicsServer contacts count.
    g.reset_run();await physics_frame;g.drop();await physics_frame
    ck(g.mode==g.FALLING and g.progression.active(),"negative controls operate during an active physical run")
    var far:=Vector2i(-1,-1)
    for c:Vector2i in g.tiles:
        if g._impact_kind(int(g.tiles[c])) in ["stone","hard"] and g.cell_to_local(c).distance_to(g.pick.position)>240:
            far=c;break
    ck(g.tiles.has(far),"actual remote stone exists for negative control")
    g.sfx.reset();g.sfx.request_hit("hard");g.sfx.advance(.083)
    g.last_contact_candidate_tick=-10000;g.next_strike_tick=g.mining_tick+3
    g._cue_cooldown_contact([far],{far:[Vector2(0,200),Vector2(0,-50),g.sfx.contact_epoch]})
    ck(g.sfx.contact_play_count==0,"forged remote new entry has no actual matching live normal, silent")
    var before_epoch:int=g.sfx.contact_epoch;g.sfx.stop_all()
    ck(g.sfx.contact_epoch==before_epoch+1,"actual game stop invalidates old motion entries")
    g.sfx.request_hit("hard");g.sfx.advance(.083)
    g._cue_cooldown_contact([far],{far:[Vector2(0,200),Vector2(0,-50),before_epoch]})
    ck(g.sfx.contact_play_count==0,"stale epoch cannot dispatch an old entry after stop/re-enable")

    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("E actual contact: %d/%d"%[passed,checks]);quit(0 if passed==checks else 1)
