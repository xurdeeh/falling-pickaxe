extends RefCounted
## Native base screen. All mutations are delegated to Progression's atomic
## API. One local hit table is used for painting and input; an exchange
## review is a separate exclusive layer with frozen debit/credit intent.
const Scene:=preload("res://scripts/base_scene.gd")
const Defs:=preload("res://scripts/base_defs.gd")
const Layout:=preload("res://scripts/mobile_layout.gd")
const ExchangeCollection:=preload("res://scripts/collection.gd")
const DESIGN:=Vector2(440,1008)
const ART:=Rect2(8,132,424,424.0*514.0/470.0)
const PANEL:=Rect2(8,608,424,392)
const CREAM:=Color("#fbe8c1")
const GOLD:=Color("#ffce64")
const MUTED:=Color("#b8c2c2")
const GREEN:=Color("#b3e779")
const WARN:=Color("#efbaa8")
const SHORTAGE:=Color("#ef8b79")
const EXCHANGE_QUANTITIES:Array[int]=[1,5,10,50,100]
const EXCHANGE_REVIEW:=Rect2(19,904,402,93)
const UPGRADE_PULSE_SECONDS:=0.30
const COMPLETION_SECONDS:=65.0/30.0
var opened:=false
var selected:=""
var exchange_open:=false
var confirmation:Dictionary={}
var world_index:=0
var from_index:=0
var to_index:=1
var quantity:=1
var choosing_from:=true
var status:=""
var status_ok:=false
var _scene:=Scene.new()
var _exchange_header_style:=ExchangeCollection.new()
var _ref:WeakRef
var _defs:Dictionary={}
var _worlds:Dictionary={}
var _reference_styles:Dictionary={}
var _pulse_module:=""
var _pulse_amount:=0.0
var _pulse_tween:Tween
var _completion_tween:Tween
var _completion_running:=false
var _completion_phase:=0.0

func _clear_completion()->void:
    if _completion_tween and _completion_tween.is_valid():_completion_tween.kill()
    _completion_tween=null
    _completion_running=false
    _completion_phase=0.0

func completion_active()->bool:
    return opened and not exchange_open and _completion_running

func completion_phase()->float:
    return _completion_phase if completion_active() else 0.0

func _completion_tick(t:float)->void:
    _completion_phase=clampf(t,0.0,1.0)
    if _completion_phase>=1.0:
        _completion_phase=0.0
        _completion_running=false
        _completion_tween=null
    var g=_game()
    if is_instance_valid(g) and is_instance_valid(g.front):g.front.queue_redraw()

func _start_completion(game)->void:
    if _completion_running:return
    _clear_completion()
    _completion_running=true
    # Approved native 65-frame/30Hz presentation, independent of display rate.
    # No input layer, additional scene nodes, or per-frame textures.
    _completion_tween=game.front.create_tween()
    _completion_tween.tween_method(_completion_tick,0.0,1.0,COMPLETION_SECONDS)
    game.front.queue_redraw()

func _total_ranks(p)->int:
    var result:=0
    var levels:Dictionary=p.base_levels()
    for id:String in Scene.ORDER:result+=int(levels.get(id,0))
    return result

func _clear_upgrade_pulse()->void:
    if _pulse_tween and _pulse_tween.is_valid():_pulse_tween.kill()
    _pulse_tween=null
    _pulse_module=""
    _pulse_amount=0.0

func upgrade_pulse_strength(id:String)->float:
    return _pulse_amount if opened and not exchange_open and id==selected and id==_pulse_module else 0.0

func _pulse_tick(t:float)->void:
    var phase:=clampf(t,0.0,1.0)
    _pulse_amount=sin(PI*phase) if phase<1.0 else 0.0
    if phase>=1.0:
        _pulse_module=""
        _pulse_tween=null
    var g=_game()
    if is_instance_valid(g) and is_instance_valid(g.front):g.front.queue_redraw()

func _start_upgrade_pulse(game,id:String)->void:
    _clear_upgrade_pulse()
    _pulse_module=id
    # Bound to the real front canvas; only the 300ms purchase animation
    # wakes this otherwise static menu. No new nodes or per-frame textures.
    _pulse_tween=game.front.create_tween()
    _pulse_tween.tween_method(_pulse_tick,0.0,1.0,UPGRADE_PULSE_SECONDS)
    game.front.queue_redraw()

