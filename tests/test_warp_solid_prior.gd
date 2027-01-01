extends SceneTree
# A legitimate previously mined host in the actual capsule footprint must
# remain a direct −1 cell, never be paid again through the landing ledger.
const P=preload("res://scripts/progression.gd")
const W=preload("res://scripts/warp_landing.gd")
var checks:=0
var bad:=0
func ck(value:bool,label:String)->void:
	checks+=1
	if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func start(file:String):
	var g=load("res://game.tscn").instantiate()
	g.progress_path=file;g.feedback_path="";g.start_in_menu=false
	root.add_child(g);await process_frame
	g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
	return g
func _run()->void:
	var file:="user://warp-prior-%d.json"%Time.get_ticks_usec()
	var p=P.new(file)
	var state:Dictionary=p.snapshot();state.seed_salt="00112233445566778899aabbccddeeff"
	ck(p._commit(state),"isolated seed")
	var g=await start(file);g.drop()
	var portal:=Vector2i(-1,-1)
	for pair in 100:
		var ov:Dictionary=g.layout.energy_overlay(pair)
		for c:Vector2i in ov:
			if int(ov[c])==55:
				portal=c;break
		if portal.x>=0:break
	ck(portal.x>=0,"actual portal exists")
	g._load_chunk(g.RunLayout.chunk_index(portal.y))
	g._commit_energy_pose(g.cell_to_local(portal)+Vector2.ONE*30.0,Vector2(0,120))
	ck(g._prepare_energy_warp(portal)!=Vector2.INF and not g._warp_cells.is_empty(),"precompute real footprint")
	var premined:Vector2i=g._warp_cells[0]
	var material:String=g.TERRAIN_ART[g.tiles[premined]]
	ck(g.break_cluster(premined,false,false)==1 and g.journal.value(premined)==-1,"real previous ordinary break")
	var direct:Dictionary=g.progression.get_run_loot()
	ck(direct=={material:1},"prior normal loot actually earned")
	ck(g._apply_block_strike(portal,g._strike_power(false),5),"actual portal collected")
	var entry:Dictionary=g.progression._warp_awards[g.progression._warp_key(portal)]
	var start_cell:Vector2i=g.layout.warp_target(portal)-Vector2i(0,portal.y)
	var footprint:=W.footprint(W.unpack_position(entry.exit,portal.y),W.unpack_angle(int(entry.angle)),entry.grown,start_cell,3)
	ck(premined-Vector2i(0,portal.y) in footprint,"chosen arrival genuinely overlaps previously mined rock")
	ck(not entry.landing.has(g.progression._warp_key(premined)) and g.journal.value(premined)==-1 and g.progression.get_run_loot()==direct,"no carved duplicate or changed direct ledger")
	g.save_checkpoint()
	ck(not P.Checkpoint.read(P.new(file)).is_empty(),"complete footprint validator accepts prior ordinary removal")
	var combined:Dictionary=g.progression.get_run_warp_bonus()
	g.free();paused=false;await process_frame
	g=await start(file)
	ck(g.manual_paused and g.journal.value(premined)==-1 and g.progression.get_run_loot()==direct,"cold restore keeps prior normal ledger")
	ck(g.progression.get_run_warp_bonus()==combined,"separate loot after cold")
	ck(g.resume_run(),"resume")
	g._finish(false,"manual")
	ck(g.result_summary().saved and int(g.result_summary().earned.get(material,0))==1+int(combined.get(material,0)),"settlement pays prior block exactly once")
	g.free();await process_frame
	print("WARP_PRIOR ",checks-bad,"/",checks)
	quit(1 if bad else 0)
