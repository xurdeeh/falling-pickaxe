extends Node2D
# Purely transient presentation: the physical pose/rewards have committed before the signal.
# Camera and rendered pick share absolute anchors across floating-origin rebases.
const WINDOW:=.62
const MAX_PENDING_NOTICES:=12
const NOTICE_MIN_TIME:=.9
const GATE=preload("res://scripts/warp_gate.gdshader")
const TEX=preload("res://assets/buff_teleport.png")
var game
var age:=2.0
var _last_painted_camera:=INF
var _last_painted_pick:=Vector2.INF
var _last_painted_angle:=0.
var _pending_notices:Array[Dictionary]=[]
var _reading_notice:Dictionary={}
var _notice_wait:=0.
var src:=Vector2.ZERO
var dst:=Vector2.ZERO
var from_angle:=0.
var camera_debt:=0.
var first_gate:Sprite2D
var last_gate:Sprite2D
var layer_dark:=Color("#49206e")
var layer_violet:=Color("#ac68f6")
var layer_hot:=Color("#f4d8ff")
func _ready()->void:
	z_index=3
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	first_gate=gate(1.0)
	last_gate=gate(-1.0)
func gate(mir:float)->Sprite2D:
	var s:=Sprite2D.new();s.texture=TEX;s.scale=Vector2(175,144)/TEX.get_size()
	s.material=ShaderMaterial.new();s.material.shader=GATE;s.material.set_shader_parameter("mirror",mir)
	s.show_behind_parent=true;s.hide();add_child(s);return s
func _origin()->Vector2:return Vector2(0,game.row_offset*game.CELL)
func _raw_pick()->Vector2:return game.pick.transform*game.pick_face.position+_origin()
func elapsed()->float:return age
func tcurve()->float:
	var t:=clampf(age/WINDOW,0.,1.)
	return t*t*(3.-2.*t)
func camera_offset()->float:
	if age>=WINDOW:return 0.
	return -camera_debt*(1.-tcurve())
func active()->bool:return age<WINDOW and game.mode==game.FALLING
func has_pending_notice()->bool:return not _pending_notices.is_empty()
func blocks_immediate_notice()->bool:return active() or has_pending_notice() or _notice_wait>0.
func effect_visible()->bool:return age<1.10 and game.mode==game.FALLING
func shown_absolute()->Vector2:
	if not active():return _raw_pick()
	var q:=smoothstep(.068,WINDOW,age)
	# Starting point and destination stay mechanically real, with a tiny
	# sideways bend so the moving pick isn't mistaken for a normal fall.
	var n:Vector2=(dst-src).normalized().orthogonal()
	return src.lerp(_raw_pick(),q)+n*(sin(q*PI)*11.)
func remember_before_warp()->void:
	# Capture before physics commits. Signals arrive synchronously after the
	# actual body and logical camera have jumped. Never touch either of them.
	_last_painted_camera=game.render_camera_abs+camera_offset()
	_last_painted_pick=shown_absolute() if active() else Vector2.INF
	_last_painted_angle=lerp_angle(from_angle,(game.pick.rotation+game.pick_face.rotation),smoothstep(.068,WINDOW,age)) if active() else game.pick.rotation+game.pick_face.rotation

func open_warp(entry_absolute:Vector2,exit_absolute:Vector2,_cleared:Array[Vector2i],_reward_count:int)->void:
	if game.mode!=game.FALLING:return
	src=entry_absolute if _last_painted_pick==Vector2.INF else _last_painted_pick
	dst=exit_absolute
	from_angle=_last_painted_angle
	camera_debt=game.render_camera_abs-_last_painted_camera if is_finite(_last_painted_camera) else exit_absolute.y-entry_absolute.y
	_last_painted_pick=Vector2.INF;_last_painted_camera=INF
	# If a newer warp interrupts an unread portion of a deferred card,
	# resume that same event (with its remaining reading interval) on arrival.
	if _notice_wait>0. and not _reading_notice.is_empty():
		_reading_notice.read_time=maxf(.25,_notice_wait)
		_enqueue_notice(_reading_notice,true)
	_reading_notice={};_notice_wait=0.;age=0.
	game.pick_face.hide()
	game.bonus_toast.clear()
	game.camera.position.y=game.painted_camera_y()
	game.camera.force_update_scroll()
	sync_anchors()
	game.queue_redraw();game.front.queue_redraw();game.back.queue_redraw()

