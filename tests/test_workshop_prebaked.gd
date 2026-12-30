extends SceneTree

const Original:=preload("res://scripts/workshop_material.gd")
const Workshop:=preload("res://scripts/workshop.gd")
const IDS:Array[String]=["wood","stone","copper","gold","diamond","netherite","fire","void","legendary"]
const SOURCES:Dictionary={
    "reference": [Rect2i(300,255,307,210),"res://assets/workshop_r20/craft_iron_backdrop.png","res://assets/workshop_r21/hero_material_mask.png","res://assets/workshop_r21/hero_special_mask.png"],
    "legacy": [Rect2i(145,143,200,136),"res://assets/workshop_scenes/iron.png","res://assets/workshop_scenes/workshop_material_mask.png","res://assets/workshop_scenes/workshop_special_mask.png"],
}
var checks:=0
var failures:=0
func check(ok:bool,message:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error(message)
func digest(image:Image)->String:
    if not image or image.is_empty():return ""
    image.convert(Image.FORMAT_RGBA8)
    var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(image.get_data())
    return h.finish().hex_encode()
func _initialize()->void:
    call_deferred("_verify")
func _verify()->void:
    var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/workshop-prebaked-pixel-manifest.json"))
    check(manifest.size()==18,"exact 18 prebakes")
    var ui:=Workshop.new()
    for variant:String in SOURCES:
        var entry:Array=SOURCES[variant]
        var renderer:RefCounted=ui._reference_materials if variant=="reference" else ui._tabletop_materials
        var oracle:=Original.new(entry[0])
        var base:=load(entry[1]) as Texture2D
        var mask:=load(entry[2]) as Texture2D
        var special:=load(entry[3]) as Texture2D
        var base_hash:=digest(base.get_image())
        check(renderer.texture_for("iron",base,null,null)==null,variant+" iron never overlays")
        check(renderer.texture_for("invalid",base,null,null)==null,variant+" invalid never overlays")
        var unique:Dictionary={}
        for id:String in IDS:
            var key:=variant+"/"+id
            var path:="res://assets/workshop_prebaked/"+key+".png"
            var expected:Dictionary=manifest[key]
            # Runtime calls must work with no input mask/CPU image readback.
            var actual:Texture2D=renderer.texture_for(id,base,null,null)
            var old:Texture2D=oracle.texture_for(id,base,mask,special)
            check(actual!=null,key+" production loads prebake without mask")
            check(old!=null,key+" original generator renders")
            if not actual or not old:continue
            check(actual is CompressedTexture2D and actual.resource_path==path,key+" imported lossless texture")
            check(actual.get_size()==Vector2(entry[0].size),key+" patch size")
            var got:=digest(actual.get_image())
            var before:=digest(old.get_image())
            check(got==before and got==expected.rgba_sha256,key+" all RGBA pixel bytes identical")
            check(FileAccess.get_sha256(path)==expected.png_sha256,key+" exact PNG digest")
            check(renderer.texture_for(id,base,null,null)==actual,key+" repeated call same cache object")
            check(renderer.texture_for(id,null,null,null)==null,key+" no patch when approved scene missing")
            check(renderer.texture_for(id,mask,null,null)==null,key+" no patch on wrong scene")
            unique[got]=true
        check(unique.size()==9,variant+" distinct approved styles")
        check(renderer.build_count==9 and renderer.cached_count()==9,variant+" nine cached imports")
        check(digest(base.get_image())==base_hash,variant+" approved source unmodified")
    ui.free()
    print("Workshop prebaked exact parity ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
