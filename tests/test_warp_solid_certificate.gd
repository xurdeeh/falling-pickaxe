extends SceneTree
# Original 64 seed/tool pairs and ten independently keyed pairs; all five worlds.
# Per-chunk material census is compared AFTER normalizing energy kind to the
# one displaced common host. Non-common positions cannot move outside the
# explicit, necessary last-resort certificate fallback.
const L=preload("res://scripts/run_layout.gd")
var checked:=0
var bad:=0
var old_portals:=0
var new_portals:=0
var group_swaps:=0
var fallbacks:=0
var rare_moved:=0
var max_rare_moved:=0
func ck(value:bool,message:String)->void:
	checked+=1
	if not value:bad+=1;printerr("FAIL: ",message)
func _initialize()->void:
	for w in ["ordinary","fire","void","temple","endless"]:
		for n in 74:
			var tool:String=["wood","stone","copper","iron","gold","diamond","netherite","fire","void","legendary"][n%10]
			var seed:=("coverage"+str(n)).sha256_text() if n<64 else ("independent-warp"+str(n)).sha256_text()
			var old=L.new(seed,w,tool,2)
			var fresh=L.new(seed,w,tool,3)
			var legacy=L.new(seed,w,tool,1)
			for group in 4:
				var previous_kinds:Array[int]=[];var next_kinds:Array[int]=[]
				var old_pair:=-1;var new_pair:=-1;var moved:=0
				var group_plan:Dictionary=fresh._warp_group_plan(group)
				for pair in range(group*4,group*4+4):
					var a:Dictionary=old.energy_overlay(pair);var b:Dictionary=fresh.energy_overlay(pair)
					var old_cell:=Vector2i(-1,-1)
					for key:Vector2i in a:
						if int(a[key])<53:continue
						previous_kinds.append(int(a[key]));old_cell=key
						if a[key]==55:old_pair=pair;old_portals+=1
					for key:Vector2i in b:
						ck(int(b[key]) in [53,54,55,56],"overlay only real energy")
						next_kinds.append(int(b[key]))
						if b[key]!=55:continue
						new_pair=pair;new_portals+=1
						var reserve:Array[Vector2i]=fresh.warp_landing_cells(key)
						ck(reserve.size()==6,"six solid certified hosts")
						for c in reserve:
							ck(fresh.cell_at(c) in fresh.replacement_materials(),"ordinary host preserved")
							ck(c.y>=key.y+2 and c.y<=key.y+4,"safe vertical band")
					for i in [pair*2,pair*2+1]:
						var baseline:PackedInt32Array=legacy.chunk(i)
						var v3:PackedInt32Array=fresh.chunk(i)
						ck(not v3.has(L.AIR),"no generated gap below datum")
						for j in baseline.size():
							if baseline[j] in [L.TNT,L.WORKBENCH,L.ANVIL,L.RUNE]:
								ck(v3[j]==baseline[j],"fixed special")
							if baseline[j] not in fresh.replacement_materials() and v3[j]!=baseline[j]:moved+=1
							if v3[j]>=53:v3[j]=55
						if old_cell.x>=0 and L.chunk_index(old_cell.y)==i:baseline[L.cell_slot(old_cell)]=55
						baseline.sort();v3.sort()
						ck(baseline==v3,"exact common/material census in same chunk")
				previous_kinds.sort();next_kinds.sort()
				ck(previous_kinds==next_kinds,"exact kind frequency per energy bag")
				if old_pair>=0:
					ck(new_pair>=0,"never lose old portal")
					if old_pair!=new_pair:group_swaps+=1
				if group_plan.fallback:
					fallbacks+=1;rare_moved+=moved;max_rare_moved=maxi(max_rare_moved,moved)
				else:ck(moved==0,"no non-common position changes unless no natural exit exists")
	print("CERT_PRODUCTION ",checked-bad,"/",checked," portals ",new_portals,"/",old_portals," group_swaps=",group_swaps," fallbacks=",fallbacks," moved_noncommon=",rare_moved," max=",max_rare_moved," bad=",bad)
	quit(1 if bad else 0)
