extends SceneTree
const Fixtures=preload("res://tests/stage54b_legacy_fixtures.gd")
# Independent real scene / real state / actual touch suite. All profiles in
# memory. Synthetic ledger fixtures are not claims of gameplay balance.
const TOOLS=["wood","stone","copper","iron","gold","diamond","netherite","fire","void"]
const TABS=["craft","upgrades","worlds"]
# Historical 0.5.35 generated UI alpha: e3b65efa3b69e01193802399b538bda897ebbc52d0cb1b3430d568525932fb8d
# Current approved L bake: actual mesh, same alpha for every resource.
const ALPHA="141dc3c8b3330eabea32d57b9b4ffc236f3ffa8cc94bd96da017796b47c009fe"
const BASE="res://assets/workshop_r20/craft_iron_backdrop.png"
const MASK="res://assets/workshop_r21/hero_material_mask.png"
const PATCH=Rect2i(300,255,307,210)
var checks:=0
var failed:=0
var resources:Dictionary={}
var tools:Dictionary={}
var heroes:Dictionary={}
var cache:Dictionary={}
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:failed+=1;printerr("FAIL: ",msg)
func _initialize()->void:run.call_deferred()
func valid(c:Variant)->bool:return is_instance_valid(c)
func c(ui:Control,k:String)->Control:return ui.get_control(k)
func descendants(n:Node)->Array[Node]:
    var out:Array[Node]=[]
    if not valid(n):return out
    for ch in n.get_children():out.append(ch);out.append_array(descendants(ch))
    return out
func has_prop(o:Object,k:String)->bool:
    for p in o.get_property_list():
        if p.name==k:return true
    return false
func img(t:Texture2D)->Image:
    if not t:return null
    var i:=t.get_image()
    if not i:return null
    if i.is_compressed() and i.decompress()!=OK:return null
    i.convert(Image.FORMAT_RGBA8);return i
func digest(b:PackedByteArray)->String:
    var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(b);return h.finish().hex_encode()
func alpha(i:Image)->String:
    var b:=i.get_data();var a:=PackedByteArray();a.resize(i.get_width()*i.get_height())
    for x in range(a.size()):a[x]=b[x*4+3]
    return digest(a)
func raw(ui:Control,n:Control)->Rect2:
    var canvas:Control=ui.get_node("SafeCanvas")
    return canvas.get_global_transform_with_canvas().affine_inverse()*(n.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,n.size))
func inside(r:Rect2,s:Rect2,pad:float=0)->bool:return r.grow(-pad+.01).encloses(s)
func rect_eq(a:Rect2,b:Rect2)->bool:return a.position.distance_to(b.position)<.02 and a.size.distance_to(b.size)<.02
func color_eq(a:Color,b:Color)->bool:return absf(a.r-b.r)<.006 and absf(a.g-b.g)<.006 and absf(a.b-b.b)<.006
func fit(l:Label)->bool:
    if not valid(l):return false
    var f:Font=l.get_theme_font("font");var s:=l.get_theme_font_size("font_size")
    return f.get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,s).x<=l.size.x+1 and f.get_height(s)<=l.size.y+1
# Exact numeric ink estimate from actual TextServer glyph boxes minus 1px
# transparent raster padding; native Label line metrics alone overestimate.
func ink(ui:Control,l:Label)->Rect2:
    if not valid(l) or l.text.is_empty():return Rect2()
    var f:Font=l.get_theme_font("font");var s:=l.get_theme_font_size("font_size")
    var rid:RID=f.get_rids()[0];var ts:=TextServerManager.get_primary_interface()
    var tw:=f.get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,s).x
    var x:=l.size.x-tw if l.horizontal_alignment==HORIZONTAL_ALIGNMENT_RIGHT else ((l.size.x-tw)*.5 if l.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER else 0.0)
    var y:=f.get_ascent(s)+(l.size.y-f.get_height(s))*.5
    var r:=Rect2()
    for ch in l.text:
        var g:=ts.font_get_glyph_index(rid,s,String(ch).unicode_at(0),0)
        ts.font_render_glyph(rid,Vector2i(s,0),g)
        var q:=Rect2(Vector2(x,y)+ts.font_get_glyph_offset(rid,Vector2i(s,0),g),ts.font_get_glyph_size(rid,Vector2i(s,0),g)).grow(-1)
        if q.has_area():r=q if not r.has_area() else r.merge(q)
        x+=ts.font_get_glyph_advance(rid,s,g).x
    var canvas:Control=ui.get_node("SafeCanvas")
    return canvas.get_global_transform_with_canvas().affine_inverse()*(l.get_global_transform_with_canvas()*r)
func contact(p:Vector2,id:int,down:bool)->void:
    var e:=InputEventScreenTouch.new();e.position=p;e.index=id;e.pressed=down;root.push_input(e,true)
func center(n:Control)->Vector2:return n.get_global_transform_with_canvas()*(n.size*.5)
func tap(ui:Control,key:String)->bool:
    var n:=c(ui,key)
    if not valid(n):check(false,"missing native tap "+key);return false
    var p:=center(n);contact(p,0,true);contact(p,0,false);return true
func select_tool(ui:Control,id:String)->void:
    if not valid(c(ui,"tool_"+id)):tap(ui,"tool_page");await process_frame
    tap(ui,"tool_"+id);await process_frame
    check(ui.highlighted_tool==id,"real highlighted tool "+id)
func bank(m:RefCounted,loot:Dictionary,floor:bool=false)->bool:
    var token:=-1;var count:=0
    for id in loot:
        for i in range(int(loot[id])):
            if token<0:
                var r:Dictionary=m.begin_run()
                if r.is_empty():return false
                token=int(r.token);count=0
            if not m.record_block(String(id),token):return false
            count+=1
            if count==400:
                if not m.finish_run(20,false,token):return false
                token=-1
    if token<0 and floor:
        var r:Dictionary=m.begin_run()
        if r.is_empty():return false
        token=int(r.token)
    return token<0 or m.finish_run(44 if floor else 20,floor,token)
