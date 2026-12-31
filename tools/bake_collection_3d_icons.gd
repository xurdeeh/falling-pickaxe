extends SceneTree
## Offline tool: render the approved L icons with the very same runtime mesh,
## material and lighting as the collection showcase. Requires graphical Godot.
## Usage: godot --path PROJECT --rendering-method gl_compatibility --script res://tools/bake_collection_3d_icons.gd
## All 51 source textures are the installed terrain; this does not change saves.
const BAKED_SCALE:=1.12*1.22
var game
func _initialize():run.call_deferred()
func run():
    if DisplayServer.get_name()=="headless":
        printerr("The icon bake needs a real graphics device.");quit(1);return
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    root.size=Vector2i(480,1040)
    game=load("res://game.tscn").instantiate()
    game.progress_path="";game.feedback_path="";game.start_in_menu=true
    root.add_child(game);await process_frame
    game.sfx.stop_all();game.feedback.set_preferences(false,false)
    var preview=game.front.resource_3d
    preview.set_process(false)
    var ids:Array=game.progression.get_resource_defs().keys()+["tnt"]
    for id:String in ids:
        if not preview._activate(id) or preview.vp==null:
            printerr("Missing actual texture "+id);quit(1);return
        preview.vp.size=Vector2i(464,464)
        preview.mesh.rotation.y=0.0
        preview.mesh.scale=Vector3.ONE*BAKED_SCALE
        preview.vp.render_target_update_mode=SubViewport.UPDATE_ONCE
        for i in 3:await process_frame;await RenderingServer.frame_post_draw
        var im:Image=preview.vp.get_texture().get_image()
        if im==null or im.is_empty():printerr("Empty 3D image "+id);quit(1);return
        im.convert(Image.FORMAT_RGBA8)
        var used:=im.get_used_rect()
        if im.get_pixel(0,0).a!=0.0 or used.position.y<1 or used.end.y>=464 or used.size.x<410 or used.size.x>440:
            printerr("Unexpected or clipped 3D silhouette "+id+" "+str(used));quit(1);return
        im.resize(232,232,Image.INTERPOLATE_LANCZOS)
        var file:=ProjectSettings.globalize_path("res://assets/collection_glyphs/small/"+id+".png")
        if im.save_png(file)!=OK:printerr("Could not bake "+file);quit(1);return
        print("BAKE ",id," original=",used," result=",im.get_used_rect())
    print("Baked ",ids.size()," resource icons")
    quit()