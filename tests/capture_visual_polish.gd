extends SceneTree

# Actual GL rendering of source assets + real BaseView via a hidden SubViewport.
# Prepared in-memory fixture only; no personal profile or production hooks.
class Samples extends Node2D:
    var game
    const IDS:=["dark_stone","blackstone","soul_soil","fire_ore","glowstone","shroomlight"]
    const DARK:=["dark_stone","obsidian","blackstone","crying_obsidian","abyss_stone"]
    func _draw()->void:
        draw_rect(Rect2(0,0,720,840),Color("#151b22"))
        var font:=ThemeDB.fallback_font
        draw_string(font,Vector2(12,28),"Live imported texture pair samples (game and UI)",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color.WHITE)
        for i in range(6):
            var x:=12+(i%3)*236;var y:=48+floori(i/3.0)*132
            var id:String=IDS[i]
            var tex:Texture2D=load("res://assets/"+id+".png")
            var cube:Texture2D=load("res://assets/workshop_r202_resources/"+id+".png")
            draw_texture_rect(tex,Rect2(x,y,96,96),false)
            draw_texture_rect(cube,Rect2(x+105,y+22,48,48),false)
            draw_texture_rect(cube,Rect2(x+170,y+30,32,32),false)
            draw_string(font,Vector2(x,y+116),id,HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
        draw_string(font,Vector2(12,336),"Dark gameplay crack textures: stage 0 / 1 / 3 / 5 / 8 / 10",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color.WHITE)
        for row in range(DARK.size()):
            var id:String=DARK[row];var kind:int=game.TERRAIN_ART.find(id);var tex:Texture2D=game.art[kind]
            var y:=358+row*94
            draw_string(font,Vector2(12,y+30),id,HORIZONTAL_ALIGNMENT_LEFT,136,18,Color.WHITE)
            for i in range(6):
                var stage:int=[0,1,3,5,8,10][i];var x:=153+i*91
                draw_texture_rect(tex,Rect2(x,y,74,74),false)
                if stage>0:
                    var script_path:="res://scripts/block_crack_art.gd"
                    var crack:Texture2D=game.crack_art[stage-1]
                    if ResourceLoader.exists(script_path):crack=load(script_path).texture_for(kind,stage-1,crack)
                    draw_texture_rect(crack,Rect2(x,y,74,74),false)
var game
var out:String
func _initialize()->void:run.call_deferred()
func save(v:Viewport,name:String)->void:
    await RenderingServer.frame_post_draw
    var image:=v.get_texture().get_image()
    if image==null or image.is_empty():push_error("No native GPU capture");return
    var path:=out.path_join(name+".png")
    if image.save_png(path)!=OK:push_error("Cannot save "+path);return
    print("NATIVE ",name," ",image.get_size()," ",FileAccess.get_sha256(path))
func run()->void:
    if DisplayServer.get_name()=="headless":quit(2);return
    out=OS.get_environment("PICKAXE_VISUAL_OUTPUT")
    if out.is_empty():quit(2);return
    if DirAccess.make_dir_recursive_absolute(out)!=OK:quit(2);return
    var vp:=SubViewport.new();vp.size=Vector2i(480,1040);vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(vp)
    game=load("res://game.tscn").instantiate();game.progress_path="";game.feedback_path="";vp.add_child(game)
    await process_frame;game.sfx.stop_all();game.feedback.set_preferences(false,false)
    var sv:=SubViewport.new();sv.size=Vector2i(720,840);sv.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(sv)
    var samples:=Samples.new();samples.game=game;samples.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;sv.add_child(samples)
    await process_frame;await save(sv,"01-native-texture-samples")
    sv.queue_free();await process_frame
    var p=game.progression;var v=game.front.base_view
    var late:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    for id:String in late.resources:
        if id!="tnt":late.resources[id]=1000000
    late.base_levels={"forge":6,"lift":8,"storage":6,"repair":6}
    p._state=late;game.reset_run();game.menu_open=true
    if not game.open_base():push_error("base open failed");quit(2);return
    v.selected="lift";game.front.queue_redraw()
    await process_frame;await save(vp,"02-base-rank8-idle")
    if not v.action(game,"base_upgrade"):push_error("upgrade failed");quit(2);return
    game.front.queue_redraw()
    for i in range(9):
        await process_frame
        if v.has_method("upgrade_pulse_strength"):print("PULSE_PEAK ",i," ",v.upgrade_pulse_strength("lift"))
    game.front.queue_redraw();await save(vp,"03-base-rank9-after-purchase")
    for i in range(45):await process_frame
    if v.has_method("upgrade_pulse_strength"):print("PULSE_IDLE ",v.upgrade_pulse_strength("lift"))
    await process_frame
    game.front.queue_redraw();await save(vp,"04-base-rank9-idle")
    v.action(game,"base_back");game.queue_free();await process_frame;game=null;vp.queue_free();await process_frame;quit(0)