"""Build Stage 5.5 O-unified sign/door art from the exact game material.
Requires Pillow and NumPy. Outputs to a separate directory unless specified.
Original REFI texture donor attributed in assets/licenses/REFI-menu-icons.txt.
"""
from pathlib import Path
from PIL import Image
import numpy as np
import random,sys
A=Path(__file__).resolve().parents[2]
R=Path(sys.argv[1]) if len(sys.argv)>1 else Path.cwd()/"generated-menu-icons"
R.mkdir(parents=True,exist_ok=True)
SOURCE=A/'tools/pickaxe_gold.png';gold=Image.open(SOURCE).convert('RGBA')
gold_crop=gold.crop(gold.getbbox()); assert gold_crop.size==(108,108)
assert gold_crop.tobytes()==Image.open(A/'workshop_tool_glyphs/gold.png').convert('RGBA').tobytes()
# Fine luminance material facets from the actual HD game sprite. This
# is the same B-stage wood detail and lighting, not a new random aesthetic.
donor=np.asarray(gold_crop).astype(float);luma=donor[:,:,0]*.2126+donor[:,:,1]*.7152+donor[:,:,2]*.0722
tiles=[]
for y in range(35,90,3):
    for x in range(max(y-8,20),min(y+13,100),2):
        patch=donor[y:y+7,x:x+7]
        if patch.shape!=(7,7,4) or patch[:,:,3].min()<255:continue
        if not (patch[:,:,0].mean()>1.32*patch[:,:,1].mean()>1.2*patch[:,:,2].mean()):continue
        v=luma[y:y+7,x:x+7]
        if np.mean(v)<24 or np.mean(v)>140 or v.std()<6:continue
        rel=np.clip(v/max(v.mean(),1),.70,1.34)
        tiles.append(rel)
assert len(tiles)>15,len(tiles)
# Authored pixel silhouettes at a native 128px canvas; surfaces hand-textured
# within each grid cell with 8x8 actual-pickaxe material samples, pixel facets
# and deliberate light/dark surfaces. Not an upscaled low-res texture.
N=16;T=8;rng=random.Random(5505)
def rgb(hex):return np.array(tuple(bytes.fromhex(hex)),dtype=float)
def icon_grid(rows,pal):
    assert len(rows)==N and {len(row) for row in rows}=={N}
    im=np.zeros((N*T,N*T,4),dtype=np.uint8)
    for y,row in enumerate(rows):
        for x,c in enumerate(row):
            if c=='.':continue
            base=rgb(pal[c])
            sample=tiles[(x*31+y*11+rng.randint(0,len(tiles)-1))%len(tiles)]
            # detail inside original grid at native resolution, mild in the
            # seam cells and stronger for bright material faces.
            fact=(1+(np.asarray(Image.fromarray(sample.astype(np.float32)).resize((T,T),Image.Resampling.BILINEAR))-1)*(.36 if c not in 'oxd' else .20))
            # Crisp small facets: lighter NW edge, shadow SE. Deliberately
            # no smooth 3D silhouette, no large gradients or glossy highlights.
            facet=np.ones((T,T));facet[0,:]*=1.07;facet[:,0]*=1.04;facet[-1,:]*=.89;facet[:,-1]*=.91
            if c in 'oxd':facet[0,:]*=.94;facet[:,0]*=.97
            # A few squared secondary bevel facets like those in gold's shaft.
            if (x+y)%3==0:
                facet[1:3,1:3]*=1.035
            col=np.clip(base[None,None,:]*fact[:,:,None]*facet[:,:,None],0,255).astype(np.uint8)
            im[y*T:(y+1)*T,x*T:(x+1)*T,:3]=col;im[y*T:(y+1)*T,x*T:(x+1)*T,3]=255
    return Image.fromarray(im,'RGBA')
# Original oak directional sign: a broad plank panel, short post,
# carved right-pointing arrow. Palette sampled to match the game's shaft.
# Dark outline and stepped corner rather than a 3D perspective box.
# Shape first, then authored colors within the grid: crisp readable arrow.
def blanks():return [['.']*16 for _ in range(16)]
def rect(g,x0,y0,x1,y1,c):
    for y in range(y0,y1+1):
        for x in range(x0,x1+1):g[y][x]=c
sg=blanks()
rect(sg,1,2,14,10,'o')
for y in range(3,10):
    rect(sg,2,y,13,y,'h' if y==3 else 'm' if y in (5,8) else 'l')
rect(sg,2,10,13,10,'x')
# Solid dark directional shape, easy to read even at native 54px.
rect(sg,4,6,9,7,'d')
for x,y in [(9,4),(9,5),(10,5),(10,6),(11,6),(12,6),(10,7),(11,7),(9,8),(10,8),(9,9)]:
    sg[y][x]='d'
rect(sg,6,11,9,15,'o');rect(sg,7,11,8,14,'m');rect(sg,7,11,7,14,'h')
sign_rows=[''.join(r) for r in sg]
sign_pal={'o':'4c3019','h':'d5a367','m':'a9763e','l':'bd8b4e','d':'3d2411','x':'704821'}
# Warm acacia grille, specific tall slats and an unmistakable cross-rail.
dg=blanks()
rect(dg,3,0,13,15,'o')
rect(dg,4,1,12,14,'m')
rect(dg,4,1,12,1,'h');rect(dg,4,14,12,14,'d')
rect(dg,4,2,4,13,'h');rect(dg,12,2,12,13,'d')
for x in [6,9]:
    rect(dg,x,2,x+1,6,'.');rect(dg,x,9,x+1,13,'.')
rect(dg,5,7,11,8,'m');rect(dg,5,7,11,7,'h')
rect(dg,5,2,5,6,'l');rect(dg,8,2,8,6,'h');rect(dg,11,2,11,6,'l')
rect(dg,5,9,5,13,'l');rect(dg,8,9,8,13,'h');rect(dg,11,9,11,13,'l')
dg[7][11]='p';dg[8][11]='q'
door_rows=[''.join(r) for r in dg]
door_pal={'o':'503019','h':'d6a168','m':'b97d47','l':'c98c55','d':'79461f','p':'c3bab0','q':'6a5a46','x':'4f3019'}
sign=icon_grid(sign_rows,sign_pal);door=icon_grid(door_rows,door_pal)
# Sign uses 14x14 occupied pixels; door uses 9x16 like original REFI
# acacia item. Normalize to the actual game's 108px visible item bounds.
def actual_size(im):
    x=im.crop(im.getbbox());x.thumbnail((108,108),Image.Resampling.LANCZOS)
    out=Image.new('RGBA',(128,128));out.alpha_composite(x,((128-x.width)//2,(128-x.height)//2));return out
sign=actual_size(sign);door=actual_size(door)
sign.save(R/'wooden-sign.png');door.save(R/'acacia-door.png')
