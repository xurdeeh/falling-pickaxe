extends Node2D
var game
var collection:=preload("res://scripts/collection.gd").new()
var base_view:=preload("res://scripts/base_view.gd").new()
var update_dialog:=preload("res://scripts/update_dialog.gd").new()
var menu_transform:=Transform2D.IDENTITY
var resource_3d:=preload("res://scripts/collection_block_preview.gd").new()
var loot_page:int=0
const LOOT_PAGE_SIZE:=8
const MenuView:=preload("res://scripts/main_menu_ui.gd")
const DISABLED_SKIN:=preload("res://assets/workshop_ui_skins/disabled.png")
var font: Font = ThemeDB.fallback_font
const HEALTH_FONT := preload("res://assets/DejaVuSans-Bold.ttf")
const INK := Color("#17242b")
const Layout := preload("res://scripts/mobile_layout.gd")
const AbilityGlyphs:=preload("res://scripts/ability_glyphs.gd")
const BonusBadges:=preload("res://scripts/active_bonus_badges.gd")
const ABILITY_HEART:=preload("res://assets/heart.png")
const ABILITY_READY_SKIN:=preload("res://assets/workshop_r20/skins/create.png")
const ABILITY_WAIT:={"wood":"Прочность полная","void":"Нет редкой руды","fire":"Нет слабых блоков"}
const ABILITY_SPARKS:=[Vector2(-1,0),Vector2(.6,-.75),Vector2(.84,.5)]
var _ability_ready_style:StyleBoxTexture
var _ability_icons:Dictionary={}
var _ability_last_charge:=-1
var _ability_last_total:=-1
var _ability_count_text:=""
var _ability_charge_text:=""
var _ability_fx_tool:=""
var _ability_fx_token:=-1
var _ability_fx_at:=-1.0
const Kit=preload("res://scripts/tool_ability.gd")
const GEAR_SKIN:=preload("res://assets/workshop_r20/skins/tool_0.png")
const WORKSHOP_SKIN:=preload("res://assets/workshop_r20/skins/inventory_header.png")
const GEAR_ICON:=preload("res://assets/workshop_ui_glyphs/settings_metal.png")
# User-approved O-unified item art, source dimensions match the actual
# in-game tool glyphs. Crop alpha padding to size the actual visible ink.
const CONTINUE_ICON:=preload("res://assets/menu_button_icons/wooden-sign.png")
const FINISH_ICON:=preload("res://assets/menu_button_icons/acacia-door.png")
const CONTINUE_SOURCE:=Rect2(10,10,108,108)
const FINISH_SOURCE:=Rect2(27,10,74,108)
const PAUSE_ICON:=preload("res://assets/workshop_ui_glyphs/pause_metal.png")
const PAUSE_NEUTRAL:=preload("res://assets/workshop_r20/skins/nav_inactive.png")
const WORKSHOP_ICON:=preload("res://assets/workshop_ui_glyphs/craft.png")
const RESULT_PANEL:=preload("res://assets/workshop_r20/skins/panel.png")
const RESULT_SLOT:=preload("res://assets/workshop_r20/skins/inventory_00.png")
const RESULT_GREEN:=preload("res://assets/workshop_r21/upgrade_enabled.png")
const RESULT_ARROW:=preload("res://assets/workshop_r20/glyphs/header_back.png")
const RESULT_MINE:=preload("res://assets/workshop_ui_glyphs/mine.png")
const CREAM:=Color("#fbe8c1")
var _gear_style:StyleBoxTexture
var _workshop_style:StyleBoxTexture
var _result_panel_style:StyleBoxTexture
var _result_slot_style:StyleBoxTexture
var _result_green_style:StyleBoxTexture
var _pause_neutral_style:StyleBoxTexture
var _menu_disabled_style:StyleBoxTexture
var _result_glyphs:Dictionary={}
# Catalogue order is permanent: results use every definition even before its
# display texture is needed. The bounded cache holds only recently painted UI.
const RESOURCE_GLYPH_ROOT:="res://assets/collection_glyphs/small/"
const RESOURCE_GLYPH_CACHE_LIMIT:=20
var _resource_glyph_recent:Array[String]=[]
var _resource_glyph_cache:Dictionary={}

func resource_glyph(id:String)->Texture2D:
    # TNT is a UI-only achievement pictogram, never a loot/resource ID.
    if id!="tnt" and not _result_glyphs.has(id):return null
    if not _resource_glyph_cache.has(id):
        if _resource_glyph_recent.size()>=RESOURCE_GLYPH_CACHE_LIMIT:
            var drop:String=_resource_glyph_recent.pop_front()
            _resource_glyph_cache.erase(drop)
        var tex:=load(RESOURCE_GLYPH_ROOT+id+".png") as Texture2D
        if tex==null:return null
        _resource_glyph_cache[id]=tex
    else:
        _resource_glyph_recent.erase(id)
    _resource_glyph_recent.append(id)
    return _resource_glyph_cache[id]

func _clear_resource_glyphs()->void:
    _resource_glyph_cache.clear()
    _resource_glyph_recent.clear()


# Approved G2: one line, no frame/icon. Metrics are cached once; never create
# a texture, image, resource, formatted String or Control per notice frame.
const PRESSURE_LABEL:="Износ кирки  "
const PRESSURE_AMOUNTS:=["","+6%","+12%","+18%","+24%","+30%"]
const PRESSURE_CREAM:=Color("#fff0d9")
const PRESSURE_CORAL:=Color("#ff826e")
const PRESSURE_INK:=Color("#161316")
const PRESSURE_LABEL_FS:=23
const PRESSURE_AMOUNT_FS:=28
var _pressure_label_width:=0.0
var _pressure_amount_widths:=PackedFloat32Array()
var _pressure_label_baseline:=0.0
var _pressure_amount_baseline:=0.0
var _pressure_full_height:=0.0


func _process(delta:float)->void:
    if collection.advance_tabs(delta):queue_redraw()

func _ready()->void:
    resource_3d.attach(self)
    add_child(resource_3d)
    texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    _pressure_label_width=HEALTH_FONT.get_string_size(PRESSURE_LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_LABEL_FS).x
    _pressure_amount_widths.resize(PRESSURE_AMOUNTS.size())
    for i in range(1,PRESSURE_AMOUNTS.size()):
        _pressure_amount_widths[i]=HEALTH_FONT.get_string_size(PRESSURE_AMOUNTS[i],HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_AMOUNT_FS).x
    _pressure_label_baseline=(HEALTH_FONT.get_ascent(PRESSURE_LABEL_FS)-HEALTH_FONT.get_descent(PRESSURE_LABEL_FS))*.5
    _pressure_amount_baseline=(HEALTH_FONT.get_ascent(PRESSURE_AMOUNT_FS)-HEALTH_FONT.get_descent(PRESSURE_AMOUNT_FS))*.5
    _pressure_full_height=HEALTH_FONT.get_height(PRESSURE_AMOUNT_FS)+16.0
    _gear_style=_skin(GEAR_SKIN,23)
    _ability_ready_style=_skin(ABILITY_READY_SKIN,27)
    _workshop_style=_skin(WORKSHOP_SKIN,21)
    _result_panel_style=_skin(RESULT_PANEL,28)
    _result_slot_style=_skin(RESULT_SLOT,16)
    _result_green_style=_skin(RESULT_GREEN,24)
    _pause_neutral_style=_skin(PAUSE_NEUTRAL,26)
    _menu_disabled_style=_skin(DISABLED_SKIN,24)
    for id in game.progression.get_resource_defs():
        _result_glyphs[id]=null

func collection_hero_texture(id:String)->Texture2D:
    return resource_3d.texture_for(id)

func _safe() -> Rect2:
    return game.mobile.safe_area if is_instance_valid(game.mobile) else Layout.LOGICAL

func _fitting_size(face:Font,label:String,wanted:int,max_width:float) -> int:
    var width:=face.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,wanted).x
    if width>max_width:
        return maxi(1,floori(wanted*max_width/maxf(width,1)))
    return wanted

func _card_text(panel:Rect2,offset:float,label:String,wanted:int,color:Color,base_height:float)->void:
    var y_scale:=minf(1,panel.size.y/base_height)
    var size:=_fitting_size(font,label,maxi(1,floori(wanted*y_scale)),maxf(1,panel.size.x-16))
    glyph(Vector2(panel.get_center().x,panel.position.y+offset*y_scale),label,size,color,0,true)

func _prompt(label:String,safe:Rect2)->void:
    var panel:=Layout.fit_panel(Rect2(87,915,306,57),safe)
    draw_rect(panel,Color(0.055,0.10,0.12,0.91))
    draw_rect(Rect2(panel.position,Vector2(minf(4,panel.size.x),panel.size.y)),Color("#64c6b7"))
    _card_text(panel,34,label,20,Color("#fff6e2"),57)

