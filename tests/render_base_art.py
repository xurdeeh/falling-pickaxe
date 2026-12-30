from PIL import Image,ImageDraw,ImageEnhance,ImageOps,ImageFilter
from pathlib import Path
import math,random
# Standalone art authoring, no concept crop or external textures. Existing
# game's actual stone and item art are mapped onto original voxel geometry.
ROOT=Path(__file__).resolve().parents[1]
ASSET=ROOT/'assets'
OUT=ASSET/'base_restore';OUT.mkdir(exist_ok=True)
S=2
N=Image.Resampling.NEAREST; L=Image.Resampling.LANCZOS; B=Image.Resampling.BICUBIC
r=lambda v:round(v*S)
xy=lambda p:(r(p[0]),r(p[1]))
rng=random.Random(222)
def texture(name):return Image.open(ASSET/(name+'.png')).convert('RGBA')
stone=texture('stone');dark=texture('dark_stone');brick=texture('temple_brick');moss=texture('moss_stone')
ore={n:texture(n) for n in ('gold_ore','coal_ore','red_ore','copper_ore','diamond_ore','glowstone')}
def material(base,kind):
    rnd=random.Random(157 if kind=='wood' else 893)
    im=Image.new('RGBA',(128,128),base);d=ImageDraw.Draw(im)
    for x in range(128):
        f=rnd.uniform(.78,1.14)
        c=tuple(int(min(255,v*f)) for v in base[:3])
        d.line((x,0,x,128),fill=c)
    for _ in range(45):
        x=rnd.randrange(128);y=rnd.randrange(128);dy=rnd.randrange(3,25)
        d.line((x,y,x,y+dy),fill=tuple(int(v*.63) for v in base[:3]),width=rnd.choice([1,1,2]))
    if kind=='wood':
        for x in (0,42,84,127):
            d.line((x,0,x,127),fill=(46,23,11),width=2)
            d.line((x+2,0,x+2,127),fill=(169,101,43),width=1)
    return im
wood=material((122,67,30,255),'wood');wood2=material((80,45,24,255),'wood')
steel=material((107,115,123,255),'steel');brass=material((153,111,47,255),'steel')
wood_h=wood.transpose(Image.Transpose.ROTATE_90);wood2_h=wood2.transpose(Image.Transpose.ROTATE_90)
anvil=texture('anvil');bench=texture('workbench')
def poly(im,pts,fill,line=None,width=1):ImageDraw.Draw(im).polygon([xy(p) for p in pts],fill=fill,outline=line,width=max(1,r(width)))
def line(im,pts,fill,width=1):ImageDraw.Draw(im).line([xy(p) for p in pts],fill=fill,width=max(1,r(width)))
def rect(im,a,b,c,d,fill):ImageDraw.Draw(im).rectangle((r(a),r(b),r(c),r(d)),fill=fill)
def tint(tex,f):
    return ImageEnhance.Brightness(tex).enhance(f)
def face(im,tex,pts,f):
    # True affine mapping on each cuboid face; front texture pixels retain
    # the project's original artwork. The side faces have directional shading.
    p0,p1,p2,p3=[xy(p) for p in pts];ux,uy=p1[0]-p0[0],p1[1]-p0[1];vx,vy=p3[0]-p0[0],p3[1]-p0[1]
    det=ux*vy-uy*vx
    if not det:return
    left,top=min(p[0] for p in (p0,p1,p2,p3)),min(p[1] for p in (p0,p1,p2,p3))
    right,bottom=max(p[0] for p in (p0,p1,p2,p3)),max(p[1] for p in (p0,p1,p2,p3))
    if right<=left or bottom<=top:return
    tw,th=tex.size; ax=vy*tw/det;ay=-vx*tw/det;bx=-uy*th/det;by=ux*th/det
    mapped=tint(tex,f).transform((right-left+1,bottom-top+1),Image.Transform.AFFINE,(ax,ay,ax*(left-p0[0])+ay*(top-p0[1]),bx,by,bx*(left-p0[0])+by*(top-p0[1])),resample=B)
    mask=Image.new('L',mapped.size);ImageDraw.Draw(mask).polygon([(x-left,y-top) for x,y in (p0,p1,p2,p3)],fill=255)
    mapped.putalpha(mask); im.alpha_composite(mapped,(left,top))