func _game():
    return _ref.get_ref() if _ref!=null else null

func open(game)->bool:
    if opened or not game.progression.base_unlocked() or game.progression.profile_blocked() or game.progression.active() or game.progression.pending_save():return false
    _clear_upgrade_pulse()
    _clear_completion()
    _ref=weakref(game)
    _defs=game.progression.get_resource_defs()
    _worlds=game.progression.get_world_defs()
    _scene.prepare()
    _prepare_reference_styles()
    opened=true
    selected="";exchange_open=false;confirmation.clear()
    world_index=0;from_index=0;to_index=1;quantity=1;choosing_from=true;status=""
    return true

func _fit(safe:Rect2)->Transform2D:
    var room:=safe if safe.has_area() else Layout.LOGICAL
    room=room.grow(-minf(8,minf(room.size.x,room.size.y)*.04))
    var fit:=maxf(.001,minf(room.size.x/462.0,room.size.y/DESIGN.y))
    return Transform2D(0,Vector2.ONE*fit,0,room.get_center()-DESIGN*fit*.5)

func _exchange_available()->bool:
    var g=_game()
    return is_instance_valid(g) and int(g.progression.base_exchange_cost(1))>0

# Exchange deliberately shares the exact Collection header and safe space.
# Its backdrop has no nested full-screen Base frame; restoration is unchanged.
func exchange_header_layout()->Dictionary:
    return {"back":Rect2(0,0,94,94),"title":Rect2(96,12,344,62),"subtitle":Rect2()}

# One touchable inventory tile per eligible material. The opposite slot
# remains visible with its balance, but cannot select the same block.
func exchange_grid(game)->Array[Dictionary]:
    var cells:Array[Dictionary]=[]
    var opts:Array=_choices(game)
    if opts.size()<2:return cells
    var pair:=_pair(game)
    if pair.is_empty():return cells
    var cols:=3 if opts.size()<=9 else 4
    var side:=93.0
    var rows:=ceili(float(opts.size())/cols)
    var step:=side+2.0
    var top:=350.0+(4-rows)*step*.5
    var selected_id:String=pair.from if choosing_from else pair.to
    var other_id:String=pair.to if choosing_from else pair.from
    for i in opts.size():
        var row:=i/cols
        var count:=mini(cols,opts.size()-row*cols)
        var x:=220.0-(count*side+(count-1)*2.0)*.5+(i%cols)*step
        var id:String=opts[i]
        cells.append({"id":id,"action":"base_grid_%d"%i,
            "rect":Rect2(x,top+row*step,side,side),"selected":id==selected_id,"enabled":id!=other_id})
    return cells

func _exchange_hits()->Dictionary:
    var hits:Dictionary={"base_back":exchange_header_layout().back,
        "base_world_prev":Rect2(11,95,93,93),
        "base_world_next":Rect2(336,95,93,93),
        "base_choose_from":Rect2(12,191,198,150),
        "base_choose_to":Rect2(230,191,198,150),
        "base_exchange_review":EXCHANGE_REVIEW}
    for i in EXCHANGE_QUANTITIES.size():hits["base_qty_%d"%EXCHANGE_QUANTITIES[i]]=Rect2(-11+i*92.5,760,92,93)
    var g=_game()
    if is_instance_valid(g):
        for cell in exchange_grid(g):
            if cell.enabled:hits[cell.action]=cell.rect
    return hits

func cost_cards(game)->Array[Dictionary]:
    var cost:Dictionary=game.progression.base_next_cost(selected)
    var cards:Array[Dictionary]=[]
    if cost.is_empty():return cards
    var bank:Dictionary=game.progression.snapshot().resources
    var cols:=mini(2,cost.size())
    var width:=398.0/cols
    var rows:=ceili(float(cost.size())/cols)
    var card_h:=57.0 if rows<=2 else 42.0
    var step:=card_h+4.0
    var start_y:=765.0 if rows<=2 else 754.0
    var i:=0
    for id:String in cost:
        var row:=floori(float(i)/cols)
        var remaining:=mini(cols,cost.size()-row*cols)
        var x0:=220.0-width*remaining*.5
        var rect:=Rect2(x0+width*(i%cols)+2,start_y+row*step,width-4,card_h)
        cards.append({"id":id,"rect":rect,"needed":int(cost[id]),"have":int(bank.get(id,0))})
        i+=1
    return cards

