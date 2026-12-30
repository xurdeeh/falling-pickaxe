extends SceneTree
var failed:=0
var checks:=0
func ck(value:bool,label:String):
    checks+=1
    if not value:
        failed+=1
        printerr("FAIL: ",label)
func _initialize():run.call_deferred()
func run():
    var g=load("res://game.tscn").instantiate()
    g.progress_path=""
    g.feedback_path=""
    root.add_child(g)
    await process_frame
    var m=g.mine_audio
    g.feedback.set_preferences(true,false)
    for i in 15:await process_frame
    ck(m.music.playing and m.music.stream.loop and not m.cave.playing,"menu music")
    ck(g.menu_play(),"enter")
    g.drop()
    await process_frame
    ck(m.cave.playing and m.cave.stream.loop,"cave loop")
    var themes:={}
    var ambience:={}
    var effects:={}
    for world in ["ordinary","fire","void","temple","endless"]:
        themes[m.SCORES[world]]=true
        ambience[m.ROOMS[world]]=true
        ck(m.SCORES[world].loop and m.ROOMS[world].loop,"loops "+world)
    ck(themes.size()==5 and ambience.size()==5,"unique world tracks")
    ck(m.music.stream==m.SCORES.ordinary and m.cave.stream==m.ROOMS.ordinary,"ordinary scene")
    for id in g.ToolAbility.COSTS:
        effects[m.TRACKS[id]]=true
        ck(g.ToolAbility.INFO[id].size()==3,"each tool explained "+id)
    ck(effects.size()==10,"unique casts")
    var loot={"saved":true,"ability_bonus":{"stone":3,"dirt":2}}
    ck(g.front.loot_heading(loot).contains("+5"),"credited bonus")
    loot.saved=false
    ck(g.front.loot_heading(loot)=="Добыча","no unsaved bonus")
    for n in 45:g.ability.earn_block()
    g._announce_charge()
    ck(g.ability_ready_at<0,"full HP waits")
    g.durability-=10
    g._announce_charge()
    ck(g.ability_ready_at>=0 and m.cue.stream==m.TRACKS.charged,"ready sound")
    var ready_at=g.ability_ready_at
    await physics_frame
    g._announce_charge()
    ck(ready_at==g.ability_ready_at,"single edge")
    ck(g.activate_ability() and g.ability_message=="+10 прочности" and m.cue.stream==m.TRACKS.wood,"actual heal")
    g.pause_run()
    await process_frame
    ck(m.cave.stream_paused and m.music.stream_paused and not m.cue.playing,"pause")
    g.resume_run()
    await process_frame
    ck(not m.music.stream_paused and not m.cave.stream_paused,"resume")
    g.feedback.set_preferences(false,false)
    await process_frame
    m.play_event("award")
    ck(m.music.stream_paused and m.cave.stream_paused and not m.cue.playing,"muted")
    g.feedback.set_preferences(true,false)
    g.deepest_y=(g.RunLayout.SURFACE_ROW+5)*g.CELL
    g._finish(false,"manual")
    g.progression.new_artifacts.append("moon")
    await process_frame
    ck(m.queue==["record","artifact","award"] and not m.cave.playing,"combined rewards queued")
    g.feedback.set_active(false)
    await process_frame
    ck(m.queue.is_empty() and m.music.stream_paused,"background")
    g.queue_free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    print("Mine audio ",checks-failed,"/",checks)
    quit(int(failed>0))
