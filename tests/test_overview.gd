extends SceneTree
const P=preload("res://scripts/progression.gd")
const Layout=preload("res://scripts/mobile_layout.gd")
var checks:=0
var bad:=0

func ck(ok:bool,label:String):
    checks+=1
    if not ok:
        bad+=1
        printerr("FAIL: ",label)

func _initialize():run.call_deferred()

func hit_area(hits:Dictionary,scale_factor:float):
    for id in hits:
        var r:Rect2=hits[id]
        ck(minf(r.size.x,r.size.y)*scale_factor>=47.99,"48dp "+id)
        for other in hits:
            if str(other)>str(id):ck(not r.intersects(hits[other]),id+" and "+other)

func run():
    var g=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=""
    root.add_child(g)
    await process_frame
    var p=g.progression
    var v=g.front.base_view
    var c=g.front.collection
    var screen:=Layout.presentation(Rect2(0,0,640,1136),Rect2(0,66,640,1070),2.0,false)
    var scale_factor:=1136.0/1040.0/2.0
    var data:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    for total in [0,1,10,39,40]:
        p._state=data.duplicate(true)
        var left:int=total
        for id in p._state.base_levels:
            var rank:=mini(10,left)
            p._state.base_levels[id]=rank
            left-=rank
        var before=p.snapshot()
        ck(g.open_base() and v.selected=="","neutral entry "+str(total))
        ck(not v.local_hits().has("base_upgrade") and not g.base_action("base_upgrade"),"no hidden transaction")
        for id in p._state.base_levels:
            var key:String="base_row_"+id
            ck(v.action_rect(key,screen.safe).has_area(),"all modules visible")
        ck(g.base_action("base_row_storage") and v.selected=="storage","user selects")
        if total==40:
            ck(g.base_action("base_exchange"),"enter exchange")
            for i in 4:
                hit_area(v.layout(screen.safe).hits,scale_factor)
                ck(g.base_action("base_world_next"),"cycle")
            g.base_action("base_back")
        ck(g.base_action("base_back") and p.snapshot()==before,"no automatic charge")
    p._state=data.duplicate(true)
    p._state.grandfathered.void_completed=false
    p._state.gate_depths.void=0
    p._state.world_completed.void=false
    p._state.tools.legendary.durability_rank=0
    for id in p.get_upgrade_cost("legendary","durability"):p._state.resources[id]=10000
    ck(p.can_upgrade("legendary","durability") and p.next_goal().kind=="upgrade","ready Echo before optional 160m")
    for depth in [49,50,51]:
        p._state=p._defaults()
        var run_data=p.begin_run()
        ck(p.finish_run(depth,false,run_data.token,"manual"),"settled")
        c.action(g,"main_collection")
        c.action(g,"tab3")
        ck(c._hits().has("claim_depth")== (depth>=50),"depth boundary")
        c.fit_tabs(screen.safe,screen.min_hit)
        c.advance_tabs(0.15)
        hit_area(c._hits(),scale_factor*c.fit(screen.safe).get_scale().x)
        if depth>=50:
            p._state.resources.stone=P.LIMIT
            c.profile=p.snapshot()
            ck(not c._hits().has("claim_depth") and not p.collection_notifications().trials.has("depth"),"no false dot")
            p._state.resources.stone=P.LIMIT-15
            c.profile=p.snapshot()
            ck(c.action(g,"claim_depth") and not c.action(g,"claim_depth") and p._state.resources.stone==P.LIMIT,"once after space")
        c.action(g,"back")
    g.sfx.stop_all()
    g.feedback.set_active(false)
    g.queue_free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    print("Overview checks ",checks," failures ",bad)
    quit(1 if bad else 0)
