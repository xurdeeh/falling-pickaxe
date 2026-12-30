extends RefCounted
## Native on-demand tabletop material mapping, never a gameplay texture edit.
## Palette anchors originate in the exact approved sprite RGB manifest.
const PATCH_RECT:=Rect2i(145,143,200,136)
const PALETTES:Dictionary={
    "wood":{"head":[[74,55,24],[170,131,59],[199,159,83]]},
    "stone":{"head":[[60,60,59],[134,136,131],[185,186,181]]},
    "copper":{"head":[[70,31,20],[193,95,62],[245,151,123]]},
    "iron":{},
    "gold":{"head":[[94,68,16],[235,193,35],[255,233,94]]},
    "diamond":{"head":[[18,61,62],[39,199,181],[73,224,206]]},
    "netherite":{"head":[[34,31,34],[98,87,93],[143,131,131]],"shaft":[[48,32,23],[79,54,34],[117,83,48]]},
    "fire":{"head":[[24,22,32],[64,58,66],[86,75,79]],"shaft":[[35,24,25],[68,41,31],[106,62,38]],"molten":[[105,41,31],[171,43,24],[241,89,31]],"ember":[[171,43,24],[241,89,31],[255,176,77]]},
    "void":{"head":[[20,11,37],[59,29,101],[80,43,124]],"shaft":[[22,22,36],[47,44,72],[74,69,101]],"crystal":[[20,11,37],[205,198,132],[241,236,183]]},
}

var patch_rect:=PATCH_RECT
# The shipped Workshop always passes a baked directory and its exact original
# scene. The empty defaults retain the source-only offline generator contract.
var _baked_folder: String=""
var _baked_source: String=""

func _init(rect:Rect2i=PATCH_RECT,baked_folder:String="",baked_source:String="")->void:
    patch_rect=rect
    _baked_folder=baked_folder
    _baked_source=baked_source

var _source_texture:Texture2D
var _source_patch:Image
var _material_mask:Image
var _special_mask:Image
var _cache:Dictionary={}
var build_count:=0 # Number of material cache fills (offline generation or imported load).

func _image_of(tex:Texture2D)->Image:
    if not tex:return null
    var img:=tex.get_image()
    if not img or img.is_empty():return null
    if img.is_compressed() and img.decompress()!=OK:return null
    return img

func _prepare(base:Texture2D,mask:Texture2D,special:Texture2D)->bool:
    if base==_source_texture and _source_patch and _material_mask and _special_mask:return true
    var base_image:=_image_of(base)
    var material:=_image_of(mask)
    var accents:=_image_of(special)
    if not base_image or not material or not accents:return false
    if not Rect2i(Vector2i.ZERO,base_image.get_size()).encloses(patch_rect):return false
    if material.get_size()!=patch_rect.size or accents.get_size()!=patch_rect.size:return false
    _source_texture=base
    _source_patch=base_image.get_region(patch_rect)
    _source_patch.convert(Image.FORMAT_RGBA8)
    _material_mask=material
    _special_mask=accents
    _cache.clear()
    build_count=0
    return true

func _rgb_scale(c:Color,k:float)->Color:
    return Color(clampf(c.r*k,0,1),clampf(c.g*k,0,1),clampf(c.b*k,0,1),1.0)

func _ramp_colors(rgb:Array)->Array[Color]:
    var c:Array[Color]=[]
    for row in rgb:c.append(Color8(int(row[0]),int(row[1]),int(row[2]),255))
    return [_rgb_scale(c[0],.28),c[0],c[1],c[2],_rgb_scale(c[2],1.04)]

func _sample(ramp:Array[Color],l:float)->Color:
    if l<=.22:return ramp[0].lerp(ramp[1],l/.22)
    if l<=.58:return ramp[1].lerp(ramp[2],(l-.22)/.36)
    if l<=.94:return ramp[2].lerp(ramp[3],(l-.58)/.36)
    return ramp[3].lerp(ramp[4],(l-.94)/.06)

func _lamp(c:Color,source:Color,l:float)->Color:
    return Color(clampf(c.r+.10*(source.r-l),0,1),clampf(c.g+.10*(source.g-l),0,1),clampf(c.b+.10*(source.b-l),0,1),1.0)

# Legendary uses the approved authored silhouette and its actual rune/metal
# pixels rather than applying a new recolour to the shared iron tool shape.
func _hero_mask(x:int,y:int)->bool:
    for dy in [-1,0,1]:
        for dx in [-1,0,1]:
            var px:int=clampi(x+dx,0,patch_rect.size.x-1)
            var py:int=clampi(y+dy,0,patch_rect.size.y-1)
            var m:=_material_mask.get_pixel(px,py)
            if maxf(m.r,maxf(m.g,m.b))>.04:return true
    return false

