extends SceneTree
# Cross-revision persistence test: make with exact 7ae5208 (115/145),
# open with approved 170/90 in the same private QA user directory.
const P=preload("res://scripts/progression.gd")
const F=preload("res://tests/stage54b_legacy_fixtures.gd")
var checks:=0
var bad:=0
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:_run.call_deferred()
func make_stone(file:String):
    var p=P.new(file)
    F.max_existing(p,"wood")
    p._state.resources.stone=70;p._state.resources.gravel=8
    ck(p.craft("stone") and p.equip("stone"),"actual stone craft prerequisite")
    F.max_existing(p,"stone")
    return p
func canonical_hash(p)->String:
    return JSON.stringify(p.snapshot(),"",true,true).sha256_text()
func _run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=2 or not args[0] in ["make","open"] or not args[1].is_valid_int():
        printerr("invalid fixture args");quit(2);return
    var prev:="user://copper-bought-"+String(args[1])+".json"
    var waiting:="user://copper-waiting-"+String(args[1])+".json"
    if args[0]=="make":
        if FileAccess.file_exists(prev) or FileAccess.file_exists(waiting):quit(2);return
        var p=make_stone(prev)
        ck(p.Defs.TOOLS.copper.recipe=={"stone":115,"copper_ore":145},"exact historical price")
        p._state.resources.stone=132;p._state.resources.copper_ore=158
        p._state.resources.gold_ore=37
        ck(p.craft("copper") and p.equip("copper"),"old code really crafts and equips at previous price")
        ck(p.snapshot().resources.stone==17 and p.snapshot().resources.copper_ore==13,"old actual debit")
        var data:={"owned_hash":canonical_hash(p),"owned_file":FileAccess.get_sha256(prev)}
        p=make_stone(waiting)
        var s:Dictionary=p.snapshot()
        s.resources.stone=170;s.resources.copper_ore=90;s.resources.gold_ore=37
        ck(p._commit(s) and not p.can_craft("copper"),"genuine old waiting profile not yet eligible")
        data.waiting_hash=canonical_hash(p);data.waiting_file=FileAccess.get_sha256(waiting)
        var f:=FileAccess.open(prev+".expected",FileAccess.WRITE);f.store_string(JSON.stringify(data));f.close()
    else:
        var data=JSON.parse_string(FileAccess.get_file_as_string(prev+".expected"))
        if not data is Dictionary:quit(2);return
        var p=P.new(prev)
        ck(p.Defs.TOOLS.copper.recipe=={"stone":170,"copper_ore":90},"new approved price")
        ck(canonical_hash(p)==data.owned_hash and FileAccess.get_sha256(prev)==data.owned_file,"already-owned profile entire logical state and bytes unchanged")
        ck(p.snapshot().tools.copper.owned and p.snapshot().selected_tool=="copper"
            and p.snapshot().resources.stone==17 and p.snapshot().resources.copper_ore==13
            and p.snapshot().resources.gold_ore==37,"no retroactive debit, refund or equipment change")
        ck(not p.craft("copper") and canonical_hash(p)==data.owned_hash,"cannot recraft or charge old owned pick")
        p=P.new(waiting)
        ck(canonical_hash(p)==data.waiting_hash and FileAccess.get_sha256(waiting)==data.waiting_file,
            "waiting profile unchanged until explicit new purchase")
        ck(p.can_craft("copper") and p.craft("copper"),"new price becomes affordable on preserved stock")
        var after:Dictionary=p.snapshot()
        ck(after.resources.stone==0 and after.resources.copper_ore==0 and after.resources.gold_ore==37 and after.tools.copper.owned and after.selected_tool=="stone",
            "exact new debit; preserve other resource and no silent equip")
        p=P.new(waiting)
        ck(p.snapshot()==after and not p.craft("copper"),"cold save exact and cannot repeat purchase")
    print("COPPER HANDOFF ",args[0]," ",checks-bad,"/",checks)
    quit(1 if bad else 0)
