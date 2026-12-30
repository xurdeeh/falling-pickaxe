extends RefCounted
## Stage 5.5 application menu view. No state ownership, touch dispatcher,
## persistence or model mutation. Geometry is shared by drawing and game.gd.
const Layout:=preload("res://scripts/mobile_layout.gd")
const BACKGROUND:=preload("res://assets/menu_background.png")
const TITLE:=preload("res://assets/menu_title.png")
const PLAY_ICON:=preload("res://assets/workshop_tool_glyphs/gold.png")
const ECHO_ICON:=preload("res://assets/workshop_tool_glyphs/legendary.png")
const ENDLESS_TITLE:="Бездонная шахта"
const BASE_TITLE:="Шахтёрская база"
const WORKBENCH:=preload("res://assets/workshop_ui_glyphs/craft.png")
const GEAR:=preload("res://assets/workshop_ui_glyphs/settings_metal.png")
const COLLECTION_BOOK:=preload("res://assets/badges_extra.png")
const COLLECTION_SOURCE:=Rect2(4,330,322,275)
const REFERENCE:=Vector2(880,1787)
const MIN_HIT:=72.0 # 48dp at the supported 320-wide logical contain layout.
const CAPTIONS:Dictionary={"play":"Играть","workshop":"Верстак","settings":"Настройки","collection":"Коллекция"}
const VISUALS:Dictionary={"play":Rect2(104,1396,672,116),"workshop":Rect2(104,1536,326,104),"settings":Rect2(450,1536,326,104),"collection":Rect2(104,1660,672,104)}

static func _reference_rect(r:Rect2,origin:Vector2,fit:float)->Rect2:
    return Rect2(origin+r.position*fit,r.size*fit)

# The wide compact branch is UI-only; normal authored geometry is untouched.
static func _compact_layout(allowed:Rect2,show_endless:bool,show_base:bool,min_hit:float)->Dictionary:
    var rows:=3+int(show_endless)+int(show_base)
    var gap:=9.0
    var margin:=minf(22.0,allowed.size.x*.045)
    var h:=maxf(82.0,min_hit)
    # Even extreme insets must keep targets separate rather than overlap.
    h=minf(h,maxf(26.0,(allowed.size.y-50.0-gap*(rows-1))/rows))
    var full:=allowed.size.x-margin*2.0
    var y:=allowed.end.y-margin-h
    var visuals:Dictionary={}
    visuals.collection=Rect2(allowed.position.x+margin,y,full,h)
    y-=h+gap
    var half:=(full-gap)*.5
    visuals.workshop=Rect2(allowed.position.x+margin,y,half,h)
    visuals.settings=Rect2(allowed.end.x-margin-half,y,half,h)
    y-=h+gap
    visuals.play=Rect2(allowed.position.x+margin,y,full,h)
    if show_endless:
        y-=h+gap;visuals.endless=Rect2(allowed.position.x+margin,y,full,h)
    if show_base:
        y-=h+gap;visuals.base=Rect2(allowed.position.x+margin,y,full,h)
    var fit:=minf(.86,full/672.0)
    var title_size:=Vector2(minf(allowed.size.x-margin*2.0,REFERENCE.x*fit),0)
    title_size.y=title_size.x*410.0/880.0
    var title_top:=allowed.position.y+margin*.72
    var clearance:=maxf(0.0,y-title_top-12.0)
    if title_size.y>clearance:title_size*=clearance/maxf(1,title_size.y)
    var title:=Rect2(Vector2(allowed.get_center().x-title_size.x*.5,title_top),title_size)
    return {"title":title,"visuals":visuals,"hits":visuals.duplicate(),"fit":fit}