func defer_notice(texture:Texture2D,title:String,detail:String,kind:int=-1,metres:float=0.,reward:int=0,repair_gain:int=0)->void:
	var known:Array[int]=[game.EnergyBuffs.GROWTH,game.EnergyBuffs.RAGE,game.EnergyBuffs.WARP,game.EnergyBuffs.SHIELD,game.ANVIL,game.WORKBENCH]
	var bucket:=kind if kind in known else -1
	var entry:Dictionary={"texture":texture,"title":title,"detail":detail,"kind":bucket,"count":1,
		"metres":metres,"reward":reward,"warps_ok":int(metres>0.),"repair_gain":repair_gain,
		"mixed":false,"read_time":NOTICE_MIN_TIME}
	_enqueue_notice(entry)

func _merge_notice(earlier:Dictionary,later:Dictionary)->Dictionary:
	# Production emits only six pickup kinds. Overflow is coalesced by kind,
	# never by a guessed number parsed out of translated card text.
	var out:Dictionary=earlier.duplicate()
	out.count+=later.count
	out.metres+=later.metres
	out.reward+=later.reward
	out.warps_ok+=later.warps_ok
	out.repair_gain+=later.repair_gain
	out.mixed=earlier.mixed or later.mixed or earlier.detail!=later.detail
	out.detail=later.detail
	out.read_time=NOTICE_MIN_TIME
	return out

func _enqueue_notice(entry:Dictionary,first:bool=false)->void:
	# A maximum of twelve waiting entries, enough for ordinary bursts. The
	# rare overflow still represents every event via grouped counts/resources.
	if _pending_notices.size()>=MAX_PENDING_NOTICES:
		for i in _pending_notices.size():
			if int(_pending_notices[i].kind)==int(entry.kind):
				_pending_notices[i]=_merge_notice(entry,_pending_notices[i]) if first else _merge_notice(_pending_notices[i],entry)
				return
		for i in _pending_notices.size():
			for j in range(i+1,_pending_notices.size()):
				if _pending_notices[i].kind!=_pending_notices[j].kind:continue
				_pending_notices[i]=_merge_notice(_pending_notices[i],_pending_notices[j])
				_pending_notices.remove_at(j)
				break
			if _pending_notices.size()<MAX_PENDING_NOTICES:break
	# All actual game notices use six kinds, so an overflow must have a pair.
	if first:_pending_notices.push_front(entry)
	else:_pending_notices.append(entry)

func cancel()->void:
	age=2.;camera_debt=0.;_pending_notices.clear();_reading_notice={};_notice_wait=0.
	_last_painted_camera=INF;_last_painted_pick=Vector2.INF
	if is_instance_valid(game) and is_instance_valid(game.pick_face):game.pick_face.show()
	if is_instance_valid(game) and is_instance_valid(game.camera):
		game.camera.position.y=game.visual_camera_y();game.camera.force_update_scroll()
	if is_instance_valid(first_gate):first_gate.hide();last_gate.hide()
	queue_redraw()

func _show_notice(data:Dictionary)->void:
	var title:String=data.title
	var detail:String=data.detail
	if int(data.count)>1:
		title+=" ×"+str(data.count)
		if int(data.kind)==game.EnergyBuffs.WARP and int(data.warps_ok)>0:
			if int(data.warps_ok)==int(data.count):
				detail="Вперёд "+("%.1f"%float(data.metres)).replace(".",",")+" м"
			else:detail="%d/%d переходов"%[int(data.warps_ok),int(data.count)]
			if int(data.reward)>0:detail+=" · +"+str(data.reward)+" ресурсов"
		elif int(data.kind)==game.ANVIL and int(data.repair_gain)>0:detail="+%d прочности"%int(data.repair_gain)
		elif bool(data.mixed):detail="Последнее: "+detail
	game.bonus_toast.show_pickup(data.texture,title,detail)

func setgate(s:Sprite2D,where:Vector2,op:float,hold:float)->void:
	s.visible=op>.003 and hold>.002 and game.mode==game.FALLING
	if not s.visible:return
	s.position=where
	s.material.set_shader_parameter("opening",op)
	s.material.set_shader_parameter("presence",hold)
	s.material.set_shader_parameter("local_time",age)
func sync_anchors()->void:
	if not is_instance_valid(first_gate):return
	var arrive:=smoothstep(.16,.42,age)
	var close_in:=1.-smoothstep(.36,.72,age)
	var close_out:=1.-smoothstep(.66,1.05,age)
	setgate(first_gate,src-_origin(),(.23+.77*smoothstep(0.,.11,age))*sqrt(close_in),close_in)
	setgate(last_gate,dst-_origin(),arrive*(.60+.40*close_out),arrive*close_out)
	queue_redraw()