func glyph(pos: Vector2, label: String, size: int, color: Color, outline: int=3, centered: bool=false) -> void:
    if centered:
        pos.x -= font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x * 0.5
    if outline>0:
        draw_string_outline(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,outline,Color(INK, color.a*0.94))
    draw_string(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

# READY-only fallback: the original HP placement is preserved whenever it
# clears the fixed top-start tool. A physical safe inset can clamp the old
# above-tool HUD down onto the tool (Android cutouts/status bars). In that
# case, keep the same heart, font, width and x-alignment below the actual
# approved visible pick bounds. Do not move the rigid body or change play.
func _health_ink_bounds(origin:Vector2,text_width:float,fs:int)->Rect2:
    var top:=maxf(23,HEALTH_FONT.get_ascent(fs)+4)
    var bottom:=maxf(2,HEALTH_FONT.get_descent(fs)+4)
    return Rect2(origin-Vector2(4,top),Vector2(text_width+38,top+bottom))

func health_display_origin(pos:Vector2,text_width:float,fs:int,safe:Rect2)->Vector2:
    var start:=Layout.health_origin(pos,text_width,safe)
    if game.mode!=game.READY or not is_instance_valid(game.pick_face):return start
    var visible:Rect2=game.pick_face.visible_rect()
    var tool_bounds:=Rect2(pos+visible.position,visible.size)
    if not _health_ink_bounds(start,text_width,fs).grow(4).intersects(tool_bounds):return start
    var top:=maxf(23,HEALTH_FONT.get_ascent(fs)+4)
    var bottom:=maxf(2,HEALTH_FONT.get_descent(fs)+4)
    start.y=maxf(safe.position.y+4,tool_bounds.end.y+8)+top
    var gear:=settings_visual_rect(safe)
    if _health_ink_bounds(start,text_width,fs).grow(4).intersects(gear):
        start.y=gear.end.y+8+top
    if not game.progression.get_profile_notice().is_empty() and not game.progression.profile_blocked():
        var notice:=profile_notice_rect(safe)
        if _health_ink_bounds(start,text_width,fs).grow(4).intersects(notice):
            start.y=notice.end.y+8+top
    start.y=clampf(start.y,safe.position.y+top,maxf(safe.position.y+top,safe.end.y-bottom))
    return start

# Main menu is simply another view of the existing native canvas. The
# game controller owns visibility, all actions and the gesture quarantine.
func _offer_endless()->bool:
    return game.progression.can_enter_endless()

func _endless_record()->int:
    return int(game.progression.snapshot().best_depth.endless) if _offer_endless() else -1

func _offer_base()->bool:
    return game.progression.base_unlocked() and not game.progression.profile_blocked() and not game.progression.active() and not game.progression.pending_save()

func _base_total()->int:
    if not _offer_base():return -1
    var total:=0
    for rank in game.progression.base_levels().values():total+=int(rank)
    return total

func _mobile_min_hit(safe:Rect2)->float:
    return float(game.mobile.min_hit) if is_instance_valid(game.mobile) and safe==game.mobile.safe_area else 72.0

func _menu_bounds(safe:Rect2)->Rect2:
    return game.mobile.presentation_bounds if is_instance_valid(game.mobile) and safe==game.mobile.safe_area else Layout.LOGICAL

func main_menu_layout(safe:Rect2)->Dictionary:return MenuView.layout(safe,_offer_endless(),_offer_base(),_mobile_min_hit(safe),_menu_bounds(safe).size.x>481.0)
func menu_caption(kind:String)->String:return MenuView.caption(kind)
func menu_action_rect(kind:String,safe:Rect2)->Rect2:
    if kind=="play" and game.progression.profile_blocked():return Rect2()
    return MenuView.action_rect(kind,safe,_offer_endless(),_offer_base(),_mobile_min_hit(safe),_menu_bounds(safe).size.x>481.0)

func menu_button_content(kind:String,safe:Rect2)->Dictionary:
    var content:=MenuView.button_content(self,kind,safe,_endless_record(),_base_total(),_mobile_min_hit(safe),_menu_bounds(safe).size.x>481.0)
    if not content.is_empty():content.hit=menu_action_rect(kind,safe)
    return content

func menu_notice()->String:
    var msg:String=game.progression.get_profile_notice()
    return "Сохранение несовместимо" if msg.is_empty() and game.progression.profile_blocked() else msg

func menu_notice_rect(safe:Rect2)->Rect2:
    var hits:Dictionary=main_menu_layout(safe).hits
    var top:Rect2=hits.get("base",hits.get("endless",hits.play))
    if hits.has("base"):
        var h:=maxf(1,minf(62,top.position.y-safe.position.y-16))
        return Layout.fit_panel(Rect2(20,top.position.y-h-8,440,h),safe)
    return Layout.fit_panel(Rect2(20,top.position.y-74,440,62),safe)

func _draw_main_menu(safe:Rect2)->void:
    MenuView.draw(self,safe,not game.progression.profile_blocked(),_endless_record(),_base_total(),_mobile_min_hit(safe),_menu_bounds(safe))
    if collection.has_notifications(game.progression):
        var r:Rect2=menu_button_content("collection",safe).visual
        var scale_:=clampf(r.size.y/56.0,.65,1.0)
        collection.draw_notification_dot(self,Vector2(r.end.x-19*scale_,r.position.y+16*scale_),7.5*scale_)
    var msg:=menu_notice()
    if msg.is_empty():return
    # Surface exact model diagnostic (not a generic substitute or an
    # invented save state). Visible above, not on, any real menu action.
    var panel:=menu_notice_rect(safe)
    _paint_skin(_result_panel_style,panel)
    var lines:Array[String]=[]
    var fs:=17
    while true:
        lines.clear()
        var line:=""
        for word in msg.split(" ",false):
            var candidate:=word if line.is_empty() else line+" "+word
            if not line.is_empty() and HEALTH_FONT.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>panel.size.x-24:
                lines.append(line)
                line=word
            else:line=candidate
        if not line.is_empty():lines.append(line)
        if lines.size()<=2 or fs<=13:break
        fs-=1
    var spacing:=float(fs)+4.0
    var top:=panel.get_center().y-(lines.size()-1)*spacing*.5
    for i in lines.size():
        _result_text(lines[i],Vector2(panel.get_center().x,top+i*spacing),fs,panel.size.x-24,Color("#efbaa8") if game.progression.profile_blocked() else CREAM)


# Same painted anchor as the visible pick. At <=60 Hz the child's local
# transform is identity and this is exactly the original rigidbody position.
func presented_pick_screen_position()->Vector2:
    if is_instance_valid(game.warp_vfx) and game.warp_vfx.active():
        return game.warp_vfx.shown_absolute()-Vector2(0,game.painted_camera_y()+game.row_offset*game.CELL)
    return game.pick.transform*game.pick_face.position-Vector2(0,game.painted_camera_y())

const DEPTH_GOLD:=Color("#ffce64")
const STATS_ATLAS:=preload("res://assets/depth_hud/stats.png")
const DEPTH_ICON:=preload("res://assets/depth_hud/depth-icon.png")
const RECORD_ICON:=preload("res://assets/depth_hud/record-icon.png")

func depth_layout(safe:Rect2,depth:int,best:int)->Dictionary:
    var digits:=Layout.group_integer(maxi(depth,best)).length()
    var width:=minf(172.0+maxi(0,digits-3)*14.0,safe.size.x-(_mobile_min_hit(safe)+40.0))
    var endless:bool=game.get("active_world")=="endless"
    var card:=Rect2(safe.position+Vector2(19,20),Vector2(width,146 if endless else 124))
    return {"card":card,"depth":depth,"best":best,"mode_title":"БЕЗДОННАЯ" if endless else ""}

func _draw_depth(h:Dictionary)->void:
    var card:Rect2=h.card
    var age:float=game.active_run_seconds-game.record_crossed_at
    var flash:=(1.0-smoothstep(1.05,1.65,age)) if game.record_crossed_at>=0 else 0.0
    _paint_skin(_gear_style,card)
    var center:=card.get_center()
    if not String(h.mode_title).is_empty():
        _result_text(h.mode_title,Vector2(center.x,card.position.y+18),16,card.size.x-28,DEPTH_GOLD)
        center.y+=11.0
    var icon_x:=card.position.x+51
    var number_x:=card.position.x+card.size.x*.5+34
    var text_width:=card.size.x-96
    draw_texture_rect(DEPTH_ICON,Rect2(icon_x-26,center.y-54,52,52),false)
    draw_texture_rect(RECORD_ICON,Rect2(icon_x-28,center.y+7,56,46),false)
    draw_texture_rect_region(STATS_ATLAS,Rect2(card.position.x+19,center.y-2,card.size.x-38,5),Rect2(47,78,142,5))
    _result_text("%s м"%Layout.group_integer(h.depth),Vector2(number_x,center.y-28),29,text_width,CREAM.lerp(DEPTH_GOLD,flash))
    _result_text("%s м"%Layout.group_integer(h.best),Vector2(number_x,center.y+28),29,text_width,CREAM)
    if flash>0:
        var msg:="Новый рекорд!"
        var size:=_fitting_size(HEALTH_FONT,msg,20,card.size.x)
        var at:=Vector2(card.position.x,card.end.y+24-5*(1-flash))
        draw_string_outline(HEALTH_FONT,at,msg,HORIZONTAL_ALIGNMENT_CENTER,card.size.x,size,5,Color(0,0,0,flash))
        draw_string(HEALTH_FONT,at,msg,HORIZONTAL_ALIGNMENT_CENTER,card.size.x,size,Color(DEPTH_GOLD,flash))

# Layout includes the heavy shadow/outline. Preserve the approved centered
# anchor unless actual HP or the painted pick occupies it. Never cover either,
# the original controls or record notice; skip only if no top-safe space fits.
func pressure_notice_rect(safe:Rect2,card:Rect2,controls:Rect2,hp_ink:Rect2,pick_pos:Vector2,percent:int,pulse:float)->Rect2:
    if percent<=0 or percent>30 or percent%6!=0 or _pressure_amount_widths.is_empty():return Rect2()
    var base_width:=_pressure_label_width+_pressure_amount_widths[percent/6]+20.0
    var scale:=minf(clampf(pulse,1.0,1.07),maxf(0.0,(safe.size.x-16.0)/base_width))
    if scale<.7:return Rect2()
    var extent:=Vector2(base_width,_pressure_full_height)*scale
    var top_end:=maxf(card.end.y,controls.end.y)
    var y:=maxf(top_end+32.0,top_end+4.0+extent.y*.5)
    if game.record_crossed_at>=0.0 and game.active_run_seconds-game.record_crossed_at<1.65:y+=27.0
    var rect:=Rect2(Vector2(safe.get_center().x,y)-extent*.5,extent)
    # The approved 69px tool can rotate; a 104px square covers its full ink
    # and transient workbench glow. HP bounds already include the heart.
    var pick_bounds:=Rect2(pick_pos-Vector2(52,52),Vector2(104,104))
    var avoid:=hp_ink.merge(pick_bounds).grow(6)
    if rect.intersects(avoid):rect.position.y=avoid.end.y+8.0
    if is_instance_valid(game.bonus_toast):
        var pickup:Rect2=game.bonus_toast.occupied_rect()
        if pickup.has_area() and pickup.grow(4.0).intersects(rect):
            rect.position.y=pickup.position.y-rect.size.y-5.0
            var header_end:=top_end+(31.0 if game.record_crossed_at>=0.0 and game.active_run_seconds-game.record_crossed_at<1.65 else 4.0)
            if rect.position.y<header_end or rect.intersects(avoid):return Rect2()
    if rect.end.y>safe.position.y+safe.size.y*.36 or not safe.encloses(rect):return Rect2()
    return rect

func _draw_pressure_notice(safe:Rect2,card:Rect2,controls:Rect2,hp_ink:Rect2,pick_pos:Vector2)->Rect2:
    if not game.has_method("pressure_notice_percent"):return Rect2()
    var amount:int=game.pressure_notice_percent()
    if amount==0:return Rect2()
    var opacity:float=game.pressure_notice_alpha()
    var rect:=pressure_notice_rect(safe,card,controls,hp_ink,pick_pos,amount,game.pressure_notice_scale())
    if not rect.has_area() or opacity<=0.0:return Rect2()
    var idx:=amount/6
    var total_width:=_pressure_label_width+_pressure_amount_widths[idx]
    var scale:=rect.size.x/(total_width+20.0)
    draw_set_transform(rect.get_center(),0.0,Vector2.ONE*scale)
    var label_at:=Vector2(-total_width*.5,_pressure_label_baseline)
    var amount_at:=Vector2(-total_width*.5+_pressure_label_width,_pressure_amount_baseline)
    var shadow:=Color(.02,.015,.01,.77*opacity)
    var ink:=Color(PRESSURE_INK,opacity)
    draw_string_outline(HEALTH_FONT,label_at+Vector2(0,2),PRESSURE_LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_LABEL_FS,9,shadow)
    draw_string_outline(HEALTH_FONT,label_at,PRESSURE_LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_LABEL_FS,7,ink)
    draw_string(HEALTH_FONT,label_at,PRESSURE_LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_LABEL_FS,Color(PRESSURE_CREAM,opacity))
    draw_string_outline(HEALTH_FONT,amount_at+Vector2(0,2),PRESSURE_AMOUNTS[idx],HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_AMOUNT_FS,10,shadow)
    draw_string_outline(HEALTH_FONT,amount_at,PRESSURE_AMOUNTS[idx],HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_AMOUNT_FS,8,ink)
    draw_string(HEALTH_FONT,amount_at,PRESSURE_AMOUNTS[idx],HORIZONTAL_ALIGNMENT_LEFT,-1,PRESSURE_AMOUNT_FS,Color(PRESSURE_CORAL,opacity))
    draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
    return rect

# Allocate a secondary label without moving the primary pickup or persistent HUD.
# Try the closest available lane. Avoid a world actor when possible, but never
# let it suppress a completed trial on a cramped screen.
static func secondary_notice_slot(preferred:Rect2,safe:Rect2,top:float,bottom:float,reserved:Array[Rect2],avoid:Rect2)->Rect2:
    var height:=preferred.size.y
    if not preferred.has_area() or bottom-top<height:return Rect2()
    var ys:Array[float]=[preferred.position.y,top,bottom-height]
    for block:Rect2 in reserved+[avoid]:
        if not block.has_area():continue
        ys.append(block.position.y-height-6.0);ys.append(block.end.y+6.0)
    var best:=Rect2()
    var score:=INF
    for y:float in ys:
        var r:=Rect2(Vector2(preferred.position.x,clampf(y,top,bottom-height)),preferred.size)
        if not safe.encloses(r):continue
        var blocked:=false
        for rect:Rect2 in reserved:
            if rect.has_area() and rect.grow(4.0).intersects(r):blocked=true;break
        if blocked:continue
        var distance:=absf(r.position.y-preferred.position.y)
        if avoid.has_area() and r.intersects(avoid):distance+=safe.size.y+height
        if distance<score:score=distance;best=r
    return best

func trial_notice_rect(safe:Rect2,card:Rect2,controls:Rect2,hp:Rect2,pos:Vector2)->Rect2:
    var top:=maxf(card.end.y,controls.end.y)+10.0
    if game.record_crossed_at>=0 and game.active_run_seconds-game.record_crossed_at<1.65:top+=28
    var pressure:=pressure_notice_rect(safe,card,controls,hp,pos,game.pressure_notice_percent(),1.07)
    if pressure.has_area():top=maxf(top,pressure.end.y+8)
    var width:=minf(356.0,safe.size.x-20.0)
    var r:=Rect2(safe.get_center().x-width*.5,top,width,80)
    var avoid:=hp.merge(Rect2(pos-Vector2(52,52),Vector2(104,104))).grow(6)
    if width<220:return Rect2()
    var pickup:=Rect2()
    if is_instance_valid(game.bonus_toast):pickup=game.bonus_toast.occupied_rect()
    if pickup.has_area():
        var ability:=ability_rect(safe)
        var badge:Rect2=active_bonus_badges_snapshot(safe).rect
        var bottom:=safe.end.y-4.0
        if ability.has_area():bottom=minf(bottom,ability.position.y-6.0)
        if badge.has_area():bottom=minf(bottom,badge.position.y-6.0)
        return secondary_notice_slot(r,safe,top,bottom,[pickup],avoid)
    if r.intersects(avoid):r.position.y=avoid.end.y+6
    if not safe.encloses(r):return Rect2()
    return r

func _draw_trial_notice(safe:Rect2,card:Rect2,controls:Rect2,hp:Rect2,pos:Vector2)->Rect2:
    if not game.has_method("trial_notice"):return Rect2()
    var id:String=game.trial_notice()
    if id.is_empty():return Rect2()
    var r:=trial_notice_rect(safe,card,controls,hp,pos)
    if not r.has_area():return Rect2()
    var goal:Dictionary=collection.Challenges.GOALS[id]
    _paint_skin(_result_panel_style,r)
    collection._icon(self,goal.icon,r.position+Vector2(42,40),54)
    var center:=r.get_center()+Vector2(31,0)
    var width:=r.size.x-92
    _result_text("Испытание выполнено!",center-Vector2(0,13),20,width,DEPTH_GOLD)
    _result_text("%s · %d/%d"%[goal.title,goal.goal,goal.goal],center+Vector2(0,13),19,width)
    return r

# Active counters use chosen C: a fixed lower-center row above the ability,
# not the tool/HP anchor. It is rendered only for live, unpaused effects.
func active_bonus_badges_snapshot(safe:Rect2)->Dictionary:
    var out:=BonusBadges.empty()
    out["items"]=[]
    out["labels"]=[]
    if not _ability_visible():return out
    var e=game.energy
    var items:=BonusBadges.items(e.growth_ticks,game._energy_size,e.rage_hits,e.shield_hits,game._energy_warp_failed_left)
    if items.is_empty():return out
    var visual:=ability_visual_rect(safe)
    var hit:=ability_rect(safe)
    var ability_state:Dictionary=game.ability_status()
    if not visual.has_area() or not hit.has_area() or int(ability_state.get("required",0))<=0:
        visual=Rect2();hit=Rect2()
    out=BonusBadges.layout(safe,items.size(),visual,hit)
    var labels:Array[String]=[]
    for item:Vector2i in items:labels.append(BonusBadges.label(item))
    out["items"]=items
    out["labels"]=labels
    return out

func _draw_energy_badges(layout:Dictionary)->Rect2:
    var place:Rect2=layout.rect
    if not place.has_area():return Rect2()
    var fit:float=layout.scale
    var items:Array=layout.items
    var captions:Array=layout.labels
    for i in items.size():
        var r:Rect2=layout.cards[i]
        if is_equal_approx(fit,1.0):
            _paint_skin(_gear_style,r)
        else:
            draw_set_transform_matrix(menu_transform*Transform2D(0,Vector2.ONE*fit*.5,0,r.position))
            draw_style_box(_gear_style,Rect2(Vector2.ZERO,BonusBadges.CARD*2.0))
            draw_set_transform_matrix(menu_transform)
        var item:Vector2i=items[i]
        draw_texture_rect(game.art[item.x],Rect2(r.position+Vector2(7,6)*fit,Vector2(26,26)*fit),false,Color(1,1,1,.55) if item.y<0 else Color.WHITE)
        var label:String=captions[i]
        var box_w:=44.0*fit
        var wanted:=maxi(1,floori(17.0*fit))
        var width_ink:=HEALTH_FONT.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,wanted).x
        var fs:=maxi(1,floori(wanted*minf(1.0,box_w/maxf(1.0,width_ink))))
        var baseline:=r.get_center().y+(HEALTH_FONT.get_ascent(fs)-HEALTH_FONT.get_descent(fs))*.5
        draw_string(HEALTH_FONT,Vector2(r.position.x+35.0*fit,baseline),label,HORIZONTAL_ALIGNMENT_CENTER,box_w,fs,CREAM)
    return place