func debit(a:Dictionary,b:Dictionary,cost:Dictionary)->bool:
    for id in a.resources:
        if int(b.resources[id])!=int(a.resources[id])-int(cost.get(id,0)):return false
    return true
func ref(ui:Control,tag:String)->bool:
    var cv:Control=ui.get_node("SafeCanvas")
    check(cv.size==Vector2(880,1787),"all actual tiers/tabs same approved source canvas "+tag)
    check(absf(cv.scale.x-cv.scale.y)<.001 and cv.scale.x>0,"uniform contain "+tag)
    return cv.size==Vector2(880,1787)
func cube(n:Control)->Control:
    for ch in descendants(n):
        if ch is Control and has_prop(ch,"display_texture") and has_prop(ch,"tex"):return ch
    return null
func resource(ui:Control,m:RefCounted,id:String,n:Control,tag:String,recipe:bool=false)->void:
    check(valid(n),"actual resource cube "+id+" "+tag)
    if not valid(n):return
    var original:Texture2D=n.get("tex");var display:Texture2D=n.get("display_texture")
    check(original!=null and original.resource_path==m.get_resource_defs()[id].texture,"original gameplay material binding "+id+" "+tag)
    var path:="res://assets/collection_glyphs/small/"+id+".png"
    var right:bool=display!=null and display.resource_path==path
    check(right,"exact UI-only material glyph / no fallback "+id+" "+tag)
    if not right or display.resource_path!=path:return
    var im:=img(display)
    check(im!=null and im.get_size()==Vector2i(232,232) and alpha(im)==ALPHA,"same HD 232px alpha silhouette "+id+" "+tag)
    if im:
        var h:=digest(im.get_data())
        if resources.has(id):check(resources[id]==h,"same material pixels wherever displayed "+id+" "+tag)
        else:resources[id]=h
        if id=="grass":
            # Approved ortho camera projects top UV onto these subpixel corners.
            var inv:=Transform2D(Vector2(115.5,42.2),Vector2(-97.3,50.1),Vector2(106.9,2.0)).affine_inverse()
            var tested:=0;var bad:=0
            for y in range(116):
                for x in range(232):
                    var uv:=inv*Vector2(x+.5,y+.5);var p:=im.get_pixel(x,y)
                    if uv.x>.04 and uv.x<.96 and uv.y>.04 and uv.y<.96 and p.a>.95:
                        tested+=1
                        if p.g<p.r or p.g<p.b:bad+=1
            check(tested>8000 and bad==0,"grass inner top fully green "+tag)
func hero(ui:Control,m:RefCounted,id:String,tag:String,pixels:bool=false)->void:
    var h:=c(ui,"hero");var scene:=c(ui,"hero_scene") as TextureRect
    check(valid(h) and valid(scene),"equipped actual hero "+tag)
    if not valid(h) or not valid(scene):return
    check(h.get("tool_id")==id and h.get("source_texture").resource_path==m.get_tool_defs()[id].texture,"hero exact equipped, not preview "+id+" "+tag)
    check(scene.texture.resource_path==BASE and h.get("tabletop_scene_texture")==scene.texture,"approved source scene, no old fallback "+id+" "+tag)
    if scene.texture.resource_path!=BASE:return
    var overlay:=c(ui,"hero_material") as TextureRect;var t:Texture2D=h.get("material_texture")
    if id=="iron":check(not valid(overlay) and t==null,"iron exact identity "+tag);return
    check(valid(overlay) and t!=null and overlay.texture==t,"native actual material patch "+id+" "+tag)
    if not valid(overlay) or not t:return
    check(rect_eq(raw(ui,overlay),Rect2(Vector2(PATCH.position)+raw(ui,scene).position,Vector2(PATCH.size))) and t.get_size()==Vector2(PATCH.size),"exact R16 patch geometry "+id+" "+tag)
    if cache.has(id):check(cache[id]==t.get_instance_id(),"cached patch reused across tabs "+id+" "+tag)
    else:cache[id]=t.get_instance_id()
    if not pixels or heroes.has(id):return
    var b:=img(scene.texture);var out:=img(t)
    var mask:=img(load(MASK) as Texture2D) if ResourceLoader.exists(MASK) else null
    if not b or not out or not mask or out.get_size()!=PATCH.size or mask.get_size()!=PATCH.size:check(false,"hero current source/mask dimensions "+id);return
    var src:=b.get_region(PATCH);var changed:=0;var escaped:=0;var heads:=0;var shafts:=0;var same_alpha:=true
    var special:=id in ["netherite","fire","void"]
    for y in range(PATCH.size.y):
        for x in range(PATCH.size.x):
            var a:=src.get_pixel(x,y);var q:=out.get_pixel(x,y);var k:=mask.get_pixel(x,y)
            if a.a!=q.a:same_alpha=false
            if a!=q:
                changed+=1
                if k.r>0:heads+=1
                if k.r<=0 and k.g+k.b>0:shafts+=1
                if k.r<=0 and (not special or k.g+k.b<=0):escaped+=1
    check(changed>6000 and heads>6000 and escaped==0 and same_alpha,"hero native patch outside-mask bytes and alpha preserved "+id)
    check(shafts>8000 if special else shafts==0,"shaft recolor only intended special tiers "+id)
    heroes[id]=digest(out.get_data())
