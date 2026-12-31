extends SceneTree
# Verify actual imported HD runtime cells against the registered cavern and
# original logical geometry, independently of the generator's pack proof.
const Scene=preload("res://scripts/base_scene.gd")
const OLD_PATCHES:Dictionary={
    "forge":Rect2(7,78,237,143),"lift":Rect2(309,29,150,265),
    "storage":Rect2(32,298,188,115),"repair":Rect2(307,332,163,144)}
const OLD_HITS:Dictionary={
    "forge":Rect2(0,40,251,188),"lift":Rect2(295,22,175,276),
    "storage":Rect2(18,263,220,157),"repair":Rect2(288,322,182,190)}
const OLD_MARKERS:Dictionary={
    "forge":Rect2(101,46,57,75),"lift":Rect2(341,97,53,71),
    "storage":Rect2(96,269,57,75),"repair":Rect2(366,328,56,75)}
const POLY:Dictionary={
    "forge":[Vector2(7,128),Vector2(77,86),Vector2(104,88),Vector2(157,112),Vector2(160,84),Vector2(190,81),Vector2(198,90),Vector2(195,147),Vector2(239,154),Vector2(242,218),Vector2(18,218),Vector2(17,198),Vector2(7,192)],
    "lift":[Vector2(313,63),Vector2(410,32),Vector2(452,48),Vector2(454,269),Vector2(442,289),Vector2(316,289),Vector2(316,217),Vector2(308,217),Vector2(308,60)],
    "storage":[Vector2(32,333),Vector2(75,302),Vector2(193,301),Vector2(215,309),Vector2(214,403),Vector2(39,412),Vector2(35,371),Vector2(32,367)],
    "repair":[Vector2(307,368),Vector2(366,350),Vector2(394,332),Vector2(448,338),Vector2(469,356),Vector2(469,473),Vector2(310,472),Vector2(313,447),Vector2(305,430)]}
const SIZE:Dictionary={
    "forge":Vector2i(1912,870),"lift":Vector2i(1216,1602),
    "storage":Vector2i(1520,702),"repair":Vector2i(1320,876)}
const HASHES:Dictionary={
    "cavern":"ca1aecee6cda4097ad47cd14c8c25000751c0b03c5eee73f10cf3dda33d2f5f4",
    "forge":"adffbc67d7df3ef537c10bd62f5e20a49b745892349f2d63072c0b05ed6e609c",
    "lift":"31180d15c491fc532c2f0def612768d4650a8416bf1e3f8c24316732e113cd16",
    "storage":"b2301ac6b54bdc0cbd8f3f69a340c827de74a0b435389101cdd6fae7717463e2",
    "repair":"5b20dcf3d47b120d725033f4fa4d9dbe5bdcc9d8e2662cff48c31798b4934360",
    "thumbnails":"8033b8ee9ca737a7d22243191f3f145eb7940166cfb6ec5f472135369493a84c"}
var checks:=0
var bad:=0
var distinct_total:=0
var decoded_bytes:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL ",label)
func _initialize()->void:run.call_deferred()
func raw(id:String)->Image:
    var path:="res://assets/base_restore/"+id+".png"
    var im:=Image.new()
    ck(im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK,"raw PNG "+id)
    ck(FileAccess.get_sha256(path)==HASHES[id],"approved exact PNG identity "+id)
    im.convert(Image.FORMAT_RGBA8)
    return im
func imported(id:String)->Image:
    var tex:Texture2D=load("res://assets/base_restore/"+id+".png")
    ck(tex!=null,"real imported asset "+id)
    if tex==null:return Image.new()
    var im:=tex.get_image()
    if im.is_compressed():im.decompress()
    im.convert(Image.FORMAT_RGBA8)
    ck(im.get_size()==Vector2i(tex.get_size()),"import has full native resolution "+id)
    return im
func sha(bytes:PackedByteArray)->String:
    var c:=HashingContext.new();c.start(HashingContext.HASH_SHA256);c.update(bytes)
    return c.finish().hex_encode()
func px_equal(a:PackedByteArray,ai:int,b:PackedByteArray,bi:int)->bool:
    return a[ai]==b[bi] and a[ai+1]==b[bi+1] and a[ai+2]==b[bi+2] and a[ai+3]==b[bi+3]
func within_legacy_mask(p:Vector2,poly:PackedVector2Array)->bool:
    if Geometry2D.is_point_in_polygon(p,poly):return true
    # Allow only the old mask's alpha feather (2.3 px Gaussian support);
    # every later rank must also remain in the exact rank-zero changed set.
    for j in poly.size():
        if p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[j],poly[(j+1)%poly.size()]))<=8.0:return true
    return false
