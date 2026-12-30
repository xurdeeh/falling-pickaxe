extends SceneTree
# Diagnostic only. Run both builds with --fixed-fps 60 --resolution 480x1040
# under a real DisplayServer and GL. Outputs: user://stage6-native/<state>.png.
# No game save/settings are ever read or written; fail rather than substitute
# a headless/surrogate image for a real viewport capture.
class CaptureGame extends "res://scripts/game.gd":
    func _create_progression()->RefCounted:
        var p:=Progression.new("")
        p._migration_salt="0123456789abcdef0123456789abcdef"
        p._state=p._defaults()
        return p
var g
var output:String
func _initialize()->void:_run.call_deferred()
func save_native(label:String)->bool:
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    if image==null or image.is_empty() or image.get_width()<240 or image.get_height()<480:
        push_error("Can't read native viewport for "+label);return false
    var file:=output.path_join(label+".png")
    if image.save_png(file)!=OK:
        push_error("Cannot save "+label);return false
    print("S6_NATIVE_FRAME %s %dx%d %s"%( [label,image.get_width(),image.get_height(),FileAccess.get_sha256(file)]))
    return true
func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("Native GL display required for stage6 screenshots");quit(2);return
    output=OS.get_environment("PICKAXE_STAGE6_CAPTURES")
    if output.is_empty():output=ProjectSettings.globalize_path("user://stage6-native")
    if DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Cannot create capture directory");quit(2);return
    g=CaptureGame.new();g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await physics_frame
    for i in 4:await process_frame
    if not await save_native("01-main"):quit(2);return
    if not g.menu_play():push_error("menu play failed");quit(2);return
    for i in 4:await process_frame
    if not await save_native("02-ready"):quit(2);return
    g.drop()
    for i in 240:await physics_frame
    if g.mode!=g.FALLING or not g.pause_run():push_error("pause failed");quit(2);return
    for i in 4:await process_frame
    if not await save_native("03-pause"):quit(2);return
    if not g.request_end_run():push_error("confirm screen failed");quit(2);return
    for i in 4:await process_frame
    if not await save_native("04-confirm"):quit(2);return
    if not g.confirm_end_run() or g.mode!=g.ENDED:push_error("end failed");quit(2);return
    for i in 4:await process_frame
    if not await save_native("05-results"):quit(2);return
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    OS.delay_msec(100);await process_frame;quit(0)
