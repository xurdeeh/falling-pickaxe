from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from PIL import Image,ImageDraw,ImageFont
from io import BytesIO
from scipy import ndimage
import numpy as np,json,hashlib,base64,shutil,re
O=Path(__file__).parent;P=O.parent;Z=ZipFile(P/'Falling-Pickaxe-0.5.5-R29-Portable-Test-source.zip');get=lambda p:Image.open(BytesIO(Z.read('assets/'+p))).convert('RGBA');sha=lambda b:hashlib.sha256(b).hexdigest();size=128
R=O/'runtime/assets';R.mkdir(parents=True,exist_ok=True);S=O/'sources';S.mkdir(exist_ok=True)
manifest={'scope':'B approved style, staged art only: 34 Ordinary terrain faces + shared bedrock + 9 exact-alpha gameplay pickaxe material variants + exact approved E background. No code, mechanics or APK changes. New textures retain material IDs/properties and distinct variants; user must see all-world actual preview before integration.','source_canonical_sha256':sha((P/'Falling-Pickaxe-0.5.5-R29-Portable-Test-source.zip').read_bytes()),'B_approved_library_id':'archived-design-reference','B_approved_native_sample_zip_sha256':'390c2a93481af1975a752fb3460ec865c364f6574b7152cd73ef45c7717f47aa','files':{},'sources':{},'attribution':{'REFI':'Original REFI Textures by MysticTempest, commit ab86c832875212f3aff151687a8ccf5d63e67166, CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/. All new HD pickaxe artwork and updated gravel are derivatives of game-approved REFI sprites/textures; keep existing credits/license and distribute these derivative artwork files under CC BY-SA4. No Mojang or other external game asset incorporated. Other generated faces/background are project-original ImageGen assets from own approved references.'}}
def add(path,im,info,oldpath=None):
 p=R/path;p.parent.mkdir(parents=True,exist_ok=True)
 if isinstance(im,Image.Image):im.save(p,optimize=True)
 else:p.write_bytes(im)
 i=Image.open(p);rec={'sha256':sha(p.read_bytes()),'dimensions':list(i.size),'mode':i.mode,'previous_runtime_sha256':sha(Z.read('assets/'+(oldpath or path))),**info};manifest['files']['assets/'+path]=rec;return p
# Exact already approved B sample bytes + E. Don't re-encode or replace them.
B=P/'hd-context-samples/B/assets';Bman=json.loads((P/'hd-context-samples/manifest.json').read_text())['assets']['B']['files']
for k in ['stone','gold_ore','diamond_ore','obsidian']:
 p=B/(k+'.png');a=p.read_bytes();assert sha(a)==Bman['assets/'+k+'.png']['sha256'];add(k+'.png',a,{'method':'EXACT approved B sample runtime PNG byte-for-byte','provenance':'B atlas exact selected source crop / 128 BOX','source_box':Bman['assets/'+k+'.png']['source_box']})
for name in ['tools/pickaxe_wood.png','background.png']:
 a=(B/name).read_bytes();assert sha(a)==Bman['assets/'+name]['sha256'];add(name,a,{'method':'EXACT approved B sample runtime PNG byte-for-byte' if name.endswith('wood.png') else 'EXACT approved E original background bytes','provenance':Bman['assets/'+name]})