func tool(ui:Control,m:RefCounted,id:String,tag:String,recipe:bool=false)->void:
    var icon:=c(ui,"recipe_result_icon" if recipe else "tool_icon_"+id) as TextureRect
    var box:=c(ui,"recipe_result" if recipe else "tool_"+id)
    check(valid(icon) and valid(box),"native actual tool glyph "+id+" "+tag)
    if not valid(icon) or not valid(box):return
    var src:Texture2D=icon.get_meta("source_texture") if icon.has_meta("source_texture") else null
    check(src!=null and src.resource_path==m.get_tool_defs()[id].texture,"original exact tool source "+id+" "+tag)
    check(icon.texture!=null and (icon.texture.resource_path=="res://assets/workshop_tool_glyphs/"+id+".png" or recipe and id=="gold" and icon.texture.resource_path=="res://assets/workshop_tool_glyphs/gold_result.png"),"all9 UI exact tool glyph/no fallback "+id+" "+tag)
    check(inside(raw(ui,box),raw(ui,icon),6) and icon.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED,"complete tool aspect-fit with padding "+id+" "+tag)
    if not recipe:
        if icon.texture:tools[id]=digest(img(icon.texture).get_data())
        var badge:=c(ui,"tool_badge_"+id);var equipped:bool=m.snapshot().selected_tool==id;var eligible:bool=m.can_craft(id)
        check(valid(badge)==(equipped or eligible),"actual equipped/craftable badge no false dot "+id+" "+tag)
        if valid(badge):check(badge.get("kind")==("equipped" if equipped else "craftable") and inside(raw(ui,box),raw(ui,badge),2),"correct padded badge "+id+" "+tag)
func expected_count(value:int)->String:
    var raw:=str(value)
    while raw.length()>3 and raw.find(" ")<0:
        var groups:Array[String]=[]
        while raw.length()>3:
            groups.push_front(raw.right(3));raw=raw.left(raw.length()-3)
        groups.push_front(raw)
        return " ".join(groups)
    return raw

func quantity(l:Label,m:RefCounted,id:String,cost:int,tag:String)->void:
    var have:=int(m.snapshot().resources[id])
    check(valid(l) and l.text==expected_count(have)+"/"+expected_count(cost) and fit(l),"actual full live amount fits "+id+" "+tag)
    if valid(l):check(color_eq(l.get_theme_color("font_color"),Color("#b0e65f") if have>=cost else Color("#f07878")),"actual per-material enough/shortage "+id+" "+tag)
func recipe(ui:Control,m:RefCounted,id:String,tag:String)->void:
    var state:Dictionary=m.snapshot();var owned:bool=state.tools[id].owned;var selected:bool=state.selected_tool==id
    var b:=c(ui,"craft_action") as Button
    var allowed:bool=m.can_equip(id) and not selected if owned else m.can_craft(id)
    var d:Dictionary=m.get_tool_defs()[id]
    if selected:
        var stats:Dictionary=m.get_tool_stats(id)
        check(not valid(b) and not valid(c(ui,"recipe_result")),"no duplicate or disabled action "+tag)
        for key in ["craft_title","craft_durability","craft_efficiency","craft_mastery","craft_rank_durability","craft_rank_efficiency","craft_rank_mastery","craft_power"]:
            var label:=c(ui,key) as Label
            check(valid(label) and fit(label),"equipped stats fit "+key+" "+tag)
        check(c(ui,"craft_power").get("text")==str(stats.power) and c(ui,"craft_durability").get("text")=="Прочность" and c(ui,"craft_efficiency").get("text")=="Эффективность" and c(ui,"craft_mastery").get("text")=="Мастерство","equipped stats "+tag)
        for kind in ["durability","efficiency","mastery"]:
            var rank:int=stats[kind+"_rank"]
            check(c(ui,"craft_rank_"+kind).get("text")=="%d/6"%rank,"live rank "+tag)
            var gauge:=c(ui,"craft_gauge_"+kind)
            check(valid(gauge) and gauge.scale.is_equal_approx(Vector2(.505,1.0)) and not raw(ui,gauge).intersects(raw(ui,c(ui,"craft_rank_"+kind))),"gauge clear of rank "+tag)
            for i in 6:
                check(valid(gauge) and gauge.filled(i)==(i<rank),"filled cells "+tag)
        return
    var expected_caption:="Экипировать" if owned else "Создать"
    var locked:=false
    if not owned:
        var required:=String(d.get("requires",""));var world:=String(d.get("world",""))
        if not required.is_empty() and (not state.tools[required].owned or state.tools[required].durability_rank<6 or state.tools[required].efficiency_rank<6 or state.tools[required].mastery_rank<6):
            var required_name:=String(m.get_tool_defs()[required].name)
            var names:Dictionary={"wood":"деревянную","stone":"каменную","copper":"медную","iron":"железную","gold":"золотую","diamond":"алмазную","netherite":"незеритовую","fire":"огненно-обсидиановую"}
            var headline:="Прокачайте %s кирку"%names[required] if state.tools[required].owned else "Нужна %s кирка"%required_name.to_lower().trim_suffix(" кирка")
            var ranks:Dictionary=state.tools[required]
            var missing:Array[String]=[]
            if ranks.durability_rank<6:missing.append("Прочность %d/6"%ranks.durability_rank)
            if ranks.efficiency_rank<6:missing.append(("Эфф." if ranks.durability_rank<6 and ranks.mastery_rank<6 else "Эффективность")+" %d/6"%ranks.efficiency_rank)
            if ranks.mastery_rank<6:missing.append("Мастерство %d/6"%ranks.mastery_rank)
            expected_caption=headline if missing.is_empty() else headline+"\n"+" · ".join(missing)
            locked=true
        elif not world.is_empty() and not state.worlds[world]:
            expected_caption="Нужен мир: "+String(m.get_world_defs()[world].name)
            locked=true
    check(valid(b) and b.disabled!=allowed and b.text==expected_caption,"actual craft/equip gate and caption "+id+" "+tag)
    var lock:=c(ui,"craft_lock")
    check(valid(lock)==locked,"lock only actual unmet prerequisite "+id+" "+tag)
    if locked and valid(lock):
        check(lock.mouse_filter==Control.MOUSE_FILTER_IGNORE and inside(raw(ui,b),raw(ui,lock),4),"decorative native lock safely within disabled action "+id+" "+tag)
    var title:=c(ui,"craft_title") as Label
    var hp:=c(ui,"craft_durability") as Label
    check(valid(title) and valid(hp) and fit(title) and fit(hp) and hp.text==Fixtures.stats_caption(m,id),"real title + HP fit "+id+" "+tag)
    if valid(title) and valid(hp):
        var ti:=ink(ui,title);var hi:=ink(ui,hp);var out:=c(ui,"recipe_result")
        check(title.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER and hp.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER and absf(raw(ui,title).get_center().x-440.0)<.05 and absf(raw(ui,hp).get_center().x-440.0)<.05,"centered header bands "+id+" "+tag)
        check(ti.end.y<=hi.position.y-2 and hi.end.y<=raw(ui,out).position.y-2,"real glyph ink entirely separate from title, durability and frames "+id+" "+tag)
    tool(ui,m,id,tag,true)
    var cost:Dictionary=m.get_tool_defs()[id].recipe
    if owned:
        for mat in cost:
            check(not valid(c(ui,"ingredient_"+String(mat))) and not valid(c(ui,"ingredient_count_"+String(mat))),"owned tool hides obsolete recipe "+id+" "+String(mat)+" "+tag)
        check(not valid(c(ui,"r20_arrow_recipe_arrow")),"owned tool has no recipe arrow "+id+" "+tag)
        var output:=c(ui,"recipe_result")
        check(valid(output) and absf(raw(ui,output).get_center().x-440.0)<.05,"owned tool result centered "+id+" "+tag)
        return
    for mat in cost:
        var slot:=c(ui,"ingredient_"+String(mat));var n:=cube(slot);var l:=c(ui,"ingredient_count_"+String(mat)) as Label
        resource(ui,m,String(mat),n,tag,true);quantity(l,m,String(mat),int(cost[mat]),tag)
        if valid(slot) and valid(n) and valid(l):
            check(inside(raw(ui,slot),raw(ui,n),5) and not raw(ui,n).intersects(ink(ui,l)),"recipe cube separate from actual numeric ink "+String(mat)+" "+tag)
