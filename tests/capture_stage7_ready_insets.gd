extends SceneTree
## Native-image witness only. Run in the baseline + candidate with the same
## Godot, GPU, --fixed-fps 60 --resolution 480x1040 and different output dirs.
## Test script only; never reads/writes a player's profile or preferences.
class CaptureGame extends "res://scripts/game.gd":
    func _create_progression()->RefCounted:
        var p:=Progression.new("");p._migration_salt="0123456789abcdef0123456789abcdef";p._state=p._defaults();return p
var g
func _initialize()->void:_run.call_deferred()
func _run()->void:
    if DisplayServer.get_name()=="headless":push_error("Real native renderer required");quit(2);return
    var out:=OS.get_environment("PICKAXE_STAGE7_CAPTURE_DIR")
    if out.is_empty() or DirAccess.make_dir_recursive_absolute(out)!=OK:push_error("Set PICKAXE_STAGE7_CAPTURE_DIR to an isolated output directory");quit(2);return
    print("Stage7 native display=",DisplayServer.get_name()," gpu=",RenderingServer.get_video_adapter_name()," renderer=",RenderingServer.get_current_rendering_method())
    g=CaptureGame.new();g.progress_path="";g.feedback_path="";root.add_child(g);await process_frame
    if not g.menu_play():push_error("Menu unavailable");quit(2);return
    g.drop()
    if not g.pause_run() or not g.request_end_run() or not g.confirm_end_run():push_error("Isolated first attempt did not settle");quit(2);return
    g.press_action()
    if g.mode!=g.READY or g.tutorial_visible or g.progression.snapshot().attempt_serial!=1:push_error("Returning READY fixture failed");quit(2);return
    for fixture in [["01-returning-ready-standard",Rect2(0,0,480,1040)],["02-returning-ready-short-inset",Rect2(5,130,470,800)]]:
        var label:String=fixture[0];var safe:Rect2=fixture[1]
        g.mobile.safe_area=safe;g.front.queue_redraw();for i in 3:await process_frame
        await RenderingServer.frame_post_draw
        var im:=root.get_texture().get_image();var path:=out.path_join(label+".png")
        if im==null or im.get_size()!=Vector2i(480,1040) or im.save_png(path)!=OK:push_error("Native 480x1040 required: "+label);quit(2);return
        var center:Vector2=g.front.Layout.fit_panel(Rect2(87,915,306,57),safe).get_center()-Vector2(0,3.5)
        print("STAGE7_NATIVE ",label," size=",im.get_size()," SHA256=",FileAccess.get_sha256(path)," hit=",g.front.workshop_rect(safe)," hint_center=",center," tap=",g.tap_target(center))
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame;quit()