func _legendary_patch()->Texture2D:
    if _cache.has("legendary"):return _cache["legendary"]
    var sprite:=_image_of(load("res://assets/tools/pickaxe_legendary.png") as Texture2D)
    if not sprite or sprite.get_size()!=Vector2i(256,256):return null
    sprite.convert(Image.FORMAT_RGBA8)
    var patch:Image=_source_patch.duplicate()
    var width:=patch_rect.size.x
    var height:=patch_rect.size.y
    var old_mask:=PackedByteArray()
    old_mask.resize(width*height)
    for y in range(height):
        for x in range(width):
            old_mask[y*width+x]=1 if _hero_mask(x,y) else 0
    # The tabletop and walls remain the existing native backdrop, including
    # original ambient shadow. Restore only old iron prop pixels using
    # nearby clean native surface samples, never alter any pixels in assets.
    for y in range(height):
        for x in range(width):
            if old_mask[y*width+x]==0:continue
            var best_dist:=100000
            var second_dist:=100000
            var best:=Color("#1c2028")
            var second:=best
            for direction:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
                for d in range(1,maxi(width,height)):
                    var q:=Vector2i(x,y)+direction*d
                    if q.x<0 or q.x>=width or q.y<0 or q.y>=height:break
                    if old_mask[q.y*width+q.x]!=0:continue
                    var sample:=_source_patch.get_pixelv(q)
                    if d<best_dist:
                        second_dist=best_dist
                        second=best
                        best_dist=d
                        best=sample
                    elif d<second_dist:
                        second_dist=d
                        second=sample
                    break
            if second_dist<100000:
                best=best.lerp(second,clampf(float(best_dist)/(best_dist+second_dist),0,.46))
            patch.set_pixel(x,y,best)
    # A single fixed affine placement is shared by the two native workbench
    # resolutions. The original sprite defines shape and markings; a short
    # shaded extrusion lets it sit in the existing angled voxel tabletop.
    var inverse:=Transform2D(Vector2(1.14,-.152),Vector2(.284,.872),Vector2(-43,30)).affine_inverse()
    var ratio:=Vector2(307,210)/Vector2(patch_rect.size)
    for y in range(height):
        for x in range(width):
            var scene_point:=(Vector2(x,y)+Vector2(.5,.5))*ratio
            var base:=patch.get_pixel(x,y)
            var back:=Vector2i((inverse*(scene_point-Vector2(4,6))).floor())
            if Rect2i(0,0,256,256).has_point(back):
                var shade:=sprite.get_pixelv(back)
                if shade.a>0.0:
                    var dark:=Color(shade.r*.43,shade.g*.43,shade.b*.49,1.0)
                    base=base.lerp(dark,shade.a)
            var front:=Vector2i((inverse*scene_point).floor())
            if Rect2i(0,0,256,256).has_point(front):
                var paint:=sprite.get_pixelv(front)
                if paint.a>0.0:
                    var lit:=Color(minf(1,paint.r*1.04+.013),minf(1,paint.g*.99+.009),paint.b*.96,1.0)
                    base=base.lerp(lit,paint.a)
            patch.set_pixel(x,y,base)
    var texture:=ImageTexture.create_from_image(patch)
    if texture:
        _cache["legendary"]=texture
        build_count+=1
    return texture
func _baked_texture_for(id:String,base:Texture2D)->Texture2D:
    if id=="iron" or (id!="legendary" and not PALETTES.has(id)):return null
    # Never apply the patch over a missing/different backdrop, nor trigger the
    # old GPU readback/dynamic upload when an imported texture is unavailable.
    if not base or base.resource_path!=_baked_source:return null
    if not Rect2i(Vector2i.ZERO,Vector2i(base.get_size())).encloses(patch_rect):return null
    if _cache.has(id):return _cache[id]
    var path:="%s/%s.png"%[_baked_folder,id]
    if not ResourceLoader.exists(path):
        push_warning("Workshop prebaked material unavailable: "+path)
        return null
    var texture:=load(path) as Texture2D
    if not texture or texture.get_size()!=Vector2(patch_rect.size):
        push_warning("Workshop prebaked material invalid: "+path)
        return null
    _cache[id]=texture
    build_count+=1
    return texture

func texture_for(id:String,base:Texture2D,mask:Texture2D,special:Texture2D)->Texture2D:
    if not _baked_folder.is_empty():return _baked_texture_for(id,base)
    # Iron is the raw approved exact source; never process its pixels.
    if id=="legendary":
        if not _prepare(base,mask,special):return null
        return _legendary_patch()
    if id=="iron" or not PALETTES.has(id):return null
    if not _prepare(base,mask,special):return null
    if _cache.has(id):return _cache[id]
    var def:Dictionary=PALETTES[id]
    var ramps:Dictionary={}
    for key in def:ramps[key]=_ramp_colors(def[key])
    var patch:Image=_source_patch.duplicate()
    for y in range(patch_rect.size.y):
        for x in range(patch_rect.size.x):
            var m:=_material_mask.get_pixel(x,y)
            var hw:=m.r
            var sw:=minf(1.0,m.g+m.b) if ramps.has("shaft") else 0.0
            # Explicitly leave original bytes untouched outside relevant masks.
            if hw<=0.0 and sw<=0.0:continue
            var total:=hw+sw
            if total>1.0:
                hw/=total
                sw/=total
                total=1.0
            var source:=_source_patch.get_pixel(x,y)
            var l:=.2126*source.r+.7152*source.g+.0722*source.b
            var head:Color=source
            var shaft:Color=source
            if hw>0.0:
                head=_sample(ramps.head,l)
                var accent:=_special_mask.get_pixel(x,y)
                if ramps.has("molten"):
                    head=head.lerp(_sample(ramps.molten,l),clampf(accent.r/maxf(m.r,.0001),0,1))
                if ramps.has("ember"):
                    head=head.lerp(_sample(ramps.ember,l),clampf(accent.g/maxf(m.r,.0001),0,1))
                if ramps.has("crystal"):
                    head=head.lerp(_sample(ramps.crystal,l),clampf(accent.b/maxf(m.r,.0001),0,1))
                head=_lamp(head,source,l)
            if sw>0.0:shaft=_lamp(_sample(ramps.shaft,l),source,l)
            var result:=Color(source.r*(1-total)+head.r*hw+shaft.r*sw,source.g*(1-total)+head.g*hw+shaft.g*sw,source.b*(1-total)+head.b*hw+shaft.b*sw,source.a)
            patch.set_pixel(x,y,result)
    var texture:=ImageTexture.create_from_image(patch)
    if texture:
        _cache[id]=texture
        build_count+=1
    return texture

func cached_count()->int:return _cache.size()

