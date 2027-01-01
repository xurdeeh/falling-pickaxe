extends SceneTree
# Controlled render-clock reproduction: two true warp presentation signals and
# pickups in a burst. The authoritative pickup hook supplies the exact text.
# Natural collision and ledger parity are covered by test_warp_presentation.gd.
var checks:=0
var bad:=0
func ck(value:bool,label:String)->void:
	checks+=1
	if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func move_and_announce(g,dy:float,credit:int)->void:
	var before:Vector2=g.pick.position+Vector2(0,g.row_offset*g.CELL)
	var after:=before+Vector2(20.,dy)
	g.warp_vfx.remember_before_warp()
	g.pick.position+=Vector2(20.,dy)
	g.render_camera_abs+=dy
	var hosts:Array[Vector2i]=[Vector2i(1,10)]
	g.warp_landed.emit(before,after,hosts,credit)
	g._last_warp_award=credit
	g._show_pickup_toast(g.EnergyBuffs.WARP,{"y":before.y},true)
func buff(g,kind:int)->void:
	g._show_pickup_toast(kind,{},true)
func expect(g,title:String,detail:String,what:String)->void:
	var state:Dictionary=g.bonus_toast.snapshot()
	ck(state.title==title and (detail.is_empty() or state.detail==detail) and not String(state.detail).is_empty() and state.remaining>0.,what+" actual "+str(state.title)+" / "+str(state.detail))
func _run()->void:
	var g=load("res://game.tscn").instantiate()
	g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
	ck(g.menu_play(),"enter isolated run");g.drop()
	g.set_physics_process(false);g.set_process(false);g.pick.freeze=true
	var fx=g.warp_vfx
	move_and_announce(g,180.,19)
	buff(g,g.EnergyBuffs.GROWTH)
	fx.advance(.15)
	buff(g,g.EnergyBuffs.RAGE)
	var camera_old:float=g.render_camera_abs+fx.camera_offset()
	var pick_old:Vector2=fx.shown_absolute()
	move_and_announce(g,240.,17)
	ck(absf(g.render_camera_abs+fx.camera_offset()-camera_old)<.01 and fx.shown_absolute().distance_to(pick_old)<.01,"second warp presentation remains continuous")
	ck(g.bonus_toast.snapshot().remaining<=0.,"no burst card over portal")
	fx.advance(.63)
	expect(g,"Разлом","Вперёд 3,0 м · +19 ресурсов","first not-yet-displayed warp retained")
	buff(g,g.EnergyBuffs.SHIELD)
	expect(g,"Разлом","Вперёд 3,0 м · +19 ресурсов","later pickup does not replace queued card before reading")
	# The live game owns pause. The clock must not drain unread events while stopped.
	g.set_process(true)
	g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var held:Dictionary=g.bonus_toast.snapshot()
	for i in 20:await process_frame
	ck(g.manual_paused and g.bonus_toast.snapshot()==held,"Back preserves currently shown notice and unread queue")
	ck(g.resume_run(),"manual resume")
	g.set_process(false)
	fx.advance(.91)
	expect(g,"Рост","","growth retained in original arrival order")
	fx.advance(.91)
	expect(g,"Ярость","Урон +3 · 6 ударов","rage retained")
	fx.advance(.91)
	expect(g,"Разлом","Вперёд 4,0 м · +17 ресурсов","second warp exact independent reward")
	fx.advance(.91)
	expect(g,"Щит","6 ударов без износа","later shield retained")
	fx.advance(.91)
	ck(not fx.has_pending_notice(),"queue drains completely")
	# Once no unread events remain, ordinary notifications retain last-visible policy.
	buff(g,g.EnergyBuffs.RAGE)
	expect(g,"Ярость","Урон +3 · 6 ударов","ordinary toast not delayed outside queue")

	# A second physical warp can interrupt the reading of a queued card.
	move_and_announce(g,180.,11)
	fx.advance(.63)
	expect(g,"Разлом","Вперёд 3,0 м · +11 ресурсов","card shown before second warp")
	fx.advance(.25)
	move_and_announce(g,240.,13)
	fx.advance(.63)
	expect(g,"Разлом","Вперёд 3,0 м · +11 ресурсов","same interrupted event resumes unread interval")
	fx.advance(.66)
	expect(g,"Разлом","Вперёд 4,0 м · +13 ресурсов","second warp follows, not discarded")
	fx.advance(.91)
	ck(not fx.has_pending_notice() and not fx.blocks_immediate_notice(),"interrupted card not queued a second time")

	# Extreme synthetic burst crosses the live bound. Repeated same-kind
	# events coalesce, but user-facing cards carry all counts and exact total.
	move_and_announce(g,180.,10)
	var expected_total:=10
	for n in range(11,28):
		g._last_warp_award=n
		g._show_pickup_toast(g.EnergyBuffs.WARP,{"y":g.absolute_pick_y()-180.},true)
		expected_total+=n
	buff(g,g.EnergyBuffs.GROWTH)
	buff(g,g.EnergyBuffs.RAGE)
	ck(fx._pending_notices.size()<=fx.MAX_PENDING_NOTICES,"overflow never creates an unbounded waiting queue")
	fx.advance(.63)
	var observed_total:=0
	var observed_warps:=0
	var observed_other:Array[String]=[]
	var displayed:=0
	while fx.blocks_immediate_notice() and displayed<30:
		var state:Dictionary=g.bonus_toast.snapshot()
		if String(state.title).begins_with("Разлом"):
			var count:=1
			if String(state.title).contains(" ×"):count=int(String(state.title).get_slice(" ×",1))
			observed_warps+=count
			observed_total+=int(String(state.detail).get_slice("+",1).get_slice(" ",0))
		else:observed_other.append(String(state.title))
		displayed+=1
		fx.advance(.91)
	ck(observed_warps==18 and observed_total==expected_total,"overflow cards preserve exact warp event count and resource sum")
	ck("Рост" in observed_other and "Ярость" in observed_other and observed_other.size()==2,"first-seen kinds survive full queue")
	ck(not fx.blocks_immediate_notice(),"overflow drains without replay or indefinite lock")

	move_and_announce(g,180.,14)
	buff(g,g.EnergyBuffs.GROWTH)
	g._build_ready_preview()
	ck(not fx.has_pending_notice() and not fx.active() and g.bonus_toast.snapshot().remaining<=0.,"reset/cold preview clears transient events")
	g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame;OS.delay_msec(300);await process_frame
	print("WARP_NOTICE_QUEUE ",checks-bad,"/",checks)
	quit(0 if bad==0 else 1)
