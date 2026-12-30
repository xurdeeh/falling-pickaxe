extends Control
## Lightweight modal for actual independent sound/vibration preferences.
## Ownership of persistence and feedback remains in Game. Input dispatch
## emits a requested value but displays only the state configure() confirms.
signal preference_changed(kind:String, enabled:bool)
signal level_changed(kind:String,level:int)
signal close_requested

const Gesture:=preload("res://scripts/tap_gesture.gd")
const FONT:=preload("res://assets/DejaVuSans-Bold.ttf")
const CREAM:=Color("#fbe8c1")
const MUTED:=Color("#b7b4af")
const PANEL_SIZE:=Vector2(390,486)
const PANEL_SKIN:=preload("res://assets/workshop_r20/skins/panel.png")
const TILE_SKIN:=preload("res://assets/workshop_r20/skins/nav_inactive.png")
const ON_SKIN:=preload("res://assets/workshop_r21/upgrade_enabled.png")
const OFF_SKIN:=preload("res://assets/workshop_r21/upgrade_disabled.png")
const TITLE_GEAR:=preload("res://assets/workshop_ui_glyphs/settings_title.png")
var _gesture:=Gesture.new()
var _safe_area:=Rect2(0,0,480,1040)
var _controls:Dictionary={}
var _panel:Panel
const CHANNELS:={"music":"Музыка","ambience":"Атмосфера","effects":"Эффекты"}
var _levels:=preload("res://scripts/feedback_preferences.gd").LEVELS.duplicate()
var _actions:Array[String]=["sound","vibration","close"]
var _sound_enabled:=true
var _vibration_enabled:=true
var _notice:=""
var _down_key:=""
var _paused:=false
var _focus_lost:=false

func _ready()->void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    mouse_filter=Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    visibility_changed.connect(func():
        if not is_visible_in_tree():_gesture.cancel();_down_key=""
        else:_gesture.invalidate_active()
    )
    resized.connect(func():_gesture.invalidate_active();_layout();queue_redraw())
    get_window().size_changed.connect(_on_window_size_changed)
    _build()
    hide()

func _on_window_size_changed()->void:
    # A physical resize can preserve Control.size and the logical safe area.
    _gesture.invalidate_active()

func configure(sound_enabled:bool,vibration_enabled:bool,levels:Dictionary={})->void:
    if not levels.is_empty():_levels=levels.duplicate()
    if sound_enabled!=_sound_enabled or vibration_enabled!=_vibration_enabled:_gesture.invalidate_active()
    _sound_enabled=sound_enabled
    _vibration_enabled=vibration_enabled
    _sync()

func set_safe_area(area:Rect2)->void:
    var viewport:=Rect2(Vector2.ZERO,get_viewport_rect().size)
    var rect:=area.intersection(viewport)
    if not rect.has_area():rect=viewport
    if rect==_safe_area:return
    _safe_area=rect
    _gesture.invalidate_active()
    _layout()

func set_notice(message:String)->void:
    _notice=message
    var label:Label=_controls.get("notice")
    if is_instance_valid(label):
        label.text=_notice
        label.visible=not _notice.is_empty()

func get_control(key:String)->Control:return _controls.get(key)

# Transfer physical contacts to game input quarantine before system Back
# hides the modal and cancels its own recognizer.
func held_contacts()->Dictionary:
    return {"fingers":_gesture.fingers.duplicate(),"mouse_down":_gesture.mouse_down}

func _draw()->void:
    draw_rect(Rect2(Vector2.ZERO,size),Color(.02,.025,.025,.74))

# Draw source-resolution nine-slice skins on a 2x panel, then uniformly
# scale to logical viewport coordinates. Native labels remain live.
func _style(texture:Texture2D,margin:float)->StyleBoxTexture:
    var box:=StyleBoxTexture.new()
    box.texture=texture
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        box.set_texture_margin(side,margin)
        box.set_content_margin(side,0)
    box.axis_stretch_horizontal=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    box.axis_stretch_vertical=StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
    return box