func _restoration_hits()->Dictionary:
    var hits:Dictionary={"base_back":Rect2(0,0,93,93)}
    for id:String in Scene.ORDER:
        hits["base_"+id]=Scene.module_rect(id,ART)
    var g=_game()
    if not is_instance_valid(g):return hits
    if selected.is_empty():
        for i in Scene.ORDER.size():hits["base_row_"+Scene.ORDER[i]]=_overview_row(i)
        return hits
    var rank:=int(g.progression.base_levels().get(selected,0))
    var can_exchange:=selected=="storage" and _exchange_available()
    if rank<10:hits.base_upgrade=Rect2(19,910,230 if can_exchange else 402,72)
    if can_exchange:hits.base_exchange=Rect2(259 if rank<10 else 19,910,162 if rank<10 else 402,72)
    return hits

func local_hits()->Dictionary:
    if not opened:return {}
    if not confirmation.is_empty():
        return {"base_exchange_cancel":Rect2(35,642,175,93),"base_exchange_commit":Rect2(230,642,175,93)}
    if exchange_open:return _exchange_hits()
    return _restoration_hits()

func layout(safe:Rect2)->Dictionary:
    var trans:=_fit(safe)
    var hits:Dictionary={}
    var local:=local_hits()
    for id:String in local:
        var r:Rect2=local[id]
        # Extend only the touch target. Keep the existing visual button and status row.
        if id in ["base_upgrade","base_exchange"]:r=Rect2(r.position.x,906,r.size.x,93)
        hits[id]=Rect2(trans*r.position,r.size*trans.get_scale())
    if exchange_open and confirmation.is_empty() and hits.has("base_back"):
        # Header is rendered in the same 480x1040 logical space as Collection.
        # The exchange body keeps the approved Base transform. Only Back has
        # this exact, independently fitted geometry.
        var room:=safe if safe.has_area() else Layout.LOGICAL
        var header_trans:=_exchange_header_style.fit(room)
        var back:Rect2=exchange_header_layout().back
        hits.base_back=Rect2(header_trans*back.position,back.size*header_trans.get_scale())
    return {"transform":trans,"hits":hits,"fit":trans.get_scale().x,"panel":Rect2(trans.origin,DESIGN*trans.get_scale())}

func action_rect(id:String,safe:Rect2)->Rect2:return layout(safe).hits.get(id,Rect2())

func target(point:Vector2,safe:Rect2)->String:
    var l:=layout(safe)
    var hits:Dictionary=l.hits
    for id:String in hits:
        if (hits[id] as Rect2).has_point(point):return id
    return ""

func _groups(game)->Dictionary:return game.progression.base_exchange_options()

func _world(game)->String:
    var keys:Array=_groups(game).keys()
    return String(keys[posmod(world_index,keys.size())]) if not keys.is_empty() else ""

func _choices(game)->Array:
    var group:Dictionary=_groups(game)
    return group.get(_world(game),[])

func _pair(game)->Dictionary:
    var options:Array=_choices(game)
    if options.size()<2:return {}
    from_index=posmod(from_index,options.size())
    to_index=posmod(to_index,options.size())
    if from_index==to_index:to_index=posmod(to_index+1,options.size())
    var rank:=int(game.progression.base_levels().storage)
    var debit:=int(game.progression.base_exchange_cost(quantity))
    if debit<=0:return {}
    return {"from":String(options[from_index]),"to":String(options[to_index]),"qty":quantity,"rank":rank,"debit":debit}

func _name(id:String)->String:return String(_defs.get(id,{}).get("name",id))
func _bank(game,id:String)->int:return int(game.progression.snapshot().resources.get(id,0))

func _message(msg:String,ok:bool=false)->void:
    status=msg
    status_ok=ok

func _exchange_issue(game,intent:Dictionary)->String:
    if intent.is_empty():return "Обмен пока недоступен"
    var have:=_bank(game,intent.from)
    if have<int(intent.debit):return "Не хватает %d блоков"%(int(intent.debit)-have)
    if _bank(game,intent.to)>int(game.progression.LIMIT)-int(intent.qty):return "Нет места для получения"
    return "Обмен недоступен"

