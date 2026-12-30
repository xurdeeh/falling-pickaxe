extends SceneTree
const P=preload("res://scripts/progression.gd")
const Game=preload("res://scripts/game.gd")

# Replay identical raw wear, without incidental repairs or different physics.
func endurance(g,stats:Dictionary)->int:
    g.run_resistance=stats.resistance
    g.wear_percent_remainder=0
    var remaining:int=stats.hp*1000
    var hits:=0
    while remaining>0:
        remaining-=g._net_wear(333)
        remaining-=g._net_wear(667)
        hits+=1
    return hits

func _initialize()->void:
    var g=Game.new()
    var failed:=0
    for id in P.Defs.TOOLS:
        var prev:String=P.Defs.TOOLS[id].requires
        if prev!="":
            var before:=endurance(g,P.ranked_stats(prev,6,6))
            var after:=endurance(g,P.ranked_stats(id,0,0))
            var ratio:=float(after)/before
            if ratio<1.10 or ratio>1.15:failed+=1
            print(prev," ",before," -> ",id," ",after," ratio ",ratio)
        for d in 7:
            for e in 7:
                var n:=endurance(g,P.ranked_stats(id,d,e))
                if d>0 and endurance(g,P.ranked_stats(id,d-1,e))>=n:failed+=1
                if e>0 and endurance(g,P.ranked_stats(id,d,e-1))>=n:failed+=1
    g.free()
    print("Wear failures: ",failed)
    quit(1 if failed else 0)
