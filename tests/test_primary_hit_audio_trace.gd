extends SceneTree
# Test-only observer. Empty paths keep both profile and preferences in memory.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
class TraceGame extends "res://scripts/game.gd":
    var direct:=false
    var extra:=false
    var strikes:=0
    var muted:=0
    var physical_effects:={}
    var direct_logs:Array=[]
    var impact_tick:=-1
    var missed_contacts:={}
    var contact_seen:={}
    func _apply_block_strike(c:Vector2i,p:int,b:float,s:int=-1)->bool:
        var old:=block_hp_remaining(c)
        var plays:int=sfx.play_count;var k:=int(tiles[c]);var had_damage:=block_damage.damaged.has(c)
        var before_n:=sfx.log_entries.size() as int
        direct=true;impact_tick=Engine.get_physics_frames()
        var broke:=super._apply_block_strike(c,p,b,s)
        direct=false;impact_tick=-1
        if broke or not tiles.has(c) or block_hp_remaining(c)<old:
            strikes+=1
            var events:Array=sfx.log_entries.slice(before_n)
            var found:=false
            for e in events:
                if e.role=="direct" and e.ok:found=true
            if not found:muted+=1
            direct_logs.append([mining_tick,k,had_damage,broke,sfx.play_count-plays,found,events])
            if EnergyBuffs.is_energy(k):physical_effects[k]=int(physical_effects.get(k,0))+1
        return broke
    func _ability_damage(c:Vector2i,p:int)->bool:
        extra=true
        var result:=super._ability_damage(c,p)
        extra=false
        return result
    func _cue_cooldown_contact(entered:Array,motion:Dictionary)->void:
        var grp:=""
        var ds=PhysicsServer2D.body_get_direct_state(pick.get_rid())
        var best:=-1.
        if ds and mode==FALLING and not manual_paused:
            for c:Vector2i in entered:
                if not motion.has(c) or not tiles.has(c) or not colliders.has(c) or is_run_buff(int(tiles[c])) or tiles[c]==TNT:continue
                for i in ds.get_contact_count():
                    if ds.get_contact_collider_object(i)!=colliders[c]:continue
                    var n:=ds.get_contact_local_normal(i)
                    var pre:Vector2=motion[c][0];var post:Vector2=motion[c][1]
                    var v:float=-pre.dot(n)
                    if n.length_squared()>.9 and v>=80 and (post-pre).length()>=50 and v>best:
                        best=v;grp=_impact_kind(int(tiles[c]))
        var plays:int=sfx.contact_play_count
        super._cue_cooldown_contact(entered,motion)
        if grp!="":
            contact_seen[grp]=int(contact_seen.get(grp,0))+1
            if sfx.contact_play_count==plays:missed_contacts[grp]=int(missed_contacts.get(grp,0))+1
class TraceSfx extends "res://scripts/sound_director.gd":
    var log_entries:Array=[]
    func _dispatch(group:String,phase:String,key:String,rank:int,strength:int=-1,physical:bool=false)->bool:
        var g=get_parent()
        var gap:=clock-last_impact
        var cap:=active_voices()
        var frame:=Engine.get_physics_frames();var start_us:=Time.get_ticks_usec()
        var ok:=super._dispatch(group,phase,key,rank,strength,physical)
        log_entries.append({"role":"aux" if g.extra else ("direct" if g.direct and phase!="special" else "other"),"frame":frame,"offset":frame-g.impact_tick,"cpu_us":Time.get_ticks_usec()-start_us,"phase":phase,"key":key,"ok":ok,"cap":cap,"gap_ms":roundi(gap*1000),"gain":voices[last_slot].volume_db if ok and last_slot>=0 else 0.})
        return ok
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    var limited:=args.has("--short")
    var rows:Array=[]
    var misses:=0
    for world:String in ["ordinary","fire","void","temple","endless"]:
        for speed:int in ([0,2] if not limited else [2]):
            var g:=TraceGame.new();g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
            var old:Node=g.sfx;g.remove_child(old);old.free();g.sfx=TraceSfx.new();g.add_child(g.sfx);g._apply_feedback_preferences()
            var d:Dictionary=F.historical_all(g.progression)
            for id:String in d.tools:
                if id!="legendary":d.tools[id].durability_rank=6;d.tools[id].efficiency_rank=6;d.tools[id].mastery_rank=6
            for id in g.progression.Artifacts.ITEMS:
                var a:Dictionary=g.progression.Artifacts.ITEMS[id];d.collection.seen[a.block]=true;d.collection.artifacts[id]={"attempts":1,"depth":a.min}
            d.collection.blocks=100;d.worlds.temple=true;d.seed_salt=("hit-audio-"+world).sha256_text().substr(0,32)
            for id in g.progression.Defs.TOOLS.legendary.recipe:d.resources[id]=g.progression.Defs.TOOLS.legendary.recipe[id]
            g.progression._state=d;assert(g.progression.craft("legendary"),g.progression.last_error)
            assert(g.progression.equip("copper" if world=="ordinary" else "legendary"));assert(g.progression.select_world("temple" if world=="endless" else world))
            g.reset_run();assert(g.menu_endless() if world=="endless" else g.menu_play());g.drop();g.speed_index=speed;g.sync_run_speed()
            for i in (2600 if limited else 6500):
                if g.mode!=g.FALLING:break
                if g.ability.ready():g.activate_ability()
                await physics_frame
            var lost:Array=g.direct_logs.filter(func(e):return not e[5])
            var offset_max:int=0
            for e in g.sfx.log_entries:
                if e.role=="direct" and e.ok:offset_max=maxi(offset_max,e.offset)
            var row:Dictionary={"world":world,"speed":g.RUN_SPEEDS[speed],"accepted":g.strikes,"muted":g.muted,"max_dispatch_ticks":offset_max,"optional":g.sfx.contact_play_count,"physical_bonus":g.physical_effects,"new_impacts":g.contact_seen,"silent_new":g.missed_contacts,"examples":lost.slice(0,2)}
            print("AUDIO_TRACE ",JSON.stringify(row));rows.append({"summary":row,"hits":g.direct_logs});misses+=g.muted
            g.sfx.stop_all();g.queue_free();await process_frame
    if not preload("res://tests/artifact_writer.gd").write_json("res://artifacts/hit-audio-trace.json",rows):
        push_error("Could not save primary hit trace");misses+=1
    await process_frame;OS.delay_msec(80);await process_frame
    quit(1 if misses>0 else 0)