# Preserve approved source atlas + newly generated source atlases. Data-only patches.
bpath=P/'HD-voxel-B-generated-atlas.png';assert sha(bpath.read_bytes())=='7e0c407496642b6e9a124795f2973a6617eb7736cc26a1a9e0ffd9cfc9b0c62e';shutil.copyfile(bpath,S/'approved-B-source-atlas.png');manifest['sources']['approved-B-source-atlas.png']={'sha256':sha(bpath.read_bytes()),'dimensions':[1536,1024],'library':manifest['B_approved_library_id']}
groups=json.loads((O/'groups.json').read_text());groups['soil'][-1][-2:]=[None,None]
expected_count={'rock':8,'ore':9,'soil':8}
for typ,rows in groups.items():
 parts=sorted(O.glob(f'{typ}-[0-9][0-9].b64'));assert len(parts)==expected_count[typ],(typ,len(parts));blob=base64.b64decode(b''.join(p.read_bytes() for p in parts));rawfile=S/(typ+'-generated-atlas.png');rawfile.write_bytes(blob);raw=Image.open(rawfile).convert('RGB');w,h=raw.size;cols=len(rows[0]);nrows=len(rows);assert abs(w/cols-h/nrows)<1.1,(typ,raw.size)
 manifest['sources'][rawfile.name]={'sha256':sha(blob),'dimensions':list(raw.size),'grid':[cols,nrows],'method':'original newly generated B-style atlas anchored to exact project current variant textures and approved B atlas; no external source.'}
 for y,row in enumerate(rows):
  for x,k in enumerate(row):
   if k is None:continue
   # generated atlases have a thin dark separator. Crop 4px inset around each square
   # to avoid carrying that separator as a new border. Keep material sample square.
   x0,x1=round(w*x/cols),round(w*(x+1)/cols);y0,y1=round(h*y/nrows),round(h*(y+1)/nrows);inset=4;box=(x0+inset,y0+inset,x1-inset,y1-inset)
   crop=raw.crop(box);im=crop.resize((128,128),Image.Resampling.BOX);p=add(k+'.png',im,{'method':'source atlas exact square cell inset4 to remove grid seams, BOX128 (same approved B sample sampler)','source':rawfile.name,'source_sha256':sha(blob),'source_box':list(box),'distinct_material_variant':True,'license':'CC BY-SA 4.0 REFI-derived gravel' if k=='gravel' else 'Original project-created art'})
 print('finished',typ,raw.size,'cells',sum(k is not None for row in rows for k in row))