func action(game,id:String)->bool:
    if not opened or game!=_game():return false
    if id=="base_back":
        if not confirmation.is_empty():confirmation.clear()
        elif exchange_open:exchange_open=false
        else:
            _clear_upgrade_pulse()
            _clear_completion()
            opened=false;_scene.release();_reference_styles.clear();_ref=null
        status=""
        return true
    if not local_hits().has(id):return false
    var p=game.progression
    if not confirmation.is_empty():
        if id=="base_exchange_cancel":confirmation.clear();status="";return true
        if id=="base_exchange_commit":
            var intent:Dictionary=confirmation.duplicate(true)
            confirmation.clear()
            if int(p.base_levels().storage)!=int(intent.rank) or p.base_exchange_cost(intent.qty)!=intent.debit:
                _message("Цена изменилась. Проверьте обмен.")
                return true
            var ok:bool=p.base_can_exchange(intent.from,intent.to,intent.qty) and p.base_exchange(intent.from,intent.to,intent.qty)
            _message("Обмен выполнен" if ok else "Обмен не выполнен. Проверьте материалы.",ok)
            return true
        return false
    if exchange_open:
        var opts:Array=_choices(game)
        if id in ["base_world_prev","base_world_next"]:
            var count:=_groups(game).size()
            if count<1:return false
            world_index=posmod(world_index+(-1 if id.ends_with("prev") else 1),count)
            from_index=0;to_index=1;choosing_from=true;status="";return true
        if id=="base_choose_from" or id=="base_choose_to":
            choosing_from=id=="base_choose_from";status="";return true
        if id.begins_with("base_grid_"):
            var idx:=int(id.get_slice("_",2))
            if idx<0 or idx>=opts.size():return false
            if (choosing_from and idx==to_index) or (not choosing_from and idx==from_index):return false
            if choosing_from:from_index=idx
            else:to_index=idx
            status="";return true

        if id.begins_with("base_qty_") and int(id.get_slice("_",2)) in EXCHANGE_QUANTITIES:
            quantity=int(id.get_slice("_",2));status="";return true
        if id=="base_exchange_review":
            var intent:=_pair(game)
            if intent.is_empty() or not p.base_can_exchange(intent.from,intent.to,intent.qty):
                _message(_exchange_issue(game,intent))
                return true
            confirmation=intent.duplicate(true);status="";return true
        return false
    if id.begins_with("base_row_"):id=id.replace("base_row_","base_")
    if id in ["base_forge","base_lift","base_storage","base_repair"]:
        _clear_upgrade_pulse()
        selected=id.trim_prefix("base_");status="";return true
    if id=="base_upgrade":
        _clear_upgrade_pulse()
        if not p.base_can_upgrade(selected):
            _message("Недостаточно материалов для улучшения")
            return true
        var total_before:=_total_ranks(p)
        var success:bool=p.base_upgrade(selected)
        if success:
            _start_upgrade_pulse(game,selected)
            # Only a successful atomic purchase can cross the permanent
            # completion threshold. Loading/reopening never replays it.
            var full:=Scene.ORDER.size()*Defs.MAX_LEVEL
            if total_before==full-1 and _total_ranks(p)==full:_start_completion(game)
        _message("Модуль улучшен" if success else "Не удалось сохранить улучшение",success)
        return true
    if id=="base_exchange" and _exchange_available():
        _clear_upgrade_pulse()
        _clear_completion()
        exchange_open=true;world_index=0;from_index=0;to_index=1;quantity=1;choosing_from=true;status=""
        return true
    return false

func _text(c,msg:String,center:Vector2,fs:int,width:float,tint:Color=CREAM)->void:c._result_text(msg,center,fs,width,tint)
func _reference_style(file:String,margin:float)->StyleBoxTexture:
    var style:=StyleBoxTexture.new()
    style.texture=load("res://assets/base_restore/reference_%s.png"%file)
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:style.set_texture_margin(side,margin)
    style.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    style.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    return style

func _prepare_reference_styles()->void:
    if not _reference_styles.is_empty():return
    _reference_styles={
        "frame":_reference_style("frame",28),
        "panel":_reference_style("panel",26),
        "header":_reference_style("header",22),
        "green":_reference_style("green",24),
        "plain":_reference_style("chip",14)
    }