static func layout(safe:Rect2,show_endless:bool=false,show_base:bool=false,min_hit:float=MIN_HIT,compact:bool=false)->Dictionary:
    var allowed:=safe if safe.has_area() else Layout.LOGICAL
    if compact:return _compact_layout(allowed,show_endless,show_base,min_hit)
    var fit:=minf(allowed.size.x/REFERENCE.x,allowed.size.y/REFERENCE.y)
    var origin:=allowed.get_center()-REFERENCE*fit*.5
    var visuals:Dictionary={}
    var hits:Dictionary={}
    for id:String in CAPTIONS:
        visuals[id]=_reference_rect(VISUALS[id],origin,fit)
    # The approved artwork is compact; invisible hits reach actual native
    # 48dp targets without obscuring one another even in inset viewports.
    var second_y:=minf((visuals.workshop as Rect2).get_center().y,allowed.end.y-MIN_HIT*1.5-12)
    var play_y:=minf((visuals.play as Rect2).get_center().y,second_y-MIN_HIT-6)
    for id:String in CAPTIONS:
        var v:Rect2=visuals[id]
        v.position.y=(play_y if id=="play" else (second_y+MIN_HIT+6 if id=="collection" else second_y))-v.size.y*.5
        visuals[id]=v
        var hs:=Vector2(maxf(MIN_HIT,v.size.x),maxf(MIN_HIT,v.size.y))
        hits[id]=Rect2(v.get_center()-hs*.5,hs).intersection(allowed)
    if show_endless:
        # A separate mode entry above Play, never a new campaign world.
        # Keep the original four buttons and their ≥48dp targets untouched.
        var play:Rect2=visuals.play
        # With a deeply inset display the campaign art scales to the short
        # axis. Keep the two-line mode card readable within the existing
        # 72px tap row, even for the longest possible record.
        var art_size:=Vector2(maxf(play.size.x,minf(300.0,allowed.size.x-16.0)),maxf(52.0,116.0*fit))
        var hit_size:=Vector2(maxf(MIN_HIT,art_size.x),maxf(MIN_HIT,art_size.y))
        var center:=Vector2(play.get_center().x,(hits.play as Rect2).position.y-6.0-hit_size.y*.5)
        visuals.endless=Rect2(center-art_size*.5,art_size)
        hits.endless=Rect2(center-hit_size*.5,hit_size).intersection(allowed)
    if show_base:
        var anchor:Rect2=visuals.endless if show_endless else visuals.play
        var above:Rect2=hits.endless if show_endless else hits.play
        var art_size:=Vector2(maxf(anchor.size.x,minf(300.0,allowed.size.x-16.0)),maxf(52.0,116.0*fit))
        var hit_size:=Vector2(maxf(MIN_HIT,art_size.x),maxf(MIN_HIT,art_size.y))
        var center:=Vector2(anchor.get_center().x,above.position.y-6.0-hit_size.y*.5)
        visuals.base=Rect2(center-art_size*.5,art_size)
        hits.base=Rect2(center-hit_size*.5,hit_size).intersection(allowed)
    var title:=_reference_rect(Rect2(0,0,880,410),origin,fit)
    if show_base:
        # Keep the new upper button below the title even at the pre-existing
        # extreme inset fixture. Never alter the locked/ordinary geometry.
        var max_title_h:=maxf(0,(hits.base as Rect2).position.y-title.position.y-8.0)
        if title.size.y>max_title_h:
            title.size*=max_title_h/title.size.y
            title.position.x=allowed.get_center().x-title.size.x*.5
    return {"title":title,"visuals":visuals,"hits":hits,"fit":fit}

static func caption(id:String)->String:return ENDLESS_TITLE if id=="endless" else (BASE_TITLE if id=="base" else String(CAPTIONS.get(id,"")))

static func action_rect(id:String,safe:Rect2,show_endless:bool=false,show_base:bool=false,min_hit:float=MIN_HIT,compact:bool=false)->Rect2:return layout(safe,show_endless,show_base,min_hit,compact).hits.get(id,Rect2())

static func _mode_content(canvas,l:Dictionary,id:String,record_text:String,caption_text:String,tex:Texture2D)->Dictionary:
    var rect:Rect2=l.visuals[id]
    var fit:=maxf(.44,float(l.fit))
    var icon_size:=Vector2.ONE*76.0*fit
    var gap:=14.0*fit
    var text_room:=maxf(1.0,rect.size.x-56.0*fit-icon_size.x-gap)
    var face:Font=canvas.HEALTH_FONT
    var title_fs:int=canvas._fitting_size(face,caption_text,maxi(1,floori(39.0*fit)),text_room)
    var record_fs:int=canvas._fitting_size(face,record_text,maxi(1,floori(27.0*fit)),text_room)
    var title_size:=face.get_string_size(caption_text,HORIZONTAL_ALIGNMENT_LEFT,-1,title_fs)
    var record_size:=face.get_string_size(record_text,HORIZONTAL_ALIGNMENT_LEFT,-1,record_fs)
    var column:=maxf(title_size.x,record_size.x)
    var center:=rect.get_center()
    var left:=center.x-(icon_size.x+gap+column)*.5
    var text_center:=left+icon_size.x+gap+column*.5
    var top:=center.y-(title_size.y+record_size.y+fit)*.5
    return {"hit":l.hits[id],"visual":rect,"texture":tex,"source":Rect2(Vector2.ZERO,tex.get_size()),"icon":Rect2(Vector2(left,center.y-icon_size.y*.5),icon_size),"caption":caption_text,"text_rect":Rect2(Vector2(text_center-title_size.x*.5,top),title_size),"font_size":title_fs,"record":record_text,"record_rect":Rect2(Vector2(text_center-record_size.x*.5,top+title_size.y+fit),record_size),"record_size":record_fs,"max_width":text_room}

