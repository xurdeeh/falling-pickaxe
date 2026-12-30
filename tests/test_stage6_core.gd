extends SceneTree
# Fixed 0.5.14 byte oracles, not property-only "similar distribution" checks.
# External frames remain capped by the device policy; the native display grade
# is tested separately. Counts here are CanvasItem command-list rebuilds.
const Layout=preload("res://scripts/run_layout.gd")
const Game=preload("res://scripts/game.gd")
const ORACLE={
    "ordinary":"4ee1fc1e8859494897974051c661eeeca38e16536e8d962a8b12495cb0993ce2",
    "fire":"bf65a455d3eb8c9836eaba71837ce1553e850e4d0188269efa1bedf66558830a",
    "void":"172d504c699976d65fe7b9d7fc206dcfccd8ea7ac4b63ba905278c53b4aec20e"}
var n:=0;var good:=0;var draws:=0
func ck(value:bool,label:String)->void:
    n+=1
    if value:good+=1
    else:push_error(label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    for world:String in ORACLE:
        var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
        for seed in 12:
            var l=Layout.new(Layout.attempt_seed("stage6-core-benchmark",seed,world),world)
            for i:int in [-1,0,1,2,3,4,5,6,9,80,624,58593]:
                h.update(l.chunk(i).to_byte_array())
        ck(h.finish().hex_encode()==ORACLE[world],"0.5.14 exact 144-chunk digest "+world)
    var g:=Game.new();g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);g.front.draw.connect(func():draws+=1)
    for i in 12:await process_frame
    # One physical body/shape independently identified per live ordinary tile.
    # Shape owners avoid a second scene node and keep the original shared RID.
    var ordinary_seen:=0
    var unchanged_shapes:=true;var compact:=true;var point_ok:=true
    for cell:Vector2i in g.tiles:
        if g.tiles[cell]==g.ANVIL:continue
        var body:StaticBody2D=g.colliders[cell]
        var owners:=body.get_shape_owners()
        unchanged_shapes=unchanged_shapes and owners.size()==1 and body.shape_owner_get_shape_count(owners[0])==1 and body.shape_owner_get_shape(owners[0],0)==g.tile_shape and body.shape_owner_get_transform(owners[0])==Transform2D.IDENTITY
        compact=compact and body.get_child_count()==0
        if ordinary_seen<12:
            var test:=PhysicsPointQueryParameters2D.new();test.position=body.position;test.collision_mask=1
            var has_exact:=false
            for hit in g.get_world_2d().direct_space_state.intersect_point(test):
                if hit.collider==body:has_exact=true
            point_ok=point_ok and has_exact
        ordinary_seen+=1
    ck(ordinary_seen>128 and unchanged_shapes,"each normal tile shares the identical canonical physics shape/transform")
    ck(ordinary_seen>128 and compact,"regular cells do not allocate a redundant CollisionShape2D node")
    ck(point_ok,"real PhysicsServer point queries hit exact registered body at 12 original coordinates")
    var initial:=draws
    for i in 120:await process_frame
    var idle:=draws-initial
    print("IDLE_FOREGROUND ",idle," rebuilds / 120 frames, initial=",initial)
    ck(initial>0,"initial CanvasItem HUD draws")
    ck(idle==0,"static main menu must retain CanvasItem commands instead of rebuilding every tick")
    var was:=draws
    ck(g.menu_play(),"enter ready via normal menu action")
    for i in 3:await process_frame
    ck(draws>was,"normal action redraws ready hint and HP immediately")
    was=draws
    ck(g.open_main_menu(),"return to main menu")
    for i in 3:await process_frame
    ck(draws>was,"explicit menu transition is repainted")
    was=draws
    ck(g.open_settings(),"main menu routes to established settings")
    g.close_settings()
    for i in 3:await process_frame
    ck(draws>was,"settings close invalidates retained menu")
    was=draws
    g.front.queue_redraw()
    for i in 3:await process_frame
    ck(draws>was,"explicit safe-area invalidation bypasses idle retention")
    for i in 3:await process_frame
    was=draws
    for i in 30:await process_frame
    ck(draws==was,"static screen returns to retention after an invalidation")
    ck(g.menu_play(),"second ready transition")
    g.drop()
    was=draws
    for i in 10:await process_frame
    ck(g.mode==g.FALLING and draws-was>=8,"gameplay front remains live while falling")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("STAGE6_CORE_GUARDS ",good,"/",n)
    quit(0 if good==n else 1)
