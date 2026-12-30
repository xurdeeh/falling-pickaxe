extends RefCounted
# Recognizer operates in logical viewport units after Godot's stretch transform.
# It returns true exactly once on a completed physical single-pointer tap.
const MAX_MOVE := 18.0
const MAX_MS := 650
var fingers: Dictionary = {}
var finger_id := -1
var finger_origin := Vector2.ZERO
var finger_started := 0
var finger_valid := false
var mouse_down := false
var mouse_origin := Vector2.ZERO
var mouse_started := 0
var mouse_valid := false

func cancel() -> void:
    fingers.clear()
    finger_id = -1
    finger_valid = false
    mouse_down = false
    mouse_valid = false

func idle() -> bool:
    return fingers.is_empty() and not mouse_down

func invalidate_active() -> void:
    # A changed layout invalidates the tap, not the physical contact cohort.
    # Retain ids/buttons until their matching release so another finger cannot
    # incorrectly become the primary pointer while one is already held.
    finger_valid=false
    mouse_valid=false

func _tap_ok(valid:bool,origin:Vector2,position:Vector2,started:int,now:int,safe:Rect2) -> bool:
    return valid and now>=started and now-started<=MAX_MS and origin.distance_to(position)<=MAX_MOVE and safe.has_point(position)

func feed(event:InputEvent,now:int,safe:Rect2) -> bool:
    if event.device==InputEvent.DEVICE_ID_EMULATION:
        return false
    if event is InputEventScreenTouch:
        var id:int=event.index
        if event.canceled:
            finger_valid=false
            fingers.erase(id)
            if fingers.is_empty():
                finger_id=-1
            return false
        if event.pressed:
            # Even duplicate-down and cross-device overlapping gestures are invalid.
            if fingers.is_empty() and not mouse_down:
                finger_id=id
                finger_origin=event.position
                finger_started=now
                finger_valid=safe.has_point(event.position)
            else:
                finger_valid=false
            fingers[id]=true
            if mouse_down:
                mouse_valid=false
            return false
        if not fingers.has(id):
            return false
        var action:bool=fingers.size()==1 and id==finger_id and _tap_ok(finger_valid,finger_origin,event.position,finger_started,now,safe)
        fingers.erase(id)
        if fingers.is_empty():
            finger_id=-1
            finger_valid=false
        return action
    if event is InputEventScreenDrag:
        if fingers.has(event.index) and (event.index!=finger_id or not safe.has_point(event.position) or finger_origin.distance_to(event.position)>MAX_MOVE):
            finger_valid=false
        return false
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        # A canceled native mouse sequence is not an explicit confirmation.
        if event.canceled:
            mouse_down=false
            mouse_valid=false
            return false
        if event.pressed:
            mouse_valid=not mouse_down and fingers.is_empty() and safe.has_point(event.position)
            mouse_down=true
            mouse_origin=event.position
            mouse_started=now
            if not fingers.is_empty():
                finger_valid=false
            return false
        if not mouse_down:
            return false
        var action:bool=fingers.is_empty() and _tap_ok(mouse_valid,mouse_origin,event.position,mouse_started,now,safe)
        mouse_down=false
        mouse_valid=false
        return action
    if event is InputEventMouseMotion and mouse_down:
        if not safe.has_point(event.position) or mouse_origin.distance_to(event.position)>MAX_MOVE:
            mouse_valid=false
    return false