func _skin(c,rect:Rect2,kind:String="panel")->void:
    _prepare_reference_styles()
    var style:StyleBoxTexture=c._menu_disabled_style if kind=="disabled" else _reference_styles.get(kind,_reference_styles.panel)
    c._paint_skin(style,rect)
func _button(c,rect:Rect2,msg:String,kind:String="plain",fs:int=23)->void:
    if not rect.has_area():return
    _skin(c,rect,kind)
    _text(c,msg,rect.get_center(),fs,rect.size.x-18,MUTED if kind=="disabled" else CREAM)

func _glyph(c,id:String,rect:Rect2)->void:
    var tex:Texture2D=c._result_glyphs.get(id)
    if tex!=null:c.draw_texture_rect(tex,rect,false)

func _percent(tenths:int)->String:
    return "%d,%d"%[tenths/10,tenths%10] if tenths%10 else str(tenths/10)

func _bonus(rank:int)->String:
    match selected:
        "forge":return "%s%s%% износа в Бездонной шахте"%["−" if rank>0 else "",_percent(rank*6)]
        "lift":return "%s%s%% прочности в Бездонной шахте"%["+" if rank>0 else "",_percent(rank*4)]
        "repair":return "Ремонт: %s%% в Бездонной шахте"%_percent(150+rank*5)
        "storage":return "Обмен откроется с 1 ранга" if rank==0 else "Обмен: 10 блоков за %d"%Defs.exchange_cost(rank,10)
    return ""

func upgrade_bonus_text(id:String,rank:int)->String:
    if rank<0 or rank>=Defs.MAX_LEVEL:return ""
    var next_rank:=rank+1
    match id:
        "forge":return "Износ −%s%%"%_percent(next_rank*6)
        "lift":return "Прочность +%s%%"%_percent(next_rank*4)
        "repair":return "Ремонт %s%%"%_percent(150+next_rank*5)
        "storage":return "10 блоков за %d"%Defs.exchange_cost(next_rank,10)
    return ""

func _draw_upgrade(c,rect:Rect2,rank:int,available:bool)->void:
    # Exact approved D, original button skin/size/hit and existing bonus row.
    _skin(c,rect,"green" if available else "disabled")
    var center:=rect.get_center()
    _text(c,"Улучшить" if rank>0 else "Восстановить",center+Vector2(0,-11),25,rect.size.x-18,CREAM if available else MUTED)
    _text(c,upgrade_bonus_text(selected,rank),center+Vector2(0,14),16,rect.size.x-18,Color("#d5e9b0") if available else Color("#c3cabe"))

func _draw_completion_highlight(c,phase:float)->void:
    var highlight:=smoothstep(0.0,.08,phase)*(1.0-smoothstep(.28,.65,phase))
    if highlight<=0.0:return
    # Rank10 storage has a live Exchange CTA: illuminate the existing
    # completion message panel instead, never paint over an action.
    var banner:=Rect2(40,757,360,127) if selected=="storage" else Rect2(19,910,402,72)
    c.draw_rect(banner.grow(-4),Color(1,.78,.28,.14*highlight))
    c.draw_rect(banner.grow(-5),Color(1,.77,.23,.94*highlight),false,2.4)
    var ink:=GREEN.lerp(Color(1.0,.93,.58),highlight)
    if selected=="storage":
        _text(c,"✓",Vector2(220,780),36,208,ink)
        _text(c,"База восстановлена!",Vector2(220,820),24,335,ink)
        _text(c,"Бонус активен",Vector2(220,854),18,222,MUTED)
    else:
        _text(c,"✓  База восстановлена!",banner.get_center(),24,368,ink)

func _overview_row(i:int)->Rect2:
    return Rect2(17,615+i*95,406,93)

