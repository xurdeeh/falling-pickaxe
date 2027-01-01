extends "res://tests/test_buff_rhythm_pairs.gd"
# A process per seed prevents broadphase/warm state leakage between samples.
# Reproduce with args: fire netherite energy-0537-B -1 and LEGACY_WARP=1.
# Other native cases use the v3 default and identical deterministic seeds.
class SeededGame:
	extends "res://scripts/game.gd"
	func _build_ready_preview(recovered_seed:String="",recovered_layout_version:int=3)->void:
		super._build_ready_preview(recovered_seed,2 if OS.get_environment("LEGACY_WARP")=="1" else recovered_layout_version)
	var pair_seed:String
	var disabled_kind:int=-1
	var events:Array=[]
	var last_physical:Dictionary={}
	var last_gold_bonus:Dictionary={}
	var expected_warp:Dictionary={}
	var warp_claimed:Dictionary={}
	var ledger_failures:Array=[]
	var collateral_checks:int=0
	var collateral_breaks:int=0
	var shield_hits:int=0
	var direct_source:=Vector2i(-1,-1)
	var direct_touched:Dictionary={}
	var direct_growth:=false
	var direct_rage:=false
	var direct_copper:=false
	var direct_extra:=0
	var direct_secondary_seen:Dictionary={}
	var authentic_growth_checks:=0
	var bounded_rage_checks:=0
	func _activate_buff(kind:int,cell:Vector2i=ToolAbility.NO_CELL,warp_target:Vector2=Vector2.INF)->bool:
		if kind>=53 and kind<=56:
			events.append({"kind":kind,"cell":[cell.x,cell.y],"tick":mining_tick,"hp":_health_units(),"pose":[pick.position.x,pick.position.y,pick.rotation],"loot":progression.get_run_loot().duplicate(true),"warp":expected_warp.duplicate(true),"charge":ability.charge,"energy":energy.snapshot()})
		if kind==disabled_kind or (disabled_kind==99 and kind>=53 and kind<=56):
			if kind==55:return super._activate_buff(kind,cell,Vector2.INF)
			return false
		return super._activate_buff(kind,cell,warp_target)
	func break_cluster(cell:Vector2i,activate_buff:bool=false,direct:bool=false,allow_chain:bool=true,strength:int=-1)->int:
		var n:int=super.break_cluster(cell,activate_buff,direct,allow_chain,strength)
		if progression.active():
			last_physical=progression.get_run_loot().duplicate(true)
			last_gold_bonus=progression.get_run_ability_bonus().duplicate(true)
		return n
	func _ability_damage(cell:Vector2i,amount:int)->bool:
		var mat:int=tiles.get(cell,-1)
		var hp0:int=block_hp_remaining(cell) if mat>=0 else 0
		var charge0:int=ability.charge
		var phys0:int=destroyed_count
		var before:Dictionary=progression.get_run_loot()
		var result:bool=super._ability_damage(cell,amount)
		if result:
			collateral_checks+=1
			if direct_source.x>=0:
				direct_extra+=1
				if direct_secondary_seen.has(cell):ledger_failures.append(["duplicate free secondary same primary",direct_source,cell])
				direct_secondary_seen[cell]=true
				var valid_growth:bool=direct_growth and direct_touched.has(direct_source) and direct_touched.has(cell)
				var delta:=cell-direct_source
				var valid_rage:bool=direct_rage and delta in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT] and layout.replacement_materials().has(mat) and amount<=3
				if valid_growth:authentic_growth_checks+=1
				if valid_rage:bounded_rage_checks+=1
				if not valid_growth and not valid_rage and not direct_copper:ledger_failures.append(["secondary outside actual/allowed target",direct_source,cell,mat,amount])
			var hp1:int=block_hp_remaining(cell) if tiles.has(cell) else 0
			if mat<0 or mat in [TNT,ANVIL,WORKBENCH,RunLayout.RUNE,53,54,55,56] or hp1>=hp0 or hp0-hp1>amount:
				ledger_failures.append(["invalid collateral",cell,mat,hp0,hp1,amount])
			if ability.charge!=charge0:ledger_failures.append(["collateral charge",cell])
			if hp1==0:
				collateral_breaks+=1
				var after:Dictionary=progression.get_run_loot()
				var id:String=TERRAIN_ART[mat]
				if destroyed_count!=phys0+1 or int(after.get(id,0))!=int(before.get(id,0))+1:ledger_failures.append(["collateral fake loot/physical",cell,mat])
			elif destroyed_count!=phys0 or progression.get_run_loot()!=before:
				ledger_failures.append(["non broken collateral earned",cell])
		return result
	var observed_contacts:Array=[]
	var faded_warps:Array=[]
	var blocked:Dictionary={}
	func _apply_block_strike(cell:Vector2i,power:int,budget:float,strength:int=-1)->bool:
		var k:int=tiles.get(cell,-1)
		if k<53 or k>56:
			var s0:int=energy.shield_hits
			var old_hp:int=_health_units()
			direct_source=cell
			direct_extra=0
			direct_secondary_seen.clear()
			direct_growth=_energy_size>1.0 and energy.growth_ticks>0 and k!=TNT and not is_run_buff(k) and k!=RunLayout.RUNE
			direct_rage=energy.rage_hits>0 and k!=TNT and not is_run_buff(k) and k!=RunLayout.RUNE
			direct_copper=ability.tool=="copper" and ability.phase==ToolAbility.ARMED
			direct_touched.clear()
			if direct_growth:
				for body in pick.get_colliding_bodies():
					if is_instance_valid(body) and body.has_meta(&"cell"):
						var c:Vector2i=body.get_meta(&"cell")
						if colliders.get(c)==body:direct_touched[c]=true
			var ret:bool=super._apply_block_strike(cell,power,budget,strength)
			var cap:int=int(direct_growth)+int(direct_rage)+(2 if direct_copper else 0)
			if direct_extra>cap:ledger_failures.append(["recursive or unbounded secondary",cell,direct_extra,cap])
			direct_source=Vector2i(-1,-1)
			if s0>0 and energy.shield_hits==s0-1:
				shield_hits+=1
				if _health_units()!=old_hp and mode==FALLING:ledger_failures.append(["shield wear or heal",cell,old_hp,_health_units()])
			return ret
		var hp0:int=_health_units();var charge0:int=ability.charge;var phys0:int=destroyed_count
		var ledger0:Dictionary=progression.get_run_loot().duplicate(true)
		var xy0:Vector2=pick.position
		var out:bool=super._apply_block_strike(cell,power,budget,strength)
		if not out:blocked[cell]=int(blocked.get(cell,0))+1
		if out:
			var disp:Vector2=(pick.position-xy0)/CELL
			var faded:bool=k==55 and absf(disp.y)<0.0001 and get("_energy_warp_failed_left")!=null and float(get("_energy_warp_failed_left"))>0.0
			if k==55 and not faded and absf(disp.y)>0.001:
				var resource:String=layout.warp_reward_resource(cell)
				var amount:=int(progression._warp_awards[progression._warp_key(cell)].amount)
				if warp_claimed.has(cell):ledger_failures.append(["duplicate portal",cell])
				warp_claimed[cell]=true
				expected_warp[resource]=int(expected_warp.get(resource,0))+amount
				var proof:Dictionary=progression._warp_awards[progression._warp_key(cell)]
				for key in proof.get("landing",{}):
					var land:Vector2i=progression._warp_cell(key)
					var material:String=proof.landing[key]
					expected_warp[material]=int(expected_warp.get(material,0))+1
					if not journal.destroyed(land) or tiles.has(land) or journal.value(land)!=-2:ledger_failures.append(["wrong physical host",str(land)])
				if not _energy_pose_clear(pick.position,_energy_size):ledger_failures.append(["overlap on warp arrival"])
			if progression.get_run_warp_bonus()!=expected_warp:
				ledger_failures.append(["portal reward ledger mismatch",cell,expected_warp.duplicate(true),progression.get_run_warp_bonus()])
			var bucket:Array=faded_warps if faded else observed_contacts
			bucket.append({"kind":k,"col":cell.x,"m":cell.y-RunLayout.SURFACE_ROW,"dx":disp.x,"dy":disp.y,"hp_delta":_health_units()-hp0,"charge_delta":ability.charge-charge0,"physical_delta":destroyed_count-phys0,"loot_delta":ledger0!=progression.get_run_loot()})
		return out
	func _create_progression()->RefCounted:
		var p=Progression.new("")
		p._state.seed_salt=pair_seed.sha256_text().substr(0,32)
		return p

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or args[3]!="-1": quit(2);return
	var w:String=args[0];var tool:String=args[1];var pair_seed:String=args[2]
	var g=SeededGame.new();g.pair_seed=pair_seed;g.disabled_kind=int(args[3]);g.progress_path="";g.feedback_path="";root.add_child(g);await physics_frame
	var p=g.progression
	if tool!="wood":
		var d:Dictionary=F.historical_all(p)
		for id in d.tools:
			if id!="legendary":
				for stat in ["durability_rank","efficiency_rank","mastery_rank"]:d.tools[id][stat]=6
		for id in p.Artifacts.ITEMS:
			var a:Dictionary=p.Artifacts.ITEMS[id]
			d.collection.seen[a.block]=true
			d.collection.artifacts[id]={"attempts":1,"depth":a.min}
		d.collection.blocks=100;d.worlds.temple=true
		for id in p.Defs.TOOLS.legendary.recipe:d.resources[id]=p.Defs.TOOLS.legendary.recipe[id]
		d.seed_salt=pair_seed.sha256_text().substr(0,32);p._state=d
		if not p.craft("legendary"):printerr("FIXTURE CRAFT ",p.last_error);quit(2);return
		for stat in ["durability_rank","efficiency_rank","mastery_rank"]:p._state.tools.legendary[stat]=6
		if not p.equip(tool) or not p.select_world("temple" if w=="endless" else w):
			printerr("FIXTURE SELECT ",p.last_error);quit(2);return
	g.reset_run()
	if not (g.menu_endless() if w=="endless" else g.menu_play()):printerr("FIXTURE ENTER ",p.last_error);quit(2);return
	var layout_seed:String=g.layout_seed
	g.drop()
	if g.mode!=g.FALLING:printerr("FIXTURE DROP ",p.last_error);quit(2);return
	if OS.get_environment("WARP_SPEED")=="2":
		if g.speed_limit<2:printerr("FIXTURE SPEED LOCKED");quit(2);return
		g.speed_index=2;g.sync_run_speed()
	var ticks:=0;var main_uses:=0;var last_depth:=0;var last_hits:=0;var quiet:=0;var longest_quiet:=0
	var min_x:float=g.pick.position.x;var max_x:float=min_x;var seen:={};var missing:={};var hit_keys:={};var options:=[]
	var last_progress_state:=[];var stall_ticks:=0
	var prev_hit:int=g.contact_count
	var t0:=Time.get_ticks_msec()
	while g.mode==g.FALLING and ticks<90000:
		await physics_frame;ticks+=1
		var d:int=g.depth_m()
		var progress_state=[d,g._health_units(),g.destroyed_count]
		stall_ticks=stall_ticks+1 if progress_state==last_progress_state else 0
		last_progress_state=progress_state
		if stall_ticks>=1800:break
		if g.contact_count!=last_hits or d>last_depth:quiet=0
		else:quiet+=1
		longest_quiet=maxi(longest_quiet,quiet);last_hits=g.contact_count;last_depth=maxi(d,last_depth)
		if ticks%20==1:
			for c:Vector2i in g.tiles:
				var k:int=g.tiles[c]
				if k>=53:seen[c]=k
			min_x=minf(min_x,g.pick.position.x);max_x=maxf(max_x,g.pick.position.x)
		if g.contact_count!=prev_hit:
			prev_hit=g.contact_count
			if seen.has(g.last_hit_cell) and not hit_keys.has(g.last_hit_cell):
				var c:Vector2i=g.last_hit_cell
				if not g.tiles.has(c):hit_keys[c]=seen[c]
		var status:Dictionary=g.ability_status()
		if status.ready and status.usable and g.activate_ability():main_uses+=1
	for c:Vector2i in seen:
		if c.y-g.RunLayout.SURFACE_ROW>last_depth:continue
		options.append([seen[c],c.x,c.y-g.RunLayout.SURFACE_ROW])
		if not g.tiles.has(c):missing[c]=seen[c]
	var summary:Dictionary=g.result_summary();var earned:Dictionary=summary.get("earned",{})
	var ok:bool=g.mode==g.ENDED and bool(summary.get("saved",false)) and earned.size()>0 and longest_quiet<1800 and g.partial_missing_normals==0
	var expected:Dictionary=g.last_physical.duplicate(true)
	for reward in [g.last_gold_bonus,g.expected_warp]:
		for id in reward:expected[id]=int(expected.get(id,0))+int(reward[id])
	if earned!=expected:g.ledger_failures.append(["final material ledger not exact",expected,earned])
	if g.destroyed_count-g.special_removed!=g.last_physical.values().reduce(func(a,b):return a+b,0):
		g.ledger_failures.append(["physical tally mismatch",g.destroyed_count,g.special_removed,g.last_physical])
	if not g.ledger_failures.is_empty():ok=false
	var report:={"disabled":g.disabled_kind,"events":g.events,"warp_reward":g.expected_warp,"physical_ledger":g.last_physical,"gold_ledger":g.last_gold_bonus,"ledger_failures":g.ledger_failures,"collateral_checks":g.collateral_checks,"collateral_breaks":g.collateral_breaks,"authentic_growth_checks":g.authentic_growth_checks,"bounded_rage_checks":g.bounded_rage_checks,"shield_hits":g.shield_hits,"world":w,"tool":tool,"seed":pair_seed,"layout_seed":layout_seed,"ticks":ticks,"wall_ms":Time.get_ticks_msec()-t0,"saved":summary.get("saved",false),"ended":g.mode==g.ENDED,"depth":g.depth_m(),"physical":g.destroyed_count,"contacts":g.contact_count,"earned":earned,"loot_total":earned.values().reduce(func(a,b):return a+b,0),"main_uses":main_uses,"peak_chunks":g.peak_chunks,"missing_normals":g.partial_missing_normals,"quiet_max_ticks":longest_quiet,"stalled_ticks":stall_ticks,"last_hit":str(g.last_hit_cell),"blocked_energy":str(g.blocked),"x_range":[min_x,max_x],"generated_to_depth":options,"direct_contacts_on_energy":g.observed_contacts,"faded_warps":g.faded_warps, "direct_by_observation":hit_keys.values(),"ok":ok}
	for ev:Dictionary in g.observed_contacts:
		if ev.kind==55 and not (absf(ev.dx)<=2.0001 and ev.dy>=1.9999 and ev.dy<=4.0001):ok=false
		if ev.hp_delta!=0 or ev.charge_delta!=0 or ev.loot_delta or ev.physical_delta not in [0,1]:ok=false
	for ev:Dictionary in g.faded_warps:
		if ev.hp_delta!=0 or ev.charge_delta!=0 or ev.loot_delta or ev.physical_delta not in [0,1] or absf(ev.dx)>0.001 or absf(ev.dy)>0.001:ok=false
	report["ok"]=ok
	if g.has_method("energy_status"):report["final_energy_status"]=g.call("energy_status")
	print("ENERGY_QA_PAIR ",JSON.stringify(report))
	g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;await process_frame;OS.delay_msec(300);await process_frame;quit(0 if ok else 1)