def box(im,x,y,w,h,d,tex=stone,brightness=1):
    if w<1 or h<1:return
    dx=d;dy=-d*.56
    face(im,tex,[(x,y),(x+w,y),(x+w+dx,y+dy),(x+dx,y+dy)],1.22*brightness)
    face(im,tex,[(x+w,y),(x+w+dx,y+dy),(x+w+dx,y+h+dy),(x+w,y+h)],.54*brightness)
    face(im,tex,[(x,y),(x+w,y),(x+w,y+h),(x,y+h)],.91*brightness)
    line(im,[(x,y+h),(x+w,y+h),(x+w+dx,y+h+dy)],(13,15,20,255),.8)
    line(im,[(x,y),(x+w,y)],(184,155,121,160),.65)
def beam(im,x,y,w,h,d=6,bright=1):
    box(im,x,y,w,h,d,wood_h if w>h else wood,bright)
def bolt(im,x,y):
    rect(im,x-1,y-1,x+1,y+1,(38,40,44,255));rect(im,x-1,y-1,x,y,(172,177,177,255))
def diagonal(im,x,y,x2,y2,w,bright=1):
    dx=x2-x;dy=y2-y;q=math.hypot(dx,dy);nx=-dy*w/q/2;ny=dx*w/q/2
    pts=[(x+nx,y+ny),(x2+nx,y2+ny),(x2-nx,y2-ny),(x-nx,y-ny)]
    face(im,wood,pts,bright)
    line(im,[(x+nx,y+ny),(x2+nx,y2+ny)],(180,111,56,255),1)
def glow(im,x,y,radius,clr=(255,140,51),alpha=100):
    sz=r(radius*2); g=Image.new('RGBA',(sz,sz));pix=g.load();mid=sz/2
    for yy in range(sz):
        for xx in range(sz):
            f=max(0,1-math.hypot(xx-mid,yy-mid)/mid)
            pix[xx,yy]=(*clr,int(alpha*f*f))
    im.alpha_composite(g,(r(x-radius),r(y-radius)))
def lantern(im,x,y,lvl=1):
    glow(im,x+6,y+10,29+(4 if lvl>=6 else 0),alpha=95)
    line(im,[(x+6,y-8),(x+6,y+1)],(117,92,62,255),2)
    box(im,x,y+1,13,4,3,steel,.74)
    box(im,x+1,y+6,10,15,2,brass,1.1)
    rect(im,x+3,y+8,x+9,y+19,(255,197,47,255));rect(im,x+4,y+11,x+7,y+16,(255,245,172,255))
    box(im,x,y+21,13,4,3,steel,.77)
def crate(im,x,y,w=29,h=27,braced=True):
    box(im,x,y,w,h,7,wood,.95)
    for xx in (x+2,x+w-5):beam(im,xx,y+1,3,h-2,1,1.15)
    for yy in (y+2,y+h-5):beam(im,x+1,yy,w-2,3,1,1.11)
    if braced:diagonal(im,x+5,y+h-5,x+w-5,y+5,3,.8)
    for xx in (x+4,x+w-4):bolt(im,xx,y+5);bolt(im,xx,y+h-4)
def rock(im,x,y,w=22,h=18,d=10,mat=dark,bright=.86):
    box(im,x,y,w,h,d,mat,bright)
def rubble(im,rank,offset=0):
    rr=random.Random(290+offset)
    for i in range(max(0,8-rank*2)):
        x=rr.randint(12,187);y=rr.randint(183,202);w=rr.randint(10,23)
        rock(im,x,y,w,rr.randint(6,15),rr.randint(5,10),stone if i%2 else dark,.72+rr.random()*.16)
def item(im,tex,x,y,w,h):
    im.alpha_composite(tex.resize((r(w),r(h)),L),(r(x),r(y)))
def floor(im,rank,style=0):
    # Irregular dark foundation; restoration adds clean stone facing,
    # then brushed brass edging and real bolts.
    for j in range(7):
        x=8+j*27
        rock(im,x,202,26,13,10,stone if rank>2 else dark,.9 if rank>2 else .74)
    if rank>=1:
        for j in range(6):rock(im,11+j*30,197,29,5,9,stone,.95)
    if rank>=6:
        box(im,10,204,186,3,4,brass,.84)
        for i in range(4):bolt(im,27+i*49,206)
