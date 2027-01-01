extends RefCounted

const Defs:=preload("res://scripts/progression_defs.gd")
const Progression:=preload("res://scripts/progression.gd")
const Layout:=preload("res://scripts/run_layout.gd")
const PLINTH:=preload("res://assets/collection.png")
const PANORAMAS:=[preload("res://assets/background.png"),preload("res://assets/background_fire.png"),preload("res://assets/background_void.png"),preload("res://assets/background_temple.png")]
const WORLDS:=["ordinary","fire","void","temple"]
const TABS:=["Блоки","Достижения","Статистика","Испытания","Артефакты"]
const TAB_DURATION:=0.15
var tab_time:=TAB_DURATION
var tab_start:Array[float]=[]
var narrow_width:=84
const Artifacts:=preload("res://scripts/artifacts.gd")
const SHEET:=preload("res://assets/artifacts.png")
const REGIONS:=[Rect2(64,35,312,388),Rect2(445,80,360,337),Rect2(909,51,260,370),Rect2(48,472,354,324),Rect2(435,464,386,326),Rect2(874,448,338,358),Rect2(91,839,267,374),Rect2(426,838,398,364),Rect2(878,824,308,380)]
var item:=-1
const Challenges:=preload("res://scripts/challenges.gd")
var trial_page:=0
var trial_error:=""
var focus_trial:=""
const GREEN:=Color("#ceff46")
const GOLD:=Color("#ffce65")
const DIM:=Color("#c5c6cf")
const PAGE_SIZE:=12
const Badges:=preload("res://scripts/achievements.gd")
const ICONS:=preload("res://assets/badges.png")
const EXTRA_ICONS:=preload("res://assets/badges_extra.png")
const UPGRADE_ICON:=preload("res://assets/workshop_ui_glyphs/craft.png")
# Atlas order is independent of the order in which achievements are listed.
const ICON_IDS:=[
    "start","miner","explore","surface","ten",
    "trophy","upgrade","blast","digger","diamond",
    "prospector","master","deep","smith","boom",
    "fifty","rare","workshop","fire","lava",
    "haul","hundred","route","expert","void",
    "stone","float","arsenal","conquer",
    "collector","all","bedrock","palette",
    "crystals","lights","tears","souls",
    "plant","portal","triple","fireworks",
    "collector50","echo_craft","echo_max","endless280","restoration40",
    "adv_old_friends","adv_geologist","adv_balanced","adv_master_school","adv_crack","adv_iron","adv_nether","adv_pull","adv_tactics","adv_energies","adv_combo","adv_field","adv_roof","adv_clean","adv_same_tool"
]
# New badge identities are unique for progression/results; reuse only their
# approved existing atlas art, not the original achievement identities.
const BADGE_ICON_ALIASES:Dictionary={
    "collector50":"collector","echo_craft":"arsenal","echo_max":"all",
    "endless280":"deep","restoration40":"workshop",
    "adv_old_friends":"route",
    "adv_geologist":"expert",
    "adv_balanced":"upgrade",
    "adv_master_school":"master",
    "adv_crack":"stone",
    "adv_iron":"master",
    "adv_nether":"boom",
    "adv_pull":"rare",
    "adv_tactics":"arsenal",
    "adv_energies":"crystals",
    "adv_combo":"triple",
    "adv_field":"collector",
    "adv_roof":"workshop",
    "adv_clean":"conquer",
    "adv_same_tool":"arsenal"
}
const PICK_RECORD_ICONS:Dictionary={
    "wood":preload("res://assets/workshop_tool_glyphs/wood.png"),
    "stone":preload("res://assets/workshop_tool_glyphs/stone.png"),
    "copper":preload("res://assets/workshop_tool_glyphs/copper.png"),
    "iron":preload("res://assets/workshop_tool_glyphs/iron.png"),
    "gold":preload("res://assets/workshop_tool_glyphs/gold.png"),
    "diamond":preload("res://assets/workshop_tool_glyphs/diamond.png"),
    "netherite":preload("res://assets/workshop_tool_glyphs/netherite.png"),
    "fire":preload("res://assets/workshop_tool_glyphs/fire.png"),
    "void":preload("res://assets/workshop_tool_glyphs/void.png"),
    "legendary":preload("res://assets/workshop_tool_glyphs/legendary.png")
}
var stats_page:=0
var badge_page:=0
# Only a page actually painted by the native view can be acknowledged.
# Keep marks visible while that page is being viewed; commit on departure.
var _drawn_badge_page:=-1
var _drawn_unread:Array[String]=[]

