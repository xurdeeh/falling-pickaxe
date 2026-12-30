extends RefCounted
## Pure presentation for the optional Android updater. The backend owns all
## checking/downloading/verifying/installing and emits changed; this helper
## never opens a URL, writes a file or mutates a backend/profile.
const LOGICAL:=Rect2(0,0,480,1040)
const FONT=preload("res://assets/DejaVuSans-Bold.ttf")
const PANEL_TEXTURE=preload("res://assets/workshop_r20/skins/panel.png")
const GREEN_TEXTURE=preload("res://assets/workshop_r21/upgrade_enabled.png")
const NEUTRAL_TEXTURE=preload("res://assets/workshop_r20/skins/nav_inactive.png")
const CREAM:=Color("#fbe8c1")
const GOLD:=Color("#ffce64")
const MUTED:=Color("#c5beb1")
const NOTE_WIDTH:=352.0
const NOTE_FONT:=19
const NOTE_MIN_FONT:=18
const MAX_NOTES:=4
const MAX_NOTE_INPUT:=4096
const BLOCKED:="update_blocked"
var _panel_style:StyleBoxTexture
var _green_style:StyleBoxTexture
var _neutral_style:StyleBoxTexture
var _markdown_prefix:=RegEx.new()
var _markdown_link:=RegEx.new()
var _markup:=RegEx.new()
var _raw_url:=RegEx.new()
var _separator:=RegEx.new()
var _space:=RegEx.new()
var _notes_source:=""
var _notes_cache:Array[String]=[]

func _init()->void:
    _panel_style=_skin(PANEL_TEXTURE,28)
    _green_style=_skin(GREEN_TEXTURE,24)
    _neutral_style=_skin(NEUTRAL_TEXTURE,26)
    _markdown_prefix.compile("^\\s*(?:(?:#{1,6}|[-*+]|\\d+[.)]|>)\\s+)+")
    _markdown_link.compile("!?\\[([^\\]]{0,180})\\]\\([^\\)]{0,512}\\)")
    _markup.compile("<[^>]{0,256}>")
    _raw_url.compile("(?i)https?://\\S+")
    _separator.compile("^[-_*=]{3,}$")
    _space.compile(" +")

func _skin(texture:Texture2D,margin:int)->StyleBoxTexture:
    var style:=StyleBoxTexture.new()
    style.texture=texture
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        style.set_texture_margin(side,margin)
    style.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    style.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    return style

# Initial network/check errors are represented by idle by the backend.
# Only an explicitly attempted download/install reaches error.
func visible(state:String)->bool:
    return state in ["available","downloading","verifying","ready","permission","installing","error"]

func _safe(area:Rect2)->Rect2:
    return area if area.has_area() else LOGICAL

func _plain(value:String,limit:int,allow_newline:bool=false)->String:
    var out:=""
    var raw:=value.left(limit).replace("\r\n","\n").replace("\r","\n")
    for i in raw.length():
        var code:=raw.unicode_at(i)
        if code==10:
            out+="\n" if allow_newline else " "
        elif code==9:
            out+=" "
        elif code<32 or (code>=127 and code<=159) or code in [0x061c,0x200b,0x200e,0x200f,0x2028,0x2029,0x202a,0x202b,0x202c,0x202d,0x202e,0x2060,0x2066,0x2067,0x2068,0x2069,0xfeff]:
            continue
        else:
            out+=raw[i]
    return out

func _width(text:String,fs:int)->float:
    return FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x

func _ellipsize(value:String,width:float,fs:int,forced:bool=false)->String:
    if not forced and _width(value,fs)<=width:return value
    var line:=value.trim_suffix("…").strip_edges()
    # Binary search avoids repeatedly shaping a long malformed release note.
    var lo:=0
    var hi:=line.length()
    while lo<hi:
        var mid:=ceili(float(lo+hi)*.5)
        if _width(line.left(mid).strip_edges()+"…",fs)<=width:lo=mid
        else:hi=mid-1
    return line.left(lo).strip_edges()+"…"

