extends SceneTree

# Independent real asset and BaseView behavior probe, no user profile.
const DARK:=[1,15,18,38,50]
const PAIRS:=[ ["dark_stone","blackstone"], ["soul_soil","fire_ore"], ["glowstone","shroomlight"] ]
var checks:=0
var bad:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;print("FAIL ",label)
func read_png(path:String)->Image:
    var i:=Image.new()
    if i.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:return null
    i.convert(Image.FORMAT_RGBA8)
    return i
func mean_rgb(path:String)->Vector3:
    var i:=read_png(path)
    if i==null:return Vector3.ZERO
    i.resize(32,32,Image.INTERPOLATE_NEAREST)
    var total:=Vector3.ZERO
    var count:=0.0
    for y in range(32):
        for x in range(32):
            var c:=i.get_pixel(x,y)
            if c.a<.5:continue
            total+=Vector3(c.r,c.g,c.b)*c.a;count+=c.a
    return total/maxf(1,count)*255
func pair_distance(a:String,b:String,root_path:String)->float:
    return mean_rgb(root_path+a+".png").distance_to(mean_rgb(root_path+b+".png"))
func crack_contrast(base:Image,overlay:Image)->float:
    var a:=base.duplicate() as Image
    var o:=overlay.duplicate() as Image
    a.resize(60,60,Image.INTERPOLATE_NEAREST);o.resize(60,60,Image.INTERPOLATE_NEAREST)
    var b:=a.duplicate() as Image
    b.blend_rect(o,Rect2i(Vector2i.ZERO,o.get_size()),Vector2i.ZERO)
    var sum:=0.0;var n:=0
    for y in range(60):
        for x in range(60):
            if o.get_pixel(x,y).a<=0:continue
            var c:=a.get_pixel(x,y);var d:=b.get_pixel(x,y)
            sum+=absf(c.r-d.r)+absf(c.g-d.g)+absf(c.b-d.b);n+=1
    return sum*255/maxi(n,1)/3