func has_notifications(progression)->bool:
    var notices:Dictionary=progression.collection_notifications()
    return not notices.achievements.is_empty() or not notices.trials.is_empty()

func draw_notification_dot(f,point:Vector2,radius:float)->void:
    f.draw_circle(point,radius+2,Color("#120e09"),true,-1,true)
    f.draw_circle(point,radius,Color("#ffce65"),true,-1,true)
    f.draw_circle(point+Vector2(-1.5,-1.7),radius*.35,Color("#fff0b5"),true,-1,true)

func _leave_drawn_badges(progression)->void:
    if _drawn_badge_page==badge_page and not _drawn_unread.is_empty():
        # A failed write intentionally leaves the model's unread IDs intact.
        progression.mark_achievements_seen(_drawn_unread)
        profile=progression.snapshot()
    _drawn_badge_page=-1
    _drawn_unread.clear()

var opened:=false
var tab:=0
var world:=-1
var selected:=0
var page:=0
var profile:Dictionary
var catalog:Array=[]
var total:=0

func fit(safe:Rect2)->Transform2D:
    var ratio:=minf(safe.size.x/480,safe.size.y/1040)
    return Transform2D(0,Vector2.ONE*ratio,0,safe.get_center()-Vector2(240,520)*ratio)

func _open(game)->void:
    _clear_collection_glyphs()
    opened=true
    item=-1
    badge_page=0
    _drawn_badge_page=-1
    _drawn_unread.clear()
    stats_page=0
    focus_trial=""
    trial_page=0
    trial_error=""
    tab=0
    tab_time=TAB_DURATION
    world=-1
    profile=game.progression.snapshot()
    # Keep the four previews in art order, then use the real generation tables.
    catalog=[[13,0,7,6],[26,17,16,20],[23,25,24,34],[45,47,49,51]]
    var strata:=[Layout.ORDINARY,Layout.FIRE,Layout.VOID,Layout.TEMPLE]
    var unique:Dictionary={}
    for i in WORLDS.size():
        for band in strata[i]:
            for kind in band:
                if kind not in catalog[i] and Defs.is_collectible(game.TERRAIN_ART[kind]):
                    catalog[i].append(kind)
        for j in catalog[i].size():
            var id:String=game.TERRAIN_ART[catalog[i][j]]
            catalog[i][j]=id
            unique[id]=true
    total=unique.size()

func advance_tabs(delta:float)->bool:
    if not opened or tab_time>=TAB_DURATION:return false
    tab_time=minf(TAB_DURATION,tab_time+delta)
    return true

func _tab_weight(i:int)->float:
    var goal:=1.0 if i==tab else 0.0
    if tab_time>=TAB_DURATION:return goal
    return lerpf(tab_start[i],goal,smoothstep(0.0,TAB_DURATION,tab_time))

func _select_tab(index:int)->void:
    if index==tab:return
    var weights:Array[float]=[]
    for i in TABS.size():weights.append(_tab_weight(i))
    tab_start=weights
    tab_time=0.0
    tab=index

func _hits()->Dictionary:
    var hits:={"back":Rect2(0,0,94,94)}
    var left:=0
    var extra:=480-narrow_width*TABS.size()
    var weight:=0.0
    for i in TABS.size():
        weight+=_tab_weight(i)
        var right:=(i+1)*narrow_width+roundi(extra*weight)
        hits["tab"+str(i)]=Rect2(left,910,right-left,120)
        left=right
    if tab==1 and _next_unread_page()>=0:hits.unread=Rect2(161,816,158,94)
    if tab==4:
        for i in Artifacts.ITEMS.size():
            if item<0 or i/3==item/3:hits["artifact"+str(i)]=_artifact_slot(i)
    if tab==3:
        for i in 3:
            var id:String=Challenges.GOALS.keys()[trial_page*3+i]
            if Challenges.claimable(profile,id):hits["claim_"+id]=_claim_rect(i)
    if tab in [1,2,3]:
        hits.prev=Rect2(61,816,98,94)
        hits.next=Rect2(321,816,98,94)
    if tab!=0:return hits
    if world<0:
        for i in WORLDS.size():hits["world"+str(i)]=Rect2(12,155+188*i,456,181)
    else:
        for i in mini(PAGE_SIZE,catalog[world].size()-page*PAGE_SIZE):
            hits["item"+str(i)]=Rect2(16+112*(i%4),515+100*floori(i/4.0),112,100)
        if catalog[world].size()<=PAGE_SIZE:return hits
        hits.prev=Rect2(61,816,98,94)
        hits.next=Rect2(321,816,98,94)
    return hits

