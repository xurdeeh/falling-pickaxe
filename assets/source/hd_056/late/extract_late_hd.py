from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import json,zipfile,io,hashlib,shutil,numpy as np,re
R=Path(__file__).parent
A=R/'assets';A.mkdir(exist_ok=True)
Z0=R.parent/'Falling-Pickaxe-0.5.5-R29-Portable-Test-source.zip';Z1=R.parent/'Falling-Pickaxe-Stage5-world-art.zip'
sha=lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()
z=zipfile.ZipFile(Z0);wz=zipfile.ZipFile(Z1)
spec={
 'Огненный мир':{'atlas':'netherHD-source.png','cols':[(6,320),(328,643),(651,965),(973,1287),(1295,1611)],'rows':[(5,321),(329,636),(643,968)],'keys':['fire_stone','basalt','blackstone','soul_sand','quartz_ore','glowstone','fire_ore','magma','nether_bricks','red_nether_bricks','soul_soil','crimson_nylium','warped_nylium','shroomlight','bone_block']},
 'Пустота':{'atlas':'endHD-source.png','cols':[(8,357),(368,719),(730,1080),(1089,1439)],'rows':[(8,358),(367,718),(727,1079)],'keys':['end_stone','purpur','void_crystal','end_stone_bricks','purpur_pillar','chorus_plant','chorus_flower','crying_obsidian','magenta_glass','purple_shulker','end_portal_frame']}}
