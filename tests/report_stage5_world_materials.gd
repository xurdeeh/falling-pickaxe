extends SceneTree
const Layout=preload("res://scripts/run_layout.gd")
func _initialize()->void:
    for world in ["ordinary","fire","void"]:
        for attempt in range(1,5):
            var layout=Layout.new(Layout.attempt_seed("53b01a5edb625f4931c348e0cf09d341",attempt,world),world)
            var counts:Dictionary={}
            for index in range(-1,4):
                for id in layout.chunk(index):
                    if id>=0:counts[id]=int(counts.get(id,0))+1
            print(world," attempt ",attempt," ",counts)
    quit()