func advance(real_delta:float)->void:
	if age>1.3 and _pending_notices.is_empty() and _notice_wait<=0.:return
	# Foreground wall time; never drain unseen cards while suspended/paused.
	var was_visible:=age<=1.3
	var old_age:=age
	age+=maxf(0.,real_delta)
	if was_visible:
		sync_anchors()
		game.pick_face.visible=not active()
	if active():return
	var read_delta:=maxf(0.,age-WINDOW) if old_age<WINDOW else maxf(0.,real_delta)
	_notice_wait=maxf(0.,_notice_wait-read_delta)
	if _notice_wait>0.:return
	_reading_notice={}
	if not _pending_notices.is_empty():
		_reading_notice=_pending_notices.pop_front()
		_notice_wait=float(_reading_notice.read_time)
		_show_notice(_reading_notice)


func diamond(p:Vector2,s:float,angle:float,c:Color)->void:
	var u:=Vector2.from_angle(angle)*s;var v:=u.orthogonal()*.49
	draw_colored_polygon(PackedVector2Array([p+u,p+v,p-u,p-v]),c)
func pathpoint(t:float)->Vector2:
	var n:Vector2=(dst-src).normalized().orthogonal()
	return src.lerp(dst,t)+n*sin(PI*t)*11.-_origin()
func flecks(at:Vector2,t:float,entry:bool)->void:
	if t<=0. or t>=1.:return
	for i in 16:
		var theta:=i*2.39996+.74
		var drift:=(1.-t if entry else t)
		var radius:=lerpf(19.,59.+13.*sin(i*3.47),drift)
		var w:=2.35+float(i%4)
		var p:=at+Vector2(cos(theta+.32*t)*radius,sin(theta+.32*t)*radius*.60)
		var intensity:=sin(PI*t)*(.68+.28*(i%2))
		if i%3==0:diamond(p,w+2.,theta+.22,Color(layer_dark,intensity*.85))
		diamond(p,w,theta+.2*t,Color(layer_hot if i%4==0 else layer_violet,intensity))
func _draw()->void:
	if not is_instance_valid(game) or age>1.15 or game.mode!=game.FALLING:return
	var o:=_origin()
	var t:=smoothstep(.068,WINDOW,age)
	var center:=shown_absolute()-o
	flecks(src-o,clampf(age/.67,0.,1.),true)
	flecks(dst-o,clampf((age-.24)/.76,0.,1.),false)
	# A broken, faceted current between two gates. It persists after passage and
	# dies from the opening towards the exit; no tint or flash over the screen.
	var n:Vector2=(dst-src).normalized().orthogonal()
	var head:=maxf(.014,t)
	var back:=smoothstep(.30,.87,age)
	var visibility:=smoothstep(.07,.20,age)*(1.-smoothstep(.57,.84,age))
	if visibility>.001 and head>back+.015 and src.distance_squared_to(dst)>256.:
		var mid:=PackedVector2Array()
		var left:=PackedVector2Array();var right:=PackedVector2Array()
		for j in 17:
			var u:=float(j)/16.
			var frac:=lerpf(back,head,u)
			var p:=pathpoint(frac)+n*(sin(frac*25.+age*12.)*2.+cos(frac*15.)*2.)
			var w:=lerpf(2.,11.,sin(PI*u)*.8+.2)
			left.append(p-n*w);right.append(p+n*w);mid.append(p)
		var shell:=left.duplicate()
		for j in range(16,-1,-1):shell.append(right[j])
		draw_colored_polygon(shell,Color(layer_dark,.7*visibility))
		draw_polyline(left,Color(layer_violet,.82*visibility),2.8)
		draw_polyline(right,Color(layer_violet,.76*visibility),2.1)
		draw_polyline(mid,Color(layer_hot,.89*visibility),3.)
		for i in 13:
			var f:=lerpf(back,head,(float(i)+.5)/13.)
			var p:=pathpoint(f)+n*((1. if i%2 else -1.)*(11.+5.*sin(i+age*7.)))
			diamond(p,2.4+float(i%3),.65+f*.4,Color(layer_hot if i%3==0 else layer_violet,.92*visibility))
	if active():
		var a:=lerp_angle(from_angle,game.pick.rotation+game.pick_face.rotation,t)
		var face=game.pick_face
		# A thin local glow briefly outlines the original dark pick; sprite shape remains.
		var spark:=sin(PI*t)
		draw_set_transform(center,a,Vector2.ONE)
		var ink:=Color.WHITE.lerp(Color(1.38,1.20,1.50),spark)
		draw_texture_rect_region(face.texture,face.visible_rect(),face.source_rect(),ink)
		draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
