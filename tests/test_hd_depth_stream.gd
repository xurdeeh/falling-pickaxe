extends SceneTree
# HD backgrounds stream through ResourceLoader; fixtures are real temporary
# texture resources. No test assets can enter the shipped asset directory.
const Back=preload("res://scripts/back.gd")
const Layout=preload("res://scripts/run_layout.gd")
class CollectionFixture extends RefCounted:
    var opened:=false
class FrontFixture extends RefCounted:
    var collection:=CollectionFixture.new()
class Mine extends RefCounted:
    const CELL:=60
    const RunLayout=preload("res://scripts/run_layout.gd")
    var active_world:="ordinary"
    var menu_open:=false
    var workshop_visible:=false
    var base_visible:=false
    var front:=FrontFixture.new()
    func workshop_open()->bool:return workshop_visible
    func base_open()->bool:return base_visible
    var self_modulate:=Color.WHITE
    var deepest_y:=0.0
    var row_offset:=0
    var active_run_seconds:=0.0
    var bg_tex:Texture2D
    var camera_y:=0.0
    func visual_camera_y()->float:return camera_y
class FixtureBack extends "res://scripts/back.gd":
    var files:Dictionary={}
    func _hd_file(id:String,index:int)->String:return files.get("%s/%d"%[id,index],"")
var checks:=0
var bad:=0
var paths:Array[String]=[]
var back:FixtureBack
var mine:Mine
var vp:SubViewport
func ck(ok:bool,what:String)->bool:
    checks+=1
    if not ok:bad+=1;printerr("FAIL ",what)
    return ok
func texture(color:Color)->Texture2D:
    var image:=Image.create(48,96,false,Image.FORMAT_RGBA8)
    image.fill(color)
    return ImageTexture.create_from_image(image)
func fixture(id:String,index:int,color:Color)->void:
    var path:="user://hd-depth-fixture-%d-%s-%d.res"%[Time.get_ticks_usec(),id,index]
    ck(ResourceSaver.save(texture(color),path)==OK,"fixture writes")
    paths.append(path)
    back.files["%s/%d"%[id,index]]=path
func state()->Dictionary:return back.call("hd_cache_state")
func check_budget(where:String)->void:
    var s:=state()
    ck(s.loaded.size()<=2 and s.loaded.size()+s.pending.size()<=3,"bounded texture+request budget "+where)
func depth(m:float)->void:
    mine.deepest_y=(Layout.SURFACE_ROW+m)*mine.CELL
    back.update_depth()
    back.queue_redraw()
func idle(expected:Array[int])->void:
    var done:=false
    for frame in 2000:
        await process_frame
        var s:=state()
        if s.loaded.size()+s.pending.size()>3:
            ck(false,"over-budget while loading");return
        if s.pending.is_empty() and s.loaded==expected:
            done=true;break
        OS.delay_msec(1)
    ck(done,"asynchronous completion "+str(expected)+" got "+str(state()))
