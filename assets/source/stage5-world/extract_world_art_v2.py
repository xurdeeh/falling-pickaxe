from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import hashlib,json,zipfile,shutil

R=Path(__file__).resolve().parent
OLD=R.parent/'falling-pickaxe-stage4-audio-042'/'assets'
PREV=R.parent/'stage5-world-art'/'assets'
S=R/'source'; A=R/'assets'; P=R/'preview'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

# Only late-world material keys after user correction. 8 ordinary candidate cells excluded.
spec={
 'expandedA': {'xs':[(10,307),(321,620),(634,933),(947,1244)],'ys':[(9,307),(320,619),(634,933),(947,1244)],
  'cells':{8:'fire_stone',9:'basalt',10:'blackstone',11:'soul_sand',12:'quartz_ore',13:'glowstone',14:'fire_ore',15:'magma'}},
 'expandedB': {'xs':[(11,310),(323,622),(634,933),(945,1244)],'ys':[(11,310),(322,621),(633,932),(944,1242)],
  'cells':{0:'nether_bricks',1:'red_nether_bricks',2:'soul_soil',3:'crimson_nylium',4:'warped_nylium',5:'shroomlight',6:'end_stone',7:'purpur',8:'void_crystal',9:'end_stone_bricks',10:'purpur_pillar',11:'chorus_plant',12:'chorus_flower',13:'crying_obsidian'}},
 'expandedC': {'xs':[(11,619),(634,1243)],'ys':[(11,619),(634,1243)],
  'cells':{0:'bone_block',1:'magenta_glass',2:'purple_shulker'}}}
