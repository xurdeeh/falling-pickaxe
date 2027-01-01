extends SceneTree
const Progression:=preload("res://scripts/progression.gd")
const Badges:=preload("res://scripts/achievements.gd")
var checks:=0
var failed:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("FAIL: ",label)

func _initialize()->void:run.call_deferred()

func legacy_earned(p:Dictionary)->int:
    var count:=0
    for b in Badges.list(p).slice(0,45):
        if b[2]>=b[3]:count+=1
    return count

func run()->void:
    var path:="user://rewards-%d.json"%Time.get_ticks_usec()
    var p:=Progression.new(path)
    var v4:=p.snapshot()
    preload("res://tests/stage54b_legacy_fixtures.gd").strip_temple(v4)
    v4.version=4;v4.collection.erase("challenges");v4.collection.erase("artifacts")
    v4.collection.seen["stone"]=true
    var migrated:=p._normalize(v4)
    check(not migrated.has("cosmetics") and migrated.collection.seen==v4.collection.seen and migrated.collection.challenges.claimed.is_empty(),"v4 migration")
    var data:=p.snapshot()
    var ids:Dictionary={}
    var secrets:=0
    for b in Badges.list(data):
        ids[b[4]]=true
        if b.size()>5:secrets+=1
    check(ids.size()==60 and secrets==10 and Badges.earned(data)==0,"60 unique badges; original secret count retained")
    var token:int=p.begin_run().token
    for id in p.get_resource_defs():
        if id not in Progression.Defs.TEMPLE_IDS:p.record_block(id,token)
    check(p.finish_run(150,false,token,"natural",60,600,100),"run")
    check(p.new_badges==legacy_earned(p.snapshot()),"old API has no fabricated advanced-event summary")
    for i in 9:
        token=p.begin_run().token
        check(p.finish_run(12,false,token),"finish")
    check(p.new_badges==1,"only the new badge")
    var before:=p.snapshot()
    before.collection.challenges={"blocks":0,"tnt":0,"gold_ore":0,"diamond_ore":0,"claimed":{},"records":{"burst":0,"variety":0,"runes":0,"crystals":0,"legacy_blocks":0,"healthy":0}}
    var migrated_before:=before.duplicate(true)
    migrated_before.unread_achievements={}
    for id:String in migrated_before.tool_records:migrated_before.tool_records[id]=0
    for v in [5,6]:
        var old:=before.duplicate(true)
        preload("res://tests/stage54b_legacy_fixtures.gd").strip_temple(old)
        old.version=v
        old.collection.erase("challenges");old.collection.erase("artifacts")
        old.cosmetics={"aura":1,"trail":3}
        if v==5:old.cosmetics.skin=3
        var file:=FileAccess.open(path,FileAccess.WRITE)
        file.store_string(JSON.stringify(old))
        file.close()
        p=Progression.new(path)
        check(not p.profile_blocked() and p.snapshot()==migrated_before,"v%d migration preserves all historically available progress; new personal records unknown"%v)
    data=p.snapshot()
    data.collection.depth=10000
    data.collection.blocks=25000
    data.collection.tnt=777
    data.last_run_id=100
    for w in data.worlds:
        data.worlds[w]=true
        data.best_depth[w]=180
    for t in data.tools.values():
        t.owned=true
        t.durability_rank=6
        t.efficiency_rank=6
        t.mastery_rank=6
    var legacy_complete:=true
    for b in Badges.list(data).slice(0,40):legacy_complete=legacy_complete and b[2]>=b[3]
    check(legacy_complete and legacy_earned(data)==42,"all original 40 goals still earned plus Echo craft/max")
    for id:String in p.get_resource_defs():data.collection.seen[id]=true
    for id:String in data.base_levels:data.base_levels[id]=10
    data.best_depth.endless=280
    check(legacy_earned(data)==45,"all 45 legacy goals still earned")

    var game=load("res://game.tscn").instantiate()
    game.progress_path=path
    game.feedback_path=""
    game.start_in_menu=true
    root.add_child(game)
    await physics_frame
    var book=game.front.collection
    book.action(game,"main_collection")
    book.action(game,"tab1")
    for i in 12:
        check(book.badge_page==i,"navigation")
        book.action(game,"next")
    check(book.badge_page==0,"wrap")
    check(not book.action(game,"rewards") and not book._hits().has("rewards"),"no cosmetics menu")
    book.action(game,"back")
    check(not book.opened,"return to main menu")
    game.menu_play()
    game.drop()
    for i in 30:await physics_frame
    check(game.pick_face.texture==game.pick_tex,"original pickaxe")
    game._finish()
    check(not p._read_raw(path).has("cosmetics"),"no cosmetics in saved profile")
    game.queue_free()
    await process_frame
    var cutoff:=Time.get_ticks_msec()+250
    while Time.get_ticks_msec()<cutoff:
        OS.delay_msec(10)
        await process_frame
    print("Achievements %d/%d"%[checks-failed,checks])
    quit(int(failed>0))