func _place(node:Control,rect:Rect2)->void:
    _panel.add_child(node)
    node.position=rect.position*2.0
    node.size=rect.size*2.0

func _plate(key:String,texture:Texture2D,margin:float,rect:Rect2)->Panel:
    var plate:=Panel.new()
    plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
    plate.add_theme_stylebox_override("panel",_style(texture,margin))
    _place(plate,rect)
    if not key.is_empty():_controls[key]=plate
    return plate

func _label(key:String,caption:String,rect:Rect2,fs:int,center:bool=false,tint:Color=CREAM)->Label:
    var label:=Label.new()
    label.text=caption
    label.mouse_filter=Control.MOUSE_FILTER_IGNORE
    label.add_theme_font_override("font",FONT)
    label.add_theme_font_size_override("font_size",fs*2)
    label.add_theme_color_override("font_color",tint)
    label.add_theme_color_override("font_shadow_color",Color.BLACK)
    label.add_theme_constant_override("shadow_offset_y",2)
    label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
    label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    label.clip_text=true
    _place(label,rect)
    if not key.is_empty():_controls[key]=label
    return label

func _button(key:String,rect:Rect2)->Button:
    var button:=Button.new()
    button.name=key
    button.focus_mode=Control.FOCUS_NONE
    # The entire tile or expanded Done rectangle is one actual action;
    # state art/labels are inert, with no second overlapping gesture target.
    button.mouse_filter=Control.MOUSE_FILTER_IGNORE
    button.add_theme_font_override("font",FONT)
    button.add_theme_font_size_override("font_size",38)
    for state in ["normal","hover","pressed","disabled","focus"]:
        button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
    for name in ["font_color","font_hover_color","font_pressed_color","font_disabled_color","font_focus_color"]:
        button.add_theme_color_override(name,Color.TRANSPARENT)
    button.pressed.connect(func():_activate(key))
    _place(button,rect)
    _controls[key]=button
    return button

func _build()->void:
    _panel=Panel.new()
    add_child(_panel)
    _panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
    _panel.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    _panel.add_theme_stylebox_override("panel",_style(PANEL_SKIN,28))
    _panel.size=PANEL_SIZE*2.0
    _controls["panel"]=_panel
    var gear:=TextureRect.new()
    gear.mouse_filter=Control.MOUSE_FILTER_IGNORE
    gear.texture=TITLE_GEAR
    gear.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    gear.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    _place(gear,Rect2(92,8,28,28))
    _controls["title_gear"]=gear
    _label("title","Настройки",Rect2(120,4,178,36),26,true)
    for i in range(2):
        var key:String="sound" if i==0 else "vibration"
        var x:=19.0+184.0*i
        _plate(key+"_tile",TILE_SKIN,26,Rect2(x,45,168,98))
        _label(key+"_label","Звук" if i==0 else "Вибрация",Rect2(x+6,53,156,28),21,true)
        _plate(key+"_status_panel",ON_SKIN,24,Rect2(x+16,89,136,42))
        _label(key+"_status","",Rect2(x+16,89,136,42),19,true)
        _button(key,Rect2(x,45,168,98))
    var y:=153
    for channel:String in CHANNELS:
        _label(channel+"_label",CHANNELS[channel],Rect2(27,y,148,72),20)
        _label(channel+"_value","",Rect2(231,y,76,72),21,true,Color("#ffcf58"))
        for direction in [-1,1]:
            var x:=162 if direction<0 else 307
            var action:=channel+("_down" if direction<0 else "_up")
            _actions.append(action)
            var tile:=Rect2(x+6,y+6,56,60)
            _plate(action+"_tile",TILE_SKIN,24,tile)
            _label(action+"_symbol","−" if direction<0 else "+",tile,31,true)
            _button(action,Rect2(x,y,68,72))
        y+=77
    var notice:=_label("notice","",Rect2(19,382,352,23),15,true,Color("#e8a08f"))
    notice.visible=false
    _plate("close_visual",TILE_SKIN,26,Rect2(55,412,280,58))
    _label("close_label","Готово",Rect2(55,412,280,58),23,true)
    var close:=_button("close",Rect2(55,405,280,72))
    close.text="Готово"
    close.tooltip_text="Готово"
    _sync();_layout()