func _draw_overview(c,p,levels:Dictionary)->void:
    for i in Scene.ORDER.size():
        var id:String=Scene.ORDER[i]
        var rank:=int(levels[id])
        var r:=_overview_row(i)
        var ready:bool=p.base_can_upgrade(id)
        _skin(c,r.grow(-2),"plain")
        _scene.draw_thumbnail(c,id,rank,Rect2(31,r.position.y+11,65,71),0.0)
        _text(c,Defs.MODULES[id],Vector2(220,r.position.y+30),22,232)
        c.metal_progress(Rect2(111,r.position.y+53,218,23),float(rank)/10)
        _text(c,"%d/10"%rank,Vector2(368,r.position.y+63),19,72,GOLD)
        if ready:
            var origin:=Vector2(368,r.position.y+30)
            var arrow:=PackedVector2Array([Vector2(0,-18),Vector2(20,1),Vector2(9,1),Vector2(9,16),Vector2(-9,16),Vector2(-9,1),Vector2(-20,1)])
            for j in arrow.size():arrow[j]+=origin
            for shade in [4,2,0]:
                var points:=arrow.duplicate()
                for j in points.size():points[j].y+=shade
                c.draw_colored_polygon(points,Color("#090804") if shade==4 else (Color("#57800b") if shade==2 else Color("#bcf120")))
            c.draw_polyline(PackedVector2Array([arrow[6],arrow[0],arrow[1]]),Color("#fff6a8"),2)
        else:
            _text(c,"✓" if rank==10 else "›",Vector2(368,r.position.y+29),30,60,CREAM)

func _draw_base(c,game)->void:
    var p=game.progression
    var levels:Dictionary=p.base_levels()
    var total:=0
    for i:String in Scene.ORDER:total+=int(levels.get(i,0))
    # Header/reference A: two lines, metal back button, beveled base title.
    _button(c,Rect2(9,8,66,66),"←","header",34)
    _text(c,"Восстановление",Vector2(250,28),29,328)
    _text(c,"шахты",Vector2(250,58),29,328)
    var banner:=Rect2(60,82,320,48)
    _skin(c,banner,"header")
    _text(c,"Шахтёрская база",Vector2(187,106),22,234)
    _text(c,"%d/40"%total,Vector2(338,106),17,60,GOLD)
    _scene.draw(c,ART,levels,selected,upgrade_pulse_strength(selected))
    c.draw_rect(ART,Color("#8e8d86"),false,1.3)
    _skin(c,PANEL)
    if selected.is_empty():
        _draw_overview(c,p,levels)
        return
    var rank:=int(levels.get(selected,0))
    var portrait:=Rect2(23,622,79,94)
    _skin(c,portrait,"plain")
    _scene.draw_thumbnail(c,selected,rank,portrait.grow(-5),upgrade_pulse_strength(selected))
    _text(c,Defs.MODULES[selected],Vector2(263,639),28,298)
    _text(c,"Ранг %d/10"%rank,Vector2(263,669),21,298,GOLD)
    c.metal_progress(Rect2(113,687,300,28),float(rank)/10)
    _text(c,_bonus(rank),Vector2(220,736),22,392,CREAM)
    var available:bool=p.base_can_upgrade(selected)
    var completion:="База восстановлена!" if total==Scene.ORDER.size()*Defs.MAX_LEVEL else "Максимальный ранг"
    if rank>=10:
        var complete:=Rect2(40,757,360,127)
        _skin(c,complete,"plain")
        _text(c,"✓",Vector2(220,780),36,208,GREEN)
        _text(c,completion if selected=="storage" else "Восстановлено",Vector2(220,820),24,335,GREEN)
        _text(c,"Бонус активен",Vector2(220,854),18,222,MUTED)
    else:
        for card:Dictionary in cost_cards(game):
            var r:Rect2=card.rect
            _skin(c,r,"plain")
            var side:=minf(41.0,r.size.y-12.0)
            _glyph(c,card.id,Rect2(r.position.x+7,r.get_center().y-side*.5,side,side))
            _text(c,"%d / %d"%[card.have,card.needed],Vector2(r.get_center().x+21,r.get_center().y),23,r.size.x-61,GREEN if card.have>=card.needed else SHORTAGE)
    var hits:=_restoration_hits()
    if hits.has("base_upgrade"):
        _draw_upgrade(c,hits.base_upgrade,rank,available)
    if hits.has("base_exchange"):_button(c,hits.base_exchange,"Обмен","header",21)
    elif rank>=10:
        # A visible, inert completion banner occupies the original CTA row.
        # It deliberately does not enter the hit map at maximum rank.
        var done:=Rect2(19,910,402,72)
        _skin(c,done,"header")
        _text(c,"✓  "+completion,done.get_center(),24,368,GREEN)
    # Do not duplicate information already conveyed by the color and CTA.
    # A short error appears only on user action; no persistent text pile.
    if not status.is_empty() and not status_ok:_text(c,status,Vector2(220,899),16,398,WARN)
    var phase:=completion_phase()
    if total==Scene.ORDER.size()*Defs.MAX_LEVEL and phase>0.0:
        _scene.draw_completion_art(c,ART,phase)
        _draw_completion_highlight(c,phase)