func _draw() -> void:
    if is_instance_valid(game.bonus_toast) and (game.mode!=game.FALLING or game.manual_paused or game.menu_open or base_view.opened or collection.opened):
        game.bonus_toast.set_context(Rect2(),false)
    if base_view.opened:
        texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
        base_view.draw(self,_safe())
        return
    if collection.opened or game.get("menu_open")==true:
        if texture_filter!=CanvasItem.TEXTURE_FILTER_LINEAR:texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
        if collection.opened:
            menu_transform=collection.fit(_safe())
            draw_set_transform_matrix(menu_transform)
            collection.draw(self)
            menu_transform=Transform2D.IDENTITY
            draw_set_transform_matrix(menu_transform)
        else:
            _clear_resource_glyphs()
            _draw_main_menu(_safe())
            if game.has_method("update_modal_snapshot"):
                var update:Dictionary=game.update_modal_snapshot()
                if not update.is_empty():update_dialog.draw(self,_safe(),update)
        return
    # Only the result screen uses linear UI sampling. Falling terrain/chips remain nearest.
    if game.mode==game.ENDED:
        if texture_filter!=CanvasItem.TEXTURE_FILTER_LINEAR:texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    else:
        _clear_resource_glyphs()
        if texture_filter!=CanvasItem.TEXTURE_FILTER_NEAREST:texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    if not is_instance_valid(game.pick):
        return
    var cy: float = game.painted_camera_y()
    var safe:=_safe()
    for f:Dictionary in game.chips:
        var p:Vector2=f.p-Vector2(0,cy)
        var s:float=f.size
        # Render the actual texture crop, nearest sampled, with only a short
        # natural end-of-life fade. No popup, outline, ring or colour overlay.
        if not Rect2(-8,-8,496,1056).has_point(p):continue
        draw_texture_rect_region(f.tex,Rect2(p.round(),Vector2(s,s)),game.scaled_terrain_region(f.src,f.tex.get_size()),Color(1,1,1,clampf(f.t/0.11,0,1)))
    var pos:=presented_pick_screen_position()
    if game.mode==game.FALLING and game._energy_warp_flash_left>0 and not game.warp_vfx.effect_visible():
        var fade:float=float(game._energy_warp_flash_left)/18.0
        for k in 3:
            var d:=Vector2(float(k-1)*15.0,-32.0-10.0*(1.0-fade))
            draw_line(pos+d,pos+d+Vector2(0,-6),Color(0.73,0.64,1.0,fade*0.75),3.0)
    var health := str(game.durability)+"/"+str(game.max_durability)
    var hs:=_fitting_size(HEALTH_FONT,health,26,maxf(1,safe.size.x-135))
    var w:=HEALTH_FONT.get_string_size(health,HORIZONTAL_ALIGNMENT_LEFT,-1,hs).x
    var start:=health_display_origin(pos,w,hs,safe)
    if game.mode==game.FALLING:
        var hud:=depth_layout(safe,game.depth_m(),game.run_best_m)
        var ink:=_health_ink_bounds(start,w,hs)
        var controls:=pause_visual_rect(safe)
        if game.speed_limit>0:controls=controls.merge(speed_visual_rect(safe))
        if ink.intersects(hud.card.grow(6)) or ink.intersects(controls):
            start.y=maxf(hud.card.end.y,controls.end.y)+36+start.y-ink.position.y
        var hp_ink:=_health_ink_bounds(start,w,hs)
        var pickup:=Rect2()
        if is_instance_valid(game.bonus_toast):
            game.bonus_toast.set_context(safe,not game.manual_paused and not get_tree().paused,[hud.card,controls,ability_visual_rect(safe)])
            pickup=game.bonus_toast.occupied_rect()
        var badge_layout:=active_bonus_badges_snapshot(safe)
        _draw_depth(hud)
        var pressure:=_draw_pressure_notice(safe,hud.card,controls,hp_ink,pos)
        var trial:=_draw_trial_notice(safe,hud.card,controls,hp_ink,pos)
        _draw_ability_cue(safe,pos,hp_ink,hud.card.merge(controls),[pickup,trial,pressure,badge_layout.rect])
        _draw_energy_badges(badge_layout)
    var heal:float=game.anvil_feedback_strength() if game.has_method("anvil_feedback_strength") else 0.0
    if heal>0:
        var glow:=_health_ink_bounds(start,w,hs).grow(2).intersection(safe)
        if glow.has_area():draw_rect(glow,Color(.42,.82,.30,.10*heal))
    if game.heart_tex:
        draw_texture_rect_region(game.heart_tex,Rect2(start+Vector2(0,-23),Vector2(25,25)),Rect2(2,1,28,29))
    draw_string_outline(HEALTH_FONT,start+Vector2(30,0),health,HORIZONTAL_ALIGNMENT_LEFT,-1,hs,6,Color("#120f10"))
    draw_string(HEALTH_FONT,start+Vector2(30,0),health,HORIZONTAL_ALIGNMENT_LEFT,-1,hs,CREAM.lerp(Color("#b9ec91"),heal*.75))
    if game.mode==game.READY:
        if ready_start_error().is_empty() and not game.progression.profile_blocked():
            _ability_intro(safe)
        if not ready_start_error().is_empty():_draw_ready_start_error(safe)
        elif game.progression.profile_blocked():_prompt("Сохранение несовместимо",safe)
        elif game.get("tutorial_visible")==true:_draw_tutorial(safe)
        else:_ready_hint(safe)
        if workshop_rect(safe).has_area():_workshop_button(safe)
        _settings_button(settings_rect(safe))
        _ready_menu_button(safe)
        var note:String=game.progression.get_profile_notice()
        if not note.is_empty() and not game.progression.profile_blocked():
            var banner:=profile_notice_rect(safe)
            draw_rect(banner,Color(0.055,0.10,0.12,0.95))
            _card_text(banner,31,note,16,Color("#f1bf9c"),51)
    elif game.mode==game.FALLING:
        _draw_ability_entry(safe)
        _pause_entry(safe)
        if game.speed_limit>0 and not game.manual_paused:_speed_entry(safe)
        if game.manual_paused and not game.settings_open():
            if game.get("end_confirm_open")==true:_draw_finish_confirmation(safe)
            else:_draw_manual_pause(safe)
    elif game.mode==game.ENDED:
        _draw_end(safe)