func upgrade(ui:Control,m:RefCounted,id:String,tag:String)->void:
    var owned:bool=m.snapshot().tools[id].owned;var stats:Dictionary=m.get_tool_stats(id)
    for k in ["durability","efficiency","mastery"]:
        var b:=c(ui,"upgrade_"+k) as Button;var rank:=int(stats[k+"_rank"])
        if owned and stats.durability_rank==6 and stats.efficiency_rank==6 and not valid(b):
            var rank_label:=c(ui,"upgrade_rank_"+k) as Label
            check(not m.can_upgrade(id,k) and valid(rank_label) and rank_label.text=="6/6" and (valid(c(ui,"max_upgrade_next")) or valid(c(ui,"max_upgrade_status"))),"completed upgrade card "+id+" "+k+" "+tag)
        else:
            check(valid(b) and b.disabled!=m.can_upgrade(id,k) and b.text==("Максимум" if rank>=6 else "Улучшить"),"real upgrade action/rank gate "+id+" "+k+" "+tag)
        var r:=c(ui,"upgrade_rank_"+k) as Label
        check(valid(r) and r.text=="%d/6"%rank and fit(r),"separate actual rank "+id+" "+k+" "+tag)
        var cost:Dictionary=m.get_upgrade_cost(id,k) if owned else {}
        for mat in cost:
            var l:=c(ui,"upgrade_cost_"+k+"_"+String(mat)) as Label
            var n:=c(ui,"upgrade_glyph_"+k+"_"+String(mat))
            var chip:=c(ui,"upgrade_cost_chip_"+k+"_"+String(mat))
            quantity(l,m,String(mat),int(cost[mat]),tag);resource(ui,m,String(mat),n,tag)
            if valid(n) and valid(chip) and valid(l):
                check(raw(ui,n).size.distance_to(Vector2(46,46))<.05,"upgrade glyph46 "+id+" "+k+" "+String(mat)+" "+tag)
                check(inside(raw(ui,chip),raw(ui,n),1) and not raw(ui,n).intersects(ink(ui,l)),"upgrade glyph/count ink disjoint "+id+" "+k+" "+String(mat)+" "+tag)
func world_crop(node:TextureRect,source_path:String,id:String,banner:bool)->bool:
    if not valid(node):return false
    var a:=node.texture as AtlasTexture
    if not a or not a.atlas:return false
    var origins:Dictionary={"ordinary":125.0,"fire":150.0,"void":112.0} if banner else {"ordinary":95.0,"fire":90.0,"void":60.0}
    var sz:=a.atlas.get_size()
    var height:=sz.x*node.size.y/node.size.x
    var y:=clampf(sz.y*float(origins[id])/1846.0,0.0,sz.y-height)
    return a.atlas.resource_path==source_path and node.get_meta("source_texture",null)==a.atlas and a.filter_clip and a.margin==Rect2() and a.region.is_equal_approx(Rect2(0,y,sz.x,height)) and Rect2(Vector2.ZERO,sz).encloses(a.region)