func _initialize()->void:_run.call_deferred()
func _run()->void:
    vp=SubViewport.new();vp.size=Vector2i(480,1040);vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    back=FixtureBack.new()
    mine=Mine.new();mine.bg_tex=texture(Color("#0000ff"));back.game=mine
    vp.add_child(back)
    if not ck(back.has_method("hd_cache_state"),"HD cache is implemented"):
        quit(1);return
    for row in [["ordinary",1,Color("#ff0000")],["ordinary",2,Color("#00ff00")],["ordinary",4,Color("#00ffff")],["ordinary",5,Color("#fedcba")],["ordinary",6,Color("#ffff00")],["fire",1,Color("#ff00ff")],["fire",2,Color("#ffffff")]]:
        fixture(row[0],row[1],row[2])
    ck(back.call("hd_asset_path","ordinary",1)=="res://assets/depth_hd/ordinary/1.png","exact integration path")
    ck(back.call("hd_asset_path","temple",6)=="res://assets/depth_hd/temple/6.png" and back.call("hd_asset_path","endless",1)=="" and back.call("hd_asset_path","ordinary",0)=="","invalid index/world has no HD path")
    var crop:Rect2=back.call("hd_source",Vector2(887,1774))
    ck(Rect2(Vector2.ZERO,Vector2(887,1774)).encloses(crop) and crop.get_center().is_equal_approx(Vector2(443.5,887)) and is_equal_approx(crop.size.x/crop.size.y,480.0/1040.0),"portrait crop centered and undistorted")
    crop=back.call("hd_source",Vector2(300,1000))
    ck(Rect2(Vector2.ZERO,Vector2(300,1000)).encloses(crop) and is_equal_approx(crop.size.x/crop.size.y,480.0/1040.0),"narrow portrait cover safe")
    depth(0.0)
    ck(back.phase==0.0 and state().wanted==[1],"surface prefetches first")
    await idle([1]);check_budget("surface")
    depth(9.0)
    ck(is_equal_approx(back.phase,.5) and state().wanted==[1],"first crossfade unchanged")
    depth(13.0);await idle([1,2])
    ck(back.phase==1.0 and state().wanted==[1,2],"current and following ready")
    check_budget("phase1")
    depth(25.0)
    ck(is_equal_approx(back.phase,1.5),"crossfade phase exact")
    if DisplayServer.get_name()!="headless":
        back.queue_redraw()
        for i in 3:
            await process_frame;await RenderingServer.frame_post_draw
        var im:=vp.get_texture().get_image()
        var sample:=im.get_pixel(240,420)
        ck(absf(sample.r-.5)<.03 and absf(sample.g-.5)<.03 and sample.b<.03,"real GL mixed red/green current+next at half crossfade "+str(sample))
    depth(34.0);await idle([2])
    ck(back.phase==2.0 and state().wanted==[2,3] and state().missing.has(3),"missing layer falls back, not discarded current")
    ck(back.get("sheet")!=null,"legacy atlas remains available")
    ck(not ResourceLoader.has_cached(back.files["ordinary/1"]),"released texture is not kept by ResourceLoader cache")
    depth(56.0);await idle([4]);check_budget("phase3 missing+lookahead")
    depth(107.0);await idle([4,5]);check_budget("phase4")
    # Jump ahead then switch world immediately while requests may be in-flight.
    depth(260.0);mine.active_world="fire";depth(13.0)
    ck(state().world=="fire" and state().loaded.is_empty(),"old world HD references released immediately")
    check_budget("fast world switch")
    await idle([1,2]);ck(state().world=="fire" and state().wanted==[1,2],"only fire pair retained")
    mine.menu_open=true
    for i in 4:await process_frame
    ck(state().loaded.is_empty() and state().wanted.is_empty(),"main menu clears HD without physics callback")
    await idle([])
    mine.menu_open=false
    for i in 4:await process_frame
    await idle([1,2]);check_budget("re-enter")
    mine.workshop_visible=true
    for i in 3:await process_frame
    ck(state().loaded.is_empty() and state().wanted.is_empty(),"full-screen Workshop releases mine backgrounds")
    mine.workshop_visible=false
    await idle([1,2])
    mine.base_visible=true
    for i in 3:await process_frame
    ck(state().loaded.is_empty() and state().wanted.is_empty(),"full-screen Base releases mine backgrounds")
    mine.base_visible=false
    await idle([1,2])
    mine.front.collection.opened=true
    for i in 3:await process_frame
    ck(state().loaded.is_empty() and state().wanted.is_empty(),"full-screen Collection releases mine backgrounds")
    mine.front.collection.opened=false
    await idle([1,2])
    # Rapid jumps test stale requests and bounded cache during menu/world changes.
    var worst_sync_usec:=0
    for i in 120:
        mine.active_world="ordinary" if i%2==0 else "fire"
        mine.menu_open=i%7==0
        var started:=Time.get_ticks_usec()
        depth(float([0,13,34,56,107,260][i%6]))
        worst_sync_usec=maxi(worst_sync_usec,Time.get_ticks_usec()-started)
        check_budget("rapid transitions "+str(i))
        if i%4==0:await process_frame
    mine.menu_open=false
    print("HD rapid transition sync max_us=",worst_sync_usec)
    mine.active_world="endless";depth(250.0)
    await idle([])
    ck(back.phase==0.0 and state().wanted.is_empty() and state().loaded.is_empty(),"Endless unchanged, no deep HD")
    # Scene destruction can occur while a large texture request is still in
    # flight. The retired request must be drained even with no renderer.
    var orphan_path:="user://hd-depth-orphan-%d.res"%Time.get_ticks_usec()
    var large:=Image.create(1200,2600,false,Image.FORMAT_RGBA8)
    large.fill(Color("#4b7465"))
    ck(ResourceSaver.save(ImageTexture.create_from_image(large),orphan_path)==OK,"orphan fixture writes")
    paths.append(orphan_path)
    back.files["ordinary/1"]=orphan_path
    mine.active_world="ordinary";depth(0.0)
    ck(state().pending.has(orphan_path),"orphan request initiated")
    back.free();back=null
    var drained:=false
    for i in 2000:
        await process_frame
        if ResourceLoader.load_threaded_get_status(orphan_path)==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
            drained=true;break
        OS.delay_msec(1)
    ck(drained and not ResourceLoader.has_cached(orphan_path),"request drained when renderer destroyed and no replacement exists")
    vp.queue_free();await process_frame
    for path in paths:DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    print("HD DEPTH STREAM ",checks-bad,"/",checks)
    quit(1 if bad>0 else 0)