# Approve B diamond material sample, with same original gameplay alpha geometry;
# mask largest foreground vs solid blue key, then preserve exact canonical alpha.
raw=Image.open(bpath).convert('RGB');cell=raw.crop((1024,512,1536,1024));ci=np.array(cell).astype(np.int16);bg=np.median(np.concatenate([ci[:20].reshape(-1,3),ci[:,:20].reshape(-1,3),ci[-20:].reshape(-1,3),ci[:,-20:].reshape(-1,3)],axis=0),axis=0)
mask=np.linalg.norm(ci-bg[None,None,:],axis=2)>45
lab,n=ndimage.label(mask);cnt=np.bincount(lab.ravel());cnt[0]=0;mask=ndimage.binary_fill_holes(lab==cnt.argmax())
ys,xs=np.where(mask);b=(xs.min(),ys.min(),xs.max()+1,ys.max()+1);cm=mask[b[1]:b[3],b[0]:b[2]];aa=ci[b[1]:b[3],b[0]:b[2]].copy();nn=ndimage.distance_transform_edt(~cm,return_distances=False,return_indices=True);aa[~cm]=aa[nn[0][~cm],nn[1][~cm]]
normalized=np.asarray(Image.fromarray(aa.astype(np.uint8),'RGB').resize((108,108),Image.Resampling.BOX)); mask_res=np.asarray(Image.fromarray(cm.astype(np.uint8)*255,'L').resize((108,108),Image.Resampling.NEAREST))>127
canonical_diamond=np.array(get('tools/pickaxe_diamond.png'));alpha=canonical_diamond[10:118,10:118,3];cov=np.sum(mask_res&(alpha>127))/np.sum(alpha>127);assert cov>.90,cov
newdiamond=canonical_diamond.copy();newdiamond[10:118,10:118,:3]=normalized;newdiamond[newdiamond[:,:,3]==0]=0;dimg=Image.fromarray(newdiamond,'RGBA');assert dimg.getbbox()==(10,10,118,118);assert np.array_equal(newdiamond[:,:,3],canonical_diamond[:,:,3]);add('tools/pickaxe_diamond.png',dimg,{'method':'exact approved B diamond generated material normalized to canonical visible108px, retain EXACT canonical 128 alpha/bbox; nearest foreground only at minor alignment mismatch','source':'approved-B-source-atlas.png','source_box':[1024,512,1536,1024],'generated_tight_box_relative':[int(x) for x in b],'generated_alpha_overlap_ratio':float(cov),'alpha_sha256':sha(newdiamond[:,:,3].tobytes()),'bbox':[10,10,118,118],'license':'CC BY-SA 4.0 MysticTempest REFI derivative'})
print('diamond overlap',cov,'bounds',b,'background',bg)
# Deterministic HD material mapping: retain per-pixel approved material tint and
# exact canonical alpha. Transfer fine B metal/wood light variation by ratio,
# preserving relative hues including fire lava and void ivory/crystals.
canon_wood=np.asarray(get('tools/pickaxe_wood.png')).astype(np.float32);bwood=np.asarray(Image.open(R/'tools/pickaxe_wood.png').convert('RGBA')).astype(np.float32);cd=canonical_diamond.astype(np.float32);bd=newdiamond.astype(np.float32)
alpha=(cd[:,:,3]>0);head=alpha&(cd[:,:,1]>cd[:,:,0]+17)&(cd[:,:,2]>cd[:,:,0]+17);shaft=alpha&(~head)
luma=lambda x:x[:,:,0]*.2126+x[:,:,1]*.7152+x[:,:,2]*.0722
# ratio within identical original colored cells: no hallucinated new texture details.
hr=np.clip((luma(bd)+18)/(luma(cd)+18),.58,1.58);wr=np.clip((luma(bwood)+18)/(luma(canon_wood)+18),.62,1.48)
for id in ['stone','copper','iron','gold','netherite','fire_obsidian','void']:
 path='tools/pickaxe_'+id+'.png';orig=np.array(get(path));assert np.array_equal(orig[:,:,3],canonical_diamond[:,:,3]),id
 a=orig.astype(np.float32);strength=.92 if id=='stone' else 1.0;strength=.8 if id in ['fire_obsidian','void'] else strength;factor=1+strength*(hr-1);result=a.copy();result[:,:,:3][head]=np.clip(a[:,:,:3][head]*factor[head,None],0,255)
 sf=1+.8*(wr-1);result[:,:,:3][shaft]=np.clip(a[:,:,:3][shaft]*sf[shaft,None],0,255)
 same_wood=shaft&np.all(a[:,:,:3]==canon_wood[:,:,:3],axis=2);result[:,:,:3][same_wood]=bwood[:,:,:3][same_wood]
 # Dark metal material stays muted, warm palette stays warm, special two-color
 # designs retain canonical tinted pixel pattern exactly; only within-pixel light detail changes.
 result=np.rint(result).astype(np.uint8);result[:,:,3]=orig[:,:,3];result[result[:,:,3]==0]=0;out=Image.fromarray(result,'RGBA');assert out.getbbox()==(10,10,118,118) and np.array_equal(result[:,:,3],orig[:,:,3]);add(path,out,{'method':'deterministic native material luminance-detail transfer from exact B HD wood and diamond surfaces onto same approved per-pixel material palette and canonical alpha; hue and head/shaft pattern preserved (not a new tool silhouette). Shared shaft exact B wood where canonical source shaft RGB identical.','source':'approved B wood + diamond atlas/material donors + prior exact approved tool palette','alpha_sha256':sha(result[:,:,3].tobytes()),'bbox':[10,10,118,118],'head_pixels':int(head.sum()),'shaft_pixels':int(shaft.sum()),'same_wood_pixels':int(same_wood.sum()),'material_style_strength':strength,'license':'CC BY-SA 4.0 MysticTempest REFI derivative'})