def shelter(im,rank,x=16,y=82,w=170,h=116):
    # Tall 3D timber structure increasingly complete at ranks 1/3/6/10.
    if rank==0:
        beam(im,x+5,y+37,12,h-37,6,.48)
        diagonal(im,x+8,y+46,x+w-4,y+99,12,.48)
        diagonal(im,x+42,y+102,x+w-10,y+69,10,.53)
        return
    beam(im,x+6,y+6,13,h-6,9,.80 if rank<3 else 1.03)
    if rank>=2:beam(im,x+w-22,y+6,13,h-6,9,1.02)
    if rank>=3:
        beam(im,x+2,y, w-5,14,10,1.1)
        diagonal(im,x+20,y+18,x+50,y+41,9,.81)
        diagonal(im,x+w-21,y+18,x+w-54,y+41,9,.86)
    else:beam(im,x+1,y+4,65,11,6,.73)
    if rank>=4:
        # Wooden roof tiles on a slightly raised sloping row.
        for j in range(5):beam(im,x-3+j*34,y-8,34,8,14,1.03)
    if rank>=6:
        for xx in (x+6,x+w-22):box(im,xx-1,y+12,15,8,2,steel,.9);bolt(im,xx+7,y+16)
    if rank>=8:
        box(im,x+6,y+58,13,5,2,brass,.95);box(im,x+w-22,y+58,13,5,2,brass,.95)
    if rank>=10:
        beam(im,x+1,y-15,w-3,6,9,1.15);box(im,x+65,y-4,38,5,3,brass,1.05)
def forge(rank):
    im=Image.new('RGBA',(r(208),r(226)));floor(im,rank)
    shelter(im,rank,16,92,173,110)
    if rank==0:
        # Broken, cold furnace; missing flue and collapsed roof.
        rock(im,92,166,55,34,13,dark,.72);rock(im,123,150,22,17,8,stone,.61)
        rect(im,103,176,132,195,(13,17,22,255));rubble(im,rank,1);return im
    if rank>=3:glow(im,128,169,61,alpha=105 if rank<6 else 133)
    furnace_w=49 if rank<6 else 63
    fx=101 if rank<6 else 92
    # Stacked stone furnace with layered lintel, deeply inset opening.
    for row in range(4):
        yy=199-(row+1)*16
        for j in range(3):rock(im,fx+j*furnace_w/3,yy,furnace_w/3-1,15,9,stone if rank>=3 else dark,.92)
    box(im,fx-4,128,furnace_w+8,9,13,stone,.98)
    height=31+rank*4
    for k in range(math.ceil(height/13)):
        yy=128-(k+1)*13
        box(im,fx+17,yy,23+(4 if rank>=6 else 0),12,8,dark if rank<3 else stone,.93)
    if rank>=10:box(im,fx+12,128-math.ceil(height/13)*13-5,35,6,11,brass,1.1)
    rect(im,fx+8,164,fx+furnace_w-7,194,(15,13,12,255))
    if rank>=3:
        for k in range(4):
            fw=34-k*7;xx=fx+furnace_w/2-fw/2;yy=188-k*7
            rect(im,xx,yy,xx+fw,194,(235,77+30*k,10+29*k,255))
        for xx in range(int(fx+12),int(fx+furnace_w-8),7):rect(im,xx,187,xx+2,193,(255,233,113,255))
    box(im,fx-2,193,furnace_w+4,6,10,steel,.64 if rank<3 else .94)
    if rank>=1:
        rock(im,23,184,30,16,8,dark);item(im,anvil,20,163,47,30)
    if rank>=2:crate(im,52,171,24,29)
    if rank>=4:lantern(im,28,112,rank)
    if rank>=5:rock(im,160,184,18,16,7,ore['coal_ore'],1)
    if rank>=6:
        beam(im,18,152,55,7,7,1.07);box(im,37,144,14,8,3,steel,1.05)
    if rank>=7:rock(im,172,168,17,16,7,ore['copper_ore'],1)
    if rank>=8:box(im,fx+1,156,furnace_w-1,4,4,brass,1.2)
    if rank>=9:lantern(im,174,124,rank)
    rubble(im,rank,1);return im
def wheel(im,x,y,radius,lvl):
    d=ImageDraw.Draw(im)
    d.ellipse((r(x-radius),r(y-radius),r(x+radius),r(y+radius)),fill=(15,20,26),outline=(171,166,156),width=r(2))
    d.ellipse((r(x-radius+4),r(y-radius+4),r(x+radius-4),r(y+radius-4)),fill=(59,67,74),outline=(91,103,114),width=r(1))
    for j in range(6):
        a=j*math.tau/6;line(im,[(x,y),(x+math.cos(a)*(radius-4),y+math.sin(a)*(radius-4))],(170,165,148),2)
    d.ellipse((r(x-4),r(y-4),r(x+4),r(y+4)),fill=(175,140,77),outline=(44,36,22),width=r(1))
