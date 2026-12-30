from PIL import Image,ImageDraw,ImageFilter,ImageOps,ImageEnhance,ImageFont
from pathlib import Path
import numpy as np,hashlib
# Clean detail portraits use original A/B/C art without the scene's wrench
# badges. Physical restoration components appear rank by rank, matching the
# scene's progression. The finished lift is the exact A detail crop.
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/base_restore'; SOURCE=ROOT/'assets/source/stage6-approved-A-B-C.png'
TH=(166,202); COLS=8; ROWS=6; ORDER=['forge','lift','storage','repair'];L=Image.Resampling.LANCZOS
DETAILS={
'forge':{
 'final':(546,239,766,393),'ruin':(1056,391,1214,585),
 'mask':[(0,42),(54,25),(54,0),(122,0),(122,59),(166,78),(166,202),(0,202)],
 'parts':[
 [(0,179),(166,179),(166,202),(0,202)],
 [(10,67),(34,67),(34,178),(10,178)],
 [(0,45),(62,25),(72,47),(0,89),(0,110),(16,110),(16,68),(0,72)],
 [(54,0),(124,0),(121,95),(53,95)],
 [(26,90),(155,90),(155,113),(74,113),(74,165),(26,165)],
 [(72,109),(137,109),(137,166),(156,166),(156,179),(72,179)],
 [(0,152),(45,152),(45,179),(0,179)],
 [(114,52),(166,79),(166,120),(145,115),(114,82)],
 [(34,143),(74,143),(74,179),(34,179)]
 ]},
'lift':{
 'final':(55,750,186,891),'ruin':(1082,331,1213,586),
 'mask':[(13,28),(109,0),(165,1),(165,202),(13,202)],
 'parts':[
 [(12,190),(166,190),(166,202),(12,202)],
 [(23,94),(45,94),(45,190),(23,190)],
 [(13,27),(108,0),(166,0),(166,22),(47,51),(47,94),(23,94),(23,38)],
 [(116,22),(143,22),(143,190),(116,190)],
 [(61,0),(115,0),(116,63),(61,63)],
 [(49,55),(110,55),(110,169),(49,169)],
 [(48,169),(112,169),(112,190),(48,190)],
 [(37,46),(69,32),(95,63),(52,111),(37,111)],
 [(139,24),(165,24),(165,188),(139,188)]
 ]},
'storage':{
 'final':(547,496,766,636),'ruin':(1047,478,1215,586),
 'mask':[(0,50),(88,0),(166,0),(166,202),(0,202)],
 'parts':[
 [(0,165),(166,165),(166,202),(0,202)],
 [(20,62),(42,62),(42,166),(20,166)],
 [(0,42),(94,0),(166,12),(166,55),(88,29),(0,75)],
 [(39,112),(83,112),(83,166),(39,166)],
 [(76,82),(123,82),(123,124),(76,124)],
 [(83,123),(130,123),(130,167),(83,167)],
 [(129,84),(166,84),(166,166),(129,166)],
 [(146,55),(166,55),(166,84),(146,84)],
 [(43,55),(95,55),(95,83),(43,83)]
 ]},
'repair':{
 'final':(1304,320,1498,596),'ruin':(1058,344,1215,585),
 'mask':[(0,16),(166,4),(166,202),(0,202)],
 'parts':[
 [(0,166),(166,166),(166,202),(0,202)],
 [(5,55),(28,55),(28,166),(5,166)],
 [(0,15),(166,11),(166,52),(0,52)],
 [(28,51),(61,51),(28,93),(12,99)],
 [(131,47),(157,47),(157,166),(131,166)],
 [(38,53),(126,53),(126,152),(38,152)],
 [(24,145),(135,145),(135,166),(24,166)],
 [(0,0),(166,0),(166,16),(0,16)],
 [(0,92),(34,92),(34,145),(0,145)]
 ]}
}
def mask(points,blur=0):
 m=Image.new('L',TH);ImageDraw.Draw(m).polygon(points,fill=255)
 return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m
def build_thumbnails(original,out=OUT,preview_dir=None):
 atlas=Image.new('RGBA',(TH[0]*COLS,TH[1]*ROWS)); all_frames={}
 for mod_i,id in enumerate(ORDER):
  info=DETAILS[id]
  final=ImageOps.fit(original.crop(info['final']).convert('RGBA'),TH,method=L,centering=(.5,.51))
  ruin=ImageOps.fit(original.crop(info['ruin']).convert('RGBA'),TH,method=L,centering=(.5,.56))
  ruin=ImageEnhance.Brightness(ruin).enhance(.83)
  outer=mask(info['mask'],1.15);broken=Image.composite(ruin,final,outer)
  order=np.full((TH[1],TH[0]),10,dtype=np.uint8);inside=np.array(outer)>100
  for n,pts in enumerate(info['parts'],1):
   part=(np.array(mask(pts))>0)&inside;order[part]=np.minimum(order[part],n)
  yy,xx=np.indices(order.shape)
  for n in range(1,10):
   if np.count_nonzero((order==n)&inside)<220:
    pending=np.argwhere((order>n)&inside)
    if len(pending):
     cy,cx=pending[len(pending)//2];region=(xx-cx)**2+(yy-cy)**2<=12**2
     order[region&inside&(order>n)]=n
  frames=[]
  for n in range(11):
   if n==0:im=broken.copy()
   elif n==10:im=final.copy()
   else:
    reveal=Image.fromarray(np.where(order<=n,255,0).astype(np.uint8)).filter(ImageFilter.GaussianBlur(.7));im=Image.composite(final,broken,reveal)
   frames.append(im);i=mod_i*11+n;atlas.alpha_composite(im,((i%COLS)*TH[0],(i//COLS)*TH[1]))
  digests=[hashlib.sha256(im.tobytes()).hexdigest() for im in frames]
  changes=[int(np.any(np.array(frames[n])!=np.array(frames[n-1]),axis=2).sum()) for n in range(1,11)]
  assert len(set(digests))==11 and min(changes)>0,id
  print(id,'11 clean physical thumbnails, adjacent changed pixels',changes)
  all_frames[id]=frames
 atlas.save(out/'thumbnails.png',optimize=True)
 if preview_dir is not None:
  f=ImageFont.truetype(str(ROOT/'assets/DejaVuSans-Bold.ttf'),19)
  lift=Image.new('RGB',(6*TH[0],2*(TH[1]+35)),'#141719');d=ImageDraw.Draw(lift)
  for n,im in enumerate(all_frames['lift']):
   x=(n%6)*TH[0];y=(n//6)*(TH[1]+35);d.text((x+TH[0]//2,y+15),str(n),font=f,fill='#fbe8c1',anchor='mm');lift.paste(im,(x,y+35),im)
  lift.save(preview_dir/'stage6-lift-thumbnails-0-10.png')
  sheet=Image.new('RGB',(4*TH[0],4*(TH[1]+35)),'#141719');d=ImageDraw.Draw(sheet)
  labels={'forge':'Кузница','lift':'Подъёмник','storage':'Склад','repair':'Ремонт'}
  for row,id in enumerate(ORDER):
   for j,n in enumerate((0,3,6,10)):
    x=j*TH[0];y=row*(TH[1]+35);im=all_frames[id][n];d.text((x+TH[0]//2,y+15),'%s %d'%(labels[id],n),font=f,fill='#fbe8c1',anchor='mm');sheet.paste(im,(x,y+35),im)
  sheet.save(preview_dir/'stage6-all-thumbnail-stages.png')
 return all_frames
if __name__=='__main__':
 build_thumbnails(Image.open(SOURCE).convert('RGB'),OUT,ROOT.parent)