# Full exact runtime filename and distinct variant coverage.
counts=[6,5,4,1,3,1,2,1,1,1,1,2,1,3,1,1];ids=['stone','dark_stone','gold_ore','red_ore','dirt','tnt','coal_ore','iron_ore','copper_ore','lapis_ore','emerald_ore','diamond_ore','amethyst_ore','grass','gravel','obsidian'];faces=[k+(('_'+str(i)) if i else '') for k,n in zip(ids,counts) for i in range(n)]+['bedrock'];assert len(faces)==35
runtime_faces={n for n in manifest['files'] if n.startswith('assets/') and not n.startswith('assets/tools/') and n!='assets/background.png'};assert runtime_faces=={'assets/'+k+'.png' for k in faces},(runtime_faces,faces)
assert len({manifest['files'][n]['sha256'] for n in runtime_faces})==35
for k in faces:
 p=R/(k+'.png');im=Image.open(p);assert im.size==(128,128) and im.mode=='RGB'
 tools=['wood','stone','copper','iron','gold','diamond','netherite','fire_obsidian','void']
for k in tools:
 p=R/('tools/pickaxe_'+k+'.png');im=Image.open(p);assert im.size==(128,128) and im.getbbox()==(10,10,118,118);assert im.getchannel('A').tobytes()==get('tools/pickaxe_'+k+'.png').getchannel('A').tobytes();manifest['files']['assets/tools/pickaxe_'+k+'.png']['alpha_sha256']=sha(im.getchannel('A').tobytes());manifest['files']['assets/tools/pickaxe_'+k+'.png']['bbox']=[10,10,118,118]
# Preserve source credits for derivative art. No external fetch or dependency.
L=O/'licenses';L.mkdir(exist_ok=True)
for source,n in [('assets/source/license/License.txt','REFI-License.txt'),('assets/source/license/README.md','REFI-README.md'),('assets/source/license/ATTRIBUTION.txt','REFI-ATTRIBUTION.txt')]: (L/n).write_bytes(Z.read(source))
manifest['invariants']={'terrain_128_count':35,'unique_terrain_sha_count':35,'tools_128_count':9,'all_tools_exact_alpha':True,'all_tools_visible_bbox':[10,10,118,118],'exact_B_base_sample_files':['stone.png','gold_ore.png','diamond_ore.png','obsidian.png','tools/pickaxe_wood.png'],'exact_E_background_sha256':manifest['files']['assets/background.png']['sha256'],'mechanics_ids_variant_counts_unchanged':True,'source_crop_runtime_scaling_required':'normalize region UV existing 64 coords for128; keep same 60 logical cell / chip size and RNG; pick sprite same 128 alpha and bounds.'}
(O/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2));zipf=O/'B-ordinary-terrain-tools-staged.zip'
with ZipFile(zipf,'w',ZIP_DEFLATED,compresslevel=9) as zz:
 for p in sorted(R.rglob('*.png')):zz.write(p,str(p.relative_to(R.parent)))
 for p in sorted(S.glob('*.png')):zz.write(p,'sources/'+p.name)
 for p in sorted(L.iterdir()):zz.write(p,'licenses/'+p.name)
 zz.write(O/'manifest.json','manifest.json');zz.write(Path(__file__),'build_ordinary_hd_stage.py');zz.write(O/'groups.json','groups.json')
with ZipFile(zipf) as zz:
 assert zz.testzip() is None
 for n,rec in manifest['files'].items():assert sha(zz.read(n))==rec['sha256']
