from PIL import Image,ImageDraw,ImageFilter,ImageOps,ImageEnhance
import numpy as np
from scipy.ndimage import distance_transform_edt
from pathlib import Path
import hashlib,json
# The user-approved 1536x1024 A/B/C concept is the original artwork source.
# Extract pixels, not a reconstruction; no labels or functional UI are baked.
# Only tiny marker regions are masked; their original artwork becomes a
# separate native sprite, and exact C ruin fragments supply physical layers.
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'assets/source/stage6-approved-A-B-C.png'
if not SRC.exists():SRC=ROOT.parent/'Falling-Pickaxe-Stage6-Base-Variants.png'
OUT=ROOT/'assets/base_restore';OUT.mkdir(exist_ok=True)
ORIGINAL=Image.open(SRC).convert('RGB')
A_BOX=(23,210,493,724)
A=ORIGINAL.crop(A_BOX)
W,H=A.size
L=Image.Resampling.LANCZOS
# Correct bounding boxes in A-local pixel coordinates. Separate original
# wrench badges; shape masks preserve the surrounding approved scene.
MARKS={
 'forge':(101,46,158,121),
 'lift':(341,97,394,168),
 'storage':(96,269,153,344),
 'repair':(366,328,422,403)
}
ORDER=['forge','lift','storage','repair']
def poly_mask(size,pts,blur=0):
 m=Image.new('L',size);ImageDraw.Draw(m).polygon(pts,fill=255)
 return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m
# Badge polygon includes lime stem and the delicate outer glow, not adjacent
# stone/wood. Runtime draws the source sprite at exactly the same position.
shape=[(.21,.02),(.78,.02),(.98,.21),(.98,.56),(.77,.70),(.61,.74),(.61,.86),(.69,.93),(.57,1.0),(.42,1.0),(.31,.93),(.40,.85),(.40,.73),(.20,.68),(.02,.55),(.02,.21)]
markers=Image.new('RGBA',(72*4,88));allmask=Image.new('L',A.size)
for i,id in enumerate(ORDER):
 x,y,x2,y2=MARKS[id];w=x2-x;h=y2-y
 local=poly_mask((w,h),[(round(k*w),round(v*h)) for k,v in shape],1.05)
 # The badge includes all pixels in the hand-authored original silhouette.
 im=A.crop((x,y,x2,y2)).convert('RGBA');im.putalpha(local)
 markers.alpha_composite(im,(i*72,0))
 # Remove original marker plus green halo in the base layer. Any pixels
 # outside these four small bounded masks remain byte-identical to A.
 erase=poly_mask((W,H),[(x+round(k*w),y+round(v*h)) for k,v in shape],0)
 erase=erase.filter(ImageFilter.MaxFilter(9))
 allmask=Image.fromarray(np.maximum(np.array(allmask),np.array(erase)))
