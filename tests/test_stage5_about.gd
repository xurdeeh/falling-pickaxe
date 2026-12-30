extends SceneTree
# Native About acceptance; actual game/viewport and local bundled license text.
# Recording native haptic backend only; no physical vibrator claim or user profile.
class RecordingHaptics extends RefCounted:
    var ui:Array[String]=[]
    func play_ui(kind:String)->bool:ui.append(kind);return true
    func play_game(_kind:String,_ms:int,_amp:float)->bool:return true
    func cancel()->void:pass
const FILES:PackedStringArray=["REFI-pickaxe.txt","REFI-pickaxe-tiers.txt","REFI-gravel.txt","Material-audio.txt","ui-feedback-cc0.txt","DejaVu-font.txt","REFI-HD-art.txt","contact-audio.txt","REFI-menu-icons.txt","Android-NDK-sysroot.txt","Android-runtime-components.txt","DejaVu-upstream-2.37.txt","Godot-engine-MIT.txt","Godot-third-party.txt","Material-audio-original-titles.txt"]
const SHAS:PackedStringArray=["2a2a4a098027635184ac7d7382c5a1ef5bec76a574733adc5e21cf27f5e22319","f6f141042e737022bcf0900ea3ac296e44b6b7d46110f705d41d7776e9556330","43a3ffbc7283c06b00823644cf4aca9d8e0226b37baa53814e78743b3b21285f","b06fd5f998118c8fff2c5ece0c9a23b3a162bcdb807c92e74d13c106db658270","36fa6c525343a7f48b9064637522acb558caac4969fbded36b33f311f50f2c32","63d3ba759d12804c5b31a9d5940d855c1820d1f5999e6b0872eb1c7ff045fbc9","b16aa235a02ba8b0b0c9b0f82ea7191231c4377f451757fad753ae5c621875c1","feceb76d9a9c5f3a62e2060b6597c7e1be1a65ac501caf989860beb72f889e5c","ac74bf1dc7b929588ef812db5e5bd961eb927c2ec3167ae30cc1b24ad5db3114","2905ac5c59628352af990c748a8f4c3675a04f36eca7914612e3068661d2c6a6","b061b4291f73333ca897da3e04f5b7a20b51ee5ff4489bbcc9639fffd79a14d1","7a083b136e64d064794c3419751e5c7dd10d2f64c108fe5ba161eae5e5958a93","b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80","6acd88cfabbcdca0e435cb90b2f90145e06bdd84231b63a420a9ee3585f1a07a","ddcb6a297e4b8cea504109912d50b8806f8e958a62df645a697de7c83dc5542f"]
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL: ",label)
func _initialize()->void:run.call_deferred()
func finish()->void:
    print("Stage5 private-test credits retention/settings: %d / %d checks passed"%[checks-failures.size(),checks])
    quit(0 if failures.is_empty() else 1)
func contact(pos:Vector2,index:int,pressed:bool,canceled:bool=false)->void:
    var e:=InputEventScreenTouch.new();e.position=pos;e.index=index;e.pressed=pressed;e.canceled=canceled;root.push_input(e,true)
func tap(pos:Vector2,index:int=0)->void:
    contact(pos,index,true);contact(pos,index,false)
func drag(start:Vector2,finish_pos:Vector2,index:int=0)->void:
    contact(start,index,true)
    var e:=InputEventScreenDrag.new();e.index=index;e.position=finish_pos;e.relative=finish_pos-start;root.push_input(e,true)
    contact(finish_pos,index,false)
func wheel(pos:Vector2,down:bool)->void:
    var e:=InputEventMouseButton.new();e.position=pos;e.button_index=MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP;e.pressed=true;root.push_input(e,true)