func note_lines(notes:String)->Array[String]:
    # The snapshot is backend-owned; sanitisation is bounded and cached.
    var raw:=notes.left(MAX_NOTE_INPUT)
    var cache_key:=raw+"\n"+str(notes.length()>MAX_NOTE_INPUT)
    if cache_key==_notes_source and not _notes_cache.is_empty():return _notes_cache.duplicate()
    var result:Array[String]=[]
    var clipped:=notes.length()>MAX_NOTE_INPUT
    for source in _plain(raw,MAX_NOTE_INPUT,true).split("\n",false):
        var line:=_markdown_prefix.sub(String(source).strip_edges(),"",false)
        if line.begins_with("```"):continue
        line=_markdown_link.sub(line,"$1",true)
        line=_markup.sub(line,"",true)
        if _separator.search(line)!=null:continue
        line=_raw_url.sub(line,"",true)
        for marker in ["**","__","~~","*","_","`"]:line=line.replace(marker,"")
        line=_space.sub(line," ",true).strip_edges()
        if line.is_empty():continue
        if result.size()>=MAX_NOTES:
            clipped=true
            break
        result.append(_ellipsize(line,NOTE_WIDTH,NOTE_MIN_FONT))
    if result.is_empty():result.append("Изменения не указаны")
    if clipped:result[result.size()-1]=_ellipsize(result.back(),NOTE_WIDTH,NOTE_MIN_FONT,true)
    _notes_source=cache_key
    _notes_cache=result.duplicate()
    return result

func _version(value:String)->String:
    var clean:=_plain(value,48).strip_edges()
    if clean.begins_with("v") and clean.length()>1 and clean[1].is_valid_int():
        clean=clean.substr(1)
    return "Версия не указана" if clean.is_empty() else "Версия "+clean

func _error_content(reason:String)->Dictionary:
    match reason:
        "network":return {"body":["Не удалось скачать файл.","Проверьте соединение."],"retry":true}
        "integrity":return {"body":["Файл не прошёл проверку.","Попробуйте скачать снова."],"retry":true}
        "storage":return {"body":["Не хватает места на устройстве.","Освободите память и повторите."],"retry":true}
        "incompatible":return {"body":["Версия не подходит устройству.","Остаётся текущая версия."],"retry":false}
        "install":return {"body":["Не удалось начать установку.","Попробуйте снова."],"retry":true}
    return {"body":["Обновление не завершено.","Остаётся текущая версия."],"retry":false}

func _part(p:Rect2,fit:float,local:Rect2)->Rect2:
    return Rect2(p.position+local.position*fit,local.size*fit)

func _button(p:Rect2,fit:float,local:Rect2,caption:String,action:String,primary:bool,fs:int=23)->Dictionary:
    var visual:=_part(p,fit,local)
    # Touch can extend around the visual border without changing approved art.
    # A two-button row has disjoint x ranges; only its vertical hit size grows.
    var margin:=maxf(0.0,(maxf(48.0,72.0*fit)-visual.size.y)*.5)
    var hit:=visual.grow_individual(0,margin,0,margin).intersection(p)
    return {"visual":visual,"hit":hit,"caption":caption,"action":action,"primary":primary,"font":fs}

func _paired(p:Rect2,fit:float,offset:float,height:float,caption:String,action:String)->Array[Dictionary]:
    return [_button(p,fit,Rect2(25,offset,181,height),"Позже","update_dismiss",false),
        _button(p,fit,Rect2(218,offset,181,height),caption,action,true)]

func _single(p:Rect2,fit:float,offset:float,caption:String,action:String)->Array[Dictionary]:
    return [_button(p,fit,Rect2(112,offset,200,53),caption,action,false)]