func run()->void:
    var g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    # Measured baseline 32px mean-RGB distances: [23.19,18.78],
    # [25.03,20.88], [49.70,45.32]; target modest >=20% separation.
    var limits:=[[28.0,23.0],[30.5,25.5],[59.0,54.0]]
    for idx:int in range(PAIRS.size()):
        var pair:Array=PAIRS[idx]
        for variant:int in range(2):
            var path:String=["res://assets/","res://assets/workshop_r202_resources/"][variant]
            var distance:=pair_distance(pair[0],pair[1],path)
            print("PAIR ",pair[0]," / ",pair[1]," ",path," ",distance," means ",mean_rgb(path+pair[0]+".png")," ",mean_rgb(path+pair[1]+".png"))
            check(distance>=limits[idx][variant],"readability separation "+pair[1]+" variant "+str(variant))
    # Exact gameplay renderer selects a preloaded alternative only on dark
    # materials. Existing damage stages, all 53 material IDs and untouched
    # original texture identity remain unchanged.
    var cell:=Vector2i(1,1)
    for id:int in range(g.TERRAIN_ART.size()):
        g.tiles[cell]=id;g.block_damage.erase(cell)
        check(g.block_crack_texture(cell)==null,"no crack on undamaged "+g.TERRAIN_ART[id])
        var hp:int=g.BLOCK_HP[id]
        if hp<=1:continue
        g.block_damage.damaged[cell]={"hp":hp-1,"budget":2,"paid":0}
        var stage:int=g.block_crack_stage(cell)
        var t:Texture2D=g.block_crack_texture(cell)
        check(t!=null,"damaged texture exists "+g.TERRAIN_ART[id])
        if t:
            check((t.resource_path.contains("cracks/dark/"))==(id in DARK),"dark-only art routing "+g.TERRAIN_ART[id])
            check(t==g.block_crack_texture(cell),"cached same texture "+g.TERRAIN_ART[id])
            if not id in DARK:check(t==g.crack_art[stage],"original unchanged identity "+g.TERRAIN_ART[id])
    g.tiles.erase(cell);g.block_damage.erase(cell)
    check(g.block_crack_texture(cell)==null,"missing cell has no overlay")
    for id:int in DARK:
        var base:=read_png("res://assets/%s.png"%g.TERRAIN_ART[id])
        for j:int in range(1,11):
            var old:=read_png("res://assets/cracks/crack_stage_%02d.png"%j)
            var path:="res://assets/cracks/dark/crack_stage_%02d.png"%j
            check(FileAccess.file_exists(path),"alternate overlay exists "+str(j))
            if not FileAccess.file_exists(path):continue
            var next:=read_png(path)
            check(next!=null and next.get_size()==old.get_size(),"same overlay geometry "+str(j))
            if next==null:continue
            var exact_alpha:=true
            for y in range(old.get_height()):
                for x in range(old.get_width()):
                    if old.get_pixel(x,y).a!=next.get_pixel(x,y).a:exact_alpha=false
            check(exact_alpha,"unchanged crack silhouette/alpha stage "+str(j))
            var before:=crack_contrast(base,old);var after:=crack_contrast(base,next)
            if j in [1,2,3]:check(after>=before+6,"early contrast improvement "+g.TERRAIN_ART[id]+" stage "+str(j))
    var p=g.progression;var v=g.front.base_view
    var late:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    for id:String in late.resources:
        if id!="tnt":late.resources[id]=1000000
    p._state=late;g.reset_run();g.menu_open=true
    check(g.open_base(),"real base open")
    check(v.selected.is_empty() and not v.local_hits().has("base_upgrade"),"overview starts without module or purchase")
    check(not v.action(g,"base_upgrade"),"stale upgrade blocked")
    check(v.action(g,"base_row_forge") and v.selected=="forge","explicit selection from overview")
    check(v.has_method("upgrade_pulse_strength"),"base success pulse exists")
    var rank:int=p.base_levels().forge
    check(v.action(g,"base_upgrade") and int(p.base_levels().forge)==rank+1,"actual rank transaction succeeds")
    if v.has_method("upgrade_pulse_strength"):
        var peak:=0.0
        for i in range(12):
            await process_frame
            peak=maxf(peak,float(v.upgrade_pulse_strength("forge")))
            check(v.upgrade_pulse_strength("lift")==0.0,"only upgraded module pulses")
        check(peak>.25,"visible bounded success feedback")
        for i in range(30):await process_frame
        check(v.upgrade_pulse_strength("forge")==0.0,"pulse finishes")
        for id:String in p._state.resources:p._state.resources[id]=0
        rank=int(p.base_levels().forge)
        check(v.action(g,"base_upgrade") and int(p.base_levels().forge)==rank and v.upgrade_pulse_strength("forge")==0.0,"failed purchase does not pulse")
        # Restoring the final physical rank must still acknowledge purchase;
        # changing selected module or closing clears any old transient state.
        for id:String in p._state.resources:p._state.resources[id]=1000000
        p._state.base_levels.forge=9
        check(v.action(g,"base_upgrade") and int(p.base_levels().forge)==10,"final rank purchase")
        for i in range(7):await process_frame
        check(v.upgrade_pulse_strength("forge")>.25,"final rank also pulses")
        check(v.action(g,"base_lift") and v.upgrade_pulse_strength("forge")==0.0 and v.upgrade_pulse_strength("lift")==0.0,"select another module cancels pulse")
        check(v.action(g,"base_upgrade"),"second module purchase")
        for i in range(7):await process_frame
        check(v.upgrade_pulse_strength("lift")>.25,"second module pulses")
        check(v.action(g,"base_back") and v.upgrade_pulse_strength("lift")==0.0,"close clears transient feedback")
        check(g.open_base() and v.upgrade_pulse_strength("forge")==0.0,"reopen starts static")
    if v.opened:v.action(g,"base_back")
    g.queue_free();await process_frame
    print("Visual polish ",checks-bad,"/",checks)
    quit(0 if bad==0 else 1)