def lift(rank):
    im=Image.new('RGBA',(r(208),r(226)));floor(im,rank)
    # Vertical shaft, solid timber frame and changed cage/equipment by rank.
    rect(im,53,43,161,199,(11,16,23,235))
    for j in range(5):
        rock(im,50,45+j*29,12,29,4,dark,.65)
        if rank>=3:rock(im,160,45+j*29,12,29,4,dark,.75)
    if rank==0:
        beam(im,33,90,16,110,9,.5);diagonal(im,43,99,157,184,14,.49);beam(im,73,187,64,10,8,.53)
        rubble(im,rank,2);return im
    top=52 if rank<6 else 32
    beam(im,34,top,15,199-top,11,1.00)
    if rank>=2:beam(im,163,top,15,199-top,11,1.06)
    else:beam(im,163,116,15,83,9,.62)
    if rank>=3:
        beam(im,23,top-5,164,15,14,1.13)
        diagonal(im,49,top+18,75,top+46,10,.86);diagonal(im,165,top+18,141,top+46,10,.83)
        wheel(im,110,top+17,17 if rank<6 else 22,rank)
        cage_y=152-rank*4
        line(im,[(97,top+34),(97,cage_y+1)],(150,145,124),2);line(im,[(123,top+34),(123,cage_y+1)],(195,189,155),2)
        beam(im,78,cage_y,66,8,7,1.03);beam(im,72,cage_y+49,79,9,9,1.03)
        for j in range(5):box(im,78+j*15,cage_y+8,4,41,2,steel,.9)
        if rank>=5:box(im,76,cage_y+34,72,5,3,brass,1.0);bolt(im,85,cage_y+36)
    else:beam(im,61,177,85,11,10,.82)
    if rank>=4:box(im,33,150,17,8,3,steel);bolt(im,41,154)
    if rank>=6:
        for xx in (34,163):
            box(im,xx-1,top+12,17,8,4,steel,1.05);box(im,xx+5,top+23,4,124,1,steel,.84)
        box(im,131,top-13,41,11,9,steel,.9);bolt(im,137,top-7)
    if rank>=7:lantern(im,21,top+48,rank)
    if rank>=8:wheel(im,145,top+22,9,rank)
    if rank>=9:lantern(im,185,top+78,rank)
    if rank>=10:
        box(im,70,top-16,68,11,13,brass,1.13)
        for x in (80,95,110,125):bolt(im,x,top-10)
    rubble(im,rank,2);return im
def storage(rank):
    im=Image.new('RGBA',(r(208),r(226)));floor(im,rank)
    shelter(im,rank,15,83,178,118)
    if rank==0:
        crate(im,91,178,31,20,False);rubble(im,rank,3);return im
    # Real crates added at each rank and expanded built-in shelving at 6/10.
    points=[(29,170,35,30),(72,171,34,29),(119,166,36,34),(68,139,32,31),(117,134,35,32),(160,173,26,27),(34,139,30,31),(156,144,27,29),(81,105,30,31),(121,101,34,32)]
    if rank>=6:
        beam(im,24,132,154,7,9,1.0)
        beam(im,24,163,154,7,9,1.0)
        beam(im,110,99,9,95,7,.98)
    if rank>=10:
        beam(im,26,98,149,7,8,1.09);box(im,71,79,65,8,4,brass,1.03)
    for i in range(rank):
        x,y,w,h=points[i];crate(im,x,y,w,h,True)
        if i>=6:box(im,x+7,y+7,w-14,4,2,steel,.94)
    if rank>=4:lantern(im,18,113,rank)
    if rank>=8:lantern(im,179,103,rank)
    rubble(im,rank,3);return im