func worlds(ui:Control,m:RefCounted,tag:String)->void:
    var state:Dictionary=m.snapshot()
    check(not valid(c(ui,"hero")) and not valid(c(ui,"hero_scene")),"Worlds no wrong tabletop hero "+tag)
    for key in ["inventory_panel","inventory_header","inventory_slot_0","inventory_slot_13","inventory_prev","inventory_next","inventory_page_label"]:
        check(not valid(c(ui,key)),"no inventory on Worlds "+key+tag)
    var p:=c(ui,"world_panorama") as Panel;var n:=c(ui,"world_panorama_texture") as TextureRect
    check(valid(p) and valid(n),"expanded panorama node "+tag)
    if valid(p) and valid(n):
        var style:StyleBox=p.get_theme_stylebox("panel")
        check(rect_eq(raw(ui,p),Rect2(20,66,840,416)) and n.position==Vector2(16,16) and n.size==Vector2(808,384),"expanded panorama framing "+tag)
        check(world_crop(n,m.get_world_defs()[state.selected_world].texture,state.selected_world,true) and n.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_COVERED,"selected world actual art/crop "+tag)
        check(style is StyleBoxTexture and style.texture.resource_path=="res://assets/workshop_r20/skins/panel.png" and inside(raw(ui,p),raw(ui,n),15),"metal workshop frame around panorama "+tag)
    for id in ["ordinary","fire","void"]:
        var b:=c(ui,"world_"+id) as Button
        check(valid(b) and b.disabled==(not m.can_select_world(id) or state.selected_world==id),"actual selected/locked world state "+id+" "+tag)
        var thumb:=c(ui,"world_thumb_"+id) as TextureRect;var title:=c(ui,"world_title_"+id) as Label
        check(world_crop(thumb,m.get_world_defs()[id].texture,id,false) and valid(title) and title.text==m.get_world_defs()[id].name and fit(title),"actual world names/art readable "+id+" "+tag)
func hits(ui:Control,physical:Vector2i,safe:Rect2,tag:String)->void:
    check(ui.layout_inside_safe_area(),"native safe area "+tag)
    var view:Vector2=root.get_visible_rect().size
    var factor:=minf(float(physical.x)/view.x,float(physical.y)/view.y)
    var bs:Array[Button]=[]
    for n in descendants(ui):
        if n is Button and n.is_visible_in_tree() and not n.disabled:
            bs.append(n);var r:Rect2=n.get_global_rect()
            check(r.size.x*factor>=47.5 and r.size.y*factor>=47.5,"actual >=48 physical touch "+String(n.name)+" "+tag+" "+str(r.size*factor))
            check(inside(safe,r),"actual hit inside safe "+String(n.name)+" "+tag)
            check(ui._button_at(center(n))==n,"actual center dispatch "+String(n.name)+" "+tag)
    for i in range(bs.size()):
        for j in range(i+1,bs.size()):
            check(not bs[i].get_global_rect().grow(-.01).intersects(bs[j].get_global_rect().grow(-.01)),"no overlapping enabled hits "+String(bs[i].name)+"/"+String(bs[j].name)+" "+tag)
func visible_keys(m:RefCounted)->Array[String]:
    var out:Array[String]=[];var state:Dictionary=m.snapshot()
    for id in state.resources:
        if id!="tnt" and int(state.resources[id])>0:out.append(String(id))
    return out
func inventory(ui:Control,m:RefCounted,tag:String,compact:bool=false)->void:
    var keys:=visible_keys(m);var pages:=maxi(1,ceili(float(keys.size())/14))
    check(ui._inventory_keys()==keys,"only actual banked materials "+tag)
    var prev:=c(ui,"inventory_prev");var next:=c(ui,"inventory_next");var count:=c(ui,"inventory_page_label") as Label;var header:=c(ui,"inventory_header")
    check(not valid(c(ui,"inventory_mode")) and valid(prev)==(pages>1) and valid(next)==(pages>1) and valid(count)==(pages>1),"pager only actual pages, no last-run filter "+tag)
    var single:bool=ui.active_tab=="craft" and ui.highlighted_tool==m.snapshot().selected_tool and keys.size()<=7
    check(valid(c(ui,"inventory_slot_7"))==(not single),"second row only when needed "+tag)
    check(rect_eq(raw(ui,header),Rect2(23,1207 if single else 1097,836 if pages==1 else (477 if compact else 565),79)),"full-width single page or exact split multi page "+tag)
    if pages==1:
        var label:=c(ui,"inventory_title")
        check(absf(raw(ui,label).get_center().x-441.0)<.05 and not valid(c(ui,"inventory_pager")) and not valid(ui._button_at(header.get_global_transform_with_canvas()*Vector2(806,39))),"single plaque centered with no stale page action "+tag)
    if valid(count):
        check(count.text=="%d/%d"%[ui.page+1,pages] and fit(count) and not valid(ui._button_at(center(count))),"actual inert page count "+tag)
        for b in [prev,next]:
            check(not raw(ui,b).grow(-.01).intersects(raw(ui,count)) and not raw(ui,b).grow(-.01).intersects(raw(ui,header)),"pager hit clear of count/title "+tag)
            if valid(c(ui,"craft_action")):check(not raw(ui,b).grow(-.01).intersects(raw(ui,c(ui,"craft_action"))),"pager clear of craft action "+tag)
    var state:Dictionary=m.snapshot()
    for i in range(7 if single else 14):
        var slot:=c(ui,"inventory_slot_"+str(i));check(valid(slot),"actual inventory cell "+str(i)+" "+tag)
        if not valid(slot):continue
        if valid(prev):check(not raw(ui,slot).grow(-.01).intersects(raw(ui,prev)) and not raw(ui,slot).grow(-.01).intersects(raw(ui,next)),"cell clear of page hit "+str(i)+" "+tag)
        var ix:int=ui.page*14+i;var n:=cube(slot);var l:=c(ui,"inventory_quantity_"+str(i)) as Label
        var rim:=slot.get_theme_stylebox("panel")
        check((rim is StyleBoxFlat if ix>=keys.size() else rim is StyleBoxTexture),"inventory rim matches occupancy "+tag)
        if ix>=keys.size():check(not valid(n) and not valid(l),"empty cells no invented qty "+tag);continue
        var id:=keys[ix];resource(ui,m,id,n,tag)
        check(valid(l) and l.text==expected_count(int(state.resources[id])) and fit(l),"actual full bank quantity "+id+" "+tag)
        if valid(n) and valid(l):
            var r:=raw(ui,n);var sr:=raw(ui,slot);var target:=53.0 if compact else 57.0
            check(absf(r.size.x-target)<.05 and absf(r.size.y-target)<.05,"approved inventory glyph size "+id+" "+tag+" actual="+str(r.size))
            check(absf(r.get_center().x-sr.get_center().x)<.05 and absf(r.position.y-sr.position.y-12)<.05 and inside(sr,r,4),"centered padded inventory glyph "+id+" "+tag)
            check(not r.intersects(ink(ui,l)) and inside(sr,ink(ui,l),3),"inventory image and actual quantity ink separate "+id+" "+tag)
