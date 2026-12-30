extends SceneTree
# Platform-neutral test of the Android same-JVM ownership registry. The Java
# FileChannel primitive itself is validated separately on the signed AVD.
const L=preload("res://scripts/profile_write_lock.gd")
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",label)
func _initialize()->void:
    var a=L.new();var b=L.new();var c=L.new()
    var x:="test-registry-%d-a"%Time.get_ticks_usec()
    var y:="test-registry-%d-b"%Time.get_ticks_usec()
    ck(a._claim_android_path(x),"first same-process owner claims")
    ck(not a._claim_android_path(y),"one helper cannot acquire a second path while claimed")
    ck(not b._claim_android_path(x),"second JVM model never opens same inode")
    ck(c._claim_android_path(y),"distinct profile paths remain independent")
    b._drop_android_claim()
    ck(not b._claim_android_path(x),"non-owner cleanup cannot remove live claim")
    a._drop_android_claim()
    ck(b._claim_android_path(x),"new owner may claim after release")
    a._drop_android_claim()
    ck(not a._claim_android_path(x),"old owner cannot release new owner's claim")
    b._drop_android_claim();c._drop_android_claim()
    ck(a._claim_android_path(x) and b._claim_android_path(y),"own paths reusable after closure")
    a._drop_android_claim();b._drop_android_claim()
    ck(a._android_flag(true,true) and a._android_flag(1,true) and a._android_flag(false,false) and a._android_flag(0,false),"exact Java bool and integer representations")
    for value in [null,"true",1.0,2,-1]:
        ck(not a._android_flag(value,true) and not a._android_flag(value,false),"ambiguous Java bool rejected "+str(value))
    print("Android same-JVM lock registry ",checks-bad,"/",checks)
    quit(1 if bad else 0)
