extends SceneTree
# Current approved UI resources: all 51 definitions, 50 obtainable blocks.
const MANIFEST="res://assets/source/collection-ui-hd/manifest.json"
const ROOT="res://assets/collection_glyphs/"
var checks:=0
var bad:=0
class DrawProbe extends RefCounted:
    const HEALTH_FONT=preload("res://assets/DejaVuSans-Bold.ttf")
    var front
    func _fitting_size(_font:Font,_label:String,fs:int,_width:float)->int:return fs
    func draw_string_outline(_font:Font,_pos:Vector2,_label:String,_align:int,_width:int,_size:int,_outline:int,_color:Color):pass
    var captured:Texture2D
    var tint:Color
    func resource_glyph(id:String)->Texture2D:return front.resource_glyph(id)
    func draw_texture_rect(tex:Texture2D,_r:Rect2,_tile:bool,_tint:Color=Color.WHITE):
        captured=tex;tint=_tint
    func _result_text(_text:String,_pos:Vector2,_size:int,_width:float,_color:Color):pass
func ck(valid:bool,label:String):
    checks+=1
    if not valid:
        bad+=1
        printerr("FAIL "+label)
func _initialize():go.call_deferred()
func digest(path:String)->String:return FileAccess.get_sha256(path)
func go():
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var f=g.front
    var c=f.collection
    var defs:Dictionary=g.progression.get_resource_defs()
    var ids:Array=defs.keys()
    ck(ids.size()==50 and f._result_glyphs.keys()==ids,"startup retains complete permanent resource order")
    ck(f._resource_glyph_recent.is_empty() and f._result_glyphs.values().all(func(t):return t==null),"startup loads zero HD mini textures")
    var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
    var provenance:Dictionary={}
    for info in manifest.files:
        provenance[info.id]=info
        ck(digest("res://assets/"+info.id+".png")==info.terrain_sha256,info.id+" current terrain provenance")
        ck(digest("res://"+info.source)==info.source_sha256,info.id+" exact source provenance")
        if info.preserved_top:ck(digest("res://assets/workshop_r202_resources/"+info.id+".png")==info.preserved_top_sha256,info.id+" preserved unique top")
        ck(digest(ROOT+"large/"+info.id+".png")==info.large_sha256,info.id+" large exact bytes")
        ck(digest(ROOT+"small/"+info.id+".png")==info.small_sha256,info.id+" small exact bytes")
        ck(info.small_source=="assets/"+info.id+".png" and digest("res://"+info.small_source)==info.small_source_sha256 and info.small_source_sha256==info.terrain_sha256,info.id+" baked from real terrain")
        ck(info.legacy_small_sha256_0_5_35.length()==64 and info.small_sha256!=info.legacy_small_sha256_0_5_35,info.id+" historical mini fingerprint retained")
    ck(provenance.size()==51 and provenance.has("tnt") and ids.all(func(id):return provenance.has(id)),"all 51 definitions manifest")
    c._open(g)
    var unknown=DrawProbe.new();unknown.front=f
    c._block(unknown,"amethyst_ore",Vector2(240,207),186)
    ck(unknown.captured.resource_path==ROOT+"large/stone.png" and not ResourceLoader.has_cached(ROOT+"large/amethyst_ore.png"),"unseen hero never loads its actual resource")
    c._clear_collection_glyphs()
    var seen:Dictionary={}
    for list in c.catalog:
        for id in list:seen[id]=true
    ck(seen.size()==50 and not seen.has("tnt"),"all actual 50 catalogue blocks; TNT is still not collectible")
    # Keep full loot list independent of lazy cache content and arbitrary prior access.
    for id in ids:
        if id!="tnt":g.progression.latest_loot[id]=1
    var expected:Array=ids.filter(func(id):return id!="tnt")
    ck(f._loot_items()==expected,"all fifty loot IDs visible before loading")
    var mask:PackedByteArray
    for id in ids+["tnt"]:
        var big:Texture2D=c._collection_block_glyph(f,id,186)
        var mini:Texture2D=f.resource_glyph(id)
        ck(big!=null and big.get_size()==Vector2(464,464) and big.resource_path==ROOT+"large/"+id+".png",id+" actual hero")
        ck(mini!=null and mini.get_size()==Vector2(232,232) and mini.resource_path==ROOT+"small/"+id+".png",id+" actual unified mini")
        ck(c._collection_large_id==id,id+" only selected large reference")
        ck(f._resource_glyph_recent.size()<=f.RESOURCE_GLYPH_CACHE_LIMIT,id+" bounded mini cache")
        var image:=mini.get_image();image.convert(Image.FORMAT_RGBA8)
        var alpha:=PackedByteArray()
        var raw:=image.get_data()
        for i in range(3,raw.size(),4):alpha.append(raw[i])
        if mask.is_empty():mask=alpha
        ck(alpha==mask,id+" common visible cube silhouette")
    ck(f._result_glyphs.keys()==ids and f._loot_items()==expected,"eviction does not change order or loot")
    var p=DrawProbe.new();p.front=f
    c.profile.collection.seen.clear()
    c._block(p,"amethyst_ore",Vector2(240,207),186)
    ck(p.captured.resource_path==ROOT+"large/stone.png" and p.tint!=Color.WHITE,"unknown hero does not reveal real material")
    c._block(p,"amethyst_ore",Vector2.ZERO,82)
    ck(p.captured.resource_path==ROOT+"small/stone.png","unknown mini does not reveal real material")
    c._icon(p,"tnt",Vector2.ZERO,80)
    ck(p.captured!=null and p.captured.resource_path==ROOT+"small/tnt.png","TNT achievement and challenge use HD block glyph")
    c.world=-1
    ck(c.action(g,"back") and not c.opened and c._collection_large==null,"close clears hero cache")
    f.queue_redraw()
    for i in 3:await process_frame
    ck(f._resource_glyph_recent.is_empty(),"ordinary menu clears mini cache")
    print("Resource UI HD ",checks-bad,"/",checks)
    quit(1 if bad else 0)