func target(point:Vector2,safe:Rect2)->String:
    var local:=fit(safe).affine_inverse()*point
    var hits:=_hits()
    for id in hits:
        if hits[id].has_point(local):return id
    return "blocked"

func _next_unread_page()->int:
    var unread:Dictionary=profile.get("unread_achievements",{})
    if unread.is_empty():return -1
    var badges:=achievements()
    for offset in range(1,badges.size()/5):
        var target_page:=wrapi(badge_page+offset,0,badges.size()/5)
        for i in 5:
            if unread.has(badges[target_page*5+i][4]):return target_page
    return -1

func action(game,id:String)->bool:
    if id=="main_collection":
        _open(game)
        return true
    if not opened or not _hits().has(id):return false
    if tab==1 and (id in ["back","prev","next","unread"] or (id.begins_with("tab") and id!="tab1")):
        _leave_drawn_badges(game.progression)
    trial_error=""
    focus_trial=""
    if id=="back":
        if tab==0 and world>=0:
            world=-1
            _clear_collection_glyphs()
        elif tab==4 and item>=0:item=-1
        else:
            opened=false
            _clear_collection_glyphs()
    elif id.begins_with("tab"):
        _clear_collection_glyphs()
        _select_tab(id.to_int())
        item=-1
        if tab==0:world=-1
    elif id.begins_with("artifact"):
        item=id.to_int()
    elif id.begins_with("world"):
        world=id.to_int()
        selected=0
        for i in catalog[world].size():
            if profile.collection.seen.has(catalog[world][i]):
                selected=i
                break
        page=floori(selected/float(PAGE_SIZE))
    elif id.begins_with("item"):
        selected=page*PAGE_SIZE+id.to_int()
    elif tab==3:
        if id.begins_with("claim_"):
            if not game.progression.claim_challenge(id.trim_prefix("claim_")):
                trial_error="Инвентарь заполнен" if game.progression.last_error=="Инвентарь заполнен" else "Не удалось получить награду"
            profile=game.progression.snapshot()
        else:
            trial_page=wrapi(trial_page+(1 if id=="next" else -1),0,Challenges.GOALS.size()/3)
    elif tab==1 and id=="unread":
        badge_page=_next_unread_page()
    elif tab==1:
        badge_page=wrapi(badge_page+(1 if id=="next" else -1),0,achievements().size()/5)
    elif tab==2:
        stats_page=wrapi(stats_page+(1 if id=="next" else -1),0,2)
    else:
        page=wrapi(page+(1 if id=="next" else -1),0,ceili(catalog[world].size()/float(PAGE_SIZE)))
        selected=page*PAGE_SIZE
    return true

func _text(f,label:String,x:float,y:float,fs:int,width:float,color:Color=Color("#ffedcb"))->void:
    var size:int=f._fitting_size(f.HEALTH_FONT,label,fs,width)
    var font:Font=f.HEALTH_FONT
    var pos:=Vector2(x-font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x/2,y+(font.get_ascent(size)-font.get_descent(size))/2)
    f.draw_string_outline(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,6,Color("#100d0e"))
    f._result_text(label,Vector2(x,y),size,width,color)

func _arrow(f,rect:Rect2,right:=false,large:=true)->void:
    f._paint_skin(f._gear_style,rect)
    var size:=Vector2(35,42) if rect.size.y>80 else Vector2(30,34)
    if rect.size.x==64:size=Vector2(26,27)
    if large:size=Vector2(42,48) if rect.size.y>80 else Vector2(36,40)
    var icon:=Rect2(rect.get_center()-size*.5,size)
    if right:icon.size.x*=-1
    f.draw_texture_rect(f.RESULT_ARROW,icon,false)

func _progress(f,found:int,count:int,y:int)->void:
    f._paint_skin(f._gear_style,Rect2(14,y-28,452,56))
    _text(f,"%d / %d"%[found,count],74,y,21,92)
    _text(f,"%d%%"%floori(100.0*found/count),419,y,21,65)
    f.metal_progress(Rect2(129,y-15,249,30),float(found)/count)

# A single large resource is retained only for the open detail card.
# All thumbnails, including unknown silhouettes and rewards, share Front's
# bounded UI texture cache instead of a duplicate set of loaded resources.
var _collection_large_id:=""
var _collection_large:Texture2D

func _clear_collection_glyphs()->void:
    _collection_large_id=""
    _collection_large=null

func _collection_block_glyph(f,id:String,side:float)->Texture2D:
    if side>=120:
        if _collection_large_id!=id or _collection_large==null:
            _collection_large_id=id
            _collection_large=load("res://assets/collection_glyphs/large/"+id+".png") as Texture2D
        return _collection_large
    return f.resource_glyph(id)

