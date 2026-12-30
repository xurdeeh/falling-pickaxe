extends RefCounted
const LOGICAL := Rect2(0,0,480,1040)

# Mirror the existing Godot canvas_items/keep uniform letterbox.
# Both window and physical safe area are in physical screen coordinates.
static func content_rect(window:Rect2) -> Rect2:
    if window.size.x<=0 or window.size.y<=0:
        return Rect2()
    var scale_factor:=minf(window.size.x/LOGICAL.size.x,window.size.y/LOGICAL.size.y)
    var fitted:=LOGICAL.size*scale_factor
    return Rect2(window.position+(window.size-fitted)*0.5,fitted)

static func safe_logical(window:Rect2,physical_safe:Rect2) -> Rect2:
    var content:=content_rect(window)
    if not content.has_area() or not physical_safe.has_area():
        return LOGICAL
    var allowed:=content.intersection(physical_safe)
    if not allowed.has_area():
        return LOGICAL
    var scale_factor:=content.size.x/LOGICAL.size.x
    return Rect2((allowed.position-content.position)/scale_factor,allowed.size/scale_factor).intersection(LOGICAL)

static func fit_panel(preferred:Rect2,safe:Rect2) -> Rect2:
    if not safe.has_area():
        safe=LOGICAL
    # Keep approved geometry unless necessary, with 8px safe-area breathing room.
    var pad:=minf(8,minf(safe.size.x,safe.size.y)*0.2)
    var room:=safe.grow(-pad)
    var size:=Vector2(minf(preferred.size.x,room.size.x),minf(preferred.size.y,room.size.y))
    var p:=preferred.position+(preferred.size-size)*0.5
    p=p.clamp(room.position,room.end-size)
    return Rect2(p,size)

static func health_origin(p:Vector2,text_width:float,safe:Rect2) -> Vector2:
    var x_min:=safe.position.x+7
    var x_max:=maxf(x_min,safe.end.x-text_width-36)
    var y_min:=safe.position.y+29
    var y_max:=maxf(y_min,safe.end.y-35)
    return Vector2(clampf(p.x-(text_width+30)*0.5,x_min,x_max),clampf(p.y-54,y_min,y_max))

# Android compact presentation is computed in the same logical coordinates as
# the root Window's keep/expand transforms. Only menu/workshop may use EXPAND.
# Gameplay always has the original fixed 480x1040 logical bounds.
static func presentation(window:Rect2,physical_safe:Rect2,density:float,allow_expand:bool)->Dictionary:
    var content:=content_rect(window)
    if not content.has_area():return {"bounds":LOGICAL,"safe":LOGICAL,"min_hit":72.0,"expanded":false}
    var pixel_scale:=content.size.x/LOGICAL.size.x
    var minimum:=maxf(72.0,48.0*maxf(1.0,density)/maxf(.001,pixel_scale))
    var expanded:=allow_expand and minimum>72.01 and window.size.x>content.size.x*1.05
    if not expanded:return {"bounds":LOGICAL,"safe":safe_logical(window,physical_safe),"min_hit":minimum,"expanded":false}
    # Wider-than-authored portrait: EXPAND keeps the same uniform scale, but
    # removes letterboxing. The game's actual view is restored before play.
    var bounds:=Rect2(Vector2.ZERO,window.size/pixel_scale)
    var allowed:=window.intersection(physical_safe)
    var safe:=Rect2((allowed.position-window.position)/pixel_scale,allowed.size/pixel_scale).intersection(bounds) if allowed.has_area() else bounds
    return {"bounds":bounds,"safe":safe,"min_hit":minimum,"expanded":true}

# Exact decimal representation, never rounding or suffixing a stored integer.
static func group_integer(value:int)->String:
    var s:=str(value)
    var out:="-" if s.begins_with("-") else ""
    if not out.is_empty():s=s.substr(1)
    for i in s.length():
        if i>0 and (s.length()-i)%3==0:out+=" "
        out+=s[i]
    return out
