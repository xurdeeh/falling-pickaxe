extends SceneTree
# Real deterministic pickup on the production v3 terrain, not a scripted collision.
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
# Pin the first READY layout too, so a preceding random preview cannot
# perturb the native broadphase before the actual test seed is chosen.
class SeededGame:
	extends "res://scripts/game.gd"
	func _create_progression()->RefCounted:
		var p=Progression.new("")
		p._state.seed_salt="settled-edge-mid1".sha256_text().substr(0,32)
		return p
var checks:=0
var failures:=0
var g
var event:Dictionary={}
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func camera_abs()->float:
	return g.camera.position.y+g.row_offset*g.CELL
func on_landed(entry:Vector2,exit:Vector2,hosts:Array[Vector2i],credit:int)->void:
	event={"entry":entry,"exit":exit,"hosts":hosts.duplicate(),"credit":credit,"offset":camera_abs()-g.render_camera_abs,"body":g.pick.position,"physics_tick":g.mining_tick}
func finish()->void:
	g.sfx.stop_all();g.feedback.set_active(false);g.queue_free()
	await process_frame;await process_frame
	OS.delay_msec(300);await process_frame
	print("WARP_PRESENTATION_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var speed:=1 if args.is_empty() else int(args[0])
	g=SeededGame.new();g.start_in_menu=false
	g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
	var p=g.progression
	var data:Dictionary=F.historical_all(p)
	for id:String in data.tools:
		if id!="legendary":
			for stat in ["durability_rank","efficiency_rank","mastery_rank"]:data.tools[id][stat]=6
	for id in p.Artifacts.ITEMS:
		var a:Dictionary=p.Artifacts.ITEMS[id]
		data.collection.seen[a.block]=true
		data.collection.artifacts[id]={"attempts":1,"depth":a.min}
	data.collection.blocks=100;data.worlds.temple=true
	for id in p.Defs.TOOLS.legendary.recipe:data.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
	data.seed_salt="settled-edge-mid1".sha256_text().substr(0,32);p._state=data
	ck(p.craft("legendary"),"unlock fixture")
	for stat in ["durability_rank","efficiency_rank","mastery_rank"]:p._state.tools.legendary[stat]=6
	ck(p.equip("copper") and p.select_world("ordinary"),"select authentic native run")
	g.reset_run()
	ck(g.mode==g.READY and not g.menu_open,"enter real run")
	g.warp_landed.connect(on_landed)
	g.drop();g.speed_index=2 if speed==2 else 0;g.sync_run_speed()
	while g.mode==g.FALLING and g.mining_tick<10000 and event.is_empty():
		await physics_frame
		var status:Dictionary=g.ability_status()
		if status.ready and status.usable:g.activate_ability()
	ck(not event.is_empty(),"natural Warp acquired")
	if event.is_empty():
		await finish();return
	var delta:Vector2=event.exit-event.entry
	ck(delta.y>119 and delta.y<241 and event.hosts.size()>0 and event.credit>event.hosts.size(),"physical relocation and real rewards")
	ck(absf(float(event.offset)+delta.y)<.01,"immediate render camera stays continuous at physical teleport")
	ck(not g.pick_face.visible,"single represented pick while real body is already at exit")
	if not g.has_method("painted_camera_y") or g.get("warp_vfx")==null:
		ck(false,"production visual transition attached to Game")
		await finish();return
	var vfx=g.warp_vfx
	var previous:=camera_abs()
	var max_delta:=0.
	var transit_frames:=0
	var last_elapsed:=0.
	var paused:=false
	var tested_hide:=false
	var start_tick:int=g.mining_tick
	while vfx.active() and transit_frames<200:
		await process_frame
		var elapsed:float=vfx.elapsed()
		var shown:Vector2=g.front.presented_pick_screen_position()
		ck(shown.y>65 and shown.y<1000 and shown.x>=0 and shown.x<=480,"represented pick stays visibly on screen")
		# Compare the visible Camera2D with the exact render-space used by HUD.
		ck(is_equal_approx(g.camera.position.y,g.painted_camera_y()),"camera and visible HUD use the same presentation")
		max_delta=maxf(max_delta,absf(camera_abs()-previous))
		previous=camera_abs()
		transit_frames+=1
		if not tested_hide and elapsed>.03:
			ck(g.bonus_toast.snapshot().remaining<=0.,"warp card doesn't obscure portal during flight")
			tested_hide=true
		if not paused and elapsed>.12:
			g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			var before_pause:float=vfx.elapsed()
			for i in 12:await process_frame
			ck(g.manual_paused and is_equal_approx(before_pause,vfx.elapsed()),"Back freezes and never restarts the running presentation")
			ck(g.resume_run(),"manual resume")
			paused=true
		last_elapsed=elapsed
	ck(transit_frames>15 and max_delta<18.,"camera catches up in small render steps")
	ck(g.pick_face.visible and absf(g.painted_camera_y()-g.visual_camera_y())<.01,"body sprite returns exactly to normal following")
	ck(g.mining_tick>start_tick,"simulation continues through transition")
	ck(not vfx.has_pending_notice(),"arrival hands off actual existing toast")
	ck(not String(g.bonus_toast._title).is_empty() and g.bonus_toast._remaining>0.,"arrival toast visible with real result")
	ck(g.progression.get_run_warp_bonus().size()>0,"warp ledger preserved")
	print("NATIVE Warp motion: ",transit_frames," frames, max camera step ",max_delta,", elapsed sample ",last_elapsed,", speed ",speed)
	await finish()
