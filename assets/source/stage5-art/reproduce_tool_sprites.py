"""Reproduce the nine final approved runtime sprites from licensed original source files and exact manifest.
User-approved final Stage5 artwork: seven A, Fire F2, Void V8.
Usage: python reproduce_tool_sprites.py <output-dir>
"""
from pathlib import Path
from PIL import Image
import hashlib,json,sys
ROOT=Path(__file__).parent
PROJECT=ROOT.parents[2]
manifest=json.loads((ROOT/'pickaxe-tier-manifest.json').read_text())
src=ROOT/'approved-diamond-source.png';sha=lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert sha(src)==manifest['canonical_diamond']['sha256']
im=Image.open(src).convert('RGBA')
HEAD=[(18,61,62,255),(29,162,149,255),(39,199,181,255),(73,224,206,255)]
WOOD=[(61,37,20,255),(145,96,44,255),(103,65,29,255),(91,56,27,255)]
b=[10,17,24,32,39,46,53,60,68,75,82,89,96,104,111,118]
out=Path(sys.argv[1]);out.mkdir(parents=True,exist_ok=True)
for record in manifest['selected_derivatives']:
 if record['method']=='A_palette_only':
  original=PROJECT/record['original_A_source']
  assert sha(original)==record['source_sha256']
  a=Image.open(original).convert('RGBA').transpose(Image.Transpose.ROTATE_90);a=a.crop(a.getbbox())
  old=list(a.getdata());m={tuple(c['from']):tuple(c['to']) for c in record['color_map']}
  new=a.copy();new.putdata([m.get(c,c) for c in old])
  assert new.getchannel('A').tobytes()==a.getchannel('A').tobytes()
  a=Image.new('RGBA',(128,128));a.alpha_composite(new.resize((108,108),Image.Resampling.NEAREST),(10,10))
 else:
  assert record['approved_variant'] in ('F2','V8')
  a=im.copy();p=a.load();base=im.load()
  wp=record['handle_palette'];wm={x:tuple(y)+(255,) for x,y in zip(WOOD,wp)}
  for y in range(15):
   for x in range(15):
    x0,x1=b[x],b[x+1];y0,y1=b[y],b[y+1];old=base[x0,y0]
    assert all(base[xx,yy]==old for xx in range(x0,x1) for yy in range(y0,y1))
    new=wm.get(old,old)
    if old in HEAD:
     start,pattern=record['head_material_pattern'][str(y)];new=tuple(record['color_key'][pattern[x-start]])+(255,)
    elif y in (4,5) and old==(145,96,44,255):
     new=tuple(record['neck_wrap_rgb'])+(255,)
    for yy in range(y0,y1):
     for xx in range(x0,x1):p[xx,yy]=new
  assert a.getchannel('A').tobytes()==im.getchannel('A').tobytes()
 assert a.size==(128,128) and a.getbbox()==(10,10,118,118)
 f=out/Path(record['runtime_path']).name;a.save(f,optimize=True)
 assert sha(f)==record['sha256'],(f,sha(f),record['sha256'])
print('PASS: all nine approved PNGs reproduced byte-for-byte')
