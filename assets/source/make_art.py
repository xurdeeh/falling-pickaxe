"""Original source art, Falling Pickaxe. Run with Python 3 and Pillow. Offline / deterministic."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import random, math
BASE=Path(__file__).resolve().parents[1]
OUT=BASE.parent/'artifacts'
N=Image.Resampling.NEAREST

def hexrgb(s):return tuple(bytes.fromhex(s.lstrip('#')))
def delta(c,n):return tuple(max(0,min(255,x+n)) for x in c)
def mix(a,b,t):return tuple(round(x+(y-x)*t) for x,y in zip(a,b))
def rect(d,p,c):d.rectangle(p,fill=c)
def poly(d,p,c):d.polygon(p,fill=c)
def line(d,p,c,w=1):d.line(p,fill=c,width=w)
def save(im,name,size):im.resize(size,N).save(BASE/(name+'.png'),optimize=True)

# Block relief and strata. Mostly 3-9px shapes at 32x32; no speckle overlay.
CHIPS=[
 (-1,3,7,5,-4),(6,2,6,6,8),(13,-1,7,6,-3),(22,0,9,5,11),(30,5,5,7,-4),
 (0,10,5,6,-4),(7,8,7,7,9),(16,7,9,6,-5),(24,9,7,8,8),
 (-1,18,8,6,6),(8,17,5,6,-8),(15,15,7,5,7),(20,19,7,5,-7),
 (28,19,6,6,3),(3,25,7,7,-5),(11,24,7,6,8),(19,26,6,7,-4),(26,26,7,6,6)]
def chip(d,x,y,w,h,body,shadow,light,offset=1):
 outline=[(x+2,y),(x+w-2,y),(x+w-2,y+1),(x+w,y+1),(x+w,y+h-2),(x+w-2,y+h-2),(x+w-2,y+h),(x,y+h),(x,y+2),(x+2,y+2)]
 poly(d,[(a+offset,b+offset) for a,b in outline],shadow)
 poly(d,outline,body)
 rect(d,(x+2,y,x+w-2,y+1),light);rect(d,(x,y+2,x+1,y+h//2),light)
 rect(d,(x+w-3,y+h-1,x+w-2,y+h),mix(body,shadow,.4))
def stone_base(body,contrast=1.,seed=17):
 im=Image.new('RGB',(32,32),body);d=ImageDraw.Draw(im);rng=random.Random(seed)
 for x,y,w,h,grade in CHIPS:
  x+=rng.choice([0,0,0,1,-1]);y+=rng.choice([0,0,0,1,-1])
  g=int((grade+rng.randint(-6,4))*contrast)
  lo=delta(body,g-int(9*contrast));mi=delta(body,g+int(4*contrast));hi=delta(body,g+int(18*contrast))
  chip(d,x,y,w,h,mi,lo,hi)
  if (x+y)%3==0:rect(d,(x+2,y+2,x+w//2,y+3),mix(hi,mi,.4))
 # Very thin and irregular picture-frame depth; engine may draw the projected exterior.
 for i in range(32):
  top=im.getpixel((i,1)); bottom=im.getpixel((i,30)); left=im.getpixel((1,i)); right=im.getpixel((30,i))
  im.putpixel((i,0),delta(top,6));im.putpixel((i,31),delta(bottom,-16))
  im.putpixel((0,i),delta(left,4));im.putpixel((31,i),delta(right,-14))
 return im
# Exposed cobbles: distinct irregular interlocking stone faces and dark seams.
# These hand-authored polygons are original, not derived from an external texture.
def rubble_face(d,shape,color):
 main=hexrgb(color);a=shape[0];b=shape[1]
 poly(d,[(x+1,y+1) for x,y in shape],delta(main,-34))
 poly(d,shape,main)
 line(d,shape[:3],delta(main,17))
 # Subtle clipped interior pixel-clusters for weathered, not flat, surfaces.
 mask=Image.new('1',(32,32));md=ImageDraw.Draw(mask);md.polygon(shape,fill=1)
 cx=sum(x for x,y in shape)//len(shape);cy=sum(y for x,y in shape)//len(shape)
 rng=random.Random(cx*29+cy*73+sum(main))
 for dx,dy,shade in [(-2,-1,7),(0,1,-7),(2,-2,4)]:
  if rng.random()<.8:
   ww=rng.randint(1,3)
   for xx in range(cx+dx,cx+dx+ww):
    for yy in range(cy+dy,cy+dy+rng.randint(1,2)):
     if 1<=xx<31 and 1<=yy<31 and all(mask.getpixel((xx+sx,yy+sy)) for sx,sy in ((0,0),(-1,0),(1,0),(0,1),(0,-1))):
      d.point((xx,yy),delta(main,shade))
 x,y=shape[1]
 if x>a[0]:line(d,[(a[0]+1,a[1]+1),(x-1,y+1)],delta(main,7))
stone=Image.new('RGB',(32,32),'#545e67');d=ImageDraw.Draw(stone)
for shape,col in [
 ([(0,0),(7,0),(9,2),(8,6),(5,8),(0,7)],'878e94'),
 ([(10,0),(18,0),(19,3),(16,7),(11,6),(9,4)],'767f88'),
 ([(20,0),(29,0),(31,3),(31,7),(26,8),(21,6),(19,4)],'91979e'),
 ([(0,10),(4,9),(9,10),(11,14),(7,17),(2,16),(0,14)],'7d8790'),
 ([(12,9),(19,8),(22,11),(22,15),(18,18),(12,17),(10,13)],'8b9199'),
 ([(24,10),(31,9),(31,17),(27,20),(23,17),(23,13)],'757f89'),
 ([(0,19),(5,18),(10,20),(11,25),(6,28),(0,26)],'90989f'),
 ([(12,20),(18,20),(21,18),(23,22),(22,27),(17,28),(12,26)],'747d87'),
 ([(25,21),(31,20),(31,29),(26,30),(23,27),(23,24)],'8c959f'),
 ([(6,29),(11,27),(16,30),(16,31),(6,31)],'7c858e'),
 ([(0,28),(5,30),(5,31),(0,31)],'77818a'),
 ([(18,30),(22,28),(25,31),(18,31)],'8a9299')]:
 rubble_face(d,shape,col)
line(d,[(0,31),(31,31)],'#505963');save(stone,'stone',(64,64))

# Compact dark shale plates, staggered horizontally to contrast with cobble.
dark=Image.new('RGB',(32,32),'#343b47');d=ImageDraw.Draw(dark)
for shape,col in [
 ([(0,0),(12,0),(13,2),(10,5),(2,5),(0,3)],'515964'),
 ([(14,0),(20,0),(22,2),(20,6),(14,6),(11,4)],'474f5b'),
 ([(24,0),(31,0),(31,5),(27,6),(22,4),(22,2)],'535966'),
 ([(0,7),(8,7),(11,9),(9,12),(1,12),(0,11)],'434b58'),
 ([(12,8),(23,8),(25,11),(21,15),(12,14),(9,12)],'565c68'),
 ([(26,7),(31,7),(31,15),(25,14),(24,11)],'444c59'),
 ([(0,14),(8,14),(12,17),(8,20),(0,20)],'525968'),
 ([(13,16),(22,16),(26,18),(24,22),(17,23),(11,20)],'484e5c'),
 ([(27,17),(31,17),(31,23),(25,23),(25,20)],'575e6a'),
 ([(0,22),(7,22),(10,25),(8,28),(0,28)],'464c59'),
 ([(11,23),(20,25),(21,29),(17,31),(9,31),(9,28)],'565d6a'),
 ([(24,25),(31,25),(31,31),(21,31),(21,28)],'444c59'),
 ([(0,30),(7,30),(8,31),(0,31)],'4e5562')]:
 rubble_face(d,shape,col)
line(d,[(0,31),(31,31)],'#303642');save(dark,'dark_stone',(64,64))
dirt=stone_base(hexrgb('725643'),.92,33);save(dirt,'dirt',(64,64))

def ore(name,palette,layout):
 im=stone_base(hexrgb('444c55'),.58,92); d=ImageDraw.Draw(im)
 outline,shade,main,light,glint=map(hexrgb,palette)
 for x,y,w,h in layout:
  if w<5 or h<4:
   rect(d,(x+1,y+1,x+w,y+h),outline);rect(d,(x,y,x+w-1,y+h-1),shade);rect(d,(x,y,x+w-2,y+h-2),main);line(d,[(x,y),(x+w-2,y)],light);continue
  # Each vein sits in a dark fissure; a few planes give weight without floating gems.
  corners=[(x+1,y),(x+w-2,y),(x+w-2,y+1),(x+w,y+1),(x+w,y+h-2),
           (x+w-2,y+h-2),(x+w-2,y+h),(x+1,y+h),(x+1,y+h-1),(x-1,y+h-1),(x-1,y+2),(x+1,y+2)]
  poly(d,[(a+1,b+1) for a,b in corners],outline);poly(d,corners,shade)
  rect(d,(x,y+2,x+w-3,y+h-2),main);rect(d,(x+1,y,x+w-3,y+1),light)
  rect(d,(x,y+2,x+1,y+h-2),light);rect(d,(x+1,y,x+w//2,y),glint)
  if w>7:rect(d,(x+2,y+2,x+4,y+h//2),mix(main,light,.55))
 save(im,name,(64,64))
ore('gold_ore',('5d4933','c57127','f19c30','ffcb58','ffe39a'),
 [(3,3,3,3),(19,3,5,3),(7,9,7,5),(24,12,3,3),(3,19,4,3),(17,20,9,5),(9,27,3,2)])
ore('red_ore',('51343a','a72f30','d34840','ee6751','ff9272'),
 [(6,4,3,2),(22,4,5,3),(6,11,6,6),(21,15,3,3),(3,24,6,4),(14,24,3,3),(23,22,5,6)])
# Extended mineral families and overburden. Their hues, silhouettes and spacing
# are deliberately authored independently, while using the existing stone matrix.
def angular_veins(name, palette, pieces, style='shard', base='4c5460', seed=92):
 im=stone_base(hexrgb(base),.57,seed);d=ImageDraw.Draw(im)
 outline,shade,main,light,glint=map(hexrgb,palette)
 for x,y,w,h in pieces:
  if style=='chip':
   shape=[(x+2,y),(x+w-1,y),(x+w-1,y+1),(x+w,y+2),(x+w-1,y+h-1),
          (x+w-3,y+h),(x+1,y+h),(x,y+h-1),(x,y+2),(x+2,y+2)]
   face=[(x+2,y+1),(x+w-2,y+1),(x+w-1,y+2),(x+w-2,y+h-2),(x+1,y+h-2),(x+1,y+2)]
   lit=[(x+2,y+1),(x+w-2,y+1),(x+w-2,y+2),(x+2,y+2),(x+1,y+3),(x+1,y+2)]
  elif style=='shard':
   shape=[(x+w//2,y),(x+w-2,y+1),(x+w,y+3),(x+w,y+h-2),(x+w//2+1,y+h),
          (x+1,y+h-1),(x,y+h-3),(x,y+3),(x+2,y+1)]
   face=[(x+w//2,y+1),(x+w-2,y+2),(x+w-1,y+3),(x+w-1,y+h-3),(x+w//2,y+h-1),
         (x+1,y+h-2),(x+1,y+3),(x+2,y+2)]
   lit=[(x+w//2,y+1),(x+w-2,y+2),(x+w//2+1,y+3),(x+1,y+h-3),(x+1,y+3)]
  elif style=='crystal':
   shape=[(x+w//2,y),(x+w-2,y+1),(x+w,y+3),(x+w-1,y+h-1),
          (x+w//2,y+h),(x+1,y+h-1),(x,y+3),(x+2,y+1)]
   face=[(x+w//2,y+1),(x+w-2,y+2),(x+w-2,y+h-2),(x+w//2,y+h-1),(x+1,y+h-2),(x+1,y+3)]
   lit=[(x+w//2,y+1),(x+w//2,y+h-2),(x+1,y+h-2),(x+1,y+3)]
  else:
   raise ValueError(style)
  poly(d,[(a+1,b+1) for a,b in shape],outline);poly(d,shape,shade);poly(d,face,main);poly(d,lit,light)
  if w>=5:rect(d,(x+w//2-1,y+1,x+w//2,y+1),glint)
  else:im.putpixel((x+w//2,y+1),glint)
 save(im,name,(64,64))

# Coal: almost-black matte slivers against a lighter host; distinct not obsidian.
angular_veins('coal_ore',('343940','22262c','32373e','50535c','666973'),
 [(4,3,7,5),(21,4,5,4),(14,11,8,7),(4,18,6,6),(23,22,6,5),(15,26,4,3)],
 'chip',base='777c87',seed=46)
# Iron: broad worn pale brown seams, cream highlights rather than metallic gold.
angular_veins('iron_ore',('5e5350','8f7863','b29b7f','d6bea0','ead5b4'),
 [(4,4,9,5),(20,6,6,4),(11,12,7,5),(24,17,5,4),(5,23,7,5),(17,26,5,4)],
 'chip',base='5b6069',seed=48)
# Copper: rust orange veins with small deposits of blue-green oxidized patina.
im=stone_base(hexrgb('505960'),.65,57);d=ImageDraw.Draw(im)
for x,y,w,h,color,oxidized in [
 (5,4,7,5,'b36c4c',False),(20,4,6,4,'5e9882',True),
 (12,12,8,6,'b66b49',False),(24,14,4,3,'79aa91',True),
 (3,19,6,5,'679883',True),(17,24,7,5,'bc7955',False),(7,27,3,3,'cb8962',False)]:
 main=hexrgb(color);lo=delta(main,-27);hi=delta(main,26)
 if w<5 or h<4:
  rect(d,(x,y,x+w-1,y+h-1),lo);rect(d,(x,y,x+w-2,y+h-2),main);line(d,[(x,y),(x+w-2,y)],hi)
 else:chip(d,x,y,w,h,main,lo,hi)
 if w>=6:
  if oxidized:rect(d,(x+w-2,y+2,x+w-1,y+3),'#bc7955')
  else:rect(d,(x+2,y+h-1,x+4,y+h),'#609580')
save(im,'copper_ore',(64,64))
# Cobalt-blue lapis: irregular wider plates.
angular_veins('lapis_ore',('303d61','293e79','3c5da4','6488c8','92abd9'),
 [(4,3,6,5),(14,7,9,5),(25,4,4,4),(5,18,5,4),(20,19,9,7),(9,26,5,4)],
 'chip',base='525c68',seed=70)
# Emerald: smaller isolated green column-like crystals.
angular_veins('emerald_ore',('2c5047','226e58','36a976','68cc90','acdfb6'),
 [(6,4,5,8),(20,3,5,7),(14,13,5,7),(3,21,5,6),(24,22,5,7),(14,27,3,4)],
 'crystal',base='454f5a',seed=72)
# Diamond: cool broad, compact pale cyan facets.
angular_veins('diamond_ore',('385c71','367f97','68bcd0','a1e4eb','d1f6f1'),
 [(4,4,7,7),(22,5,6,6),(13,14,7,5),(5,23,6,5),(23,22,6,6)],
 'shard',base='495460',seed=78)
# Solid amethyst block: interlocked purple crystal faces, not ore set in stone.
# Sparse bright facet edges and subdued purple shadows keep it readable at tile size.
amethyst=Image.new('RGB',(32,32),'#644477');d=ImageDraw.Draw(amethyst)
crystals=[
 ((-3,0,13,12),'8860a8'),((10,-2,10,12),'9a72bd'),((20,-2,14,13),'79569e'),
 ((0,10,10,11),'a178bd'),((10,10,13,13),'8963b1'),((23,9,10,13),'a47fca'),
 ((-3,21,12,13),'815ba6'),((9,23,11,10),'b28ed6'),((20,22,14,13),'79539e')]
for (x,y,w,h),base in crystals:
 c=hexrgb(base)
 shape=[(x+w//2,y),(x+w-2,y+2),(x+w,y+5),(x+w-2,y+h-2),
        (x+w//2,y+h),(x+1,y+h-2),(x,y+5),(x+2,y+2)]
 poly(d,[(a+1,b+1) for a,b in shape],'#563764')
 poly(d,shape,c)
 poly(d,[(x+w//2,y),(x+w-2,y+2),(x+w//2,y+h//2),(x+2,y+2)],mix(c,hexrgb('d4b8e3'),.45))
 poly(d,[(x+w//2,y+h//2),(x+w-2,y+2),(x+w,y+5),(x+w-2,y+h-2),
         (x+w//2,y+h)],mix(c,hexrgb('563c76'),.38))
 poly(d,[(x+2,y+2),(x+w//2,y+h//2),(x+w//2,y+h),(x+1,y+h-2),(x,y+5)],
      mix(c,hexrgb('bc9bdb'),.2))
 line(d,[(x+2,y+2),(x+w//2,y)],mix(c,hexrgb('ebd6f5'),.55))
line(d,[(0,31),(31,31)],'#644477');save(amethyst,'amethyst_ore',(64,64))

# Grass: a deep but ragged, multitone sod cap over the existing earthen matrix.
im=dirt.copy();d=ImageDraw.Draw(im)
sod=[(0,0),(31,0),(31,7),(30,7),(30,9),(27,9),(27,8),(24,8),(24,10),(21,10),
     (21,8),(18,8),(18,7),(15,7),(15,10),(12,10),(12,9),(8,9),(8,7),(5,7),
     (5,9),(2,9),(2,8),(0,8)]
poly(d,[(x,y+1) for x,y in sod],'#4a5330');poly(d,sod,'#53763b')
poly(d,[(0,0),(31,0),(31,5),(29,5),(29,6),(26,6),(26,5),(23,5),(23,7),(20,7),
        (20,6),(17,6),(17,5),(14,5),(14,7),(11,7),(11,5),(8,5),(8,4),(4,4),(4,6),(0,6)],'#739b4a')
for x,y,w,c in [(0,1,6,'#8bad5e'),(8,0,7,'#91b467'),(18,1,6,'#8ab05d'),(25,1,5,'#8aad5b'),
                (3,4,4,'#82a853'),(13,3,5,'#88ac52'),(22,4,3,'#83a756')]:
 rect(d,(x,y,x+w-1,y+1),c)
save(im,'grass',(64,64))

# Gravel: subdued warm and cool pebbles, broken outlines; no fine noise.
im=Image.new('RGB',(32,32),'#68615e');d=ImageDraw.Draw(im);rng=random.Random(310)
for y in range(-2,33,5):
 for x in range(-3+(y%3),33,6):
  xx=x+rng.randint(-1,1);yy=y+rng.randint(-1,1);w=rng.randint(3,5);h=rng.randint(3,5)
  body=hexrgb(rng.choice(['8e8d88','8d847a','a09b92','777e83','77716c','9c948b','727477']))
  pts=[(xx+1,yy),(xx+w-1,yy),(xx+w,yy+1),(xx+w,yy+h-2),
       (xx+w-2,yy+h),(xx+1,yy+h),(xx,yy+h-1),(xx,yy+2)]
  poly(d,[(a+1,b+1) for a,b in pts],delta(body,-29));poly(d,pts,body)
  line(d,[(xx+1,yy),(xx+w-1,yy)],delta(body,16))
  if w>=4:line(d,[(xx+1,yy+1),(xx,yy+2)],delta(body,10))
line(d,[(0,31),(31,31)],'#554f50');save(im,'gravel',(64,64))

# Obsidian: purplish dark, interlocking fractured glass plates, matte overall.
im=stone_base(hexrgb('373343'),.48,33);d=ImageDraw.Draw(im)
for pts in [
 [(1,2),(11,0),(11,3),(15,6),(10,12),(4,10),(0,6)],
 [(16,0),(26,1),(31,5),(29,10),(22,11),(18,6)],
 [(1,13),(6,12),(14,15),(16,19),(10,24),(5,20),(0,20)],
 [(18,13),(24,12),(31,14),(30,22),(26,25),(20,22),(16,17)],
 [(0,24),(7,23),(11,26),(16,29),(11,31),(0,31)],
 [(18,25),(23,24),(28,27),(31,26),(31,31),(18,31),(16,29)]]:
 rng=random.Random(sum(a+b for a,b in pts));basec=hexrgb(rng.choice(['3c374c','433c51','332e40','413949']))
 poly(d,[(x+1,y+1) for x,y in pts],'#242233');poly(d,pts,basec)
 line(d,pts[:3],delta(basec,11));line(d,pts[2:4],delta(basec,5))
line(d,[(0,31),(31,31)],'#282538')
save(im,'obsidian',(64,64))

# Red sticks / paper band, with bespoke block lettering, precisely T-N-T.
im=Image.new('RGB',(32,32),'#8f292b');d=ImageDraw.Draw(im)
for x,w,b,h in [(0,6,'#ac342e','#ce4840'),(6,7,'#bd372e','#d94c3e'),(13,6,'#a72f2d','#c7463d'),(19,7,'#b93a30','#ce483a'),(26,6,'#a6322c','#c54435')]:
 rect(d,(x,0,x+w-1,31),b);rect(d,(x+1,1,x+2,30),h);line(d,[(x+w-1,0),(x+w-1,31)],'#872a2b')
line(d,[(0,1),(31,1)],'#df5b46');rect(d,(0,8,31,22),'#9a6552')
rect(d,(0,9,31,21),'#ddd2b9');rect(d,(0,9,31,10),'#efe3c9');line(d,[(0,21),(31,21)],'#baab96')
letters={'T':['11111','11111','00100','00100','00100','00100','00100'],'N':['11001','11001','11101','10101','10111','10011','10011']}
for j,k in enumerate('TNT'):
 for yy,row in enumerate(letters[k]):
  for xx,v in enumerate(row):
   if v=='1':im.putpixel((6+j*7+xx,12+yy),hexrgb('2a2828'))
line(d,[(0,31),(31,31)],'#752526');save(im,'tnt',(64,64))

# Compact orthographic isometric steel pick: its head turns a corner; body points down-right.
im=Image.new('RGBA',(32,32));d=ImageDraw.Draw(im)
# Shaft silhouette and two bevels. Parallel stepped contours stay legible in motion.
shaft=[(8,10),(10,8),(12,9),(28,25),(28,27),(26,29),(24,29),(8,13)]
poly(d,shaft,'#382c27')
poly(d,[(9,10),(11,9),(27,25),(27,27),(25,28),(9,12)],'#754021')
poly(d,[(10,10),(11,9),(27,25),(25,26),(10,12)],'#a95729')
for i,col in [(1,'#c67536'),(5,'#c26b30'),(9,'#bc642d'),(13,'#c37134')]:
 x,y=10+i,10+i
 poly(d,[(x,y),(x+1,y-1),(x+3,y+1),(x+3,y+2),(x+1,y+3)],col)
 line(d,[(x-1,y+2),(x+1,y+4)],'#6a3922')
# Shorter, tapered tips rather than a square right-angle bracket.
edge=[(2,23),(2,15),(3,15),(3,12),(4,12),(4,9),(6,9),(6,7),(8,7),(8,5),(11,5),
      (11,4),(14,4),(14,3),(24,3),(26,5),(26,7),(24,8),(16,8),(16,9),(12,9),(12,11),
      (10,11),(10,12),(8,12),(8,15),(7,15),(7,19),(6,19),(6,23),(4,25)]
poly(d,edge,'#104248')
poly(d,[(3,22),(3,15),(4,15),(4,12),(5,12),(5,9),(7,9),(7,7),(9,7),(9,5),(13,5),
        (13,4),(24,4),(25,5),(24,6),(15,6),(15,7),(11,7),(11,9),(9,9),(9,11),(7,11),(7,14),
        (6,14),(6,18),(5,18),(5,22),(4,23)],'#209c9c')
rect(d,(14,4,23,5),'#53cdca');rect(d,(9,6,13,7),'#59d9cc');rect(d,(6,9,8,10),'#70dbce')
rect(d,(4,12,5,14),'#4fc3bc');rect(d,(3,16,4,20),'#36aba9')
rect(d,(16,6,23,7),'#197f86');line(d,[(13,4),(18,4)],'#90e9d8')
# warm side of hub, intentionally limited to two pixels.
im=im.resize((128,128),N)
# Enforce center registration of nontransparent silhouette (pivot at 64,64).
bb=im.getbbox();shift=(64-(bb[0]+bb[2])//2,64-(bb[1]+bb[3])//2)
ax=Image.new('RGBA',im.size);ax.alpha_composite(im,shift);ax.save(BASE/'pickaxe.png',optimize=True)
im=Image.new('RGBA',(16,16));d=ImageDraw.Draw(im)
mask=[(1,3),(2,3),(2,2),(5,2),(5,3),(7,3),(7,4),(8,4),(8,3),(10,3),(10,2),(13,2),(13,3),(14,3),(14,4),(15,4),(15,8),(14,8),(14,9),(13,9),(13,10),(12,10),(12,11),(11,11),(11,12),(10,12),(10,13),(9,13),(9,14),(7,14),(7,13),(6,13),(6,12),(5,12),(5,11),(4,11),(4,10),(3,10),(3,9),(2,9),(2,8),(1,8)]
poly(d,mask,'#3b242c')
poly(d,[(2,4),(3,3),(5,3),(8,6),(11,3),(13,3),(14,5),(14,7),(8,13),(2,7)],'#c93a36')
poly(d,[(3,4),(5,4),(8,7),(11,4),(13,4),(13,7),(8,11),(3,7)],'#ef5246')
rect(d,(3,4,4,5),'#ffb48e');im.putpixel((5,4),hexrgb('ff8d70')+(255,))
save(im,'heart',(32,32))

# Flat layered landscape, algorithmically authored silhouette/planes, original and sans noise.
W,H=480,1040
bg=Image.new('RGB',(W,H));d=ImageDraw.Draw(bg)
a,b=hexrgb('9dc9ed'),hexrgb('c5dfdf')
for y in range(H):
 t=min(1.,y/(H*.85));line(d,[(0,y),(W-1,y)],mix(a,b,t))
def ridge(points,color,facets):
 poly(d,points+[(W,H),(0,H)],color)
 for verts,col in facets:poly(d,verts,col)
ridge([(-10,462),(48,413),(84,430),(148,369),(194,343),(226,323),(272,347),(311,313),(364,267),(413,207),(453,188),(480,206)],
 '#93b9cc',[
 ([(157,364),(226,323),(219,371),(178,399)],'#9dc1d0'),
 ([(311,313),(364,267),(413,207),(401,249),(364,292)],'#9fc3d1'),
 ([(401,249),(413,207),(453,188),(444,219)],'#a5c7d4'),
 ([(453,188),(480,206),(480,291),(450,261),(444,219)],'#8bafc5')])
ridge([(-10,539),(52,474),(86,452),(132,465),(187,432),(248,395),(300,348),(353,295),(384,302),(418,329),(453,358),(480,375)],
 '#779dbb',[
 ([(248,395),(300,348),(353,295),(338,334),(318,362)],'#88aec6'),
 ([(353,295),(384,302),(418,329),(453,358),(406,343),(379,322)],'#739ab9'),
 ([(86,452),(132,465),(108,477),(59,507)],'#81a7c0')])
ridge([(-10,620),(49,589),(112,551),(158,534),(215,548),(260,530),(316,486),(354,477),(390,435),(428,413),(461,392),(485,391)],
 '#75a9a7',[
 ([(316,486),(354,477),(390,435),(428,413),(407,443),(375,467),(358,490)],'#86b4a8'),
 ([(428,413),(461,392),(485,391),(485,419),(457,417)],'#83b6aa')])
ridge([(-10,710),(45,680),(83,667),(126,638),(159,617),(209,600),(255,572),(293,553),(321,535),(344,536),(372,549),(410,570),(454,577),(485,559)],
 '#579991',[
 ([(159,617),(209,600),(255,572),(293,553),(321,535),(308,557),(259,582),(218,612)],'#64a69a'),
 ([(321,535),(344,536),(372,549),(359,558),(325,554)],'#69a89a'),
 ([(410,570),(454,577),(485,559),(485,577),(448,597)],'#50958e')])
ridge([(-10,865),(50,835),(85,822),(128,797),(172,786),(207,759),(241,751),(277,728),(317,720),(359,694),(405,681),(447,672),(480,652)],
 '#4c8b83',[
 ([(277,728),(317,720),(359,694),(405,681),(390,696),(350,701),(309,732)],'#549287'),
 ([(405,681),(447,672),(480,652),(480,678),(448,685)],'#55958a')])
def tree(x,y,h,col):
 # Tapered simple bough wedges, no detailed foliage at this distance.
 w=int(h*.19)
 for f,g,m in [(0,.46,.56),(.22,.71,.80),(.43,.91,1)]:
  poly(d,[(x,y+int(h*f)),(x+int(w*m),y+int(h*g)),(x-int(w*m),y+int(h*g))],col)
 rect(d,(x-1,y+int(h*.84),x+1,y+h),col)
rng=random.Random(479)
ground=[]
for x in range(-10,491,10):
 y=int(879+16*math.cos(x/53)-.09*x+10*math.sin(x/76));ground.append((x,y))
 if rng.random()<.54:tree(x+rng.randrange(-3,4),y-rng.randrange(15,29),rng.randrange(23,39),'#47867f')
ridge(ground,'#488780',[])
ground=[]
for x in range(-12,493,9):
 y=int(998-.16*x+19*math.sin(x/58));ground.append((x,y))
 if rng.random()<.79:
  h=rng.randrange(30,60);tree(x+rng.randrange(-3,3),y-h+4,h,'#3c7773')
ridge(ground,'#3c7773',[]);bg.save(BASE/'background.png',optimize=True)

# Standalone art-swatch sheet; intentionally not a gameplay mock-up.
OUT.mkdir(exist_ok=True)
sheet=Image.new('RGB',(1008,798),'#19242a');d=ImageDraw.Draw(sheet)
try:ft=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',14);ftb=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',22)
except OSError:ft=ftb=ImageFont.load_default()
d.text((24,16),'FALLING PICKAXE  /  MATERIAL STUDY',font=ftb,fill='#dfefe9')
d.text((25,47),'Asset sheet   ·   original textures and sprites',font=ft,fill='#9bb4b6')
tiles=['stone','dark_stone','dirt','grass','gravel','obsidian','coal_ore','iron_ore','copper_ore','gold_ore','red_ore','lapis_ore','emerald_ore','diamond_ore','amethyst_ore','tnt']
for i,name in enumerate(tiles):
 col,row=i%4,i//4;x,y=24+col*159,84+row*137
 sheet.paste(Image.open(BASE/(name+'.png')).resize((104,104),N),(x,y))
 d.text((x,y+108),('AMETHYST BLOCK' if name=='amethyst_ore' else name.replace('_',' ').upper()),font=ft,fill='#e2e8e3')
sheet.paste(bg.resize((292,632),Image.Resampling.LANCZOS),(687,80));d.text((687,49),'LANDSCAPE',font=ft,fill='#e2e8e3')
for name,x,s,y in [('pickaxe',24,120,633),('heart',189,64,664)]:
 im=Image.open(BASE/(name+'.png')).resize((s,s),N);sheet.paste(im,(x,y),im)
 d.text((x,754),name.upper(),font=ft,fill='#e2e8e3')
sheet.save(OUT/'asset-contact-sheet.png',optimize=True)