func layout(area:Rect2,snapshot:Dictionary)->Dictionary:
    var state:=String(snapshot.get("state",""))
    if not visible(state):return {}
    var safe:=_safe(area)
    var notes:Array[String]=[]
    if state=="available":notes=note_lines(String(snapshot.get("notes","")))
    var height:=330.0+37.0*maxi(0,notes.size()-3) if state=="available" else (188.0 if state=="installing" else 236.0)
    var pad:=minf(8.0,minf(safe.size.x,safe.size.y)*.15)
    var room:=safe.grow(-pad)
    var fit:=minf(1.0,minf(room.size.x/424.0,room.size.y/height))
    var size:=Vector2(424,height)*fit
    var p:=Rect2(safe.get_center()-size*.5,size)
    var r:Dictionary={"panel":p,"fit":fit,"state":state,"version":_version(String(snapshot.get("version",""))),"title":"","body":[],"buttons":[],"notes":notes}
    match state:
        "available":
            r.title="Доступно обновление"
            r.buttons=_paired(p,fit,height-78,57,"Обновить","update_download")
        "downloading":
            r.title="Скачивание обновления"
            var expected:=int(snapshot.get("size_bytes",0))
            var received:=maxi(0,int(snapshot.get("received_bytes",0)))
            var ratio:=clampf(float(received)/float(expected),0,1) if expected>0 else 0.0
            r.progress=_part(p,fit,Rect2(28,110,307,28))
            r.ratio=ratio
            r.percent="%d%%"%floori(ratio*100.0) if expected>0 else "—"
            r.buttons=_single(p,fit,164,"Отмена","update_cancel")
        "verifying":
            r.title="Проверка обновления"
            r.body=["Проверка целостности файла…"]
            r.buttons=_single(p,fit,164,"Отмена","update_cancel")
        "ready":
            r.title="Обновление готово"
            r.body=["Файл проверен.","Продолжите установку в Android."]
            r.buttons=_paired(p,fit,164,53,"Установить","update_install")
        "permission":
            r.title="Разрешение на установку"
            r.body=["Android откроет настройки.","Затем установите обновление."]
            r.buttons=_paired(p,fit,164,53,"Разрешить","update_permission")
        "installing":
            r.title="Установка обновления"
            r.body=["Продолжите в системном окне.","Текущая версия пока не изменена."]
        "error":
            r.title="Не удалось обновиться"
            var error:=_error_content(String(snapshot.get("reason","")))
            r.body=error.body
            r.buttons=_paired(p,fit,164,53,"Повторить","update_download") if error.retry else _single(p,fit,164,"Позже","update_dismiss")
    return r

## An empty result means the normal screen owns the input. Every other
## point, including outside the safe area, is consumed by a visible modal.
func target(safe:Rect2,point:Vector2,snapshot:Dictionary)->String:
    if not visible(String(snapshot.get("state",""))):return ""
    for button in layout(safe,snapshot).buttons:
        if button.hit.has_point(point):return String(button.action)
    return BLOCKED

func back_action(snapshot:Dictionary)->String:
    match String(snapshot.get("state","")):
        "available","ready","permission","error":return "update_dismiss"
        "downloading","verifying":return "update_cancel"
        "installing":return BLOCKED
    return ""

func _paint(c:CanvasItem,style:StyleBoxTexture,r:Rect2,fit:float)->void:
    if not r.has_area():return
    c.draw_set_transform_matrix(Transform2D(0,Vector2.ONE*.5*fit,0,r.position))
    c.draw_style_box(style,Rect2(Vector2.ZERO,r.size*2.0/fit))
    c.draw_set_transform_matrix(Transform2D.IDENTITY)

func _text(c:CanvasItem,s:String,at:Vector2,fs:int,limit:float,tint:Color=CREAM,left:bool=false)->void:
    var width:=_width(s,fs)
    while width>limit and fs>1:
        fs-=1
        width=_width(s,fs)
    var pos:=at+Vector2(0.0 if left else -width*.5,(FONT.get_ascent(fs)-FONT.get_descent(fs))*.5)
    c.draw_string(FONT,pos+Vector2(0,1),s,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color(0,0,0,.7))
    c.draw_string(FONT,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,tint)

func _fs(base:int,fit:float)->int:
    return maxi(1,floori(base*fit))