# Measure the real native font and the approved item glyph as a single
# centered group. Geometry is shared by drawing and UI regression guards.
static func button_content(canvas,id:String,safe:Rect2,endless_record:int=-1,base_total:int=-1,min_hit:float=MIN_HIT,compact:bool=false)->Dictionary:
    var l:=layout(safe,endless_record>=0,base_total>=0,min_hit,compact)
    if id=="endless" and endless_record>=0:return _mode_content(canvas,l,id,"Рекорд: %s м"%Layout.group_integer(endless_record),ENDLESS_TITLE,ECHO_ICON)
    if id=="base" and base_total>=0:return _mode_content(canvas,l,id,"Восстановлено: %d/40"%base_total,BASE_TITLE,WORKBENCH)
    if not CAPTIONS.has(id):return {}
    var visual:Rect2=l.visuals[id]
    var fit:float=l.fit
    var face:Font=canvas.HEALTH_FONT
    var tex:Texture2D=PLAY_ICON if id=="play" else (WORKBENCH if id=="workshop" else (COLLECTION_BOOK if id=="collection" else GEAR))
    var icon_side:float=(60.0 if id=="play" else 48.0)*fit
    var source:=COLLECTION_SOURCE if id=="collection" else Rect2(Vector2.ZERO,tex.get_size())
    var icon_height:=icon_side*source.size.y/source.size.x if id=="collection" else icon_side
    var gap:=14.0*fit
    var caption_text:=caption(id)
    var fs:int=canvas._fitting_size(face,caption_text,maxi(1,floori((49.0 if id=="play" else 35.0)*fit)),visual.size.x-50.0*fit-icon_side-gap)
    var tw:=face.get_string_size(caption_text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
    var left:=visual.get_center().x-(tw+icon_side+gap)*.5
    var icon:=Rect2(left,visual.get_center().y-icon_height*.5,icon_side,icon_height)
    var th:=face.get_height(fs)
    var text_rect:=Rect2(icon.end.x+gap,visual.get_center().y-th*.5,tw,th)
    return {"hit":l.hits[id],"visual":visual,"icon":icon,"text_rect":text_rect,"font_size":fs,"caption":caption_text,"texture":tex,"source":source,"max_width":visual.size.x-20.0*fit}

static func draw(canvas,safe:Rect2,play_allowed:bool,endless_record:int=-1,base_total:int=-1,min_hit:float=MIN_HIT,bounds:Rect2=Layout.LOGICAL)->void:
    # Preserve the new HD art's aspect ratio. Cover the fixed gameplay
    # logical canvas and crop only side margins on tall devices.
    var source:=BACKGROUND.get_size()
    var cover:=maxf(bounds.size.x/source.x,bounds.size.y/source.y)
    var used:=bounds.size/cover
    var crop:=Rect2((source-used)*.5,used)
    canvas.draw_texture_rect_region(BACKGROUND,bounds,crop)
    var compact:=bounds.size.x>Layout.LOGICAL.size.x+1.0
    var l:=layout(safe,endless_record>=0,base_total>=0,min_hit,compact)
    canvas.draw_texture_rect(TITLE,l.title,false)
    for id:String in l.visuals:
        var content:=button_content(canvas,id,safe,endless_record,base_total,min_hit,compact)
        var blocked:=id=="play" and not play_allowed
        var style:StyleBoxTexture=canvas._menu_disabled_style if blocked else (canvas._result_green_style if id=="play" else canvas._workshop_style)
        canvas._paint_skin(style,content.visual)
        var tint:=Color(0.65,0.65,0.65,0.8) if blocked else Color.WHITE
        if id=="collection":canvas.draw_texture_rect_region(content.texture,content.icon,content.source,tint,false,true)
        else:canvas.draw_texture_rect(content.texture,content.icon,false,tint)
        canvas._result_text(content.caption,content.text_rect.get_center(),content.font_size,content.max_width,Color("#d0c2ae") if blocked else canvas.CREAM)
        if id in ["endless","base"]:
            canvas._result_text(content.record,content.record_rect.get_center(),content.record_size,content.max_width,Color("#b7cec9"))