rgb=np.array(A);hole=np.array(allmask)>0
idx=distance_transform_edt(hole,return_distances=False,return_indices=True)
fill=rgb[idx[0],idx[1]]
# A one-pixel transition removes the tiny bright edge but preserves all
# non-marker pixels. The replacement is hidden under native badges.
soft=Image.fromarray(fill).filter(ImageFilter.GaussianBlur(1.7))
base=Image.composite(soft,A,allmask).convert('RGBA')
base.save(OUT/'cavern.png',optimize=True)
markers.save(OUT/'markers.png',optimize=True)
# Real object silhouettes, in exact A-local scene coordinates. The C artwork
# already conveys collapsed material and perspective; its regions are
# cropped/covered without stretching and blended only inside these shapes.
MODULES={
'forge':{
 'box':(7,78,244,221),
 'ruin':(1056,391,1214,585),'focus':(.48,.60),
 'mask':[(7,128),(77,86),(104,88),(157,112),(160,84),(190,81),(198,90),(195,147),(239,154),(242,218),(18,218),(17,198),(7,192)],
 'parts':[
  [(14,184),(75,184),(91,218),(15,218)],
  [(70,122),(103,126),(96,218),(70,218)],
  [(9,126),(78,86),(112,90),(239,151),(239,161),(86,112),(9,155)],
  [(160,81),(197,81),(195,149),(160,149)],
  [(139,151),(213,151),(215,176),(139,176),(139,216),(158,216),(158,183),(204,182),(204,216),(215,216),(215,151)],
  [(139,165),(217,165),(217,219),(95,219),(95,183),(139,183)],
  [(61,137),(106,137),(106,172),(61,172)],
  [(209,151),(240,151),(240,218),(209,218)],
  [(30,131),(70,131),(70,217),(30,217)]
 ]},
'lift':{
 'box':(309,29,459,294),
 'ruin':(1082,331,1213,586),'focus':(.44,.53),
 'mask':[(313,63),(410,32),(452,48),(454,269),(442,289),(316,289),(316,217),(308,217),(308,60)],
 'parts':[
  [(311,255),(456,255),(456,291),(311,291)],
  [(318,133),(343,133),(343,265),(318,265)],
  [(309,62),(409,32),(454,48),(450,76),(344,88),(343,146),(318,146),(318,77)],
  [(408,54),(450,54),(450,270),(411,270)],
  [(359,48),(410,48),(410,102),(359,102)],
  [(337,100),(401,100),(401,254),(337,254)],
  [(317,248),(451,248),(451,275),(317,275)],
  [(407,105),(446,105),(446,177),(407,177)],
  [(411,178),(449,178),(449,247),(411,247)]
 ]},
'storage':{
 'box':(32,298,220,413),
 'ruin':(1047,478,1215,586),'focus':(.42,.56),
 'mask':[(32,333),(75,302),(193,301),(215,309),(214,403),(39,412),(35,371),(32,367)],
 'parts':[
  [(47,385),(100,385),(100,408),(47,409)],
  [(71,325),(89,325),(89,410),(71,410)],
  [(32,333),(76,302),(214,301),(215,323),(72,338),(32,355)],
  [(93,354),(146,354),(146,386),(93,386)],
  [(84,379),(147,379),(147,408),(84,408)],
  [(149,351),(192,351),(192,410),(149,410)],
  [(193,323),(215,323),(215,406),(193,406)],
  [(198,371),(220,371),(220,408),(198,408)],
  [(90,323),(180,323),(180,354),(90,354)]
 ]},
'repair':{
 'box':(307,332,470,476),
 'ruin':(1058,344,1215,585),'focus':(.46,.64),
 'mask':[(307,368),(366,350),(394,332),(448,338),(469,356),(469,473),(310,472),(313,447),(305,430)],
 'parts':[
  [(309,444),(470,444),(470,476),(309,476)],
  [(317,378),(344,378),(344,461),(317,461)],
  [(308,366),(370,349),(449,340),(469,353),(469,378),(352,375),(308,390)],
  [(335,371),(366,371),(350,408),(332,412)],
  [(428,368),(455,368),(455,469),(428,469)],
  [(348,385),(434,385),(434,453),(348,453)],
  [(350,438),(442,438),(442,473),(350,473)],
  [(370,332),(469,332),(469,364),(370,364)],
  [(444,409),(470,409),(470,471),(444,471)]
 ]},
}
CELL=(312,339)
def module_patch(info):
 box=info['box'];x,y,x2,y2=box;w=x2-x;h=y2-y
 exact=base.crop(box)
 mask=poly_mask((w,h),[(a-x,b-y) for a,b in info['mask']],1.15)
 c=ORIGINAL.crop(info['ruin']).convert('RGBA')
 c=ImageOps.fit(c,(w,h),method=L,centering=info['focus'])
 # Ruin is shaded to the original cavern's cool rank-0 light, not a
 # fabricated flat texture. Preserve its real carved stone and broken wood.
 c=ImageEnhance.Brightness(c).enhance(.81)
 ruined=Image.composite(c,exact,mask)
 order=np.full((h,w),10,dtype=np.uint8)
 for n,pts in enumerate(info['parts'],1):
  part=np.array(poly_mask((w,h),[(a-x,b-y) for a,b in pts]))>0
  order[part]=np.minimum(order[part],n)
 # Every rank must reveal newly restored physical pixels; force no artificial
 # rank counter difference. If a tight tracing overlaps entirely, assign a
 # small still-broken adjacent fragment to that actual improvement.
 inside=np.array(mask)>90
 for n in range(1,10):
  if not np.any((order==n)&inside):
   pending=np.argwhere((order>n)&inside)
   if len(pending):
    cy,cx=pending[len(pending)//2];rr,cc=np.indices((h,w))
    area=(rr-cy)**2+(cc-cx)**2<=36
    order[area&inside&(order>n)]=n
 frames=[]
 for n in range(11):
  if n==10:frame=exact.copy()
  elif n==0:frame=ruined.copy()
  else:
   reveal=Image.fromarray(np.where(order<=n,255,0).astype(np.uint8)).filter(ImageFilter.GaussianBlur(.7))
   frame=Image.composite(exact,ruined,reveal)
  frames.append(frame)
 return frames
frames={id:module_patch(info) for id,info in MODULES.items()}
for id in ORDER:
 atlas=Image.new('RGBA',(CELL[0]*4,CELL[1]*3))
 for n,im in enumerate(frames[id]):atlas.alpha_composite(im,((n%4)*CELL[0],(n//4)*CELL[1]))
 atlas.save(OUT/(id+'.png'),optimize=True)
 # Verify each actual source cell differs physically, not just text.
 assert len(set(hashlib.sha256(im.tobytes()).hexdigest() for im in frames[id]))==11,id
# Clean 11-rank selected-object detail atlas from the same approved art.
from render_reference_thumbnails import build_thumbnails
build_thumbnails(ORIGINAL,OUT)
# Extract clean bevel skins from actual A frame/button components. Corners
# and edge strips carry no lettering, icons, numbers, nor functional state.
# Godot applies these native StyleBoxTexture 9-patches to live UI.
def skin(name,rect,b,center):
 x0,y0,x1,y1=rect;w=x1-x0;h=y1-y0
 m=b*2;s=96
 tile=ORIGINAL.crop(center).resize((s,s),L).convert('RGBA')
 out=tile.copy()
 for sx,sy,dx,dy in [(x0,y0,0,0),(x1-b,y0,s-m,0),(x0,y1-b,0,s-m),(x1-b,y1-b,s-m,s-m)]:
  out.alpha_composite(ORIGINAL.crop((sx,sy,sx+b,sy+b)).resize((m,m),L).convert('RGBA'),(dx,dy))
 # Sample short edge strips clear of all title/number ink; only the outer
 # bevels are included. Inner area remains the reference's dark stone.
 xx=x0+b+3;yy=y0+b+3
 strips=[((xx,y0,xx+b,y0+b),(m,0,s-2*m,m)),((xx,y1-b,xx+b,y1),(m,s-m,s-2*m,m)),((x0,yy,x0+b,yy+b),(0,m,m,s-2*m)),((x1-b,yy,x1,yy+b),(s-m,m,m,s-2*m))]
 for src,dst in strips:
  dx,dy,dw,dh=dst
  if dw>0 and dh>0:out.alpha_composite(ORIGINAL.crop(src).resize((dw,dh),L).convert('RGBA'),(dx,dy))
 out.save(OUT/(name+'.png'),optimize=True)
skin('reference_frame',(11,68,504,1000),14,(101,98,137,135))
skin('reference_panel',(28,724,490,986),13,(199,748,208,783))
skin('reference_header',(90,157,431,211),11,(107,169,137,198))
skin('reference_green',(77,901,442,967),12,(102,922,138,943))
skin('reference_chip',(214,826,338,891),7,(220,838,226,876))
# Native stage composite uses exact same source regions as Godot, with the
# original separate wrench markers. Not a screenshot and never shipped.
preview=Image.new('RGB',(W*5,H+44),'#15171a')
d=ImageDraw.Draw(preview)
from PIL import ImageFont
font=ImageFont.truetype(str(ROOT/'assets/DejaVuSans-Bold.ttf'),22)
preview.paste(A,(0,44));d.text((W//2,22),'ОРИГИНАЛ A',font=font,fill='#fbe8c1',anchor='mm')
for i,n in enumerate((0,3,6,10),1):
 composite=base.copy()
 for id in ORDER:
  x,y,_,_=MODULES[id]['box'];composite.alpha_composite(frames[id][n],(x,y))
 mod=np.array(composite).astype(np.float32)
 tint=np.array([.78,.82,.89])+(1-n/10)*0
 tint=np.array([.78+.22*n/10,.82+.18*n/10,.89+.11*n/10])
 mod[:,:,:3]*=tint;composite=Image.fromarray(np.clip(mod,0,255).astype('uint8'),'RGBA')
 for k,id in enumerate(ORDER):
  x,y,x2,y2=MARKS[id];composite.alpha_composite(markers.crop((k*72,0,k*72+x2-x,y2-y)),(x,y))
 preview.paste(composite.convert('RGB'),(i*W,44));d.text((i*W+W//2,22),f'{n*4}/40',font=font,fill='#fbe8c1',anchor='mm')
preview.save(ROOT.parent/'stage6-reference-scene-comparison.png')
print(json.dumps({'source_crop':A_BOX,'original_size':ORIGINAL.size,'preserved_pixels_outside_mark_masks':float(np.mean(np.all(np.array(base)[:,:,:3]==rgb,axis=2))),'module_boxes':{k:v['box'] for k,v in MODULES.items()},'marker_boxes':MARKS},indent=2))
for p in OUT.glob('*.png'):print(p.name,p.stat().st_size)