func _cut(c:CanvasItem,r:Rect2,corner:float,ink:Color)->void:
    if not r.has_area():return
    if minf(r.size.x,r.size.y)<=2*corner+.001:
        c.draw_rect(r,ink)
        return
    var a:=r.position
    var b:=r.end
    c.draw_colored_polygon(PackedVector2Array([Vector2(a.x+corner,a.y),Vector2(b.x-corner,a.y),Vector2(b.x,a.y+corner),Vector2(b.x,b.y-corner),Vector2(b.x-corner,b.y),Vector2(a.x+corner,b.y),Vector2(a.x,b.y-corner),Vector2(a.x,a.y+corner)]),ink)

func _progress(c:CanvasItem,r:Rect2,ratio:float)->void:
    var k:=r.size.y/28.0
    _cut(c,r,6*k,Color("#100d0b"))
    _cut(c,r.grow(-k),6*k,Color("#c6baa9"))
    _cut(c,r.grow(-k).grow_individual(0,-2*k,0,0),5*k,Color("#63574d"))
    _cut(c,r.grow(-3*k),4*k,Color("#080808"))
    var bed:=r.grow(-5*k)
    _cut(c,bed,3*k,Color("#292a2b"))
    var fill:=bed
    fill.size.x*=clampf(ratio,0,1)
    if fill.size.x>0:
        _cut(c,fill,3*k,Color("#608b04"))
        _cut(c,Rect2(fill.position,Vector2(fill.size.x,8*k)),3*k,Color("#8cb90c"))
        if fill.size.x>5*k:
            c.draw_rect(Rect2(fill.position+Vector2(2*k,0),Vector2(fill.size.x-4*k,2*k)),Color("#d2eb49"))
    for j in range(1,10):
        c.draw_rect(Rect2(bed.position+Vector2(bed.size.x*j/10.0-k,0),Vector2(2*k,bed.size.y)),Color("#100f0e"))

func draw(front:CanvasItem,safe:Rect2,snapshot:Dictionary)->void:
    var r:=layout(safe,snapshot)
    if r.is_empty():return
    var p:Rect2=r.panel
    var fit:float=r.fit
    var x:=p.get_center().x
    var y:=p.position.y
    front.draw_set_transform_matrix(Transform2D.IDENTITY)
    var dim:=front.get_viewport_rect().merge(_safe(safe))
    front.draw_rect(dim,Color8(6,9,12,95))
    _paint(front,_panel_style,p,fit)
    var available:bool=r.state=="available"
    _text(front,String(r.title),Vector2(x,y+38*fit),_fs(28 if available else 26,fit),p.size.x-40*fit)
    _text(front,String(r.version),Vector2(x,y+(79 if available else 78)*fit),_fs(23 if available else 19,fit),p.size.x-40*fit,GOLD if available else MUTED)
    if available:
        front.draw_line(p.position+Vector2(26,104)*fit,Vector2(p.end.x-26*fit,y+104*fit),Color("#544c44"),1.2*fit)
        for i in r.notes.size():
            var line_y:float=y+(134+i*37)*fit
            front.draw_rect(Rect2(Vector2(p.position.x+29*fit,line_y-3*fit),Vector2.ONE*6*fit),Color("#d6b876"))
            _text(front,String(r.notes[i]),Vector2(p.position.x+45*fit,line_y),_fs(NOTE_FONT,fit),p.size.x-72*fit,CREAM,true)
    elif r.state=="downloading":
        _progress(front,r.progress,float(r.ratio))
        _text(front,String(r.percent),Vector2(p.end.x-55*fit,y+124*fit),_fs(24,fit),82*fit,GOLD)
    else:
        for i in r.body.size():
            var line_y:float=y+(124 if r.body.size()==1 else 112+i*24)*fit
            _text(front,String(r.body[i]),Vector2(x,line_y),_fs(17,fit),p.size.x-48*fit,MUTED)
    for button in r.buttons:
        var visual:Rect2=button.visual
        _paint(front,_green_style if button.primary else _neutral_style,visual,fit)
        _text(front,String(button.caption),visual.get_center(),_fs(int(button.font),fit),visual.size.x-22*fit)
    front.draw_set_transform_matrix(Transform2D.IDENTITY)