func rect(c:Control)->Rect2:return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)
func at(c:Control,f:Vector2=Vector2(.5,.5))->Vector2:return c.get_global_transform_with_canvas()*(c.size*f)
func near(a:Rect2,b:Rect2)->bool:return a.position.distance_to(b.position)<.05 and a.size.distance_to(b.size)<.05
# 0.5.5 user removed only the visible About entry and nested reader. The
# complete exact bundled credits and source/provenance remain mandatory.
func case_(dim:Vector2i,safe:Rect2,tag:String,full:bool)->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(480,1040);root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.size=dim
    await process_frame
    var g=load("res://game.tscn").instantiate();g.start_in_menu=false;g.progress_path="";g.feedback_path="";var h:=RecordingHaptics.new();g.feedback_backend=h;root.add_child(g);await process_frame
    var ui:Control=g.settings
    var absent:bool=not is_instance_valid(ui.get_control("about")) and not is_instance_valid(ui.get_control("about_visual")) and not ui.has_method("about_open") and not ui.has_method("close_about")
    check(absent,tag+" no user-facing About control or nested route")
    g.mobile.safe_area=safe;ui.set_safe_area(safe);var baseline:Dictionary=g.progression.snapshot();var prefs:Dictionary=g.feedback_preferences.snapshot()
    check(g.open_settings(),tag+" settings opens")
    if absent:
        var panel:Control=ui.get_control("panel");var sound:Control=ui.get_control("sound");var vib:Control=ui.get_control("vibration");var done:Control=ui.get_control("close")
        if full:check(near(rect(panel),Rect2(45,400,390,240)) and near(rect(done),Rect2(100,577,280,72)),"approved B unchanged exact panel and Done geometry")
        var factor:=minf(float(dim.x)/480.0,float(dim.y)/1040.0)
        for c in [sound,vib,done]:
            check(c.is_visible_in_tree() and safe.grow(.5).encloses(rect(c)) and rect(c).size.x*factor>=47.5 and rect(c).size.y*factor>=47.5,tag+" actual retained control >=48dp "+c.name)
        var old_about:=Vector2(rect(panel).get_center().x,rect(done).end.y+36.0)
        g.feedback.advance(.1);var n:=h.ui.size();tap(old_about);await process_frame
        check(g.settings_open() and g.mode==g.READY and panel.is_visible_in_tree() and g.feedback_preferences.snapshot()==prefs and h.ui.size()==n,tag+" former About area inert (no click, view, toggle or drop)")
        g.feedback.advance(.1);tap(at(sound));await process_frame
        check(g.feedback_preferences.snapshot().sound!=prefs.sound and g.feedback_preferences.snapshot().vibration==prefs.vibration,"independent actual sound toggle "+tag)
        var changed:Dictionary=g.feedback_preferences.snapshot()
        g.feedback.advance(.1);tap(at(vib));await process_frame
        check(g.feedback_preferences.snapshot().sound==changed.sound and g.feedback_preferences.snapshot().vibration!=changed.vibration,"independent actual vibration toggle "+tag)
        changed=g.feedback_preferences.snapshot()
        # System Back while another finger is physically held hands off to
        # the same game gesture cohort, preventing any following accidental drop.
        var held:=at(sound);contact(held,0,true);g.mobile.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
        tap(Vector2(240,600),1);contact(held,0,false);await process_frame
        check(not g.settings_open() and g.mode==g.READY and g.progression.snapshot()==baseline and g.feedback_preferences.snapshot()==changed,tag+" one system Back closes settings, held cohort prevents drop or toggle")
        check(g.open_settings(),tag+" reopen exact settings")
        tap(at(done));await process_frame
        check(not g.settings_open() and g.mode==g.READY and g.progression.snapshot()==baseline and g.feedback_preferences.snapshot()==changed,tag+" Done closes only settings")
    else:g.close_settings()
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
func run()->void:
    var files:=DirAccess.get_files_at("res://assets/licenses")
    check(files.size()==FILES.size(),"all and only 15 bundled notices present (nine original + six stage 7 supplements)")
    for i in range(FILES.size()):
        var path:="res://assets/licenses/"+FILES[i]
        check(files.has(FILES[i]) and FileAccess.get_sha256(path)==SHAS[i] and not FileAccess.get_file_as_string(path).is_empty(),"exact complete bundled notice "+FILES[i])
    var cfg:=ConfigFile.new()
    check(cfg.load("res://export_presets.cfg")==OK and cfg.get_value("preset.0","include_filter")=="assets/licenses/*.txt","full credits still in Android export filter")
    check(not ResourceLoader.exists("res://scripts/about_credits.gd"),"no dead About reader in runtime source")
    await case_(Vector2i(480,1040),Rect2(0,0,480,1040),"480 full",true)
    await case_(Vector2i(320,694),Rect2(0,0,480,1040),"320 compact",false)
    await case_(Vector2i(320,694),Rect2(16,30,448,980),"320 inset",false)
    await case_(Vector2i(720,1600),Rect2(24,60,432,920),"720 inset",false)
    finish.call_deferred()