def repair(rank):
    im=Image.new('RGBA',(r(208),r(226)));floor(im,rank)
    shelter(im,rank,15,85,176,115)
    if rank==0:
        diagonal(im,32,159,117,185,12,.48);rock(im,132,179,30,21,10,dark,.61);rubble(im,rank,4);return im
    item(im,bench,27,146,62,54)
    if rank>=2:
        rock(im,117,178,50,22,10,stone);item(im,anvil,117,145,56,36)
    if rank>=3:
        beam(im,35,130,136,9,10,1.06)
        box(im,37,125,133,4,9,steel,1.02)
    if rank>=4:lantern(im,25,109,rank)
    if rank>=5:
        for i in range(3):box(im,48+i*25,116,12,9,7,steel,.9)
    if rank>=6:
        beam(im,32,99,136,7,6,1.07)
        for i in range(3):
            x=53+i*31
            line(im,[(x,108),(x+9,122)],(193,162,100),3)
            box(im,x-6,107,13,5,2,steel,1.0)
        box(im,107,158,66,4,5,brass,1.0)
    if rank>=7:crate(im,85,171,25,28)
    if rank>=8:rock(im,153,187,17,13,5,ore['iron_ore'] if 'iron_ore' in ore else ore['copper_ore'],.95)
    if rank>=9:lantern(im,174,112,rank)
    if rank>=10:
        box(im,31,141,61,6,6,steel,1.18);box(im,118,173,48,5,4,brass,1.1)
    rubble(im,rank,4);return im
MODULES={'forge':forge,'lift':lift,'storage':storage,'repair':repair}
CELL=(312,339)
def make_sheet(name,fn):
    atlas=Image.new('RGBA',(CELL[0]*4,CELL[1]*3))
    for n in range(11):
        sprite=fn(n).resize(CELL,L);atlas.alpha_composite(sprite,((n%4)*CELL[0],(n//4)*CELL[1]))
    atlas.save(OUT/(name+'.png'),optimize=True)
def scenery():
    bg=Image.open(ASSET/'background_endless.png').convert('RGBA')
    # Existing approved cave art behind our authored architecture, uniform crop.
    bg=ImageOps.fit(bg,(r(424),r(522)),method=L,centering=(.5,.4));bg=ImageEnhance.Brightness(bg).enhance(.58)
    # Stone border/ledge arrangement makes the modules one cavern, not four cards.
    for i in range(7):
        y=20+i*33
        rock(bg,-14,y,26,31,11,moss if i==1 else dark,.67)
        rock(bg,405,y+9,25,31,10,dark,.54)
    for x in range(0,424,35):
        rock(bg,x,225,34,15,9,dark,.77);rock(bg,x,480,34,17,10,stone,.85)
    # Stair rail linking upper and lower cave floors in the center.
    # Structural columns and a continuous stair stringer support both levels.
    for j in range(6):
        rock(bg,18,240+j*39,19,39,9,dark,.58)
        rock(bg,388,240+j*39,19,39,9,dark,.58)
    for j in range(16):
        rock(bg,176+j*2.15,240+j*15,37,18,9,stone,.79)
    # Inlaid rails on the front floor and side crystals drawn from game stone.
    for j in range(9):
        y=488+j*4;t=(y-488)/33
        left=183-85*t;right=253+31*t
        line(bg,[(left-5,y),(right+7,y)],(110,69,33,255),3)
    line(bg,[(98,521),(183,488)],(154,160,164,255),3)
    line(bg,[(284,521),(253,488)],(154,160,164,255),3)
    for x,y,tex in [(13,67,ore['red_ore']),(389,186,ore['gold_ore']),(7,381,ore['diamond_ore'])]:
        rock(bg,x,y,23,19,7,tex,.93)
    return bg
if __name__=='__main__':
    for name,fn in MODULES.items():make_sheet(name,fn)
    scenery().save(OUT/'cavern.png',optimize=True)
    # Local non-scoring ambient illumination, placed under restored modules.
    light=Image.new('RGBA',(256,256));p=light.load()
    for y in range(256):
        for x in range(256):
            f=max(0,1-math.hypot(x-127.5,y-127.5)/128)
            p[x,y]=(255,154,62,int(100*f*f))
    light.save(OUT/'light.png',optimize=True)
    # Contact sheet used for human visual inspection, not part of game.
    preview=Image.new('RGB',(424*4,522),'#15171a')
    for i,n in enumerate((0,3,6,10)):
        bg=scenery();bg=bg.resize((424,522),L)
        for name,(x,y) in zip(MODULES,((4,12),(212,12),(4,266),(212,266))):
            sp=MODULES[name](n).resize((208,226),L);bg.alpha_composite(sp,(x,y))
        preview.paste(bg,(i*424,0))
    preview.save(ROOT.parent/'stage6-base-actual-art-stages.jpg',quality=95)

