extends SceneTree
# Generator-only deterministic, quota, surface and seam contract.
var total:=0
var bad:=0
const HP:=preload("res://scripts/block_durability.gd").HP
func check(ok:bool,label:String)->void:
    total+=1
    if not ok:
        bad+=1
        if bad<=24:print("FAIL ",label)
func _initialize()->void:_run.call_deferred()
func _run()->void:
    check(ResourceLoader.exists("res://scripts/run_layout.gd"),"pure endless layout provider exists")
    if bad:
        print("Endless layout stress: ",total-bad,"/",total);quit(1);return
    var L=load("res://scripts/run_layout.gd")
    var salt:="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    check(L.chunk_start(-1)==-11 and L.chunk_start(0)==5 and L.chunk_start(1)==21 and L.chunk_index(4)==-1 and L.chunk_index(5)==0 and L.chunk_index(21)==1,"absolute chunk boundary")
    check(L.cell_slot(Vector2i(0,5))==0 and L.cell_slot(Vector2i(7,20))==127 and L.cell_slot(Vector2i(0,21))==0,"row-major exact slot boundary")
    var fps:Dictionary={}
    var worlds:=["ordinary","fire","void"]
    for world in worlds:
        # 384 independent seeds × 3 worlds = 1152, with two distinct strata
        # and a far absolute chunk per seed. No actual player save.
        for n in range(384):
            var seed:String=L.attempt_seed(salt,n,world,0)
            var gen=L.new(seed,world)
            check(seed.length()==64 and seed.is_valid_hex_number(false),"seed hex "+world)
            var heights:PackedInt32Array=gen.surface_heights
            check(heights.size()==8 and Array(heights).min()>=3 and Array(heights).max()==5,"surface bounds "+world+str(n))
            var slopes:=true
            for x in range(1,8):slopes=slopes and absi(heights[x]-heights[x-1])<=1
            check(slopes,"no invisible/vertical extreme spawn cliff")
            var specials:Dictionary=gen.specials
            var kinds:Dictionary={}
            var seen:Array[Vector2i]=[]
            var valid_specials:=true
            for cell:Vector2i in specials:
                var k:int=specials[cell]
                kinds[k]=int(kinds.get(k,0))+1
                valid_specials=valid_specials and cell.x>=2 and cell.x<=5 and cell.y>=5 and cell.y<49
                for other:Vector2i in seen:valid_specials=valid_specials and maxi(absi(cell.x-other.x),absi(cell.y-other.y))>1
                seen.append(cell)
            check(specials.size()==6 and kinds=={43:3,44:3} and valid_specials,"finite six separated near migration milestone")
            var prefix:PackedInt32Array=gen.chunk(-1)
            var prefix_ok:=prefix.size()==128
            for y in range(-11,5):
                for x in range(8):
                    var k:int=prefix[(y+11)*8+x]
                    prefix_ok=prefix_ok and ((k==-1)==(y<heights[x]))
            check(prefix_ok,"prefix air only above exact surface")
            var fp:String=gen.fingerprint()
            check(fp.length()==64 and not fps.has(world+fp),"different seeds actual layout fingerprint")
            fps[world+fp]=true
            for index in [0,1,2,100000+n]:
                var arr:PackedInt32Array=gen.chunk(index)
                var base:PackedInt32Array=gen.base_chunk(index)
                var count:Dictionary={}
                var central:Dictionary={}
                var valid:=arr.size()==128 and base.size()==128
                var changed:=0
                var tnt:=0
                var six:=0
                for y in range(16):
                    var soft:=0
                    for x in range(8):
                        var slot:=y*8+x
                        var k:int=arr[slot];var orig:int=base[slot]
                        valid=valid and k>=0 and k<=44 and orig>=0 and orig<=42
                        count[orig]=int(count.get(orig,0))+1
                        if x>=2 and x<=5:
                            central[k]=int(central.get(k,0))+1
                            if k>=0 and HP[k]<=10:soft+=1
                        if k==5:tnt+=1
                        if k==43 or k==44:
                            six+=1
                            valid=valid and specials.get(Vector2i(x,L.chunk_start(index)+y),-1)==k
                        if orig!=k:
                            changed+=1
                            valid=valid and (k in [5,13,43,44]) and orig in gen.replacement_materials()
                    valid=valid and soft>=2
                check(valid and tnt<=1 and (six==0 if index>=3 else true),"all128 positions, only common replacements, no hard center wall/tnt duplication "+world+str(n)+":"+str(index))
                check(count==gen.quota(index),"exact pre-overlay quota by depth "+world+str(index))
                var minima:Dictionary=gen.central_minima(index)
                var meets:=true
                for k in minima:meets=meets and int(central.get(k,0))>=minima[k]
                check(meets,"actual central rare minima retained through overlays "+world+str(index))
                if n%128==0:
                    var other=L.new(seed,world)
                    check(arr==other.chunk(index) and fp==other.fingerprint() and gen.specials==other.specials,"seed deterministic regardless instance/request order")
                    for cell in [Vector2i(0,L.chunk_start(index)),Vector2i(7,L.chunk_start(index)+15)]:
                        check(gen.cell_at(cell)==arr[L.cell_slot(cell)],"absolute single cell matches exact streamed chunk")
            if n%128==0:
                check(gen.cell_at(Vector2i(-1,5))==-1 and gen.cell_at(Vector2i(8,5))==-1 and gen.cell_at(Vector2i(0,-12))==-1,"outside shaft/prefix air")
    print("Endless layout stress: ",total-bad,"/",total,"; ",fps.size()," distinct first-two-chunk fingerprints")
    quit(1 if bad else 0)