func _exchange_steel_button(c,r:Rect2,msg:String,selected_option:bool=false,fs:int=25)->void:
    c._paint_skin(c._result_green_style if selected_option else c._gear_style,r)
    _text(c,msg,r.get_center(),fs,r.size.x-14)

func _exchange_slot_skin(c,r:Rect2,active:bool,margin:float)->void:
    if active:
        c._paint_skin(c._result_green_style,r)
        c._paint_skin(c._result_slot_style,r.grow(-margin))
    else:c._paint_skin(c._result_slot_style,r)

func _exchange_amount(value:int)->String:return Layout.group_integer(value) if value>=10000 else str(value)

func _exchange_grid_slot(c,cell:Dictionary,have:int)->void:
    var r:Rect2=cell.rect.grow(-2)
    _exchange_slot_skin(c,r,cell.selected,5)
    var center:=r.get_center()
    var side:=r.size.x*.65
    var tex:Texture2D=c._result_glyphs.get(cell.id)
    if tex:
        c.draw_texture_rect(tex,Rect2(center-Vector2(side*.5,side*.5+10),Vector2.ONE*side),false,Color.WHITE if cell.enabled else Color(.42,.42,.42,.8))
    var label:=_exchange_amount(have)
    if have>=1000000000:label="1 млрд"
    elif have>=1000000:label=str(have/1000000)+" млн"
    elif have>=10000:label=str(have/1000)+" тыс."
    _text(c,label,center+Vector2(0,r.size.y*.30),20,r.size.x-9,CREAM if cell.enabled else MUTED)

func _draw_exchange(c,game)->void:
    var p=game.progression
    var pair:=_pair(game)
    if pair.is_empty():_text(c,"Обмен пока недоступен",Vector2(220,500),24,396,WARN);return
    var hits:=_exchange_hits()
    var bank:Dictionary=p.snapshot().resources
    var have:=int(bank.get(pair.from,0))
    var can:bool=p.base_can_exchange(pair.from,pair.to,pair.qty)
    c._paint_skin(c._result_panel_style,Rect2(106,107,228,70))
    _exchange_steel_button(c,hits.base_world_prev.grow(-7),"‹",false,32)
    _exchange_steel_button(c,hits.base_world_next.grow(-7),"›",false,32)
    _text(c,String(_worlds[_world(game)].name),Vector2(220,142),23,213)
    for i in 2:
        var id:String=pair.from if i==0 else pair.to
        var x:=111 if i==0 else 329
        var active:bool=choosing_from==(i==0)
        var tint:Color=GREEN if active else CREAM
        _text(c,"Отдать" if i==0 else "Получить",Vector2(x,203),22,200,tint)
        _skin(c,Rect2(x-99,220,198,123),"green" if active else "plain")
        _glyph(c,id,Rect2(x-84,231,51,51))
        _text(c,("−" if i==0 else "+")+str(pair.debit if i==0 else pair.qty),Vector2(x+29,257),27,108,SHORTAGE if i==0 and have<pair.debit else CREAM)
        _text(c,_name(id),Vector2(x,294),19,184)
        _text(c,_exchange_amount(bank[id]),Vector2(x,320),22,180,GOLD)
    _text(c,"›",Vector2(220,278),25,20)
    for cell in exchange_grid(game):
        _exchange_grid_slot(c,cell,int(bank.get(cell.id,0)))
    _text(c,"Количество к получению",Vector2(220,742),20,408)
    for n:int in EXCHANGE_QUANTITIES:
        _exchange_steel_button(c,hits["base_qty_%d"%n].grow(-3),str(n),quantity==n,27)
    var caption:=status
    if caption.is_empty() and not can:
        caption=_exchange_issue(game,pair)
    if not caption.is_empty():_text(c,caption,Vector2(220,878),20,398,GREEN if not status.is_empty() and status_ok else SHORTAGE)
    _button(c,hits.base_exchange_review,"Проверить обмен","green" if can else "disabled",25)