func _block(f,id:String,center:Vector2,side:float)->void:
    var known:bool=profile.collection.seen.has(id)
    var size:=Vector2.ONE*side
    var glyph:Texture2D=null
    if known and side>=120 and f.has_method("collection_hero_texture"):glyph=f.collection_hero_texture(id)
    if glyph==null:glyph=_collection_block_glyph(f,id if known else "stone",side)
    f.draw_texture_rect(glyph,Rect2(center-size/2,size),false,Color.WHITE if known else Color(.36,.37,.42))
    if not known:_text(f,"?",center.x,center.y+side*.06,int(side*.48),side,DIM)

func _slot(f,id:String,rect:Rect2,active:=false)->void:
    f._paint_skin(f._result_green_style if active else f._gear_style,rect)
    _block(f,id,rect.get_center(),minf(rect.size.x,rect.size.y)*.79)

func _overview(f,hits:Dictionary)->void:
    _progress(f,profile.collection.seen.size(),total,115)
    for i in WORLDS.size():
        var card:Rect2=hits["world"+str(i)]
        var y:=card.position.y
        f._paint_skin(f._result_panel_style,card)
        f.draw_texture_rect_region(PANORAMAS[i],Rect2(23,y+10,434,70),Rect2(0,331,1024,165) if i==3 else Rect2(0,160,852,138))
        var found:Array=[]
        var hidden:Array=[]
        for id in catalog[i]:
            if profile.collection.seen.has(id):found.append(id)
            else:hidden.append(id)
        f.draw_rect(Rect2(23,y+10,434,70),Color(0,0,0,.19))
        _text(f,Defs.WORLDS[WORLDS[i]].name,240,y+30,28,396)
        _text(f,"%d / %d"%[found.size(),catalog[i].size()],240,y+61,20,160)
        var preview:=found+hidden
        for j in 4:_slot(f,preview[j],Rect2(22+j*88,y+84,86,87))
        _arrow(f,Rect2(374,y+84,83,87),true)

func _details(f,hits:Dictionary)->void:
    var ids:Array=catalog[world]
    var id:String=ids[selected]
    var known:bool=profile.collection.seen.has(id)
    _block(f,id,Vector2(240,207),186)
    f._paint_skin(f._gear_style,Rect2(48,330,384,58))
    _text(f,Defs.NAMES[id] if known else "Неизвестный блок",240,359,27,350)
    if known:
        _text(f,"Прочность %d"%Layout.HP[f.game.TERRAIN_ART.find(id)],119,412,23,203)
        _text(f,"В запасе %d"%profile.resources[id],361,412,23,203)
    else:
        _text(f,"Разбей блок, чтобы открыть его",240,412,23,435)
    var found:=0
    for key in ids:
        if profile.collection.seen.has(key):found+=1
    _progress(f,found,ids.size(),470)
    for j in mini(PAGE_SIZE,ids.size()-page*PAGE_SIZE):
        var index:=page*PAGE_SIZE+j
        _slot(f,ids[index],hits["item"+str(j)].grow(-2),index==selected)
    if ids.size()<=PAGE_SIZE:
        if WORLDS[world]=="temple":
            if not profile.worlds.temple:
                _text(f,"Собери 9 артефактов,",240,779,23,426)
                _text(f,"чтобы открыть храм",240,816,23,426,GOLD)
            elif profile.collection.seen.has("rune"):
                _text(f,"Разбей руну киркой,",240,779,23,426,GOLD)
                _text(f,"чтобы разрушить до 4 блоков рядом",240,816,22,434)
        return
    _arrow(f,hits.prev.grow(-4))
    _arrow(f,hits.next.grow(-4),true)
    _text(f,"%d / %d"%[page+1,ceili(ids.size()/float(PAGE_SIZE))],240,866,28,140)

func badge_icon_id(id:String)->String:return String(BADGE_ICON_ALIASES.get(id,id))

