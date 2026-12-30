from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from PIL import Image,ImageDraw,ImageFont
from io import BytesIO
import hashlib,numpy as np,json
P=Path(__file__).parent;Z=ZipFile(P.parent/'Falling-Pickaxe-0.5.6-Final-HD-source.zip');get=lambda p:Image.open(BytesIO(Z.read('assets/'+p+'.png'))).convert('RGBA');fontdata=Z.read('assets/DejaVuSans-Bold.ttf');font=lambda size:ImageFont.truetype(BytesIO(fontdata),size);sha=lambda b:hashlib.sha256(b).hexdigest()
# New original crack-graph on a native16 grid, conceived after observing reference behavior
# (ten cumulative steps, coarse black/grey cells). The topology, start point and pixel map
# are independently authored here, not copied from Minecraft PNGs. No external bitmaps read.
steps=[
 [[(6,6),(7,7)]],
 [[(6,6),(5,5)],[(7,7),(8,7),(9,8)],[(7,7),(7,8)]],
 [[(5,5),(5,3)],[(7,8),(6,9),(6,10)],[(9,8),(10,9)]],
 [[(5,3),(3,2),(3,0)],[(9,8),(11,7),(13,7)],[(6,10),(5,11),(3,11)]],
 [[(10,9),(12,10),(12,12)],[(13,7),(15,6)],[(6,6),(7,4),(9,3)],[(3,11),(2,12),(0,12)],[(6,10),(7,12),(7,13)]],
 [[(9,3),(10,1),(11,0)],[(12,12),(13,13),(15,13)],[(7,13),(6,15)],[(5,5),(3,5),(2,6),(0,5)],[(11,7),(11,5),(13,4)]],
 [[(3,2),(1,2),(0,1)],[(2,6),(3,8),(2,9),(0,9)],[(7,12),(9,12),(10,14),(11,15)],[(13,4),(15,3)],[(12,10),(15,10)]],
 [[(7,4),(6,2),(6,0)],[(9,3),(9,5),(8,7)],[(3,8),(5,8),(6,9)],[(2,12),(4,13),(4,15)],[(12,12),(11,14),(11,15)]],
 [[(13,7),(13,9),(15,10)],[(7,13),(8,14),(9,15)],[(5,11),(5,13),(4,13)],[(9,12),(10,11),(12,10)],[(13,4),(13,1),(15,0)]],
 [[(3,5),(3,3),(3,2)],[(6,2),(8,1),(9,0)],[(11,7),(10,8),(10,9)],[(4,13),(2,14),(0,15)],[(12,12),(13,14),(14,15)],[(7,8),(8,9),(9,10),(9,12)]]
]
# Mask growth with constant palette and alpha, never swap pattern/reset or blanket damage tint.
# Only core and a sparse adjacent muted grey fracture face. Actual B texture remains unchanged
# and visible through alpha; no bar/number/outline.
O=P/'crack10-proposal';O.mkdir(exist_ok=True);core=Image.new('L',(16,16));draw=ImageDraw.Draw(core);old=np.zeros((16,16),bool);edge_old=np.zeros_like(old);stages=[];meta=[]
for i,paths in enumerate(steps,1):
 for path in paths:draw.line(path,fill=255,width=1)
 m=np.asarray(core)>0;assert np.all(m|~old);assert m.sum()>old.sum();
 # Adjacent gray pixel is a fracture-lip, sparse and darker/smaller alpha than filled opaque
 # paint. Deterministic per core cell to avoid flicker. Gray tone is visible on obsidian.
 sh=edge_old.copy()
 for y,x in zip(*np.where(m)):
  sel=(x*11+y*7)%7
  if sel in [0,1,2,3,4,5]:
   offsets=[(1,0),(0,1),(1,0),(0,1),(-1,0),(0,-1)]
   dx,dy=offsets[sel];xx=x+dx;yy=y+dy
   if 0<=xx<16 and 0<=yy<16:sh[yy,xx]=True
 sh&=~m
 # The previously shaded cell may become core as fracture grows, but coverage never shrinks.
 assert np.all((m|sh)|~(old|edge_old)),i
 yy,xx=np.indices((16,16));mid_core=m&(((3*xx+5*yy)%9)<2);dark_core=m&(~mid_core);gray_shade=sh|mid_core
 pix=np.zeros((16,16,4),np.uint8);pix[gray_shade]=[105,102,112,135];pix[dark_core]=[20,20,24,185]
 rgba=Image.fromarray(pix,'RGBA').resize((128,128),Image.Resampling.NEAREST);name=f'crack_stage_{i:02d}.png';p=O/name;rgba.save(p,optimize=True);stages.append(rgba);meta.append({'stage':i,'design_hp_lost_fraction':f'{(i-1)/10:.1f} < fraction <= {i/10:.1f}','core_cells':int(m.sum()),'dark_cells':int(dark_core.sum()),'shade_cells':int(gray_shade.sum()),'total_mask_coverage':round(float((m|sh).sum()/256),4),'sha256':sha(p.read_bytes()),'dimensions':[128,128]});old=m.copy();edge_old=sh.copy()