func all_pages(ui:Control,m:RefCounted,tag:String,compact:bool=false)->void:
    var state:Dictionary=m.snapshot();var latest:Dictionary=m.latest_run.duplicate(true);var loot:Dictionary=m.latest_loot.duplicate(true)
    for attempt in range(4):
        if ui.page<=0 or not tap(ui,"inventory_prev"):break
        await process_frame
    var pages:=maxi(1,ceili(float(visible_keys(m).size())/14))
    for page in range(pages):
        check(ui.page==page,"actual page reach "+tag+" "+str(page));inventory(ui,m,tag+" page"+str(page),compact)
        if page+1<pages:
            if not tap(ui,"inventory_next"):break
            await process_frame
    for attempt in range(4):
        if ui.page<=0 or not tap(ui,"inventory_prev"):break
        await process_frame
    check(m.snapshot()==state and m.latest_run==latest and m.latest_loot==loot,"paging preserves profile and last-run raw data "+tag)
func shared(ui:Control)->Dictionary:
    var d:Dictionary={}
    for key in ["header_panel","tab_craft","tab_upgrades","tab_worlds","play","mine_icon_pair","mine_label"]:
        var n:=c(ui,key)
        if valid(n):d[key]=raw(ui,n)
    return d
func g_ready(dim:Vector2i,literal:bool)->Node:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED if literal else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=dim if literal else Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=dim
    await process_frame
    var g:Node=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";root.add_child(g);await process_frame
    return g
func budget(m:RefCounted,price:Dictionary)->bool:
    # Give only required missing units through the production run ledger;
    # prices, purchase, debit and all GUI actions remain authoritative.
    var missing:Dictionary={}
    for k in price:
        var qty:int=int(price[k])-int(m.snapshot().resources[k])
        if qty>0:missing[k]=qty
    return bank(m,missing)
func ordinary(m:RefCounted)->bool:
    var initial:Dictionary={}
    for id in m.snapshot().resources.keys().slice(0,16):
        if id!="tnt":initial[id]=20
    # Retain historical high-quantity labels and the genuine coal shortage.
    initial.merge({"stone":5500,"dark_stone":1800,"gold_ore":700,"iron_ore":260,"copper_ore":140,"coal_ore":19,"diamond_ore":650,"emerald_ore":240,"amethyst_ore":220,"obsidian":230},true)
    return bank(m,initial,true)
func fire(m:RefCounted)->bool:
    var initial:Dictionary={}
    for id in ["fire_stone","basalt","blackstone","soul_sand","quartz_ore","glowstone","fire_ore","magma","nether_bricks","red_nether_bricks","soul_soil","crimson_nylium","warped_nylium","shroomlight","bone_block"]:initial[id]=20
    initial.fire_stone=800;initial.fire_ore=500
    return bank(m,initial,true)
func void_bank(m:RefCounted)->bool:
    var initial:Dictionary={}
    for id in ["end_stone","purpur","void_crystal","end_stone_bricks","purpur_pillar","chorus_plant","chorus_flower","crying_obsidian","magenta_glass","purple_shulker","bedrock","end_portal_frame"]:initial[id]=20
    initial.end_stone=400;initial.void_crystal=300
    return bank(m,initial,true)
func held_resize(ui:Control,m:RefCounted,safe:Rect2,tag:String)->void:
    var before:Dictionary=m.snapshot();var b:=c(ui,"craft_action")
    if not valid(b):return
    var old:=center(b);contact(old,0,true);ui.set_safe_area(safe.grow(-3));await process_frame
    var current:=c(ui,"craft_action")
    if valid(current):
        var p:=center(current);contact(p,1,true);contact(p,1,false)
    contact(old,0,false);await process_frame
    check(m.snapshot()==before,"held resize and second finger cannot duplicate purchase "+tag)
    ui.set_safe_area(safe);await process_frame
func buy_equip(ui:Control,m:RefCounted,id:String,tag:String)->void:
    await select_tool(ui,id)
    var old:String=m.snapshot().selected_tool
    hero(ui,m,old,tag+" preview")
    if not m.snapshot().tools[id].owned:
        var before:Dictionary=m.snapshot();var price:Dictionary=m.get_tool_defs()[id].recipe
        check(m.can_craft(id),"fixture can afford "+id);recipe(ui,m,id,tag)
        tap(ui,"craft_action");await process_frame
        var after:Dictionary=m.snapshot()
        check(after.tools[id].owned and after.selected_tool==old and debit(before,after,price),"actual craft exact debit/no autoequip "+id)
        hero(ui,m,old,tag+" craft only")
    if old!=id:
        var before:Dictionary=m.snapshot();tap(ui,"craft_action");await process_frame
        check(m.snapshot().selected_tool==id and m.snapshot().resources==before.resources,"actual deliberate equip no charge "+id)
    ref(ui,tag+" "+id);hero(ui,m,id,tag+" equipped",true)
func unique(a:Array)->int:
    var d:Dictionary={}
    for v in a:d[v]=true
    return d.size()