# The height is a function of total positive keys, not the current page.
# The final short page therefore keeps exactly the same panel and targets.
func result_save_notice_lines()->Array[String]:
    if not game.progression.pending_save():return []
    var p=game.progression
    var reason:=String(p.get_profile_notice() if p.profile_blocked() else p.last_error)
    if reason.is_empty():reason="Не удалось сохранить результат; повторите попытку"
    var lines:Array[String]=[reason]
    if p.profile_blocked():
        # Keep the protected profile and held tally. A version/conflict fence
        # is deliberately sticky; a pretend Retry would never resolve it.
        if reason.contains("более новый профиль"):
            lines.append("Откройте подходящую версию игры.")
        elif not reason.contains("Перезапустите игру"):
            lines.append("Проверьте файл сохранения перед перезапуском.")
        lines.append("Текущая добыча может быть потеряна.")
    return lines

func results_layout(safe:Rect2)->Dictionary:
    var count:=_loot_items().size()
    var pending:bool=game.progression.pending_save()
    var overflow:bool=not pending and not game.progression.latest_run.get("overflow",{}).is_empty()
    var pager:=count>LOOT_PAGE_SIZE
    var rows:=maxi(1,ceili(float(mini(count,LOOT_PAGE_SIZE))/4.0))
    var run:Dictionary=game.progression.latest_run
    var best:bool=not pending and run.get("new_record",false)
    var rule_y:=144 if pending else (204 if best and run.get("previous_best_depth",0)>0 else (184 if best else 173))
    var badge_h:=86 if not pending and (game.progression.new_badges>0 or not game.progression.new_artifacts.is_empty()) else 0
    var header:=rule_y+badge_h+49+(26 if pending or overflow else 0)
    var row_h:=90 if rows==1 else 70
    var grid_h:=rows*row_h+(rows-1)*7
    var pager_y:=header+grid_h+6
    var guide:Dictionary=game.progression.result_guidance() if not pending else {}
    var base_goal:Dictionary=guide.get("base",{})
    var goal_lines:=result_goal_lines()
    var has_goal:=not pending and (not goal_lines.is_empty() or not base_goal.is_empty())
    var goal_y:float=header+grid_h+8+(74 if pager else 0)
    var progress:Dictionary=game.progression.goal_progress() if has_goal and base_goal.is_empty() and String(run.get("world",""))!="endless" else {}
    var goal_h:=80 if has_goal else 0
    if not progress.is_empty():goal_h=result_goal_height(progress.rows)
    if not base_goal.is_empty():goal_h=56+42*ceili(float(base_goal.rows.size())/2.0)
    var notice_y:=goal_y+goal_h+10
    var notice_lines:Array[String]=[]
    for line in result_save_notice_lines():notice_lines.append_array(_wrap_save_notice(line,380,17))
    var notice_h:=0 if notice_lines.is_empty() else 24+notice_lines.size()*22
    var footer_y:=notice_y+notice_h
    var retryable:bool=pending and not game.progression.profile_blocked()
    # Never edit the model's cached guidance. Only the result view adds its
    # own direct Collection route. Keep the existing primary and every goal.
    var secondary:Array=[]
    if not pending:
        var original:Array=guide.get("secondary",["menu"] if String(run.get("world",""))=="endless" else ["workshop","menu"])
        for kind:String in original:
            if kind not in ["menu","collection"] and kind!=guide.get("primary","restart") and not secondary.has(kind):secondary.append(kind)
        secondary.append("collection")
        secondary.append("menu")
    var secondary_rows:=ceili(float(maxi(0,secondary.size()-1))/2.0)+(1 if not pending else 0)
    var footer_h:float=(72 if retryable else 0) if pending else 72+78*secondary_rows
    var legacy_h:=footer_y+((72 if retryable else 0) if pending else 150)+18
    var height:=footer_y+footer_h+18
    # B: retain the position of the approved original header and body, adding
    # the Menu row below rather than moving the entire card upward.
    var panel:=Layout.fit_panel(Rect2(28,(1040.0-legacy_h)*.5,424,height),safe)
    var scale_v:=panel.size/Vector2(424,height)
    var footer_scale:=scale_v.y
    var pager_height:=72.0
    if not pending and scale_v.y<1.0:
        # Reserve full-height actions and pagers before compacting the body.
        var pager_reserved:=74.0 if pager else 0.0
        var fixed_h:=footer_h+18.0+pager_reserved
        var body_scale:float=(panel.size.y-fixed_h)/maxf(1.0,footer_y-pager_reserved)
        if body_scale>=.35:
            scale_v.y=minf(body_scale,1.0)
            footer_scale=1.0
            if pager:
                pager_height=72.0/scale_v.y
                var extension:=pager_reserved/scale_v.y-pager_reserved
                goal_y+=extension;notice_y+=extension;footer_y+=extension
            height=footer_y+footer_h+18.0
    var save_notice:=_result_rect({"panel":panel,"scale":scale_v},Rect2(18,notice_y,388,notice_h)) if notice_h>0 else Rect2()
    return {"count":count,"panel":panel,"rule_y":rule_y,"badge_h":badge_h,"progress":progress,"rows":rows,"row_h":row_h,"gap":7,"header":header,"grid_h":grid_h,"grid_y":panel.position.y+header*scale_v.y,"pager_y":pager_y,"goal_y":goal_y,"goal_h":goal_h,"has_goal":has_goal,"footer_hit_y":panel.position.y+footer_y*scale_v.y,"footer_y":footer_y,"height":height,"scale":scale_v,"pager":pager,"pending":pending,"overflow":overflow,"guidance":guide,"base_goal":base_goal,"save_notice":save_notice,"save_notice_lines":notice_lines,"retryable":retryable,"secondary":secondary,"footer_scale":footer_scale,"pager_height":pager_height}

func end_panel(safe:Rect2)->Rect2:return results_layout(safe).panel

func _result_rect(layout:Dictionary,local:Rect2)->Rect2:
    return Rect2(layout.panel.position+local.position*layout.scale,local.size*layout.scale)

func result_slot_rect(i:int,safe:Rect2)->Rect2:
    var r:=results_layout(safe)
    return _loot_cell(r,i)

func _loot_cell(r:Dictionary,i:int)->Rect2:
    var used:=clampi(int(r.count)-loot_page*LOOT_PAGE_SIZE-(i/4)*4,1,4)
    var x:=16+(4-used)*49.5+(i%4)*99
    return _result_rect(r,Rect2(x,r.header+floori(float(i)/4.0)*77,94,r.row_h))

func _result_footer_rect(r:Dictionary,local:Rect2)->Rect2:
    var scale_v:=Vector2(r.scale.x,r.footer_scale)
    return Rect2(Vector2(r.panel.position.x,r.footer_hit_y)+local.position*scale_v,local.size*scale_v)

func result_action_rect(kind:String,safe:Rect2)->Rect2:
    var r:=results_layout(safe)
    if kind=="retry" and r.retryable:return _result_footer_rect(r,Rect2(18,0,388,72))
    if r.pending:return Rect2()
    if kind==String(r.guidance.get("primary","restart")):return _result_footer_rect(r,Rect2(18,0,388,72))
    var secondary:Array=r.secondary
    var index:=secondary.find(kind)
    if index<0:return Rect2()
    var paired_count:=secondary.size()-1
    # Menu always occupies a distinct full-width final row. When a claim is
    # primary, keep every previous action; the odd Collection button gets its
    # own full-width row rather than squeezing three text/icon pairs.
    if kind=="menu":return _result_footer_rect(r,Rect2(18,78*(1+ceili(float(paired_count)/2.0)),388,72))
    var last_single:=paired_count%2==1 and index==paired_count-1
    return _result_footer_rect(r,Rect2(18 if last_single else 18+index%2*198,78*(1+floori(float(index)/2.0)),388 if last_single else 190,72))

# Stage 5.5 pause/confirmation use distinct view states and the existing
# native gesture dispatcher. Their hit areas never overlap one another.
func pause_rect(safe:Rect2)->Rect2:return settings_rect(safe)
func pause_visual_rect(safe:Rect2)->Rect2:return settings_visual_rect(safe)
func pause_panel(safe:Rect2)->Rect2:return Layout.fit_panel(Rect2(32,316,416,358),safe)
func pause_action_rect(kind:String,safe:Rect2)->Rect2:
    if kind not in ["continue","settings","finish"]:return Rect2()
    var panel:=pause_panel(safe)
    var scale_v:=panel.size/Vector2(416,358)
    var y:float={"continue":91.0,"settings":177.0,"finish":261.0}[kind]
    return Rect2(panel.position+Vector2(28,y)*scale_v,Vector2(360,72)*scale_v)

func confirm_panel(safe:Rect2)->Rect2:return Layout.fit_panel(Rect2(34,331,412,338),safe)
func confirm_action_rect(kind:String,safe:Rect2)->Rect2:
    if kind not in ["cancel","finish"]:return Rect2()
    var panel:=confirm_panel(safe)
    var scale_v:=panel.size/Vector2(412,338)
    return Rect2(panel.position+Vector2(27,178 if kind=="cancel" else 252)*scale_v,Vector2(358,72)*scale_v)

func speed_rect(safe:Rect2)->Rect2:
    var hit:=pause_rect(safe)
    hit.position.y=hit.end.y
    return hit.intersection(safe)

func speed_visual_rect(safe:Rect2)->Rect2:
    var rect:=pause_visual_rect(safe)
    rect.position.y+=rect.size.y+10
    return rect


# The approved lower-center shape is visual only: the enlarged touch envelope
# can reach 48 dp on short phones without changing the displayed frame or text.
func ability_visual_rect(safe:Rect2)->Rect2:
    var factor:=minf(1.0,(safe.size.x-16.0)/230.0)
    if factor<0.58:return Rect2()
    var size:=Vector2(230,64)*factor
    var y:=safe.end.y-size.y-minf(34.0,safe.size.y*.07)
    if y<safe.position.y+190.0:return Rect2()
    return Rect2(Vector2(safe.get_center().x-size.x*.5,y),size)

func ability_rect(safe:Rect2)->Rect2:
    var visual:=ability_visual_rect(safe)
    if not visual.has_area():return Rect2()
    # Reserve the original top controls even on unusually large-density devices.
    var first_y:=maxf(safe.position.y+160.0,speed_rect(safe).end.y+8.0)
    if first_y>visual.position.y:return Rect2()
    var min_hit:=_mobile_min_hit(safe)
    var width:=minf(safe.size.x,maxf(visual.size.x,min_hit))
    var height:=minf(safe.end.y-first_y,maxf(visual.size.y,min_hit))
    var at_y:=clampf(visual.get_center().y-height*.5,first_y,safe.end.y-height)
    return Rect2(safe.get_center().x-width*.5,at_y,width,height)

func _ability_visible()->bool:
    return game.mode==game.FALLING and not game.manual_paused and not game.end_confirm_open and not game.menu_open and not collection.opened and not base_view.opened and not game.settings_open() and not game.workshop_open() and is_instance_valid(game.mobile) and not game.mobile.resume_required and not game.mobile.inactive() and not get_tree().paused and game.progression.active()

func ability_target(point:Vector2)->String:
    if not _ability_visible() or not ability_rect(_safe()).has_point(point):return ""
    var state:Dictionary=game.ability_status()
    return "ability" if state.get("ready",false) and state.get("usable",false) and not state.get("active",false) else "blocked"

func ability_icon(tool:String)->Texture2D:
    if tool=="wood":return ABILITY_HEART
    if not _ability_icons.has(tool):_ability_icons[tool]=AbilityGlyphs.make(tool)
    return _ability_icons[tool]

func _ability_text(rect:Rect2,label:String,size:int,color:Color=CREAM)->void:
    size=_fitting_size(HEALTH_FONT,label,size,rect.size.x)
    var p:=Vector2(rect.position.x,rect.get_center().y+(HEALTH_FONT.get_ascent(size)-HEALTH_FONT.get_descent(size))*.5)
    draw_string_outline(HEALTH_FONT,p,label,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,size,3,Color("#151311"))
    draw_string(HEALTH_FONT,p,label,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,size,color)