func _draw_confirmation(c,game)->void:
    var intent:=confirmation
    _skin(c,Rect2(14,266,412,488))
    _text(c,"Подтвердить обмен?",Vector2(220,306),27,380)
    _text(c,"Только материалы одного мира",Vector2(220,344),18,380,MUTED)
    for i in range(2):
        var id:String=intent.from if i==0 else intent.to
        var amount:int=intent.debit if i==0 else intent.qty
        var y:=376+i*112
        _skin(c,Rect2(35,y,370,96),"plain")
        _glyph(c,id,Rect2(50,y+16,64,64))
        _text(c,("−" if i==0 else "+")+str(amount)+" · "+_name(id),Vector2(259,y+30),21,270,WARN if i==0 else GREEN)
        _text(c,"После: %s"%_exchange_amount(_bank(game,id)+(-amount if i==0 else amount)),Vector2(259,y+62),17,270,MUTED)
    _text(c,"Обмен необратим после подтверждения",Vector2(220,615),16,380,MUTED)
    var h:=local_hits()
    _button(c,h.base_exchange_cancel,"Отмена","plain",22)
    _button(c,h.base_exchange_commit,"Обменять","green",22)

func _draw_exchange_screen(c,game,safe:Rect2)->void:
    # Approved B: exact Collection presentation, muted amber cave crop from
    # the existing full-resolution image, not a second border or an atlas
    # thumbnail. Shared fit/arrow/text preserves native header alignment.
    var room:=safe if safe.has_area() else Layout.LOGICAL
    var t:=_exchange_header_style.fit(room)
    c.menu_transform=t;c.draw_set_transform_matrix(t)
    c.draw_rect(Rect2(-480,-1040,1440,3120),Color("#0c0d12"))
    var tex:Texture2D=ExchangeCollection.PLINTH
    var body:=Rect2(0,140,480,900)
    var region:=Rect2(0,120,630,904)
    var cover:=maxf(body.size.x/region.size.x,body.size.y/region.size.y)
    var visible:=body.size/cover
    var crop:=Rect2(region.get_center()-visible*.5,visible)
    c.draw_texture_rect_region(tex,body,crop,Color(.46,.40,.34))
    c.draw_rect(body,Color(.02,.025,.035,.27))
    for j in 28:
        c.draw_rect(Rect2(0,160+j*3,480,3),Color(.047,.051,.071,1.0-(j+1)/28.0))
    var h:=160
    c.draw_texture_rect_region(tex,Rect2(0,0,480,h),Rect2(0,0,tex.get_width(),tex.get_height()*h/455.0))
    for j in 32:c.draw_rect(Rect2(0,h-96+j*3,480,3),Color(.047,.051,.071,(j+1)/32.0))
    for j in 20:c.draw_rect(Rect2(0,j*6,480,6),Color(0,0,0,.54*(20-j)/20.0))
    var header:=exchange_header_layout()
    _exchange_header_style._arrow(c,(header.back as Rect2).grow(-6),false,false)
    _exchange_header_style._text(c,"Обмен",header.title.get_center().x,header.title.get_center().y,43,350)
    # The inventory body and footer stay in the approved native Base layout.
    t=_fit(room);c.menu_transform=t;c.draw_set_transform_matrix(t)
    _draw_exchange(c,game)
    if not confirmation.is_empty():
        # Dim the entire visible logical screen, including the independent
        # Collection header, before the same exclusive confirmation panel.
        c.draw_set_transform_matrix(Transform2D.IDENTITY)
        c.draw_rect(Layout.LOGICAL,Color(0,0,0,.78))
        c.draw_set_transform_matrix(t)
        _draw_confirmation(c,game)
    c.menu_transform=Transform2D.IDENTITY;c.draw_set_transform_matrix(Transform2D.IDENTITY)

func draw(c,safe:Rect2)->void:
    var game=_game()
    if not opened or not is_instance_valid(game):return
    if exchange_open:
        _draw_exchange_screen(c,game,safe)
        return
    # Restoration retains the exact approved A frame, art and layout.
    c.draw_rect(Layout.LOGICAL,Color("#101317"))
    var trans:=_fit(safe)
    c.menu_transform=trans
    c.draw_set_transform_matrix(trans)
    _skin(c,Rect2(Vector2.ZERO,DESIGN),"frame")
    _draw_base(c,game)
    c.menu_transform=Transform2D.IDENTITY
    c.draw_set_transform_matrix(Transform2D.IDENTITY)