func full()->void:
    var dim:=Vector2i(880,1787);var safe:=Rect2(0,0,880,1787);var tag:="880x1787"
    cache.clear()
    var g:Node=await g_ready(dim,true);var m:RefCounted=g.progression
    m._state.resources.tnt=23
    check(ordinary(m),"actual ordinary ledger fixture");check(g.open_workshop(),"real game opens workshop")
    var ui:Control=g.workshop;ui.set_safe_area(safe);await process_frame
    ref(ui,tag+" wood");hero(ui,m,"wood",tag,true);hits(ui,dim,safe,tag+" initial")
    for id in TOOLS.slice(0,5):tool(ui,m,id,tag)
    var before:Dictionary=m.snapshot()
    tap(ui,"tool_page");await process_frame
    for id in TOOLS.slice(5,9):tool(ui,m,id,tag)
    check(m.snapshot()==before,"tool pager never equips or spends");hero(ui,m,"wood",tag+" late preview")
    tap(ui,"tool_page");await process_frame
    await select_tool(ui,"iron");recipe(ui,m,"iron",tag+" locked precursor")
    await select_tool(ui,"void");recipe(ui,m,"void",tag+" locked long precursor")
    await select_tool(ui,"stone");await held_resize(ui,m,safe,tag)
    for id in TOOLS:
        if id=="iron":
            await select_tool(ui,id);before=m.snapshot()
            check(not m.can_craft(id),"true iron recipe shortage");recipe(ui,m,id,tag+" shortage")
            tap(ui,"craft_action");await process_frame;check(m.snapshot()==before,"shortage denies purchase")
            # Currently short; the actual current recipe is funded below.
        if id=="netherite" or id=="void":
            tap(ui,"tab_worlds");await process_frame;worlds(ui,m,tag)
            var key:="fire" if id=="netherite" else "void"
            var attempt:Dictionary=m.begin_run()
            check(not attempt.is_empty() and m.finish_run(96 if key=="fire" else 128,false,attempt.token),"permanent selected predecessor makes qualified world record")
            ui.refresh()
            check(m.can_select_world(key),"actual prerequisites unlock "+key)
            tap(ui,"world_"+key);await process_frame
            check(m.snapshot().selected_world==key,"actual UI selects "+key)
            check(fire(m) if key=="fire" else void_bank(m),"actual "+key+" run ledger fixture")
            ui.refresh();tap(ui,"tab_craft");await process_frame
        if id!="wood":check(budget(m,m.get_tool_defs()[id].recipe),"earn exactly affordable current recipe")
        ui.refresh()
        await buy_equip(ui,m,id,tag)
        recipe(ui,m,id,tag+" equipped")
        tap(ui,"tab_upgrades");await process_frame
        hero(ui,m,id,tag+" upgrades");upgrade(ui,m,id,tag)
        for k in ["durability","efficiency","mastery"]:
            for rank_step in range(1 if id=="void" else 6):
                check(budget(m,m.get_upgrade_cost(id,k)),"fund current upgrade, no synthetic purchase");ui.refresh()
                before=m.snapshot();var cost:Dictionary=m.get_upgrade_cost(id,k)
                tap(ui,"upgrade_"+k);await process_frame
                var after:Dictionary=m.snapshot()
                check(int(after.tools[id][k+"_rank"])==int(before.tools[id][k+"_rank"])+1 and debit(before,after,cost),"actual one rank exact debit "+id+" "+k)
                upgrade(ui,m,id,tag+" updated")
        tap(ui,"tab_craft");await process_frame
        hero(ui,m,id,tag+" return")
    check(m.snapshot().selected_tool=="void" and m.snapshot().tools.void.owned,"all9 crafted/equipped manually")
    var one_each:Dictionary={}
    for mat in m.get_resource_defs():one_each[mat]=1
    check(bank(m,one_each),"all 50 collectible materials in inventory");ui.refresh()
    check(visible_keys(m).size()==50 and m.snapshot().resources.size()==51 and m.snapshot().resources.tnt==23,"all50 collectible IDs visible; raw51 legacy TNT preserved")
    var sig:Dictionary={}
    for tab in TABS:
        tap(ui,"tab_"+tab);await process_frame;ref(ui,tag+" "+tab)
        check(ui.active_tab==tab,"actual tab "+tab)
        if tab=="worlds":
            tap(ui,"world_ordinary");await process_frame
            check(m.snapshot().selected_world=="ordinary","all unlocked ordinary chosen before hit audit")
            worlds(ui,m,tag)
        else:hero(ui,m,"void",tag)
        if sig.is_empty():sig=shared(ui)
        else:check(sig==shared(ui),"shared navigation/Mine geometry")
        hits(ui,dim,safe,tag+" "+tab)
        if tab!="worlds":await all_pages(ui,m,tag+" "+tab)
    tap(ui,"tab_upgrades");await process_frame
    await all_pages(ui,m,tag+" inventory restored after Worlds")
    await select_tool(ui,"void")
    for target_rank in range(2,7):
        var price:Dictionary=m.get_upgrade_cost("void","durability")
        check(budget(m,price),"fund next optional durability rank")
        ui.refresh();before=m.snapshot();tap(ui,"upgrade_durability");await process_frame
        check(m.snapshot().tools.void.durability_rank==target_rank and debit(before,m.snapshot(),price),"actual optional rank exact cost")
    var maxed:Dictionary=m.snapshot();tap(ui,"upgrade_durability");await process_frame
    check(m.snapshot()==maxed and c(ui,"upgrade_durability").disabled,"max rank blocks repeat debit")
    check(heroes.size()==8 and unique(heroes.values())==8,"eight distinct native hero patches, iron identity")
    check(resources.size()==50 and not resources.has("tnt") and unique(resources.values())==50,"all50 distinct real UI glyphs, TNT never drawn")
    check(tools.size()==9 and unique(tools.values())==9,"all9 distinct carousel glyphs")
    tap(ui,"play");await process_frame
    check(not g.workshop_open() and g.mode==g.READY and g.max_durability==m.get_tool_stats("void").hp,"Mine upgraded selected tier, no accidental drop")
    g.sfx.stop_all();g.queue_free();await process_frame
