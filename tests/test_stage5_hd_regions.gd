extends SceneTree
# Actual rendering contract, source coordinates remain canonical 64-unit.
var checks:=0
var passed:=0

func check(ok:bool,what:String)->void:
    checks+=1
    if ok:passed+=1
    else:print("FAIL ",what)

func _initialize()->void:
    run.call_deferred()

func run()->void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""
    scene.feedback_path=""
    root.add_child(scene)
    await physics_frame
    check(scene.has_method("scaled_terrain_region"),"terrain region helper available on actual scene")
    # Headless has no GPU capture. Assert every actual draw site consumes the
    # tested helper, so restoring the old fixed-size source rect fails here.
    var terrain_code:=FileAccess.get_file_as_string("res://scripts/game.gd")
    var front_code:=FileAccess.get_file_as_string("res://scripts/front.gd")
    check(terrain_code.count("scaled_terrain_region(Rect2(")==5,"each exposed edge and seam uses resolution-aware source region")
    check(front_code.count("scaled_terrain_region(f.src,f.tex.get_size())")==1,"actual chip render scales canonical crop exactly once")
    if scene.has_method("scaled_terrain_region"):
        var unit:=64.0/60.0
        for n in [64,128,192]:
            var size:=Vector2(n,n)
            var k:=float(n)/64.0
            for i in range(4):
                var top:=Rect2(0,i*3.5,64,3.5)
                var right:=Rect2(50+i*3.5,0,3.5,64)
                check(scene.scaled_terrain_region(top,size).is_equal_approx(Rect2(top.position*k,top.size*k)),"full-width exposed top "+str(n)+":"+str(i))
                check(scene.scaled_terrain_region(right,size).is_equal_approx(Rect2(right.position*k,right.size*k)),"right strip samples far edge "+str(n)+":"+str(i))
            var bottom:=Rect2(0,64-unit,64,unit)
            var seam:=Rect2(64-unit,0,unit,64)
            var corner:=Rect2(64-unit,64-unit,unit,unit)
            for r in [bottom,seam,corner]:
                var actual:Rect2=scene.scaled_terrain_region(r,size)
                check(actual.is_equal_approx(Rect2(r.position*k,r.size*k)) and absf(actual.end.x-n)<0.001 and absf(actual.end.y-n)<0.001,"actual texture far-edge seam "+str(n))
        var c:=Vector2i(-1,-1)
        for cell:Vector2i in scene.tiles:
            if scene.tiles[cell]==scene.GOLD:c=cell;break
        check(c.x>=0,"generated real ore fixture exists")
        var face:Texture2D=scene.terrain_texture(c)
        check(scene.break_cluster(c)==1,"actual destroyed cell")
        for f in scene.chips:
            var r:Rect2=f.src
            var actual:Rect2=scene.scaled_terrain_region(r,face.get_size())
            check(f.tex==face and Rect2(Vector2.ZERO,face.get_size()).encloses(actual) and Rect2(actual.position*64.0/face.get_size(),actual.size*64.0/face.get_size()).is_equal_approx(r),"actual chip variant source fraction preserved")
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    print("HD region contract: %d / %d checks passed"%[passed,checks])
    quit(0 if passed==checks else 1)