func audit_module(id:String,cave:Image)->void:
    var a:=raw(id);var native:=imported(id);var expected_size:Vector2i=SIZE[id]
    ck(a.get_size()==expected_size and native.get_size()==expected_size and Vector2i(Scene.atlas_size(id))==expected_size,id+" tightly packed 4x3 HD atlas")
    if a.get_size()!=expected_size or native.get_size()!=expected_size:return
    decoded_bytes+=a.get_width()*a.get_height()*4
    var dest:Rect2=OLD_PATCHES[id]
    var expected_rect:=Rect2(dest.position*2.0,dest.size*2.0)
    ck(Scene.cavern_patch_source(id)==expected_rect,id+" exactly scaled source only")
    var crop:=cave.get_region(Rect2i(expected_rect))
    var base:=crop.get_data()
    var w:=crop.get_width();var h:=crop.get_height()
    var poly:=PackedVector2Array()
    for v:Vector2 in POLY[id]:poly.append((v-dest.position)*2.0)
    var rank0_changed:=PackedByteArray();rank0_changed.resize(w*h)
    var prev:PackedByteArray=PackedByteArray()
    var prev_count:=w*h+1
    var digests:Dictionary={}
    for n in range(11):
        var source:=Scene.patch_source(id,n)
        var cell:=Scene.sprite_source(id,n)
        ck(source.size==Vector2(w,h) and source.position==cell.position+Vector2(2,2) and Rect2(Vector2.ZERO,Vector2(expected_size)).encloses(cell),id+" exact cell/clip "+str(n))
        var frame:=a.get_region(Rect2i(source)).get_data()
        var runtime:=native.get_region(Rect2i(source)).get_data()
        ck(frame==runtime,id+" imported visible pixels exact "+str(n))
        var digest:=sha(frame)
        ck(not digests.has(digest),id+" physical rank unique "+str(n));digests[digest]=true
        var edge_ok:=true
        var within_ok:=true
        var same_footprint:=true
        var differs:=0
        var changed:=0
        for y in h:
            for x in w:
                var pi:=(y*w+x);var o:=pi*4
                var different:=not px_equal(frame,o,base,o)
                if different:
                    differs+=1
                    if x==0 or y==0 or x==w-1 or y==h-1:edge_ok=false
                    if n==0:
                        rank0_changed[pi]=1
                        if not within_legacy_mask(Vector2(x,y),poly):within_ok=false
                    elif rank0_changed[pi]==0:same_footprint=false
                if n>0 and not px_equal(frame,o,prev,o):changed+=1
        ck(edge_ok,id+" exact registered cavern perimeter "+str(n))
        ck(within_ok and same_footprint,id+" no changed pixels outside damaged original region "+str(n))
        ck(differs<=prev_count,id+" restoration monotonic "+str(n))
        if n>0:ck(changed>0,id+" each next rank changes geometry/material pixels "+str(n))
        if n==10:ck(frame==base,id+" final rank identical to completed cavern")
        prev=frame;prev_count=differs
    distinct_total+=digests.size()
    print(id," 11 registered rank regions; native ",a.get_size()," patch ",Vector2i(w,h))
func run()->void:
    ck(Scene.SCENE_SIZE==Vector2(470,514),"old logical cavern aspect/dest")
    ck(Scene.PATCHES==OLD_PATCHES and Scene.HITS==OLD_HITS and Scene.MARKERS==OLD_MARKERS,"all exact original destinations, markers and hit areas")
    var cave:=raw("cavern");var actual:=imported("cavern")
    ck(cave.get_size()==Vector2i(940,1028) and actual.get_size()==cave.get_size(),"real registered HD cavern 2x")
    ck(cave.get_data()==actual.get_data(),"native imported cavern identical")
    decoded_bytes=cave.get_width()*cave.get_height()*4
    for id:String in Scene.ORDER:audit_module(id,cave)
    ck(distinct_total==44,"all 44 independent ranks remain present (40 overlays and 4 completed)")
    var thumbs:=raw("thumbnails")
    ck(thumbs.get_size()==Vector2i(1328,1212),"original dedicated detail thumbnails retained")
    var old_decoded:=4*(470*514+4*1248*1017)
    ck(decoded_bytes<=int(old_decoded*1.35),"tightly packed HD cavern+atlases under +35% RGBA estimate")
    print("base art decoded estimate old=",old_decoded," HD=",decoded_bytes)
    print("Base HD art: ",checks-bad,"/",checks)
    quit(1 if bad else 0)
