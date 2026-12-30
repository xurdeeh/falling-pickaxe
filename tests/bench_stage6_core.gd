extends SceneTree
# Diagnostic only: true generator and StaticBody2D/RigidBody2D paths at fixed 60 Hz.
# Timing excludes test validation/hash work. No writes to any game profile.
const L=preload("res://scripts/run_layout.gd")
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
class TimedGame extends "res://scripts/game.gd":
    # Pin the *first* preview before _ready creates any body: a random
    # warm-up topology otherwise changes PhysicsServer insertion history
    # and makes late multi-contact paths incomparable in long ABBA tests.
    func _create_progression()->RefCounted:
        var p:=Progression.new("")
        p._migration_salt="0123456789abcdef0123456789abcdef"
        p._state=p._defaults()
        return p
    var chunks_us:Array[int]=[]
    var make_body_us:int=0
    var sync_us:Array[int]=[]
    var contact_us:Array[int]=[]
    func _make_tile_body(c:Vector2i,k:int)->StaticBody2D:
        var t:=Time.get_ticks_usec()
        var b:=super._make_tile_body(c,k)
        make_body_us+=Time.get_ticks_usec()-t
        return b
    func _load_chunk(index:int)->void:
        var t:=Time.get_ticks_usec()
        super._load_chunk(index)
        chunks_us.append(Time.get_ticks_usec()-t)
    func _sync_window()->void:
        var t:=Time.get_ticks_usec()
        super._sync_window()
        sync_us.append(Time.get_ticks_usec()-t)
    func _resolve_contacts()->void:
        var t:=Time.get_ticks_usec()
        super._resolve_contacts()
        contact_us.append(Time.get_ticks_usec()-t)
func dist(v:Array[int])->Dictionary:
    if v.is_empty():return {}
    var s=v.duplicate();s.sort()
    var total:int=0
    for us:int in s:total+=us
    return {"n":s.size(),"p50_us":s[(s.size()-1)/2],"p95_us":s[ceili(s.size()*.95)-1],"p99_us":s[ceili(s.size()*.99)-1],"max_us":s[-1],"total_us":total}
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var g:=TimedGame.new()
    g.progress_path="";g.feedback_path="";g.start_in_menu=false
    root.add_child(g)
    await physics_frame
    var args:=OS.get_cmdline_user_args()
    var generator:=not "--game-only" in args
    var game_bench:=not "--generator-only" in args
    var obj:Dictionary={}
    if generator:
        var perf:Array[int]=[]
        var hashes:={}
        for w in ["ordinary","fire","void"]:
            var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
            for s in 12:
                var layout=L.new(L.attempt_seed("stage6-core-benchmark",s,w),w)
                for i:int in [-1,0,1,2,3,4,5,6,9,80,624,58593]:
                    var t:=Time.get_ticks_usec()
                    var a:PackedInt32Array=layout.chunk(i)
                    var dt:=Time.get_ticks_usec()-t
                    if s>=2 and i>=0:perf.append(dt)
                    h.update(a.to_byte_array())
            hashes[w]=h.finish().hex_encode()
        obj.generator=dist(perf);obj.layout_hashes=hashes
    if game_bench:
        var all:Array=[]
        for w in ["ordinary","fire","void"]:
            g.progression._state=Fixtures.historical_all(g.progression)
            g.progression._state.seed_salt="0123456789abcdef0123456789abcdef"
            g.progression._state.selected_world=w
            g.progression._state.selected_tool="wood" if w=="ordinary" else w
            g.progression._state.attempt_serial={"ordinary":12,"fire":13,"void":14}[w]
            g.reset_run();await physics_frame
            g.chunks_us.clear();g.sync_us.clear();g.contact_us.clear();g.make_body_us=0
            var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
            var peak_nodes:=0;var peak_bytes:=0;var max_bodies:=0
            var steps:=0;var walls:Array[int]=[]
            var prev:=Time.get_ticks_usec()
            g.drop()
            if g.mode!=g.FALLING: push_error("fixture failed to start "+w);quit(2);return
            var untrimmed:bool="--full-fall" in args
            while g.mode==g.FALLING and (untrimmed or steps<3600) and steps<36000:
                await physics_frame
                var now:=Time.get_ticks_usec()
                if steps>=60:walls.append(now-prev)
                prev=now
                if steps%30==0:
                    peak_nodes=maxi(peak_nodes,get_node_count());peak_bytes=maxi(peak_bytes,OS.get_static_memory_usage());max_bodies=maxi(max_bodies,g.colliders.size())
                    var packed:=PackedFloat64Array([g.pick.position.x,g.pick.position.y,g.pick.rotation,g.pick.linear_velocity.x,g.pick.linear_velocity.y,g.pick.angular_velocity,g.durability,g.wear_remainder,g.depth_m(),g.contact_count,g.destroyed_count,g.row_offset])
                    h.update(packed.to_byte_array())
                steps+=1
            var rec={"world":w,"max_nodes":peak_nodes,"peak_observed_engine_bytes":peak_bytes,"peak_tile_bodies":max_bodies,"physics_count":steps,"contacts":g.contact_count,"destroyed":g.destroyed_count,"depth":g.depth_m(),"mode":g.mode,"chunks_peak":g.peak_chunks,"chunks":dist(g.chunks_us),"make_bodies_total_us":g.make_body_us,"sync_window":dist(g.sync_us),"resolve":dist(g.contact_us),"wall_fixed_step":dist(walls),"trace_digest":h.finish().hex_encode(),"loot":g.progression.latest_loot if g.mode==g.ENDED else g.progression.get_run_loot()}
            all.append(rec)
        obj.game=all
    print("STAGE6_CORE ",JSON.stringify(obj))
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    quit(0)