func _draw_ability_entry(safe:Rect2)->void:
    if not _ability_visible():return
    var visual:=ability_visual_rect(safe)
    if not visual.has_area() or not ability_rect(safe).has_area():return
    var state:Dictionary=game.ability_status()
    if state.is_empty():return
    var tool:=String(state.tool)
    var icon:=ability_icon(tool)
    if not icon:return
    var n:=int(state.charge)
    var total:=int(state.required)
    if total<=0:return
    var active:=bool(state.active)
    var ready:=bool(state.ready) and not active
    var can_use:=ready and bool(state.usable)
    if n!=_ability_last_charge or total!=_ability_last_total:
        _ability_last_charge=n;_ability_last_total=total
        _ability_count_text="%d/%d"%[n,total]
        _ability_charge_text=_ability_count_text
    # Match the approved native mock even on high DPI: half-source nine-slice,
    # 40×40 heart and full-size nonsqueezed glyphs in the same 230×64 box.
    var scale_v:=Vector2.ONE*(visual.size.x/230.0)
    draw_set_transform_matrix(Transform2D(0,scale_v*.5,0,visual.position))
    draw_style_box(_ability_ready_style if can_use else _gear_style,Rect2(0,0,460,128))
    draw_set_transform_matrix(Transform2D(0,scale_v,0,visual.position))
    draw_texture_rect(icon,Rect2(14,12,40,40),false)
    if can_use:
        _ability_text(Rect2(59,6,158,24),"Активировать",19)
        _ability_text(Rect2(59,31,158,24),_ability_count_text,21,Color("#c6e7a5"))
    elif active:
        _ability_text(Rect2(59,10,158,24),Kit.INFO[tool][0],19)
        _ability_text(Rect2(59,32,158,21),game.ability_detail(),16,Color("#c6d9ce"))
    elif ready:
        # Do not advertise action on full HP or when there is no proper target.
        var why: String=ABILITY_WAIT.get(tool,"Нет цели")
        _ability_text(Rect2(59,7,158,26),_ability_charge_text,23)
        _ability_text(Rect2(59,36,158,16),why,13,Color("#efcf95"))
    else:
        _ability_text(Rect2(57,4,162,20),Kit.INFO[tool][0],17,DEPTH_GOLD)
        _ability_text(Rect2(57,22,162,23),_ability_charge_text,22)
        metal_progress(Rect2(62,46,152,10),float(n)/float(total))
    draw_set_transform_matrix(Transform2D.IDENTITY)

# This cue is issued only after simulation accepted a real tap. A tiny copy
# of the matching icon (not large text or a new dialog) appears beside the
# tool. No engine RNG, simulation counters, body transform or HP are touched.
var _ability_particles:=true
func show_ability_use(tool:String,particles:bool=true)->void:
    _ability_particles=particles
    _ability_fx_tool=tool
    _ability_fx_token=game.run_token
    _ability_fx_at=game.active_run_seconds
    queue_redraw()

func ability_cue_slot(tag:Rect2,safe:Rect2,top:Rect2,hp:Rect2,pos:Vector2,reserved:Array[Rect2])->Rect2:
    for block:Rect2 in reserved:
        if block.has_area() and block.grow(4.0).intersects(tag):
            var avoid:=hp.merge(Rect2(pos-Vector2(52,52),Vector2(104,104)))
            return secondary_notice_slot(tag,safe,top.end.y+6.0,ability_rect(safe).position.y-6.0,reserved,avoid)
    return tag

func _draw_ability_cue(safe:Rect2,pos:Vector2,hp:Rect2,top:Rect2,reserved:Array[Rect2])->Array[Rect2]:
    var rects:Array[Rect2]=[]
    if not _ability_visible():return rects
    var ready_age:float=game.active_run_seconds-game.ability_ready_at
    if game.ability_ready_at>=0 and ready_age<1.6 and game.ability.ready():
        var tag:=Rect2(clampf(pos.x-84,safe.position.x+4,safe.end.x-172),hp.position.y-43,168,36)
        tag=ability_cue_slot(tag,safe,top,hp,pos,reserved)
        if tag.has_area() and tag.position.y>top.end.y and safe.encloses(tag):
            _paint_skin(_gear_style,tag)
            _result_text("Заряд готов!",tag.get_center(),18,148,DEPTH_GOLD)
            rects.append(tag)
    if _ability_fx_token!=game.run_token or _ability_fx_at<0.0:return rects
    var age:float=game.active_run_seconds-_ability_fx_at
    if age<0.0 or age>=1.55:return rects
    var strip:=ability_visual_rect(safe)
    var tag:=Rect2(strip.get_center().x-137,strip.position.y-48,274,42)
    tag=ability_cue_slot(tag,safe,top,hp,pos,reserved)
    if tag.has_area() and _ability_fx_tool!="legendary" and safe.encloses(tag) and not hp.intersects(tag) and not tag.intersects(Rect2(pos-Vector2(52,52),Vector2(104,104))):
        _paint_skin(_gear_style,tag)
        _result_text(game.ability_message,tag.get_center(),18,250,DEPTH_GOLD)
        rects.append(tag)
    if age>=.46 or not _ability_particles:return rects
    var fade:float=1.0-smoothstep(.22,.46,age)
    var progress:=age/.46
    var dir:=1 if pos.x<safe.get_center().x else -1
    var center:=pos+Vector2(dir*(66.0+9.0*progress),12.0-8.0*progress)
    var bounds:=Rect2(center-Vector2(20,20),Vector2(40,40))
    if not safe.encloses(bounds) or bounds.intersects(hp) or bounds.intersects(top) or bounds.intersects(ability_visual_rect(safe)):return rects
    for block:Rect2 in reserved:
        if block.has_area() and block.intersects(bounds):return rects
    var tint:Color=AbilityGlyphs.GLOW.get(_ability_fx_tool,CREAM)
    var sprite:=ability_icon(_ability_fx_tool)
    if not sprite:return rects
    draw_texture_rect(sprite,Rect2((center-Vector2(10,10)).round(),Vector2(20,20)),false,Color(1,1,1,.93*fade))
    for direction:Vector2 in ABILITY_SPARKS:
        var p:=(center+direction*(12.0+6.0*progress)).round()
        draw_rect(Rect2(p,Vector2(2,2)),Color(tint,fade*.9))
    rects.append(bounds)
    return rects

func _speed_entry(safe:Rect2)->void:
    var rect:=speed_visual_rect(safe)
    _paint_skin(_gear_style,rect)
    var value:String=["×1","×1,5","×2"][game.speed_index]
    var fs:=17 if game.speed_index==1 else 26
    var pos:=rect.position+Vector2(0,rect.size.y/2+fs*0.35)
    draw_string_outline(HEALTH_FONT,pos,value,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,fs,4,Color.BLACK)
    draw_string(HEALTH_FONT,pos,value,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,fs,CREAM if game.speed_index==0 else DEPTH_GOLD)

func _pause_entry(safe:Rect2)->void:
    var visual:=pause_visual_rect(safe)
    var fit:=visual.size.x/58.0
    _paint_skin(_gear_style,visual)
    draw_texture_rect(PAUSE_ICON,Rect2(visual.position+Vector2(9,9)*fit,Vector2(40,38)*fit),false)

func _modal_rule(panel:Rect2,y:float,fit:float)->void:
    var pad:=25.0*fit
    draw_line(Vector2(panel.position.x+pad,y),Vector2(panel.end.x-pad,y),Color("#544c44"),maxf(1,fit))

# Content rectangles are the actual rectangles handed to the native
# drawing calls. The approved art is fitted by visible aspect ratio,
# while the pre-existing settings tile retains its original square size.
func _modal_button_content(hit:Rect2,caption:String,fs:int,tex:Texture2D,source:Rect2=Rect2())->Dictionary:
    if not hit.has_area():return {}
    var visual:=Rect2(hit.position+Vector2(0,4),Vector2(hit.size.x,hit.size.y-8))
    var icon_size:=Vector2.ZERO
    var cropped:=source.has_area()
    if tex:
        if not cropped:source=Rect2(Vector2.ZERO,tex.get_size())
        var isize:=minf(34.0,visual.size.y*.53) if cropped else minf(30.0,visual.size.y*.48)
        icon_size=source.size*(isize/maxf(source.size.x,source.size.y)) if cropped else Vector2(isize,isize)
    var gap:=0.0 if tex==null else 10.0
    var font_size:=_fitting_size(HEALTH_FONT,caption,fs,maxf(1,visual.size.x-30-icon_size.x-gap))
    var width:=HEALTH_FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
    var left:=visual.get_center().x-(icon_size.x+gap+width)*.5
    var icon:=Rect2(Vector2(left,visual.get_center().y-icon_size.y*.5),icon_size)
    var th:=HEALTH_FONT.get_height(font_size)
    var text_rect:=Rect2(icon.end.x+gap,visual.get_center().y-th*.5,width,th)
    return {"hit":hit,"visual":visual,"icon":icon,"text_rect":text_rect,"font_size":font_size,"caption":caption,"texture":tex,"source":source,"cropped":cropped,"max_width":visual.size.x-20}

func pause_button_content(kind:String,safe:Rect2)->Dictionary:
    var hit:=pause_action_rect(kind,safe)
    if not hit.has_area():return {}
    var v:=pause_panel(safe).size/Vector2(416,358)
    var fit:=minf(v.x,v.y)
    match kind:
        "continue":return _modal_button_content(hit,"Продолжить",maxi(1,floori(28*fit)),CONTINUE_ICON,CONTINUE_SOURCE)
        "settings":return _modal_button_content(hit,"Настройки",maxi(1,floori(25*fit)),GEAR_ICON)
        "finish":return _modal_button_content(hit,"Завершить забег",maxi(1,floori(24*fit)),FINISH_ICON,FINISH_SOURCE)
    return {}

func confirm_button_content(kind:String,safe:Rect2)->Dictionary:
    var hit:=confirm_action_rect(kind,safe)
    if not hit.has_area():return {}
    var v:=confirm_panel(safe).size/Vector2(412,338)
    var fit:=minf(v.x,v.y)
    if kind=="cancel":return _modal_button_content(hit,"Продолжить",maxi(1,floori(25*fit)),CONTINUE_ICON,CONTINUE_SOURCE)
    return _modal_button_content(hit,"Завершить",maxi(1,floori(24*fit)),FINISH_ICON,FINISH_SOURCE)

func _modal_button(content:Dictionary,style:StyleBoxTexture,tint:Color=CREAM)->void:
    if content.is_empty():return
    _paint_skin(style,content.visual)
    if content.texture:
        if content.cropped:draw_texture_rect_region(content.texture,content.icon,content.source)
        else:draw_texture_rect(content.texture,content.icon,false)
    _result_text(content.caption,content.text_rect.get_center(),content.font_size,content.max_width,tint)

func _draw_manual_pause(safe:Rect2)->void:
    draw_rect(Layout.LOGICAL,Color8(6,9,12,117))
    var panel:=pause_panel(safe)
    _paint_skin(_result_panel_style,panel)
    var v:=panel.size/Vector2(416,358)
    var fit:=minf(v.x,v.y)
    _result_text("Забег восстановлен" if game.restored_pause else "Пауза",panel.position+Vector2(208,42)*v,maxi(1,floori(34*fit)),panel.size.x-30)
    _modal_rule(panel,panel.position.y+77*v.y,fit)
    _modal_button(pause_button_content("continue",safe),_result_green_style)
    _modal_button(pause_button_content("settings",safe),_pause_neutral_style)
    _modal_button(pause_button_content("finish",safe),_pause_neutral_style,Color("#efbaa8"))