names={'fire_stone':'Огненная порода','basalt':'Базальт','blackstone':'Чернит','soul_sand':'Песок душ','quartz_ore':'Кварц','glowstone':'Светокамень','fire_ore':'Огненная руда','magma':'Магма','nether_bricks':'Незерские кирпичи','red_nether_bricks':'Красные незерские кирпичи','soul_soil':'Почва душ','crimson_nylium':'Багровый нилий','warped_nylium':'Искажённый нилий','shroomlight':'Грибосвет','bone_block':'Костный блок','end_stone':'Камень Пустоты','purpur':'Пурпур','void_crystal':'Кристалл Пустоты','end_stone_bricks':'Кирпичи Пустоты','purpur_pillar':'Пурпурная колонна','chorus_plant':'Хорус','chorus_flower':'Цветок хоруса','crying_obsidian':'Плачущий обсидиан','magenta_glass':'Пурпурное стекло','purple_shulker':'Фиолетовый шалкер-блок','end_portal_frame':'Рамка портала с оком'}
manifest={'title':'0.5.6 staged Fire/Void HD B late-world material palette and exact clean original backgrounds','base_source_archive':Z0.name,'base_source_sha256':sha(Z0),'style_reference_library_id':'archived-design-reference','style_reference_sha256':'7e0c407496642b6e9a124795f2973a6617eb7736cc26a1a9e0ffd9cfc9b0c62e','native_sample_reference_library_id':'archived-design-reference','method':'New ImageGen HD front-face artwork reference-guided by exact current matching material atlas/order + user-approved B visual style. Source cells 300–350px, measured black gutters excluded, inset2px, square centered crop, BOX downsample 128×128 matching approved B extraction. Not upscaled old 64px textures. Only original generated artwork; no proprietary texture extraction. Distinct material identities preserved, no map/data/code edits. Prior approved UI cube shapes/top faces unchanged by this pack. Fire/Void backgrounds exact original generation bytes, no scaling or re-render. User final art approval pending.','atlas_sources':{},'files':{}}
for world,v in spec.items():
 p=R/v['atlas'];im=Image.open(p).convert('RGB');manifest['atlas_sources'][p.name]={'sha256':sha(p),'dimensions':list(im.size),'source_reference':('fire-source-reference.png' if world=='Огненный мир' else 'void-source-reference.png')}
 for i,k in enumerate(v['keys']):
  x,X=v['cols'][i%len(v['cols'])];y,Y=v['rows'][i//len(v['cols'])];x+=2;X-=2;y+=2;Y-=2;side=min(X-x,Y-y);cx=(x+X)//2;cy=(y+Y)//2;box=(cx-side//2,cy-side//2,cx-side//2+side,cy-side//2+side)
  assert side>280
  crop=im.crop(box);out=crop.resize((128,128),Image.Resampling.BOX);dst=A/(k+'.png');out.save(dst,optimize=True)
  orig=z.read('assets/'+k+'.png');old=Image.open(io.BytesIO(orig));assert old.size==(64,64)
  a=np.array(out);assert (a.max(2)<16).mean()<.85 # not accidentally empty reserved tile
  manifest['files']['assets/'+dst.name]={'material_id':k,'world':world,'sha256':sha(dst),'dimensions':[128,128],'previous_sha256':hashlib.sha256(orig).hexdigest(),'previous_dimensions':[64,64],'source_atlas':'source/'+p.name,'source_crop_xyxy':list(box),'source_crop_size':[side,side],'sampling':'BOX downsample','visual_identity':names[k]}
for k in ['fire','void']:
 src='source/'+k+'.png';b=wz.read(src);dst=A/('background_'+k+'.png');dst.write_bytes(b);im=Image.open(dst);assert im.size==(852,1846)
 old=z.read('assets/'+dst.name)
 manifest['files']['assets/'+dst.name]={'sha256':sha(dst),'dimensions':list(im.size),'source_archive':Z1.name,'source_archive_sha256':sha(Z1),'source_member':src,'previous_sha256':hashlib.sha256(old).hexdigest(),'previous_dimensions':list(Image.open(io.BytesIO(old)).size),'sampling':'byte-identical exact clean original, no resample'}
assert len(manifest['files'])==28
M=R/'HD-late-world-manifest.json';M.write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
Z=R/'Falling-Pickaxe-HD-B-late-worlds-stage-only.zip'
with zipfile.ZipFile(Z,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as zz:
 for n in manifest['files']:zz.write(R/n,n)
 for v in spec.values():zz.write(R/v['atlas'],'source/'+v['atlas'])
 for n in ['fire-source-reference.png','void-source-reference.png']:zz.write(R/n,'source/'+n)
 zz.write(M,M.name);zz.write(Path(__file__),'extract_late_hd.py')
with zipfile.ZipFile(Z) as zz:
 assert zz.testzip() is None
 for n,v in manifest['files'].items():assert hashlib.sha256(zz.read(n)).hexdigest()==v['sha256']
 assert len([n for n in zz.namelist() if n.startswith('assets/')])==28

# Actual front art old/new pair for every late block. Preview 135 physical pixels
# = 60 logical at 1080/480 2.25x, identical slot size (no fake 3D presentation).
font=lambda n:ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',n)
for world,v in spec.items():
 cols=5 if world=='Огненный мир' else 4;rows=(len(v['keys'])+cols-1)//cols;cw=296;ch=196
 B=Image.new('RGB',(cols*cw+24,rows*ch+116),'#14171e');d=ImageDraw.Draw(B)
 d.text((14,12),world+' — все новые HD-текстуры B',font=font(31),fill='#f4ecdb')
 d.text((14,57),'Слева текущая 64px · справа новая 128px · размер показа 135px (1080p)',font=font(20),fill='#b9c1cb')
 for i,k in enumerate(v['keys']):
  x=14+(i%cols)*cw;y=97+(i//cols)*ch
  prev=Image.open(io.BytesIO(z.read('assets/'+k+'.png'))).convert('RGB').resize((135,135),Image.Resampling.NEAREST);new=Image.open(A/(k+'.png')).resize((135,135),Image.Resampling.NEAREST)
  B.paste(prev,(x,y));B.paste(new,(x+143,y));d.rectangle((x,y,x+134,y+134),outline='#616775');d.rectangle((x+143,y,x+277,y+134),outline='#616775')
  fn=font(16);txt=names[k]
  while d.textlength(txt,font=fn)>278 and fn.size>12:fn=font(fn.size-1)
  d.text((x+139,y+141),txt,font=fn,anchor='mt',fill='#f4ecdb');d.text((x+139,y+162),k,font=font(12),anchor='mt',fill='#aeb5c0')
 B.save(R/('HD-B-fire-actual-tiles.png' if world=='Огненный мир' else 'HD-B-void-actual-tiles.png'),optimize=True)
print('ZIP',Z.stat().st_size,sha(Z));print('files',len(manifest['files']))
