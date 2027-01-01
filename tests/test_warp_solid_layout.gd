extends SceneTree
const L=preload("res://scripts/run_layout.gd")
var bad:=0
var checks:=0
func ck(value:bool,label:String)->void:
	checks+=1
	if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:
	for w in ["ordinary","fire","void","temple","endless"]:
		var old=L.new("one-solid-fixture".sha256_text(),w,"legendary",2)
		var fresh=L.new(old.seed_hex,w,"legendary",3)
		var reversed=L.new(old.seed_hex,w,"legendary",3)
		var legacy=L.new(old.seed_hex,w,"legendary",1)
		var first:Dictionary={}
		for pair in 12:
			var b:Dictionary=fresh.energy_overlay(pair)
			for c in b:
				ck(b[c]>=53 and b[c]<=56,"v3 overlay contains only real energy")
				if b[c]==55:
					var reserve:Array=fresh.warp_landing_cells(c)
					ck(reserve.size()==6,"six solid certified hosts")
					for s in reserve:ck(fresh.cell_at(s) in fresh.replacement_materials(),"ordinary host preserved")
			for i in [pair*2,pair*2+1]:
				var before:PackedInt32Array=legacy.chunk(i);var now:PackedInt32Array=fresh.chunk(i)
				first[i]=now
				ck(not now.has(-1),"no generated gap below datum")
				for slot in before.size():
					if before[slot] in [L.TNT,L.WORKBENCH,L.ANVIL,L.RUNE]:ck(now[slot]==before[slot],"special stays pinned")
		for i in range(23,-1,-1):
			ck(reversed.chunk(i)==first[i],"request order and cache eviction cannot change terrain")
		for i in range(23,-1,-1):
			ck(fresh.chunk(i)==first[i],"cache rebuild deterministic")
	print("SOLID_LAYOUT ",checks-bad,"/",checks)
	quit(1 if bad else 0)