func _draw_finish_confirmation(safe:Rect2)->void:
    draw_rect(Layout.LOGICAL,Color8(6,9,12,153))
    var panel:=confirm_panel(safe)
    var v:=panel.size/Vector2(412,338)
    var fit:=minf(v.x,v.y)
    _paint_skin(_result_panel_style,panel)
    _result_text("Завершить забег?",panel.position+Vector2(206,43)*v,maxi(1,floori(29*fit)),panel.size.x-28)
    _modal_rule(panel,panel.position.y+74*v.y,fit)
    _result_text("Забег закончится.",panel.position+Vector2(206,102)*v,maxi(1,floori(19*fit)),panel.size.x-36)
    _result_text("Добыча будет учтена",panel.position+Vector2(206,134)*v,maxi(1,floori(17*fit)),panel.size.x-36,Color("#c5beb1"))
    _result_text("в результате забега.",panel.position+Vector2(206,157)*v,maxi(1,floori(17*fit)),panel.size.x-36,Color("#c5beb1"))
    _modal_button(confirm_button_content("cancel",safe),_result_green_style)
    _modal_button(confirm_button_content("finish",safe),_pause_neutral_style,Color("#efbaa8"))

func settings_rect(safe:Rect2)->Rect2:
    var side:=minf(_mobile_min_hit(safe),safe.size.x*.3)
    return Layout.fit_panel(Rect2(safe.end.x-12-side,safe.position.y+12,side,side),safe)

# Draw exact source UI skin at half source scale, preserving the per-edge
# texture margins and the existing gameplay canvas filtering.
func _skin(texture:Texture2D,margin:float)->StyleBoxTexture:
    var style:=StyleBoxTexture.new()
    style.texture=texture
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:style.set_texture_margin(side,margin)
    style.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    style.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    return style

func _paint_skin(style:StyleBoxTexture,rect:Rect2)->void:
    if not style or not rect.has_area():return
    draw_set_transform_matrix(menu_transform*Transform2D(0,Vector2(.5,.5),0,rect.position))
    draw_style_box(style,Rect2(Vector2.ZERO,rect.size*2.0))
    draw_set_transform_matrix(menu_transform)

func ready_menu_rect(safe:Rect2)->Rect2:
    var side:=minf(_mobile_min_hit(safe),safe.size.x*.3)
    return Layout.fit_panel(Rect2(safe.position.x+12,safe.position.y+12,side,side),safe)

func _ready_menu_visual_rect(safe:Rect2)->Rect2:
    var hit:=ready_menu_rect(safe)
    var fit:=minf(hit.size.x/72.0,hit.size.y/72.0)
    var size:=Vector2(58,56)*fit
    return Rect2(hit.get_center()-size*.5,size)

func _ready_menu_button(safe:Rect2)->void:
    var rect:=_ready_menu_visual_rect(safe)
    _paint_skin(_gear_style,rect)
    var size:=Vector2(30,26)*(rect.size.x/58.0)
    draw_texture_rect(RESULT_ARROW,Rect2(rect.get_center()-size*.5,size),false)

func settings_visual_rect(safe:Rect2)->Rect2:
    var hit:=settings_rect(safe)
    var fit:=minf(hit.size.x/72.0,hit.size.y/72.0)
    var size:=Vector2(58,56)*fit
    return Rect2(hit.get_center()-size*.5,size)

func _settings_button(rect:Rect2)->void:
    var fit:=minf(rect.size.x/72.0,rect.size.y/72.0)
    var visual:=Rect2(rect.get_center()-Vector2(29,28)*fit,Vector2(58,56)*fit)
    _paint_skin(_gear_style,visual)
    draw_texture_rect(GEAR_ICON,Rect2(visual.position+Vector2(9,9)*fit,Vector2(40,38)*fit),false)

func profile_notice_rect(safe:Rect2)->Rect2:
    # Notice is exceptional diagnostic UI, not part of the default design.
    # Place below the existing actual gear touch target, never on top of it.
    return Layout.fit_panel(Rect2(24,settings_rect(safe).end.y+8,432,51),safe)

func workshop_rect(safe:Rect2)->Rect2:
    if game.mode==game.ENDED:
        return result_action_rect("workshop",safe)
    if game.mode==game.READY and game.get("tutorial_visible")==true:return Rect2()
    # Visual remains the approved 180x53. Real target stays >=48dp at 320.
    # The hint is fitted upward when Android reserves the bottom of the
    # screen. Move its sibling hit/skin with it, keeping the authored 13px
    # gap: the text asking the player to tap must never open the workbench.
    var y:=minf(830.0,_ready_hint_rect(safe).position.y-13.0-72.0)
    return Layout.fit_panel(Rect2(146,y,188,72),safe)

func workshop_visual_rect(safe:Rect2)->Rect2:
    var hit:=workshop_rect(safe)
    var ended:bool=game.mode==game.ENDED
    var fit:=minf(hit.size.x/(190.0 if ended else 188.0),hit.size.y/72.0)
    var size:=Vector2(188 if ended else 180,54 if ended else 53)*fit
    return Rect2(hit.get_center()-size*.5+Vector2(0,0 if ended else 3.5)*fit,size)

func _cream_text(label:String,center:Vector2,size:int,outline:int=0)->void:
    var width:=HEALTH_FONT.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
    var baseline:=Vector2(center.x-width*.5,center.y+(HEALTH_FONT.get_ascent(size)-HEALTH_FONT.get_descent(size))*.5)
    if outline>0:draw_string_outline(HEALTH_FONT,baseline+Vector2(0,1),label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,outline,Color("#171f20"))
    draw_string(HEALTH_FONT,baseline+Vector2(0,1),label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Color(0,0,0,.7))
    if outline>0:draw_string_outline(HEALTH_FONT,baseline,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,outline,Color("#171f20"))
    draw_string(HEALTH_FONT,baseline,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,CREAM)

func _workshop_button(safe:Rect2)->void:
    var r:=workshop_visual_rect(safe)
    var fit:=r.size.y/53.0
    _paint_skin(_workshop_style,r)
    draw_texture_rect(WORKSHOP_ICON,Rect2(r.position+Vector2(16,11)*fit,Vector2(32,32)*fit),false)
    var label_center:=r.get_center()+Vector2(13,0)*fit
    _cream_text("Верстак",label_center,maxi(1,floori(21*fit)))

# Both failure views use the original panel/font; wrap at canonical width
# before scaling, never truncate a real save diagnostic.
func _wrap_save_notice(message:String,width:float,fs:int)->Array[String]:
    var lines:Array[String]=[]
    var line:=""
    for word in message.split(" ",false):
        var next:=word if line.is_empty() else line+" "+word
        if not line.is_empty() and HEALTH_FONT.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>width:
            lines.append(line)
            line=word
        else:line=next
    if not line.is_empty():lines.append(line)
    return lines

func ready_start_error()->String:
    return String(game.run_start_error) if game.mode==game.READY and not game.menu_open else ""

func ready_hint_caption()->String:
    if ready_start_error().is_empty():return "Коснись экрана"
    return "Вернись в меню" if game.progression.profile_blocked() else "Коснись, чтобы повторить"

func _ready_error_lines()->Array[String]:
    return _wrap_save_notice(ready_start_error(),360,18)

func _ready_hint_rect(safe:Rect2)->Rect2:
    if not ready_start_error().is_empty():
        var h:=maxf(98.0,46+_ready_error_lines().size()*23)
        return Layout.fit_panel(Rect2(40,973-h,400,h),safe)
    return Layout.fit_panel(Rect2(87,915,306,57),safe)

func _draw_ready_start_error(safe:Rect2)->void:
    var panel:=_ready_hint_rect(safe)
    var lines:=_ready_error_lines()
    var h:=maxf(98.0,46+lines.size()*23)
    var v:=panel.size/Vector2(400,h)
    var fit:=minf(v.x,v.y)
    _paint_skin(_result_panel_style,panel)
    for i in lines.size():
        _result_text(lines[i],panel.position+Vector2(200,20+i*23)*v,maxi(1,floori(18*fit)),panel.size.x-24,Color("#efbaa8"))
    _result_text(ready_hint_caption(),panel.position+Vector2(200,h-20)*v,maxi(1,floori(19*fit)),panel.size.x-24)


func _ability_intro(safe:Rect2)->void:
    var id:String=game.active_tool
    if not Kit.INFO.has(id):return
    var limit:=tutorial_action_rect("ack",safe).position.y if game.get("tutorial_visible")==true else workshop_rect(safe).position.y
    var r:=Layout.fit_panel(Rect2(30,limit-110,420,98),safe)
    var center:=r.get_center()
    _paint_skin(_result_panel_style,r)
    _result_text(Kit.INFO[id][0],center-Vector2(0,26),22,r.size.x-30,DEPTH_GOLD)
    _result_text(Kit.INFO[id][1],center,19,r.size.x-28)
    _result_text("Разбей киркой %d блоков для заряда"%game.progression.get_ability_charge_required(id),center+Vector2(0,25),17,r.size.x-25,Color("#c6e7a5"))

func _ready_hint(safe:Rect2)->void:
    var region:=_ready_hint_rect(safe)
    var fit:=minf(region.size.x/306.0,region.size.y/57.0)
    var center:=region.get_center()+Vector2(0,-3.5)*fit
    _cream_text(ready_hint_caption(),center,maxi(1,floori(20*fit)),2)

func tutorial_lines()->Array[String]:return ["Коснись экрана","Кирка падает сама.","Добывай блоки и улучшай кирку."]

func tutorial_action_rect(kind:String,safe:Rect2)->Rect2:
    if kind!="ack":return Rect2()
    return Layout.fit_panel(Rect2(40,850,400,124),safe)

func _draw_tutorial(safe:Rect2)->void:
    var panel:=tutorial_action_rect("ack",safe)
    var v:=panel.size/Vector2(400,124)
    var fit:=minf(v.x,v.y)
    _paint_skin(_result_panel_style,panel)
    var lines:=tutorial_lines()
    _result_text(lines[0],panel.position+Vector2(200,33)*v,maxi(1,floori(27*fit)),panel.size.x-24)
    _result_text(lines[1],panel.position+Vector2(200,71)*v,maxi(1,floori(18*fit)),panel.size.x-24)
    _result_text(lines[2],panel.position+Vector2(200,98)*v,maxi(1,floori(16*fit)),panel.size.x-24,Color("#c5beb1"))

func _in_panel(panel:Rect2,local:Rect2)->Rect2:
    var scale_v:=panel.size/Vector2(432,560)
    return Rect2(panel.position+local.position*scale_v,local.size*scale_v)

func _button(rect:Rect2,label:String,wanted:int)->void:
    draw_rect(rect,Color(0.055,0.10,0.12,0.94))
    draw_rect(rect,Color("#69c3ae"),false,2.0)
    var size:=_fitting_size(font,label,maxi(1,floori(wanted*minf(1,rect.size.y/46))),maxf(1,rect.size.x-12))
    glyph(rect.get_center()+Vector2(0,size*0.35),label,size,Color("#ddf5df"),0,true)

func _summary()->Dictionary:
    return game.result_summary() if game.has_method("result_summary") else {}

func result_record_lines(summary:Dictionary={})->Array[String]:
    var data:=_summary() if summary.is_empty() else summary
    var lines:Array[String]=[]
    if not bool(data.get("saved",false)):return lines
    var previous:=int(data.get("previous_best_depth",0))
    var depth:=int(data.get("depth",0))
    if bool(data.get("new_record",false)) and depth>previous:
        lines.append("Новый рекорд!")
        lines.append("Предыдущий: %s м"%Layout.group_integer(previous))
    else:lines.append("Рекорд: %s м"%Layout.group_integer(maxi(previous,depth)))
    return lines

