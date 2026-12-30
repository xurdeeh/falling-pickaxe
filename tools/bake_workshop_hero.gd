extends SceneTree

# Source-only reproducible bake from the approved original Godot material code.
const Original:=preload("res://scripts/workshop_material.gd")
const IDS:Array[String]=["wood","stone","copper","gold","diamond","netherite","fire","void","legendary"]
const SOURCES:Dictionary={
    "reference": [Rect2i(300,255,307,210),"res://assets/workshop_r20/craft_iron_backdrop.png","res://assets/workshop_r21/hero_material_mask.png","res://assets/workshop_r21/hero_special_mask.png"],
    "legacy": [Rect2i(145,143,200,136),"res://assets/workshop_scenes/iron.png","res://assets/workshop_scenes/workshop_material_mask.png","res://assets/workshop_scenes/workshop_special_mask.png"],
}

func _initialize()->void:
    call_deferred("_bake")

func _bake()->void:
    var result:Dictionary={}
    for variant:String in SOURCES:
        var entry:Array=SOURCES[variant]
        var material:=Original.new(entry[0])
        var base:=load(entry[1]) as Texture2D
        var mask:=load(entry[2]) as Texture2D
        var special:=load(entry[3]) as Texture2D
        var count:=0
        for id:String in IDS:
            var texture:=material.texture_for(id,base,mask,special)
            if not texture:
                push_error("Unable to generate "+variant+"/"+id)
                quit(1);return
            var image:=texture.get_image()
            if not image or image.is_empty() or image.get_size()!=entry[0].size:
                push_error("Invalid source patch "+variant+"/"+id)
                quit(1);return
            image.convert(Image.FORMAT_RGBA8)
            var path:="res://assets/workshop_prebaked/%s/%s.png"%[variant,id]
            if image.save_png(path)!=OK:
                push_error("Save failed "+path)
                quit(1);return
            var disk:=Image.new()
            if disk.load(path)!=OK:
                push_error("Reload failed "+path)
                quit(1);return
            disk.convert(Image.FORMAT_RGBA8)
            if disk.get_data()!=image.get_data():
                push_error("PNG altered pixels "+path)
                quit(1);return
            var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(image.get_data())
            result[variant+"/"+id]={"rgba_sha256":h.finish().hex_encode(),"width":image.get_width(),"height":image.get_height(),"png_sha256":FileAccess.get_sha256(path)}
            count+=1
            print("bake ",variant,"/",id," ",result[variant+"/"+id])
        if count!=9 or material.texture_for("iron",base,mask,special)!=null or material.build_count!=9:
            push_error("unexpected generator outputs")
            quit(1);return
    var f:=FileAccess.open("res://docs/workshop-prebaked-pixel-manifest.json",FileAccess.WRITE)
    if f==null:
        push_error("Cannot write digest manifest");quit(1);return
    f.store_string(JSON.stringify(result,"  ",true)+"\n")
    print("Workshop offline exact PNG bake ",result.size(),"/18")
    quit(0)
