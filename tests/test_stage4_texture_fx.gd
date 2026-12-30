extends SceneTree
# User-approved revised Stage 4: no floating hit/score/flash/ring/glint,
# particles are actual nearest-filtered pieces of destroyed block textures.
var failures:Array[String]=[]
var count:=0
func _initialize()->void:
    run.call_deferred()

func check(ok:bool,label:String)->void:
    count+=1
    if not ok:
        failures.append(label)
        push_error(label)

func valid_chip(f:Dictionary,expected:Dictionary)->bool:
    if not f.has_all(["tex","src","cell","p","v","size","life","t"]):return false
    if f.has("glint") or f.has("c") or f.has("reward") or f.has("s"):return false
    if not expected.has(f.cell) or f.tex!=expected[f.cell]:return false
    if not f.tex is Texture2D or f.tex.get_size()!=Vector2(128,128):return false
    if not f.src is Rect2:return false
    var src:Rect2=f.src
    return Rect2(0,0,64,64).encloses(src) and src.size.x==src.size.y and src.size.x>=4 and src.size.x<=12 and f.size>=4 and f.size<=8 and f.life>=0.3 and f.life<=0.45

func run()->void:
    var scene=load("res://game.tscn").instantiate();scene.start_in_menu=false
    scene.progress_path=""

    root.add_child(scene)
    await physics_frame
    var props:Dictionary={}
    for p in scene.get_property_list():props[p.name]=true
    check(not props.has("pops") and not props.has("bursts") and not props.has("flashes"),"no gameplay popup/flash/ring storage")
    check(not scene.has_method("_show_popup") and not scene.has_method("_burst") and not scene.has_method("_local_flash"),"no obsolete floating effect interface")
    var draw_code:=FileAccess.get_file_as_string("res://scripts/front.gd")
    check("game.pops" not in draw_code and "game.flashes" not in draw_code and "draw_arc(" not in draw_code and ".glint" not in draw_code,"no gameplay floating number flash/ring/glint draw code")
    check(scene.front.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,"explicit nearest filter on cropped fragments")
    var c:=find_cell(scene,scene.GOLD)
    var tex:Texture2D=scene.terrain_texture(c)
    var score:int=scene.scores
    check(scene.break_cluster(c)==1 and scene.scores-score==10,"gold score remains real internal result")
    check(scene.chips.size()>=4 and scene.chips.size()<=6,"ordinary destroyed block emits 4–6 pieces")
    var expected:Dictionary={}
    expected[c]=tex
    check(scene.chips.all(func(f):return valid_chip(f,expected)),"every gold fragment uses exact selected texture and valid square crop/size/lifetime")
    scene.reset_run()
    expected.clear()
    for cell:Vector2i in scene.tiles:
        expected[cell]=scene.terrain_texture(cell)
    var tnt_cell:=find_cell(scene,scene.TNT)
    check(scene.break_cluster(tnt_cell)>1,"TNT still destroys neighboring blocks")
    check(scene.chips.size()>=8 and scene.chips.size()<=12,"TNT cluster total 8–12 fragments")
    check(scene.chips.all(func(f):return valid_chip(f,expected) and not scene.tiles.has(f.cell)),"TNT fragments sample actual removed cells, not guessed tones")
    check(scene.sfx.requests.get("tnt_break",0)==1,"one sound for cluster, not neighbors")
    scene._update_fx(.46)
    check(scene.chips.is_empty(),"short fragments expire within 0.45s")
    scene.reset_run()
    check(scene.chips.is_empty(),"restart leaves no old particles")
    scene.sfx.stop_all()
    scene.queue_free()
    await process_frame
    OS.delay_msec(100)
    await process_frame
    if failures.is_empty():print("PASS ",count," revised texture effect checks")
    else:print("FAIL ",failures)
    quit(0 if failures.is_empty() else 1)

# Select an actual generated tile; never assume the old authored coordinates.
func find_cell(g,kind:int)->Vector2i:
    for c:Vector2i in g.tiles:
        if g.tiles[c]==kind:return c
    assert(false,"required generated material "+str(kind))
    return Vector2i(-1,-1)