func _sync()->void:
    for key in ["sound","vibration"]:
        var button:Button=_controls.get(key)
        if not is_instance_valid(button):continue
        var on:=_sound_enabled if key=="sound" else _vibration_enabled
        button.text="Вкл" if on else "Выкл"
        button.tooltip_text=("Звук" if key=="sound" else "Вибрация")+(": включено" if on else ": выключено")
        var status:Label=_controls.get(key+"_status")
        status.text=button.text
        status.add_theme_color_override("font_color",CREAM if on else MUTED)
        var plate:Panel=_controls.get(key+"_status_panel")
        plate.add_theme_stylebox_override("panel",_style(ON_SKIN if on else OFF_SKIN,24))
    for channel:String in CHANNELS:
        var level:int=_levels[channel]
        _controls[channel+"_value"].text="%d%%"%level
        for direction in [-1,1]:
            var action:=channel+("_down" if direction<0 else "_up")
            var limited:bool=level==0 if direction<0 else level==100
            _controls[action].disabled=limited
            _controls[action+"_symbol"].modulate=Color(.42,.42,.42) if limited else Color.WHITE
    set_notice(_notice)

func _layout()->void:
    if not is_instance_valid(_panel):return
    var fit:=minf(1.0,minf(maxf(1.0,_safe_area.size.x-16)/PANEL_SIZE.x,maxf(1.0,_safe_area.size.y-34)/PANEL_SIZE.y))
    _panel.scale=Vector2.ONE*fit*.5
    _panel.position=_safe_area.position+(_safe_area.size-PANEL_SIZE*fit)*.5

func _active()->bool:return is_visible_in_tree() and not _paused and not _focus_lost

func _activate(key:String)->void:
    if not _active():return
    match key:
        "sound":preference_changed.emit("sound",not _sound_enabled)
        "vibration":preference_changed.emit("vibration",not _vibration_enabled)
        "close":close_requested.emit()
        _:
            var channel:=key.get_slice("_",0)
            if CHANNELS.has(channel):
                var delta:=10 if key.ends_with("_up") else -10
                level_changed.emit(channel,clampi(int(_levels[channel])+delta,0,100))

func _key_at(point:Vector2)->String:
    for key in _actions:
        var button:Button=_controls.get(key)
        if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
            var local:=button.get_global_transform_with_canvas().affine_inverse()*point
            if Rect2(Vector2.ZERO,button.size).has_point(local):return key
    return ""

func _notification(what:int)->void:
    var was_inactive:=_paused or _focus_lost
    match what:
        NOTIFICATION_APPLICATION_PAUSED:_paused=true
        NOTIFICATION_APPLICATION_RESUMED:_paused=false
        NOTIFICATION_APPLICATION_FOCUS_OUT:_focus_lost=true
        NOTIFICATION_APPLICATION_FOCUS_IN:_focus_lost=false
        _:return
    if was_inactive or _paused or _focus_lost:
        _gesture.cancel();_down_key=""
    else:_gesture.invalidate_active()

func _input(event:InputEvent)->void:
    if not is_visible_in_tree():return
    if not (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion):return
    get_viewport().set_input_as_handled()
    if not _active() or event.device==InputEvent.DEVICE_ID_EMULATION:return
    var down:bool=(event is InputEventScreenTouch and event.pressed and not event.canceled) or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT)
    if _gesture.idle() and down:_down_key=_key_at(event.position)
    if _gesture.feed(event,Time.get_ticks_msec(),_safe_area):
        var key:=_down_key
        _down_key=""
        if not key.is_empty() and key==_key_at(event.position):_activate(key)
    elif _gesture.idle():_down_key=""