func _icon(f,id:String,center:Vector2,side:float)->void:
    if id=="tnt":
        f.draw_texture_rect(f.resource_glyph("tnt"),Rect2(center-Vector2.ONE*side*.5,Vector2.ONE*side),false)
        return
    # The upgrade action belongs to the workbench, not the repair anvil.
    if id=="upgrade":
        var workbench_size:=Vector2(UPGRADE_ICON.get_size())
        var icon_size:=workbench_size*(side/maxf(workbench_size.x,workbench_size.y))
        f.draw_texture_rect(UPGRADE_ICON,Rect2(center-icon_size*.5,icon_size),false)
        return
    id=badge_icon_id(id)
    var index:=ICON_IDS.find(id)
    if index<0:return
    var extra:=index>=25
    var atlas:Texture2D=EXTRA_ICONS if extra else ICONS
    var cols:=4 if extra else 5
    if extra:index-=25
    var cell:=atlas.get_width()/float(cols)
    var source:=Rect2(Vector2(index%cols,floori(index/float(cols)))*cell,Vector2.ONE*cell)
    # A few silhouettes extend beyond the evenly spaced grid.
    if id=="trophy":source=Rect2(10,267,240,240)
    elif id=="prospector":source=Rect2(0,512,271,242)
    elif id=="master":source=Rect2(277,511,210,247)
    elif id=="smith":source=Rect2(756,511,228,237)
    elif id=="boom":source=Rect2(990,510,260,243)
    elif id=="fifty":source=Rect2(0,758,258,237)
    elif id=="workshop":source=Rect2(493,759,253,239)
    elif id=="route":source=Rect2(482,1006,264,243)
    elif id=="expert":source=Rect2(747,1005,244,241)
    elif id=="void":source=Rect2(997,1005,250,242)
    elif id=="collector":source=Rect2(4,330,322,275)
    elif id=="all":source=Rect2(333,315,280,300)
    var size:=source.size*(side/maxf(source.size.x,source.size.y))
    f.draw_texture_rect_region(atlas,Rect2(center-size*.5,size),source)

func _caption(f,label:String,x:float,y:float,width:float,fs:int,tint:Color)->void:
    var font:Font=f.HEALTH_FONT
    var size:int=f._fitting_size(font,label,fs,width)
    var pos:=Vector2(x,y+(font.get_ascent(size)-font.get_descent(size))*.5)
    f.draw_string_outline(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,4,Color("#100d0e"))
    f.draw_string(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,size,tint)