func result_goal_lines(summary:Dictionary={})->Array[String]:
    var data:=_summary() if summary.is_empty() else summary
    var lines:Array[String]=[]
    if not bool(data.get("saved",false)):return lines
    if data.get("world","")=="endless":
        if game.progression.latest_run.get("world","")=="endless" and (summary.is_empty() or data.get("id",-1)==game.progression.latest_run.get("id",-2)):
            var target:Dictionary=game.progression.result_guidance().get("base",{})
            if not target.is_empty():lines=["База: "+String(target.title),"Ранг %d → %d"%[int(target.rank),int(target.rank)+1]]
        return lines
    var goal:Dictionary=data.get("next_goal",{})
    var text:=String(goal.get("text",""))
    var detail:=String(goal.get("detail",""))
    if not text.is_empty():lines.append(text)
    if not detail.is_empty():lines.append(detail)
    return lines

func loot_heading(run:Dictionary)->String:
    var bonus:=0
    if run.get("saved",false):
        for count in run.get("ability_bonus",{}).values():bonus+=int(count)
    return "Добыча · бонус кирки +%d"%bonus if bonus>0 else "Добыча"

func _loot()->Dictionary:
    if game.progression.pending_save():return game.progression.get_run_loot()
    var data:=_summary()
    if bool(data.get("saved",false)):return data.get("earned",{})
    # The canonical R2 standalone view fixtures expose the actual ledger.
    return game.progression.latest_loot

func _loot_items()->Array[String]:
    var result:Array[String]=[]
    var all:Dictionary=_loot()
    for id in _result_glyphs:
        if int(all.get(id,0))>0:result.append(id)
    return result

func loot_page_count()->int:
    return maxi(1,ceili(float(_loot_items().size())/LOOT_PAGE_SIZE))

func loot_page_button(direction:int,safe:Rect2)->Rect2:
    var r:=results_layout(safe)
    if not r.pager:return Rect2()
    # Width 80 remains at least 48dp in the 320dp safe-inset fixture.
    return _result_rect(r,Rect2(100 if direction<0 else 244,r.pager_y,80,r.pager_height))

func change_loot_page(direction:int)->void:
    if game.mode==game.ENDED:
        loot_page=clampi(loot_page+direction,0,loot_page_count()-1)
        queue_redraw()

func _result_text(text:String,center:Vector2,size:int,max_width:float,tint:Color=CREAM)->void:
    var fs:=_fitting_size(HEALTH_FONT,text,size,max_width)
    var width:=HEALTH_FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
    var at:=Vector2(center.x-width*.5,center.y+(HEALTH_FONT.get_ascent(fs)-HEALTH_FONT.get_descent(fs))*.5)
    draw_string(HEALTH_FONT,at+Vector2(0,1),text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color(0,0,0,.7))
    draw_string(HEALTH_FONT,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,tint)

# Measure the real native font before arranging the approved icon/text group.
# The group's center is independent of text length and viewport scale; no
# glyph touches the icon or the beveled right rim.
func result_footer_content(kind:String,safe:Rect2)->Dictionary:
    var hit:=result_action_rect(kind,safe)
    if not hit.has_area():return {}
    var r:=results_layout(safe)
    var endless_menu:=kind=="menu" and String(game.progression.latest_run.get("world",""))=="endless"
    var primary:bool=kind==r.guidance.get("primary","restart") or kind=="retry"
    var broad:bool=hit.size.x>=r.panel.size.x*.85
    var small:bool=not broad and hit.size.x<r.panel.size.x*.35
    var fit:=minf(hit.size.x/(388.0 if broad else (124.0 if small else 190.0)),hit.size.y/72.0)
    var visual_size:=Vector2(386 if broad else (122 if small else 188),64 if broad and primary else 58)*fit
    var visual:=Rect2(hit.get_center()-visual_size*.5,visual_size)
    var caption:="В меню" if endless_menu else String({"restart":"Ещё раз","workshop":"Верстак","menu":"Меню","retry":"Повторить сохранение","base":"На базу","claim":"Награда","collection":"Коллекция"}.get(kind,""))
    if kind=="workshop" and primary:caption="Создать кирку" if r.guidance.workshop.branch=="craft" else "Улучшить кирку"
    if kind=="claim":caption="К награде · "+String(r.guidance.trial.title)
    var icon_size:=Vector2.ZERO
    if not small and kind=="restart":icon_size=Vector2(46,35)*fit
    elif not small and kind in ["workshop","base","collection","menu"]:icon_size=Vector2(30,30)*fit
    elif kind=="claim":icon_size=Vector2.ONE*38*fit
    var gap:=maxf(6.0,(9.0 if not primary else 8.0)*fit) if icon_size.x>0 else 0.0
    var pad:=maxf(8.0,8.0*fit)
    var max_width:=maxf(1.0,visual.size.x-2.0*pad-icon_size.x-gap)
    var base_fs:=29 if primary and kind in ["restart","workshop","base"] else (20 if kind=="retry" or small else 22)
    var fs:=_fitting_size(HEALTH_FONT,caption,maxi(1,floori(base_fs*fit)),max_width)
    var width:=HEALTH_FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
    while fs>1 and width>max_width:
        fs-=1
        width=HEALTH_FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
    var left:=visual.get_center().x-(icon_size.x+gap+width)*.5
    var icon_rect:=Rect2(Vector2(left,visual.get_center().y-icon_size.y*.5),icon_size)
    var text_height:=HEALTH_FONT.get_height(fs)
    var text_rect:=Rect2(Vector2(icon_rect.end.x+gap,visual.get_center().y-text_height*.5),Vector2(width,text_height))
    return {"visual":visual,"fit":fit,"icon":icon_rect,"text_rect":text_rect,"caption":caption,"font_size":fs,"max_width":max_width,"primary":primary}

func _result_home_pixel(origin:Vector2,px:float,x:int,y:int,w:int,h:int,ink:Color)->void:
    draw_rect(Rect2(origin+Vector2(x,y)*px,Vector2(w,h)*px),ink)
func _result_home_icon(center:Vector2,side:float)->void:
    # Approved 24px silhouette at the same pixel scale as native item art.
    var px:=side/24.0;var o:=center-Vector2.ONE*side*.5
    var edge:=Color("#211b19")
    _result_home_pixel(o,px,4,10,16,13,edge)
    _result_home_pixel(o,px,5,11,14,10,Color("#9b8871"))
    for yy in [12,16,19]:
        for xx in range(5,19):
            if (xx+yy)%5==0:_result_home_pixel(o,px,xx,yy,2,1,Color("#695c51"))
    _result_home_pixel(o,px,15,12,4,9,Color("#75614e"))
    _result_home_pixel(o,px,5,21,14,1,Color("#5d6160"))
    _result_home_pixel(o,px,6,13,5,5,edge);_result_home_pixel(o,px,7,14,3,3,Color("#e9b65a"));_result_home_pixel(o,px,8,14,1,3,Color("#a3692b"))
    _result_home_pixel(o,px,12,15,5,8,edge);_result_home_pixel(o,px,13,16,3,6,Color("#aa7037"));_result_home_pixel(o,px,13,16,1,6,Color("#dca95e"));_result_home_pixel(o,px,15,19,1,1,Color("#f4d284"))
    for y in range(2,12):
        var span:=y-1;var a:=12-span;var b:=12+span
        _result_home_pixel(o,px,a,y,b-a+1,1,edge)
        if span>1:
            _result_home_pixel(o,px,a+1,y,span-1,1,Color("#c58a43"));_result_home_pixel(o,px,12,y,span,1,Color("#7d4725"))
            if y%3==0:_result_home_pixel(o,px,a+1,y,span-1,1,Color("#d8a35e"))
    _result_home_pixel(o,px,1,11,22,2,edge);_result_home_pixel(o,px,2,11,20,1,Color("#98602e"))

func _result_footer_button(kind:String,safe:Rect2)->void:
    var content:=result_footer_content(kind,safe)
    if content.is_empty():return
    var visual:Rect2=content.visual
    _paint_skin(_result_green_style if content.primary else _workshop_style,visual)
    if (content.icon as Rect2).has_area():
        if kind=="collection":collection._icon(self,"collector",content.icon.get_center(),content.icon.size.x)
        elif kind=="menu":_result_home_icon(content.icon.get_center(),content.icon.size.x+2.0*content.fit)
        else:
            var icon:Texture2D=WORKSHOP_ICON if kind in ["workshop","base"] else RESULT_MINE
            if kind=="claim":icon=resource_glyph(game.progression.result_guidance().trial.reward)
            if icon:draw_texture_rect(icon,content.icon,false)
    var text_rect:Rect2=content.text_rect
    _result_text(content.caption,text_rect.get_center(),content.font_size,content.max_width)
    if kind=="collection" and collection.has_notifications(game.progression):
        collection.draw_notification_dot(self,Vector2(visual.end.x-12*content.fit,visual.position.y+10*content.fit),4.8*content.fit)

func _result_pager(direction:int,safe:Rect2)->void:
    var hit:=loot_page_button(direction,safe)
    var fit:=minf(hit.size.x/80.0,hit.size.y/72.0)
    var active:=loot_page>0 if direction<0 else loot_page<loot_page_count()-1
    var visual:=Rect2(hit.get_center()-Vector2(35,32)*fit,Vector2(70,64)*fit)
    _paint_skin(_gear_style,visual)
    var icon:=Rect2(hit.get_center()-Vector2(13,19)*fit,Vector2(26,38)*fit)
    # The original left chevron is mirrored for Next by the native canvas;
    # neither decoration is a separate hit target.
    draw_set_transform(icon.get_center(),0,Vector2(1 if direction<0 else -1,1))
    draw_texture_rect(RESULT_ARROW,Rect2(-icon.size*.5,icon.size),false,Color.WHITE if active else Color(.45,.45,.45))
    draw_set_transform(Vector2.ZERO)

func result_title()->String:
    var summary:=_summary()
    if summary.get("world","")=="endless":return MenuView.ENDLESS_TITLE
    return "Забег завершён" if String(summary.get("finish_reason","natural"))=="manual" else "Кирка сломалась"

func result_depth_m()->int:
    # Preserve the actual authoritative depth for R2 replay/legacy views.
    return int(_summary().get("depth",game.depth_m()))

const RESULT_GOLD:=Color("#ffce59")
const RESULT_LIME:=Color("#c1ef47")

func _record_sparks(r:Dictionary,number:String,fs:int)->void:
    var t:float=game.end_time
    if t<0 or t>=1:return
    var edge:float=HEALTH_FONT.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x/(2*r.scale.x)+12
    if edge>181:return
    # Analytic paths keep the effect independent of frame rate and gameplay RNG.
    for side in [-1,1]:
        for i in 9:
            var age:float=t-((i*5+side+1)%7)*.019
            if age<0:continue
            var x:=edge+(184-edge)*minf(1,age*(.85+.22*(i%4)))
            var y:float=102+age*(-142+21*i+side*7)+135*age*age
            if y>127:continue
            var size:=4+(i*3)%5
            var tint:=RESULT_GOLD if i%2 else Color("#ffef9f")
            tint.a=1.0-smoothstep(.55,1.0,t)
            draw_rect(_result_rect(r,Rect2(212+side*x-size*.5,y,size,size)),tint)

