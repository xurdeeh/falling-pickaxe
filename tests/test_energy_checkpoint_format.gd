extends SceneTree
# Durable run reservation, sidecar round-trip and genuine v4 field set.
const P=preload("res://scripts/progression.gd")
const Ability=preload("res://scripts/tool_ability.gd")
const ZERO:={"growth_ticks":0,"rage_hits":0,"shield_hits":0}
var checks:=0
var failures:=0
func ck(condition:bool,label:String)->void:
    checks+=1
    if not condition:failures+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    var file:="user://energy-cp-fixture-%d.json"%Time.get_ticks_usec()
    var p=P.new(file)
    var initial:Dictionary=p.snapshot();initial.seed_salt="00112233445566778899aabbccddeeff"
    ck(p._commit(initial),"deterministic isolated fixture")
    var run:Dictionary=p.begin_run()
    if run.is_empty():ck(false,"reserve isolated profile");quit(1);return
    var a=Ability.new();a.reset("wood")
    var r:Dictionary=p._make_settlement_receipt()
    r.pending=p._pending_values(p._state,"ordinary","wood",0,"manual",1000)
    r.pending.merge({"blocks":0,"tnt":0,"artifacts":{},"burst":0,"healthy":0})
    var legacy:={"version":4,"receipt":r,"seed":run.seed,"pose":[230.,200.,0.,0.,0.,0.,200.,200.,0.],"counts":[0,40000,0,0,0,0,2,0],"cells":[],"rng":"123","ability":a.snapshot()}
    var profile_bytes:=FileAccess.get_file_as_bytes(file)
    put(file,legacy)
    var back:Dictionary=P.Checkpoint.read(P.new(file))
    ck(back.get("layout_version",-1)==1 and back.get("energy")==ZERO,"v4 retained as legacy with no energy")
    var modern:=legacy.duplicate(true);modern.version=6;modern.energy=ZERO.duplicate();modern.grown=false
    put(file,modern);back=P.Checkpoint.read(P.new(file))
    ck(back.get("layout_version",-1)==2 and back.get("energy")==ZERO,"v6 retained with exact defaults")
    ck(FileAccess.get_file_as_bytes(file)==profile_bytes,"sidecar reads never rewrite profile")
    for patch in [{"growth_ticks":301},{"growth_ticks":-1},{"growth_ticks":1.5},{"growth_ticks":true},{"growth_ticks":"1"},{"rage_hits":7},{"shield_hits":7},{"pending_warp":true}]:
        var malformed:=modern.duplicate(true);malformed.energy.merge(patch,true)
        put(file,malformed);ck(P.Checkpoint.read(P.new(file)).is_empty(),"invalid energy "+str(patch))
    for value in [true,1,"false",null]:
        var shape:=modern.duplicate(true);shape.grown=value;put(file,shape)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"invalid active-shape flag "+str(value))
    for k in ZERO:
        var missing:=modern.duplicate(true);missing.energy.erase(k)
        put(file,missing);ck(P.Checkpoint.read(P.new(file)).is_empty(),"missing "+k)
        var unpaid:=modern.duplicate(true);unpaid.energy[k]=1
        put(file,unpaid);ck(P.Checkpoint.read(P.new(file)).is_empty(),"no consumed tile "+k)
    var smuggled:=legacy.duplicate(true);smuggled.energy=ZERO.duplicate()
    put(file,smuggled);ck(P.Checkpoint.read(P.new(file)).is_empty(),"v4 rejects energy extension")
    if back.get("layout_version")==2:
        var ld=load("res://scripts/run_layout.gd")
        var layout=ld.new(run.seed,"ordinary","wood",2)
        var effects:={53:"growth_ticks",54:"rage_hits",56:"shield_hits"}
        var found:={}
        var all_cells:Array=[]
        var seen_portal:=false
        for pair in 128:
            if seen_portal and found.size()==3:break
            var overlay:Dictionary=layout.energy_overlay(pair)
            for cell in overlay:
                var kind:int=overlay[cell]
                if kind==55 and not seen_portal:
                    var portal:=modern.duplicate(true)
                    portal.cells=[[ld.chunk_index(cell.y),ld.cell_slot(cell),-1]]
                    portal.receipt.pending.blocks=1;portal.counts[5]=1
                    put(file,portal)
                    ck(P.Checkpoint.read(P.new(file)).get("energy")==ZERO,"instant warp has no pending payload")
                    portal.energy["pending_warp"]=true;put(file,portal)
                    ck(P.Checkpoint.read(P.new(file)).is_empty(),"warp cannot be replayed as a pending effect")
                    portal.energy.erase("pending_warp")
                    var pocket:Vector2i=layout.warp_target(cell)
                    portal.cells=[[ld.chunk_index(pocket.y),ld.cell_slot(pocket),-1]]
                    put(file,portal);ck(P.Checkpoint.read(P.new(file)).is_empty(),"portal pocket is never mined")
                    seen_portal=true
                if not effects.has(kind) or found.has(kind):continue
                var key:String=effects[kind]
                var valid:=modern.duplicate(true);valid.energy[key]=1
                valid.cells=[[ld.chunk_index(cell.y),ld.cell_slot(cell),-1]]
                valid.receipt.pending.blocks=1;valid.counts[5]=1
                put(file,valid)
                ck(P.Checkpoint.read(P.new(file)).get("energy")==valid.energy,"grounded "+key)
                var other_key:String="rage_hits" if key!="rage_hits" else "shield_hits"
                valid.energy[other_key]=1;put(file,valid)
                ck(P.Checkpoint.read(P.new(file)).is_empty(),"mismatched type "+other_key)
                all_cells.append(valid.cells.front())
                found[kind]=true
        ck(seen_portal,"a seeded safe portal was tested")
        ck(found.size()==3,"all three persistent bonus types checked")
        var combo:=modern.duplicate(true);combo.cells=all_cells
        combo.receipt.pending.blocks=3;combo.counts[5]=3
        combo.energy={"growth_ticks":299,"rage_hits":3,"shield_hits":2};put(file,combo)
        ck(P.Checkpoint.read(P.new(file)).get("energy")==combo.energy,"combined consumed bonuses retained exactly")
        combo.energy=ZERO.duplicate();put(file,combo)
        ck(P.Checkpoint.read(P.new(file)).get("energy")==ZERO,"exhausted bonuses do not reactivate")
        combo.counts[5]=2;combo.receipt.tally={"stone":1};put(file,combo)
        ck(P.Checkpoint.read(P.new(file)).is_empty(),"energy cannot masquerade as collectible loot")
    print("Energy checkpoint format ",checks-failures,"/",checks)
    quit(1 if failures else 0)
func put(file:String,blob:Dictionary)->void:
    var data:=JSON.stringify(blob,"",true,true)
    var f=FileAccess.open(file+".checkpoint",FileAccess.WRITE)
    f.store_string(data.sha256_text()+"\n"+data);f.close()