func _lines(font:Font,label:String,width:float)->Array[String]:
    if font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x<=width:return [label]
    var best:=INF
    var split:=0
    for i in label.length():
        if label[i]!=" ":continue
        # Keep units, thousands groups and short prepositions with their words.
        if label.substr(i+1,3)=="000" or label.substr(i+1,2)=="м ":continue
        if label.ends_with(" м") and i==label.length()-2:continue
        if label.left(i).rsplit(" ",true,1)[-1] in ["в","и","на"]:continue
        var left:=font.get_string_size(label.left(i),HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
        var right:=font.get_string_size(label.substr(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
        if maxf(left,right)<best:
            best=maxf(left,right)
            split=i
    if split==0:return [label]
    return [label.left(split),label.substr(split+1)]

func achievements()->Array:return Badges.list(profile)

# Keep the same secret reveal gates as the Workshop. Old secret badges
# still conceal their requirements until earned.
func _legendary_visible()->bool:
    if bool(profile.get("tools",{}).get("legendary",{}).get("owned",false)):return true
    var rank:Dictionary=profile.get("tools",{}).get("void",{})
    var artifacts:Dictionary=profile.get("collection",{}).get("artifacts",{})
    return bool(profile.get("worlds",{}).get("temple",false)) and Artifacts.complete(artifacts) and bool(rank.get("owned",false)) and int(rank.get("durability_rank",0))==Progression.MAX_RANK and int(rank.get("efficiency_rank",0))==Progression.MAX_RANK and int(rank.get("mastery_rank",0))==Progression.MAX_RANK

func badge_is_secret(b:Array)->bool:
    return b[2]<b[3] and (b.size()>5 or (b[4] in ["echo_craft","echo_max"] and not _legendary_visible()))

func _badges(f,unread:Array=[])->void:
    var hits:=_hits()
    var shown:Array[String]=[]
    var badges:=achievements()
    _progress(f,Badges.earned(profile),badges.size(),115)
    for i in 5:
        var b:Array=badges[badge_page*5+i]
        var done:bool=b[2]>=b[3]
        var secret:=badge_is_secret(b)
        var y:=217+i*133
        f._paint_skin(f._gear_style,Rect2(14,y-61,452,122))
        if secret:_text(f,"?",73,y,46,74,DIM)
        else:_icon(f,b[4],Vector2(73,y),94)
        var progress:="" if done or secret else "%d/%d"%[b[2],b[3]]
        var reserved:=clampf(f.HEALTH_FONT.get_string_size(progress,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+10,52,117)
        var width:=323.0-reserved
        var lines:=_lines(f.HEALTH_FONT,"Открой в игре" if secret else b[1],width)
        if not secret and b[4]=="adv_same_tool":
            lines=["Одна кирка: по 80 м и 50","прямых блоков в Верхнем,","Огненном мире и Пустоте"]
        var tall:=lines.size()>2
        var top:=y-38 if tall else (y-27 if lines.size()>1 else y-18)
        _caption(f,"Секретное" if secret else b[0],124,top,width,26,GOLD if not secret else f.CREAM)
        for j in lines.size():_caption(f,lines[j],124,top+30+19*j if tall else top+34+27*j,width,18 if tall else 22,Color("#fff3df"))
        if done:
            f.draw_polyline(PackedVector2Array([Vector2(408,y),Vector2(418,y+10),Vector2(440,y-13)]),GREEN,7,true)
            if not secret and String(b[4]) in unread:
                draw_notification_dot(f,Vector2(442,176+i*133),6.5)
                shown.append(String(b[4]))
        elif not secret:_text(f,progress,449-reserved*.5,y,19,reserved-6,f.CREAM)
    _drawn_badge_page=badge_page
    _drawn_unread=shown
    _arrow(f,hits.prev.grow(-8))
    _arrow(f,hits.next.grow(-8),true)
    var jump:=hits.has("unread")
    _text(f,"%d / %d"%[badge_page+1,badges.size()/5],240,849 if jump else 866,26,135)
    if jump:_text(f,"К новым ›",240,883,21,148,GOLD)

func _endless_record()->String:
    return "%d м"%profile.best_depth.endless if profile.tools.legendary.owned else "—"

# The second Statistics page uses permanent start-tool best depth only.
# Unknown, unowned and legacy-unrecorded values stay an honest dash.
func pick_record_rows()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    var records:Dictionary=profile.get("tool_records",{})
    var reveal:=_legendary_visible()
    for id:String in Defs.TOOLS:
        var hidden:=id=="legendary" and not reveal
        var depth:=int(records.get(id,0))
        var known:=not hidden and bool(profile.tools[id].owned) and depth>0
        rows.append({"id":id,"name":"Неизвестная кирка" if hidden else String(Defs.TOOLS[id].name),
            "value":"%d м"%depth if known else "—","texture":null if hidden else PICK_RECORD_ICONS[id]})
    return rows

func _stats(f)->void:
    var hits:=_hits()
    if stats_page==0:
        var c:Dictionary=profile.collection
        var rows:=[[ "Забегов завершено",profile.last_run_id],["Блоков найдено","%d / %d"%[c.seen.size(),total]],["Пройдено","%d м"%c.depth],["Разрушено блоков",c.blocks],["Взорвано TNT",c.tnt]]
        for i in WORLDS.size():rows.append([Defs.WORLDS[WORLDS[i]].name,"%d м"%profile.best_depth[WORLDS[i]]])
        rows.append([Defs.WORLDS.endless.name,_endless_record()])
        for i in rows.size():
            var y:=128+i*64+(36 if i>=2 else 0)+(36 if i>=5 else 0)
            f._paint_skin(f._gear_style,Rect2(14,y-29,452,58))
            _text(f,rows[i][0],157,y,21,253)
            _text(f,str(rows[i][1]),371,y,22,148,GOLD)
        _text(f,"С обновления" if c.legacy_runs else "За все забеги",240,240,23,420,DIM)
        _text(f,"Рекорды глубины",240,468,23,420,DIM)
    else:
        _text(f,"Рекорды кирок",240,116,24,435,DIM)
        var rows:=pick_record_rows()
        for i in rows.size():
            var row:Dictionary=rows[i]
            var y:=177+i*67
            f._paint_skin(f._gear_style,Rect2(14,y-30,452,60))
            var tex:Texture2D=row.texture
            if tex:
                var size:=tex.get_size()*42.0/maxf(tex.get_width(),tex.get_height())
                f.draw_texture_rect(tex,Rect2(Vector2(49,y)-size*.5,size),false)
            else:_text(f,"?",49,y,31,42,DIM)
            _caption(f,row.name,84,y,265,23,f.CREAM)
            _text(f,row.value,389,y,23,126,GOLD)
    _arrow(f,hits.prev.grow(-8))
    _arrow(f,hits.next.grow(-8),true)
    _text(f,"%d / 2"%[stats_page+1],240,866,26,135)

func _claim_rect(i:int)->Rect2:
    return Rect2(278,278+222*i,172,94)

func _challenges(f,hits:Dictionary)->void:
    _text(f,"Выполнено %d из %d"%[Challenges.completed_count(profile),Challenges.GOALS.size()],240,98,24,430,GOLD)
    _text(f,"Лучший результат за один забег" if trial_error.is_empty() else trial_error,240,132,19,438)
    for i in 3:
        var id:String=Challenges.GOALS.keys()[trial_page*3+i]
        var a:Dictionary=Challenges.GOALS[id]
        var best:=mini(Challenges.progress(profile,id),a.goal)
        var y:=161+222*i
        f._paint_skin(f._result_panel_style,Rect2(14,y,452,211))
        if id==focus_trial:f.draw_rect(Rect2(19,y+5,442,201),GOLD,false,3)
        _icon(f,a.icon,Vector2(74,y+58),80 if a.icon=="tnt" else 87)
        var records:Dictionary=profile.collection.challenges.records
        var lines:Array=a.get("lines",[a.task])
        if id=="guardian":
            lines=["Руны в Храме: %d/%d"%[records.runes,Challenges.RUNES],"Кристаллы прилива: %d/%d"%[records.crystals,Challenges.CRYSTALS]]
        elif id=="sturdy":lines=["Достигни %d м"%a.goal,"с прочностью от 25%"]
        elif id=="mine":lines=["Добудь %d видов ресурсов"%a.goal,"одним взрывом TNT"]
        elif id=="master":lines=["Собери %d видов ресурсов"%a.goal,"по %d ед. каждого"%Challenges.BATCH]
        if Challenges.OLD_GOALS.has(id) and records.legacy_blocks>=Challenges.OLD_GOALS[id]:
            lines=["Зачтено до обновления"]
        _caption(f,a.title,131,y+23 if lines.size()==3 else (y+27 if lines.size()>1 else y+39),305,25 if lines.size()==3 else 28,GOLD)
        for j in lines.size():
            _caption(f,lines[j],131,y+48+j*19 if lines.size()==3 else (y+58+j*25 if lines.size()>1 else y+76),305,18 if lines.size()==3 else (21 if lines.size()>1 else 23),f.CREAM)
        f.metal_progress(Rect2(39,y+106,226 if best==a.goal else 287,29),float(best)/a.goal)
        if best<a.goal:_text(f,"%d/%d"%[best,a.goal],387,y+120,23,110,f.CREAM)
        _caption(f,"Награда",40,y+167,110,21,DIM)
        f.draw_texture_rect(f.resource_glyph(a.reward),Rect2(151,y+144,46,46),false)
        _caption(f,"×"+str(a.amount),201,y+167,68,22,GOLD)
        if hits.has("claim_"+id):
            f._paint_skin(f._result_green_style,_claim_rect(i).grow_individual(-2,-4,-4,-9))
            _text(f,"Забрать",362,y+167,23,140)
        elif Challenges.available(profile,id):
            _text(f,"Нет места",362,y+149,21,155,GOLD)
            _text(f,"Освободи "+str(Challenges.missing_space(profile,id)),362,y+179,18,151)
        elif profile.collection.challenges.claimed.has(id):
            _text(f,"Получено",362,y+167,22,150,GREEN)
    _arrow(f,hits.prev.grow(-8))
    _arrow(f,hits.next.grow(-8),true)
    _text(f,"%d / %d"%[trial_page+1,Challenges.GOALS.size()/3],240,866,26,135)

func _artifact_slot(i:int)->Rect2:
    if item>=0:return Rect2(24+i%3*146,702,140,130)
    return Rect2(27+i%3*143,236+214*(i/3),139,117)

func artifact_icon(f,i:int,pt:Vector2,side:float,known:=true)->void:
    var src:Rect2=REGIONS[i]
    var size:=src.size*side/maxf(src.size.x,src.size.y)
    f.draw_texture_rect_region(SHEET,Rect2(pt-size/2,size),src,Color.WHITE if known else Color(.18,.19,.23))
    if not known:_text(f,"?",pt.x,pt.y+4,int(side*.47),side,DIM)

func _artifacts(f)->void:
    var records:Dictionary=profile.collection.artifacts
    var ids:=Artifacts.ITEMS.keys()
    if item<0:
        _progress(f,Artifacts.count(records),ids.size(),119)
        for i in 3:
            var y:=161+214*i
            f._paint_skin(f._result_panel_style,Rect2(14,y,452,205))
            f.draw_texture_rect_region(PANORAMAS[i],Rect2(24,y+10,432,60),Rect2(0,162,852,119))
            f.draw_rect(Rect2(24,y+10,432,60),Color(0,0,0,.35))
            _caption(f,Defs.WORLDS[WORLDS[i]].name,43,y+39,300,28,f.CREAM)
            _text(f,"%d / 3"%Artifacts.count(records,WORLDS[i]),394,y+39,24,90,GOLD)
        if Artifacts.complete(records):
            _text(f,"Все артефакты собраны!",240,835,24,440,GREEN)
            _text(f,"Затерянный храм открыт",240,868,24,440,GOLD)
        else:
            _text(f,"Собери все 9 артефактов,",240,835,24,440)
            _text(f,"чтобы открыть тайный мир",240,868,24,440,GOLD)
    else:
        var id:String=ids[item]
        var a:Dictionary=Artifacts.ITEMS[id]
        var found:=Artifacts.found(records,id)
        artifact_icon(f,item,Vector2(240,207),205,found)
        f._paint_skin(f._gear_style,Rect2(23,331,434,66))
        _text(f,a.name if found else "Неизвестный артефакт",240,364,29,400,GOLD)
        _text(f,Defs.WORLDS[a.world].name,240,432,26,420)
        f._paint_skin(f._result_panel_style,Rect2(14,474,452,205))
        _text(f,"Глубина находки   %d м"%records[id].depth if found else "Где искать",240,517,25,405,GREEN if found else GOLD)
        f.draw_rect(Rect2(49,550,382,3),Color("#706764"))
        _text(f,a.lore[0] if found else a.hint,240,592,24,410)
        _text(f,a.lore[1] if found else "на глубине от %d м."%a.min,240,627,24,410)
        _text(f,"Найдено в этом мире   %d / 3"%Artifacts.count(records,a.world),240,869,22,430,DIM)
    for i in ids.size():
        if item>=0 and i/3!=item/3:continue
        var slot:=_artifact_slot(i)
        f._paint_skin(f._result_green_style if i==item else f._gear_style,slot)
        artifact_icon(f,i,slot.get_center(),101 if item>=0 else 92,Artifacts.found(records,ids[i]))

func fit_tabs(safe:Rect2,min_hit:float)->void:
    var scale_factor:=fit(safe).get_scale().x
    narrow_width=clampi(ceili(min_hit/maxf(scale_factor,0.001)),84,96)

func draw(f)->void:
    if tab!=0 or world<0:_clear_collection_glyphs()
    fit_tabs(f.game.mobile.safe_area,f.game.mobile.min_hit)
    var hits:=_hits()
    var notices:Dictionary=f.game.progression.collection_notifications()
    f.draw_rect(Rect2(-480,-1040,1440,3120),Color("#0c0d12"))
    var details:=tab==0 and world>=0
    var h:=455 if details else (215 if tab==3 else 160)
    if tab==4:h=455 if item>=0 else 175
    f.draw_texture_rect_region(PLINTH,Rect2(0,0,480,h),Rect2(0,0,PLINTH.get_width(),PLINTH.get_height()*h/455.0))
    for j in 32:f.draw_rect(Rect2(0,h-96+j*3,480,3),Color(.047,.051,.071,(j+1)/32.0))
    for j in 20:f.draw_rect(Rect2(0,j*6,480,6),Color(0,0,0,.54*(20-j)/20.0))
    _arrow(f,hits.back.grow(-13),false,false)
    _text(f,TABS[tab] if tab>0 else "Коллекция",268,43,43,350)
    if details:_details(f,hits)
    elif tab==0:_overview(f,hits)
    elif tab==1:_badges(f,notices.achievements)
    elif tab==3:_challenges(f,hits)
    elif tab==4:_artifacts(f)
    else:_stats(f)
    for i in TABS.size():
        var r:Rect2=hits["tab"+str(i)].grow_individual(-2,-9,-2,-7)
        f._paint_skin(f._result_green_style if i==tab else f._gear_style,r)
        var x:=r.get_center().x
        var y:=971-roundi(18*_tab_weight(i))
        if i==0:f.draw_texture_rect(_collection_block_glyph(f,"grass",54),Rect2(x-27,y-27,54,54),false)
        elif i==1:_icon(f,"trophy",Vector2(x,y),57)
        elif i==3:_icon(f,"route",Vector2(x,y),59)
        elif i==4:artifact_icon(f,0,Vector2(x,y),52)
        else:
            for j in 3:
                f.draw_rect(Rect2(x-22+j*17,y+6-j*12,12,16+j*12),DIM)
        if i==tab and _tab_weight(i)>=0.75:_text(f,TABS[i],x,996,18,r.size.x-14)
        if (i==1 and not notices.achievements.is_empty()) or (i==3 and not notices.trials.is_empty()):
            draw_notification_dot(f,Vector2(r.end.x-11,r.position.y+13),6.5)
