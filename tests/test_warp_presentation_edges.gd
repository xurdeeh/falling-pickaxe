extends SceneTree
# Synthetic presentation edge cases complement the real-pickup suite.
# No weapon/body collision is simulated by production presentation.
var checks:=0
var bad:=0
func ck(condition:bool,what:String)->void:
	checks+=1
	if not condition:bad+=1;printerr("FAIL ",what)
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var g=load("res://game.tscn").instantiate()
	g.progress_path="";g.feedback_path="";root.add_child(g)
	await process_frame
	ck(g.menu_play(),"enter isolated fresh run")
	g.drop()
	g.set_physics_process(false);g.set_process(false);g.pick.freeze=true
	if g.get("warp_vfx")==null:
		ck(false,"presentation exists")
		g.queue_free();await process_frame
		quit(1);return
	var fx=g.warp_vfx
	# Use an actual 200-pixel relocation seam without altering production physics.
	var offset:=Vector2(0,float(g.row_offset)*float(g.CELL))
	var start:Vector2=g.pick.position+offset
	var end:Vector2=start+Vector2(45.,200.)
	var cells:Array[Vector2i]=[Vector2i(1,10)]
	fx.remember_before_warp()
	g.pick.position=end-offset;g.render_camera_abs+=200.
	g.warp_landed.emit(start,end,cells,6)
	ck(fx.active() and absf(fx.camera_offset()+200.)<.01,"first warp debt is the actual camera displacement")
	var original_body:Transform2D=g.pick.transform
	var original_vel:Vector2=g.pick.linear_velocity
	var phys_tick:int=g.mining_tick
	fx.advance(.25)
	ck(g.pick.transform==original_body and g.pick.linear_velocity==original_vel and g.mining_tick==phys_tick,"draw/advance never modifies body, velocity or tick")
	# Absolute anchors do not move after a floating origin shift.
	var pose_before:Vector2=fx.shown_absolute()
	var screen_before:Vector2=pose_before-Vector2(0,g.render_camera_abs+fx.camera_offset())
	var shift_rows:int=16
	g.row_offset+=shift_rows
	g.pick.position.y-=shift_rows*g.CELL
	fx.sync_anchors()
	ck(fx.shown_absolute().distance_to(pose_before)<.01,"absolute drawn pose survives origin shift")
	ck((fx.shown_absolute()-Vector2(0,g.render_camera_abs+fx.camera_offset())).distance_to(screen_before)<.01,"screen pose survives origin shift")
	# Immediate second warp while the image is in transit.
	offset=Vector2(0,g.row_offset*g.CELL)
	var next_end:Vector2=end+Vector2(-55.,220.)
	var old_pick:Vector2=fx.shown_absolute()
	var old_cam:float=g.render_camera_abs+fx.camera_offset()
	fx.remember_before_warp()
	g.pick.position=next_end-offset;g.render_camera_abs+=220.
	g.warp_landed.emit(end,next_end,cells,8)
	ck(fx.shown_absolute().distance_to(old_pick)<.01,"second warp begins from currently shown pick, no visual snap")
	ck(absf(g.render_camera_abs+fx.camera_offset()-old_cam)<.01,"second warp begins from currently shown camera, no snap")
	fx.advance(.4);fx.advance(.4)
	ck(not fx.active() and g.pick_face.visible and absf(fx.camera_offset())<.01,"arrival settles and restores original pick")
	# Clear run and preview paths remove pending notices and portal nodes. No
	# presentation data appears in checkpoint persistence.
	fx.remember_before_warp()
	g.warp_landed.emit(next_end,next_end,cells,1)
	fx.defer_notice(g.art[g.EnergyBuffs.WARP],"Warp","test")
	g._build_ready_preview()
	ck(not fx.active() and not fx.has_pending_notice() and g.pick_face.visible,"fresh/restore preview cancels portal state and toast")
	ck(not g.get_tree().paused,"visual never toggles tree pause")
	g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame;OS.delay_msec(300);await process_frame
	print("WARP_PRESENTATION_EDGES ",checks-bad,"/",checks)
	quit(0 if bad==0 else 1)