print('Final ZIP',zipf,zipf.stat().st_size,sha(zipf.read_bytes()),'runtime count',len(manifest['files']),'unique terrain',len({manifest['files'][n]['sha256'] for n in runtime_faces}))
# Compact actual-resolution contacts for QA only, not native screenshots.
fontdata=Z.read('assets/DejaVuSans-Bold.ttf');font=lambda size:ImageFont.truetype(BytesIO(fontdata),size);bg='#181e20';cream='#fbe8c1';muted='#b9bdbb';green='#b8e271';
# 17 material identities, 3 rows of6 pairs: previous/new side-by-side
baseids=ids+['bedrock'];ru={'stone':'Камень','dark_stone':'Глуб. сланец','gold_ore':'Золото','red_ore':'Редстоун','dirt':'Земля','tnt':'TNT','coal_ore':'Уголь','iron_ore':'Железо','copper_ore':'Медь','lapis_ore':'Лазурит','emerald_ore':'Изумруд','diamond_ore':'Алмаз','amethyst_ore':'Аметист','grass':'Дёрн','gravel':'Гравий','obsidian':'Обсидиан','bedrock':'Бедрок'}
CW=240;CH=160;cols=5;rows=(len(baseids)+cols-1)//cols;board=Image.new('RGB',(cols*CW+30,80+rows*CH),bg);d=ImageDraw.Draw(board);d.text((16,12),'B HD voxel · все материалы обычного мира',font=font(27),fill=cream);d.text((16,47),'Слева прежний, справа новый • одинаковый размер • без изменения механики',font=font(19),fill=muted)
for i,k in enumerate(baseids):
 x=15+(i%cols)*CW;y=84+(i//cols)*CH;d.text((x+110,y+8),ru[k],font=font(17),fill=cream,anchor='mm');a=get(k+'.png').convert('RGB').resize((108,108),Image.Resampling.NEAREST);b=Image.open(R/(k+'.png')).convert('RGB').resize((108,108),Image.Resampling.NEAREST);board.paste(a,(x,y+30));board.paste(b,(x+112,y+30));d.text((x+54,y+146),'было',font=font(13),anchor='mm',fill=muted);d.text((x+166,y+146),'B',font=font(13),anchor='mm',fill=green)
board.save(O/'B-ordinary-all-materials-before-after.png')
# All 35 variant IDs demonstrate no copied/repeated textures.
cols=7;CW=146;CH=156;board=Image.new('RGB',(cols*CW+24,80+((len(faces)+cols-1)//cols)*CH),bg);d=ImageDraw.Draw(board);d.text((15,13),'35 текстур B · разные варианты, не повтор одного блока',font=font(25),fill=cream);d.text((15,48),'Каждая ячейка 128×128, один и тот же визуальный размер',font=font(18),fill=muted)
for i,k in enumerate(faces):
 x=12+i%cols*CW;y=80+i//cols*CH;board.paste(Image.open(R/(k+'.png')).convert('RGB'),(x+9,y));d.text((x+73,y+139),k.replace('_ore',''),font=font(13),anchor='mm',fill=cream)
board.save(O/'B-ordinary-all-variants.png')
# Actual 135px visible tools current/new, matching pose and material IDs, 3 per row.
CW=322;CH=185;board=Image.new('RGB',(cols*0+3*CW+20,80+3*CH),bg);d=ImageDraw.Draw(board);d.text((13,13),'B · девять кирок, одинаковая форма и палитра',font=font(26),fill=cream);d.text((13,48),'Слева прежняя, справа HD B • ровно 135px видимый размер',font=font(18),fill=muted)
for i,k in enumerate(tools):
 x=10+i%3*CW;y=83+i//3*CH;d.text((x+155,y+10),k,font=font(17),anchor='mm',fill=cream)
 for j,im in enumerate([get('tools/pickaxe_'+k+'.png'),Image.open(R/('tools/pickaxe_'+k+'.png')).convert('RGBA')]):
  box=Image.new('RGBA',(150,150),'#618ba4');p=im.crop((10,10,118,118)).resize((135,135),Image.Resampling.NEAREST);box.alpha_composite(p,(7,7));board.paste(box.convert('RGB'),(x+j*155,y+24))
board.save(O/'B-nine-pickaxes-before-after.png')
print('catalogs ready')
