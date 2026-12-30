extends SceneTree
# TDD: exact bounded model plus independently checked gameplay hooks.
const COSTS:={"wood":45,"stone":55,"copper":65,"iron":85,"gold":105,"diamond":125,"netherite":145,"fire":180,"void":195,"legendary":225}
var n:=0
var bad:=0
func check(ok:bool,what:String)->void:
    n+=1
    if not ok:
        bad+=1
        printerr("FAIL: ",what)
func _initialize()->void:
    var path:="res://scripts/tool_ability.gd"
    check(ResourceLoader.exists(path),"ability model exists")
    if bad:quit(1);return
    var m=load(path)
    for id:String in COSTS:
        var a=m.new()
        a.reset(id)
        check(a.tool==id and a.charge==0 and a.required()==COSTS[id] and not a.active() and not a.ready(),"permanent tier "+id)
        for i in COSTS[id]-1:a.earn_block()
        check(not a.ready() and not a.begin(),"no early spend "+id)
        a.earn_block();a.earn_block()
        check(a.ready() and a.charge==COSTS[id] and not a.active(),"no auto, capped "+id)
        var snap:Dictionary=a.snapshot()
        check(m.canonical_snapshot(JSON.parse_string(JSON.stringify(snap)),id)==snap,"strict JSON round trip "+id)
        check(not a.restore(snap,"unsupported"),"invalid tool rejected")
        snap.charge=COSTS[id]+1
        check(not a.restore(snap,id) and a.ready(),"invalid charge rejected atomically")
    # Only valid JSON-equivalent, exactly bounded states may enter a recovered run.
    var a=m.new()
    for id:String in COSTS:
        a.reset(id)
        for i in a.required():a.earn_block()
        check(a.begin(Vector2i(1,8)),id+" confirm valid activation")
        var valid:Dictionary=a.snapshot()
        check(m.canonical_snapshot(valid,id)==valid,id+" active or spent snapshot")
        for field in valid:
            var altered:=valid.duplicate()
            altered[field]="noise"
            check(not a.restore(altered,id) and a.snapshot()==valid,id+" atomic bad "+field)
        var invalid:=valid.duplicate();invalid.extra=1
        check(not a.restore(invalid,id),"no unexpected keys "+id)
        invalid=valid.duplicate();invalid.charge=0.5
        check(not a.restore(invalid,id),"fractional charge rejected "+id)
        if a.active():
            a.earn_block();check(a.charge==0 and not a.begin(),"no stored next activation")
        if id=="diamond":
            for j in 10:a.accept_damage(7,Vector2i.ZERO,3)
            check(a.window==2 and a.hits==2 and a.strike_power(6,11)==6,"diamond soft contact only spends window")
            a.accept_damage(16,Vector2i.ZERO,8)
            check(a.window==1 and a.hits==1 and a.strike_power(8,12)==9 and a.restore(a.snapshot(),id),"diamond hard charge, actual cap, valid snapshot")
            a.accept_damage(4,Vector2i.ZERO,4)
            check(not a.active(),"diamond finite window")
        if id=="legendary":
            a.accept_damage(12,Vector2i(6,314),5)
            check(a.ticks==12 and a.anchor==Vector2i(6,314) and a.restore(a.snapshot(),id),"echo absolute signed snapshot")
            for x in [-1,8]:
                invalid=a.snapshot();invalid.x=x;check(not a.restore(invalid,id),"no outside column")
        if id=="void":
            for v in [0,49]:
                invalid=a.snapshot();invalid.ticks=v;check(not a.restore(invalid,id),"strict pull time")
        if id=="iron":
            var numerators:=[211,103,1122334,417];var actual:=0;var expected:=0
            for z:int in numerators:actual+=a.scale_guarded_numerator(z,true);expected+=7*z
            check(actual==expected/10 and a.iron_rem==expected%10 and a.restore(a.snapshot(),id),"real carry before resistance rounding")
            check(a.scale_guarded_numerator(19,false)==19,"inactive wear unchanged")
    print("ABILITY_CORE ",n," checks; failures=",bad);quit(mini(1,bad))