print([(r['stage'],r['core_cells'],r['shade_cells'],r['total_mask_coverage']) for r in meta]);assert len({r['sha256'] for r in meta})==10
baseids=[('stone','Камень'),('gold_ore','Золотая руда'),('obsidian','Обсидиан')];BG='#161d20';CREAM='#fbe8c1';MUTED='#bfc3c0';GREEN='#b8e271';line='#404849';N=Image.Resampling.NEAREST
def merge(id,i):
 a=get(id).copy()
 if i:a.alpha_composite(stages[i-1])
 return a.convert('RGB')
# Main game-size layout each row section has 0..5 and 6..10. Native physical tile 135px.
W=1034;H=1152;board=Image.new('RGB',(W,H),BG);d=ImageDraw.Draw(board);d.text((20,13),'Наше разрушение · 10 ступеней',font=font(29),fill=CREAM);d.text((20,55),'Оригинальный пиксельный рисунок; остальные свойства материала не меняются',font=font(17),fill=MUTED)
for r,(id,label) in enumerate(baseids):
 y=99+r*333;d.text((20,y+4),label,font=font(21),fill=CREAM)
 for i in range(11):
  row=0 if i<=5 else 1;col=i if i<=5 else i-6;x=20+col*163+20*(row==1);yy=y+36+row*151
  a=merge(id,i).resize((135,135),N);board.paste(a,(x,yy));d.rectangle((x-1,yy-1,x+135,yy+135),outline=line,width=1)
  d.text((x+143,yy+68),'0' if not i else str(i),font=font(15),fill=CREAM if not i else GREEN,anchor='lm')
 d.line((20,y+332,W-20,y+332),fill=line,width=1)
d.text((20,H-18),'Реальный размер 135px при ширине экрана 1080px. Числа только в каталоге, не в игре.',font=font(15),anchor='ls',fill=MUTED)
out1=P/'Original-crack-10-stages-game-size.png';board.save(out1)
# Focus 10 sequential enlarged actual-render samples on stone, 2x nearest.
W2=1430;H2=720;bd=Image.new('RGB',(W2,H2),BG);dd=ImageDraw.Draw(bd);dd.text((18,10),'Наш рисунок, крупно · 10 последовательных состояний',font=font(27),fill=CREAM);dd.text((18,48),'Характер Minecraft: крупные тёмные ступенчатые трещины, без копирования рисунка',font=font(17),fill=MUTED)
for i in range(1,11):
 x=17+(i-1)%5*282;y=104+(i-1)//5*307;dd.text((x+135,y-13),f'Стадия {i}',font=font(17),fill=CREAM,anchor='mm');sample=merge('stone',i).resize((135,135),N).resize((270,270),N);bd.paste(sample,(x,y))
out2=P/'Original-crack-10-stages-zoom.png';bd.save(out2)
manifest={'scope':'Original new 10-stage Minecraft-inspired crack design only on exact 0.5.6 B textures; NOT vanilla texture copies, not product edits/APK. No official PNGs loaded into this script. Reference: https://minecraft.wiki/w/Breaking and previously verified reference-only sheet separately. General principle ten accumulating stepped cracks, authored new graph and colors.','canonical_zip_sha256':sha((P.parent/'Falling-Pickaxe-0.5.6-Final-HD-source.zip').read_bytes()),'base_texture_sha256':{k:sha(Z.read('assets/'+k+'.png')) for k,n in baseids},'pattern_native_grid':[16,16],'rgba_dims':[128,128],'logical_game_cell':60,'sample_physical_cell':135,'dark_core_rgba':[20,20,24,185],'grey_fracture_lip_rgba':[105,102,112,135],'original_independent_paths_by_stage':steps,'stages':meta,'invariants':{'ten_unique':True,'cumulative_coverage_monotonic':True,'base_texture_mutation':False,'stage_mapping':'0=no damage; 1..10 = clamp(ceil(10*damage_fraction),1,10) if still alive, destroyed immediately removed. Each block uses its own HP independently; this is proposed visual mapping only, no game code.','no_numeric_game_overlay':True},'preview_sha256':{p.name:sha(p.read_bytes()) for p in (out1,out2)}}
(O/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2));zipf=P/'Original-crack-10-stages-design-assets.zip'
with ZipFile(zipf,'w',ZIP_DEFLATED,compresslevel=9) as zz:
 for p in sorted(O.glob('crack_stage_*.png')):zz.write(p,p.name)
 zz.write(O/'manifest.json','manifest.json');zz.write(Path(__file__),'render_10_step_crack_design.py')
with ZipFile(zipf) as zz:assert zz.testzip() is None
print('ZIP',zipf,zipf.stat().st_size,sha(zipf.read_bytes()));print('preview',manifest['preview_sha256'])