func responsive(dim:Vector2i,safe:Rect2,compact:bool)->void:
    var tag:="%dx%d canvas_items"%[dim.x,dim.y];cache.clear()
    var g:Node=await g_ready(dim,false);var m:RefCounted=g.progression
    # The full source-width path above purchased every tool through native
    # controls. Here use a validated historical UI fixture to isolate viewport layout.
    m._state=Fixtures.historical_all(m,1);m._state.resources.tnt=23
    var inventory_stock:Dictionary={}
    for mat in m.get_resource_defs():inventory_stock[mat]=20
    inventory_stock.stone=5500;inventory_stock.dark_stone=1800
    check(bank(m,inventory_stock),"responsive all-material ledger including four-digit quantities")
    check(m.equip("iron") and m.select_world("ordinary"),"fixture equipped iron")
    check(g.open_workshop(),"actual opens Workshop "+tag)
    var ui:Control=g.workshop;ui.set_safe_area(safe);await process_frame
    var before:Dictionary=m.snapshot();var sig:Dictionary={}
    for tab in TABS:
        tap(ui,"tab_"+tab);await process_frame;ref(ui,tag+" "+tab)
        hits(ui,dim,safe,tag+" "+tab)
        if tab=="worlds":worlds(ui,m,tag)
        else:hero(ui,m,"iron",tag+" "+tab)
        if sig.is_empty():sig=shared(ui)
        else:check(sig==shared(ui),"same shared UI geometry "+tag)
        if tab!="worlds" and (compact or tab=="craft"):await all_pages(ui,m,tag+" "+tab,compact)
    check(m.snapshot()==before,"all responsive tabs/pages preserve profile "+tag)
    tap(ui,"tab_craft");await process_frame
    if compact:await all_pages(ui,m,tag+" inventory restored after Worlds",compact)
    await select_tool(ui,"void");await held_resize(ui,m,safe,tag)
    tap(ui,"craft_action");await process_frame
    check(m.snapshot().selected_tool=="void" and m.snapshot().resources==before.resources,"responsive deliberate equip/no charge "+tag)
    hero(ui,m,"void",tag);tap(ui,"play");await process_frame
    check(not g.workshop_open() and g.mode==g.READY,"responsive Mine no drop "+tag)
    g.sfx.stop_all();g.queue_free();await process_frame
func low_funds()->void:
    var dim:=Vector2i(320,694);var safe:=Rect2(0,0,480,1040)
    var g:Node=await g_ready(Vector2i(720,1560),false);var m:RefCounted=g.progression;cache.clear()
    Fixtures.max_existing(m,"wood")
    check(bank(m,m.get_tool_defs().stone.recipe),"low-funds fixture actual ledger")
    check(g.open_workshop(),"actual opens low-funds workshop")
    var ui:Control=g.workshop;ui.set_safe_area(safe);await process_frame
    inventory(ui,m,"low funds single page",false)
    await select_tool(ui,"stone")
    var held_before:Dictionary=m.snapshot()
    var old:=center(c(ui,"craft_action"))
    check(not ui._reference_compact,"wide actual initial mode")
    contact(old,0,true)
    root.size=dim
    await process_frame;await process_frame
    check(ui._reference_compact and ui._needs_compact_reference(),"live wide→320 without changing logical safe area")
    var new:=center(c(ui,"craft_action"))
    contact(new,1,true);contact(new,1,false);contact(old,0,false);await process_frame
    check(m.snapshot()==held_before,"actual live physical resize preserves held-contact quarantine")
    hits(ui,dim,safe,"live 320 after resize")
    root.size=Vector2i(720,1560);await process_frame;await process_frame
    check(not ui._reference_compact and not ui._needs_compact_reference(),"actual return wide restores approved reference")
    root.size=dim;await process_frame;await process_frame
    check(ui._reference_compact,"second physical shrink independently reflows")
    await held_resize(ui,m,safe,"single page")
    await buy_equip(ui,m,"stone","low funds")
    tap(ui,"tab_upgrades");await process_frame
    upgrade(ui,m,"stone","insufficient zero stone")
    var before:Dictionary=m.snapshot()
    check(not m.can_upgrade("stone","durability"),"actual insufficient durability cost")
    tap(ui,"upgrade_durability");await process_frame
    check(m.snapshot()==before,"insufficient upgrade cannot charge")
    check(budget(m,m.get_upgrade_cost("stone","durability")),"fixture earns exact durability price");ui.refresh();await process_frame
    before=m.snapshot();var cost:Dictionary=m.get_upgrade_cost("stone","durability")
    tap(ui,"upgrade_durability");await process_frame
    check(m.snapshot().tools.stone.durability_rank==1 and debit(before,m.snapshot(),cost),"exact funded upgrade once")
    tap(ui,"tab_craft");await process_frame
    recipe(ui,m,"stone","after durability purchase")
    tap(ui,"tab_upgrades");await process_frame
    var paid:Dictionary=m.snapshot();tap(ui,"upgrade_durability");await process_frame
    check(m.snapshot()==paid,"single debit when rank2 unaffordable")
    tap(ui,"tab_worlds");await process_frame;worlds(ui,m,"locked worlds")
    tap(ui,"world_fire");await process_frame
    check(m.snapshot()==paid,"locked world cannot change")
    hits(ui,dim,safe,"low funds locked/single page")
    tap(ui,"play");await process_frame
    check(not g.workshop_open() and g.mode==g.READY and g.max_durability==floori(float(m.get_tool_defs().stone.hp)*1.01),"actual selected upgraded Stone ready")
    g.sfx.stop_all();g.queue_free();await process_frame
func run()->void:
    await full()
    await low_funds()
    await responsive(Vector2i(320,694),Rect2(0,0,480,1040),true)
    await responsive(Vector2i(720,1600),Rect2(24,60,432,920),false)
    print("R22 independent complete actual viewport: %d / %d checks passed"%[checks-failed,checks])
    print("Coverage actual UI resources=",resources.size()," tools=",tools.size()," distinct hero patches=",heroes.size())
    # The newly audible UI voice has been stopped/freed; allow the audio
    # mix thread to release its final playback reference before test exit.
    OS.delay_msec(100);await process_frame
    quit(1 if failed>0 else 0)