func _result_badge(r:Dictionary,fit:float)->void:
    var badges:Array=game.progression.result_badges
    var finds:Array=game.progression.new_artifacts
    var idx:=floori(game.end_time/2.5)%(badges.size()+finds.size())
    var label:String
    var title:String
    var y:float=r.rule_y+r.badge_h*.5
    if idx<finds.size():
        var id:String=finds[idx]
        label="Найден артефакт" if finds.size()==1 else "Артефакты  %d / %d"%[idx+1,finds.size()]
        title=collection.Artifacts.ITEMS[id].name
        collection.artifact_icon(self,collection.Artifacts.ITEMS.keys().find(id),_result_rect(r,Rect2(40,y-30,60,60)).get_center(),60*fit)
    else:
        idx-=finds.size()
        label="Достижение открыто" if badges.size()==1 else "Достижения  %d / %d"%[idx+1,badges.size()]
        var badge:Dictionary=badges[idx]
        title=badge.title
        collection._icon(self,badge.id,_result_rect(r,Rect2(40,y-30,60,60)).get_center(),60*fit)
    if not finds.is_empty() and not badges.is_empty():
        label+="  ·  %d/%d"%[1+floori(game.end_time/2.5)%(badges.size()+finds.size()),badges.size()+finds.size()]
    var x:float=r.panel.position.x+253*r.scale.x
    _result_text(label,Vector2(x,r.panel.position.y+(y-15)*r.scale.y),floori(17*fit),282*r.scale.x,Color("#d4cabc"))
    _result_text(title,Vector2(x,r.panel.position.y+(y+12)*r.scale.y),floori(25*fit),282*r.scale.x,RESULT_GOLD)
    _modal_rule(r.panel,r.panel.position.y+(r.rule_y+r.badge_h)*r.scale.y,fit)

func result_goal_ready(rows:Array)->bool:
    for row in rows:
        if row.have<row.need:return false
    return not rows.is_empty()

func result_goal_height(rows:Array)->int:
    return 49+41*rows.size()+(32 if result_goal_ready(rows) else 0)

func _progress_goal(r:Dictionary,fit:float)->void:
    var info:Dictionary=r.progress
    var center:float=r.panel.get_center().x
    var base:float=r.panel.position.y+r.goal_y*r.scale.y
    var width:float=r.panel.size.x-40
    var title:String=info.title
    if info.kind!="craft" and info.tool!=game.progression.latest_run.get("tool",""):
        title+=" · "+String(game.progression.Defs.TOOLS[info.tool].name)
    _result_text(title,Vector2(center,base+23*r.scale.y),floori(23*fit),width)
    var y:float=r.goal_y+60
    for row in info.rows:
        var ratio:float=float(row.have)/row.need
        draw_texture_rect(resource_glyph(row.id),_result_rect(r,Rect2(30,y-18,36,36)),false)
        var bar:=_result_rect(r,Rect2(79,y-12,226,24))
        metal_progress(bar,ratio)
        _result_text("%d/%d"%[row.have,row.need],Vector2(r.panel.position.x+353*r.scale.x,r.panel.position.y+y*r.scale.y),floori(20*fit),87*r.scale.x)
        y+=41
    var at:=Vector2(center,base+(r.goal_h-19)*r.scale.y)
    if result_goal_ready(info.rows):
        _result_text("Можно создать" if info.kind=="craft" else "Можно улучшить",at,floori(20*fit),width,RESULT_LIME)

# Compact per-module objective; all (including five-item) recipes fit in
# two columns, each row reports the real bank/price and this run's credit.
func _draw_base_goal(r:Dictionary,fit:float)->void:
    var goal:Dictionary=r.base_goal
    var center:float=r.panel.get_center().x
    var y:float=r.goal_y
    _modal_rule(r.panel,r.panel.position.y+y*r.scale.y,fit)
    _result_text("База: %s · %d→%d/10"%[goal.title,goal.rank,goal.rank+1],Vector2(center,r.panel.position.y+(y+24)*r.scale.y),maxi(1,floori(21*fit)),r.panel.size.x-32,RESULT_LIME if goal.ready else CREAM)
    _result_text("В запасе/нужно · за забег + · ещё не хватает",Vector2(center,r.panel.position.y+(y+43)*r.scale.y),maxi(1,floori(13*fit)),r.panel.size.x-32,Color("#c5beb1"))
    y+=56
    for i in goal.rows.size():
        var row:Dictionary=goal.rows[i]
        var x:float=20+200*(i%2)
        var yy:float=y+42*floori(i/2.0)
        var rect:=_result_rect(r,Rect2(x,yy,190,36))
        _paint_skin(_result_slot_style,rect)
        var glyph:Texture2D=resource_glyph(row.id)
        if glyph:draw_texture_rect(glyph,_result_rect(r,Rect2(x+5,yy+4,28,28)),false)
        var right:float=r.panel.position.x+(x+110)*r.scale.x
        _result_text("%d/%d"%[row.have,row.need],Vector2(right,r.panel.position.y+(yy+10)*r.scale.y),maxi(1,floori(16*fit)),145*r.scale.x,RESULT_LIME if row.missing==0 else CREAM)
        var detail:="+%d · готово"%row.earned if row.missing==0 else "+%d · ещё %d"%[row.earned,row.missing]
        _result_text(detail,Vector2(right,r.panel.position.y+(yy+26)*r.scale.y),maxi(1,floori(14*fit)),145*r.scale.x,Color("#c5beb1"))

func _cut_rect(r:Rect2,c:float,color:Color)->void:
    if not r.has_area():return
    # A tiny progress fill can be narrower than two bevels. Clamping to
    # half its width produces coincident vertices and invalid triangles.
    # Draw only that sliver as a rectangle, preserving full-size art.
    if c<=0.0 or minf(r.size.x,r.size.y)<=2.0*c+.001:
        draw_rect(r,color)
        return
    var a:=r.position
    var b:=r.end
    draw_colored_polygon(PackedVector2Array([Vector2(a.x+c,a.y),Vector2(b.x-c,a.y),Vector2(b.x,a.y+c),Vector2(b.x,b.y-c),Vector2(b.x-c,b.y),Vector2(a.x+c,b.y),Vector2(a.x,b.y-c),Vector2(a.x,a.y+c)]),color)

func metal_progress(r:Rect2,ratio:float)->void:
    var k:=r.size.y/28.0
    _cut_rect(r,6*k,Color("#100d0b"))
    _cut_rect(r.grow(-k),6*k,Color("#c6baa9"))
    _cut_rect(r.grow(-k).grow_individual(0,-2*k,0,0),5*k,Color("#63574d"))
    _cut_rect(r.grow(-3*k),4*k,Color("#080808"))
    var bed:=r.grow(-5*k)
    _cut_rect(bed,3*k,Color("#292a2b"))
    var fill:=bed
    fill.size.x*=clampf(ratio,0,1)
    if fill.size.x>0:
        _cut_rect(fill,3*k,Color("#608b04"))
        _cut_rect(Rect2(fill.position,Vector2(fill.size.x,8*k)),3*k,Color("#8cb90c"))
        if fill.size.x>5*k:draw_rect(Rect2(fill.position+Vector2(2*k,0),Vector2(fill.size.x-4*k,2*k)),Color("#d2eb49"))
    for j in range(1,10):
        draw_rect(Rect2(bed.position+Vector2(bed.size.x*j/10.0-k,0),Vector2(2*k,bed.size.y)),Color("#100f0e"))

func _draw_end(safe:Rect2)->void:
    var r:=results_layout(safe)
    var panel:Rect2=r.panel
    var v:Vector2=r.scale
    var fit:=minf(v.x,v.y)
    draw_rect(Layout.LOGICAL,Color8(4,6,8,106))
    _paint_skin(_result_panel_style,panel)
    var center:=panel.get_center().x
    var max_width:=panel.size.x-32
    _result_text(result_title(),Vector2(center,panel.position.y+36*v.y),maxi(1,floori(30*fit)),max_width)
    var record:=result_record_lines()
    var number:="%s м"%Layout.group_integer(result_depth_m())
    var fs:=_fitting_size(HEALTH_FONT,number,floori(64*fit),max_width)
    _result_text(number,Vector2(center,panel.position.y+100*v.y),fs,max_width)
    if record.size()==2:
        _record_sparks(r,number,fs)
        _result_text(record[0],Vector2(center,panel.position.y+154*v.y),floori(27*fit),max_width,RESULT_GOLD)
        if r.rule_y>184:_result_text(record[1],Vector2(center,panel.position.y+183*v.y),floori(16*fit),max_width,Color("#d4cabc"))
    elif record.size()==1:
        _result_text(record[0],Vector2(center,panel.position.y+150*v.y),floori(19*fit),max_width,Color("#d4cabc"))
    _modal_rule(panel,panel.position.y+r.rule_y*v.y,fit)
    if r.badge_h>0:_result_badge(r,fit)
    _result_text(loot_heading(game.progression.latest_run) if not r.pending else "Добыча",Vector2(center,panel.position.y+(r.rule_y+r.badge_h+25)*v.y),floori(25*fit),max_width)
    if r.pending or r.overflow:
        _result_text("Добыча не сохранена" if r.pending else "Часть добычи не зачислена: предел",Vector2(center,panel.position.y+(r.header-16)*v.y),floori(15*fit),max_width,Color("#e8a08f"))
    var loot:Dictionary=_loot()
    var items:Array[String]=_loot_items()
    loot_page=clampi(loot_page,0,loot_page_count()-1)
    var page_items:Array[String]=items.slice(loot_page*LOOT_PAGE_SIZE,mini(items.size(),(loot_page+1)*LOOT_PAGE_SIZE))
    for i in page_items.size():
        var id:String=page_items[i]
        var slot:=_loot_cell(r,i)
        _paint_skin(_result_slot_style,slot)
        var icon_size:=Vector2.ONE*(59 if r.rows==1 else 44)*fit
        var tex:Texture2D=resource_glyph(id)
        if tex:draw_texture_rect(tex,Rect2(Vector2(slot.get_center().x,slot.position.y+(34 if r.rows==1 else 26)*v.y)-icon_size*.5,icon_size),false)
        _result_text(Layout.group_integer(int(loot[id])),Vector2(slot.get_center().x,slot.position.y+(r.row_h-15)*v.y),maxi(1,floori(18*fit)),slot.size.x-12)
    if items.is_empty():
        _result_text("Нет добытых блоков",Vector2(center,float(r.grid_y)+35*v.y),maxi(1,floori(18*fit)),max_width,Color("#b7b4af"))
    if r.pager:
        _result_pager(-1,safe)
        _result_pager(1,safe)
        _result_text("%d / %d"%[loot_page+1,loot_page_count()],Vector2(center,panel.position.y+(r.pager_y+r.pager_height*.5)*v.y),maxi(1,floori(18*fit)),80*fit)
    if not r.base_goal.is_empty():
        _draw_base_goal(r,fit)
    elif not r.progress.is_empty():
        _progress_goal(r,fit)
    elif r.has_goal:
        var goal:=result_goal_lines()
        _modal_rule(panel,panel.position.y+r.goal_y*v.y,fit)
        _result_text("Следующая цель",Vector2(center,panel.position.y+(r.goal_y+16)*v.y),maxi(1,floori(15*fit)),max_width,Color("#c5beb1"))
        _result_text(goal[0],Vector2(center,panel.position.y+(r.goal_y+43)*v.y),maxi(1,floori(19*fit)),max_width)
        if goal.size()>1:_result_text(goal[1],Vector2(center,panel.position.y+(r.goal_y+67)*v.y),maxi(1,floori(16*fit)),max_width)
    if r.pending:
        var note:Rect2=r.save_notice
        if note.has_area():
            _modal_rule(panel,note.position.y+2*v.y,fit)
            for i in r.save_notice_lines.size():
                _result_text(String(r.save_notice_lines[i]),Vector2(note.get_center().x,note.position.y+(17+i*22)*v.y),maxi(1,floori(17*fit)),note.size.x-8,Color("#efbaa8"))
        if r.retryable:_result_footer_button("retry",safe)
    else:
        _result_footer_button(String(r.guidance.get("primary","restart")),safe)
        for kind:String in r.secondary:
            _result_footer_button(kind,safe)
