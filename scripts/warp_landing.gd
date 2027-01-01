extends RefCounted
# Exact fitted pick geometry; the same endpoints as game._make_pick.
# Integer pose evidence is durable without a separate float JSON policy.
const CELL:=60.0
const FIT:=57.0
const POSE_SCALE:=1000
const ANGLE_SCALE:=1000000
const SAFE_MARGIN:=1.5
const SEGMENTS:=[[-15.5,-25.5,11.1,-28.0,5.9],[-22.5,-23.0,-28.5,-14.0,6.2],[-28.0,-15.0,-29.2,12.0,5.0],[-10.0,-8.0,29.5,29.5,4.7]]
const MATERIALS:Dictionary={0:"stone",1:"dark_stone",4:"dirt",14:"gravel",16:"fire_stone",17:"basalt",18:"blackstone",19:"soul_sand",23:"end_stone",24:"purpur",26:"magma",27:"nether_bricks",28:"red_nether_bricks",29:"soul_soil",34:"end_stone_bricks",35:"purpur_pillar",45:"temple_stone",46:"temple_brick",48:"moss_stone"}

static func pack_position(v:Vector2,row_offset:int=0)->Array:return [roundi(v.x*POSE_SCALE),roundi(v.y*POSE_SCALE)+row_offset*60000]
static func unpack_position(v:Array,row_offset:int=0)->Vector2:return Vector2(float(v[0])/POSE_SCALE,float(int(v[1])-row_offset*60000)/POSE_SCALE)
static func pack_angle(angle:float)->int:return roundi(wrapf(angle,-PI,PI)*ANGLE_SCALE)
static func unpack_angle(angle:int)->float:return float(angle)/ANGLE_SCALE

static func within_fit(pos:Vector2,start:Vector2i,rows:int)->bool:
    var origin:=Vector2(start)*CELL
    var end:=origin+Vector2(2,rows)*CELL
    return pos.x>=origin.x+FIT and pos.x<=end.x-FIT and pos.y>=origin.y+FIT and pos.y<=end.y-FIT

# Accepted portal contacts are resolved in a fixed simulated 1/60s step,
# even at speed x2. The post-break horizontal cap is 193px/s and downward
# cap is 1050px/s; allow a wider 24px queue/collision-correction margin.
# The rotationally invariant capsule radius avoids rejecting a separating
# contact that rotates before resolution. This checks plausibility, not a
# cryptographic proof that a historic contact occurred at a precise angle.
static func origin_near_portal(origin:Vector2,col:int,grown:bool)->bool:
    var radius:=0.0
    var scale_factor:=1.2 if grown else 1.0
    for s in SEGMENTS:
        radius=maxf(radius,(Vector2(s[0],s[1]).length()+float(s[4]))*scale_factor)
        radius=maxf(radius,(Vector2(s[2],s[3]).length()+float(s[4]))*scale_factor)
    radius+=24.0
    return _distance_sq_to_rect(origin,Rect2(Vector2(col*CELL,0),Vector2.ONE*CELL))<=radius*radius

static func _distance_sq_to_rect(p:Vector2,r:Rect2)->float:
    return p.distance_squared_to(p.clamp(r.position,r.end))

static func _capsule_hits(a:Vector2,b:Vector2,radius:float,rect:Rect2)->bool:
    var radius2:=radius*radius
    if _distance_sq_to_rect(a,rect)<=radius2 or _distance_sq_to_rect(b,rect)<=radius2:return true
    var corners:=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
    for i in 4:
        var corner:Vector2=corners[i]
        if Geometry2D.segment_intersects_segment(a,b,corner,corners[(i+1)%4])!=null:return true
        if corner.distance_squared_to(Geometry2D.get_closest_point_to_segment(corner,a,b))<=radius2:return true
    return false

static func footprint(pos:Vector2,angle:float,grown:bool,start:Vector2i,rows:int)->Array[Vector2i]:
    var out:Array[Vector2i]=[]
    var scale_factor:=1.2 if grown else 1.0
    var segments:Array=[]
    for s in SEGMENTS:
        segments.append([pos+(Vector2(s[0],s[1])*scale_factor).rotated(angle),pos+(Vector2(s[2],s[3])*scale_factor).rotated(angle),s[4]*scale_factor+SAFE_MARGIN])
    for y in range(start.y,start.y+rows):
        for x in range(start.x,start.x+2):
            var c:=Vector2i(x,y);var rect:=Rect2(Vector2(c)*CELL,Vector2.ONE*CELL)
            for s in segments:
                if _capsule_hits(s[0],s[1],s[2],rect):
                    out.append(c);break
    return out

static func dividend(distance_units:int,legacy:bool)->int:
    # Historical v2's reserved square sometimes cannot be reached in the
    # advertised interval. Credit its measured distance, not a fictional 2m.
    if distance_units<=0:return 0
    if not legacy and (distance_units<2000000 or distance_units>4000000):return 0
    return clampi(distance_units/250000,0,16)