entries={}
for stem,record in spec.items():
 src=S/(stem+'.png'); im=Image.open(src).convert('RGB'); assert im.size==(1254,1254)
 cols=len(record['xs'])
 for i,name in record['cells'].items():
  x1,x2=record['xs'][i%cols]; y1,y2=record['ys'][i//cols]
  crop=(x1,y1,x2,y2)
  out=A/(name+'.png'); im.crop(crop).resize((64,64),Image.Resampling.NEAREST).save(out,optimize=True)
  entries['assets/'+out.name]={'sha256':sha(out),'dimensions':[64,64],'source':'source/'+src.name,'crop':list(crop),'sample':'NEAREST'}
 entries['source/'+src.name]={'sha256':sha(src),'dimensions':[1254,1254],'origin':'ImageGen original atlas; generated from existing approved project block style and familiar named material prototypes; no third-party textures extracted. Unused ordinary/filler cells are NOT shipped as runtime assets.'}
for name,expected in {'background_fire.png':'faa2735594a6c1ba9eac194c9dfd56f8e3aa88eb9fe9f3a782d81cb6d4f617ba','background_void.png':'567a74241283636a3817a43d8967082b7ca645bcba6e9dcc89a9986e3b11c939'}.items():
 assert sha(PREV/name)==expected
 shutil.copyfile(PREV/name,A/name)
 assert sha(A/name)==expected
 entries['assets/'+name]={'sha256':expected,'dimensions':[480,1040],'origin':'Exact byte-for-byte unchanged Stage5 world-art v1 original generated runtime background. Prior World-art-manifest provenance and original sources retained in original v1 archive.'}

fire=[('fire_stone','Адский камень'),('basalt','Базальт'),('blackstone','Чернит'),('soul_sand','Песок душ'),('quartz_ore','Кварцевая руда'),('glowstone','Светокамень'),('fire_ore','Древние обломки'),('magma','Магмовый блок'),('nether_bricks','Незерские кирпичи'),('red_nether_bricks','Красный незерский кирпич'),('soul_soil','Почва душ'),('crimson_nylium','Багровый нилий'),('warped_nylium','Искажённый нилий'),('shroomlight','Грибосвет'),('bone_block','Костный блок')]
void=[('end_stone','Камень Края'),('purpur','Пурпур'),('void_crystal','Кристалл пустоты'),('end_stone_bricks','Кирпичи Края'),('purpur_pillar','Пурпуровая колонна'),('chorus_plant','Хорус (стебель)'),('chorus_flower','Цветок хоруса'),('crying_obsidian','Плачущий обсидиан'),('magenta_glass','Пурпурное стекло'),('purple_shulker','Панцирь шалкера')]
assert len(fire)==15 and len(void)==10
assert set(x for x,_ in fire+void)==set(v for rec in spec.values() for v in rec['cells'].values())
assert len(list(A.glob('*.png')))==27

def catalog(items,title,sub,color,target):
 width=840; rows=(len(items)+2)//3; height=122+rows*214+28
 board=Image.new('RGB',(width,height),'#111620'); d=ImageDraw.Draw(board)
 bold=OLD/'DejaVuSans-Bold.ttf'; reg=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
 f=lambda n,b=False:ImageFont.truetype(str(bold if b or not reg.exists() else reg),n)
 d.text((25,18),title,font=f(38,True),fill=color)
 d.text((25,68),sub,font=f(20),fill='#b4becb')
 for i,(name,label) in enumerate(items):
  col=i%3; row=i//3; x=col*280+62;y=118+row*214
  d.rounded_rectangle((x-5,y-5,x+161,y+161),radius=7,fill='#232b38',outline='#344153',width=2)
  board.paste(Image.open(A/(name+'.png')).resize((156,156),Image.Resampling.NEAREST),(x,y))
  label=f'{i+1}. {label}'; size=20
  while d.textlength(label,font=f(size,True))>266 and size>14:size-=1
  d.text((x+78,y+162),label,font=f(size,True),fill='#edf2fb',anchor='mt')
  d.text((x+78,y+186),name,font=f(15),fill='#9ba9b9',anchor='mt')
 board.save(P/target,optimize=True)
catalog(fire,'АД — 15 блоков','Оригинальные игровые текстуры 64×64 · обзор','#ffab81','Stage5-fire-blocks-expanded.png')
catalog(void,'КРАЙ — 10 блоков','Оригинальные игровые текстуры 64×64 · обзор','#cba8fb','Stage5-void-blocks-expanded.png')

manifest={'title':'Stage 5 expanded late-world original art V2','revision_note':'User approved ordinary world; NO ordinary textures shipped/modified. 25 late-world tiles, 10 refinements of former candidate and 15 extra types. Both v1 backgrounds copied exactly. Canonical existing approved PNG untouched.','prototype_reference':['https://minecraft.wiki/w/Netherrack','https://minecraft.wiki/w/Crimson_Nylium','https://minecraft.wiki/w/Warped_Nylium','https://minecraft.wiki/w/End_Stone','https://minecraft.wiki/w/Chorus_Flower','https://minecraft.wiki/w/Chorus_Plant_(feature)'],'reference_basis':'Named block families, familiar material attributes, and approved existing game style; no protected game sprite/texture downloaded or copied. Original generated bitmaps, exact extraction retained.','license_note':'Generated artwork created for this game using ImageGen. Existing project asset licenses are unchanged. No externally sourced proprietary textures or third-party assets copied. Project owner manages distribution under applicable service terms.','files':entries}
(R/'World-art-expanded-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
target=R/'Falling-Pickaxe-Stage5-world-art-expanded.zip'
with zipfile.ZipFile(target,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
 for path in sorted(A.glob('*.png'))+sorted(S.glob('*.png'))+[R/'World-art-expanded-manifest.json',Path(__file__)]:z.write(path,path.relative_to(R))
with zipfile.ZipFile(target) as z:
 assert z.testzip() is None
 for path,entry in entries.items():assert hashlib.sha256(z.read(path)).hexdigest()==entry['sha256']
 assert len([n for n in z.namelist() if n.startswith('assets/')])==27
for path in sorted(A.glob('*.png')):
 im=Image.open(path); assert list(im.size)==entries['assets/'+path.name]['dimensions']; im.verify()
print('VERIFIED',len(fire),len(void),len(entries),'manifest entries',len(list(A.glob('*.png'))),'runtime PNG files')
print('ZIP',target.stat().st_size,sha(target))
