"""Diagnostic reconstruction: exact live Godot state + original approved textures.
NOT an in-engine screenshot or renderer benchmark. Headless's dummy GPU cannot
render the actual project; this verifies authored layout and asset integration.
"""
from pathlib import Path
import json, math
from PIL import Image,ImageDraw,ImageFont,ImageEnhance,ImageChops
P=Path(__file__).resolve().parents[1]
A=P/'assets';O=P/'artifacts'
trace={}
N=Image.Resampling.NEAREST;C=60;W,H=480,1040;depth=4
grid={}
cache={}
def front(name):
    if name not in cache:cache[name]=Image.open(A/name).convert('RGB')
    return cache[name]
def draw_state(f,overlay=None):
    cy=round(f['camera_y'])
    scroll=min(f['camera_y']*.026,72)
    im=Image.open(A/trace.get('background','background.png')).convert('RGB').resize((W,round(H+scroll)),Image.Resampling.BILINEAR).crop((0,round(scroll),W,round(scroll)+H))
    for (x,y),(k,name) in grid.items():
        a=x*C;b=y*C-cy;t=front(name)
        if b>H+4 or b<-C-4:continue
        if (x,y-1) not in grid:
            strip=ImageEnhance.Brightness(t.crop((0,0,t.width,14*t.height/64)).resize((C,depth),N)).enhance(1.16)
            for i in range(depth):im.paste(strip.crop((0,i,C,i+1)),(a+depth-i,b-depth+i))
        if (x+1,y) not in grid:
            strip=ImageEnhance.Brightness(t.crop((50*t.width/64,0,t.width,t.height)).resize((depth,C),N)).enhance(.74)
            for i in range(depth):im.paste(strip.crop((i,0,i+1,C)),(a+C+i,b-i))
    for (x,y),(k,name) in grid.items():
        a=x*C;b=y*C-cy
        if b>H+4 or b<-C-4:continue
        t=front(name).resize((C,C),N);d=ImageDraw.Draw(t)
        for q in range(C):
            d.point((q,C-1),tuple(round(v*.76) for v in t.getpixel((q,C-1))))
            d.point((C-1,q),tuple(round(v*.79) for v in t.getpixel((C-1,q))))
        im.paste(t,(a,b))
    for x,y,hp,stage in f.get('damage',[]):
        if stage<0 or (x,y) not in grid:continue
        mask=Image.open(A/f'cracks/crack_stage_{stage+1:02}.png').convert('RGBA').resize((C,C),N)
        im.paste(mask,(x*C,y*C-cy),mask.getchannel('A'))
    for d in trace['decorations']:
        if grid.get((d['x'],d['y']),(-1,''))[0]!=13:continue
        t=Image.open(A/d['texture']).convert('RGBA').crop(tuple(map(int,d['crop']))).resize((d['width'],d['height']),N)
        im.paste(t,(d['x']*C+(C-d['width'])//2+2,d['y']*C-d['height']-cy),t)
    p=f['pick']['p']; pos=(round(p[0]),round(p[1]-cy))
    sprite=Image.open(A/trace.get('pickaxe','pickaxe.png')).convert('RGBA');sprite=sprite.crop(sprite.getbbox()).resize((69,69),N)
    sprite=sprite.rotate(-math.degrees(f['pick']['r']),N,expand=True)
    im.paste(sprite,(pos[0]-sprite.width//2,pos[1]-sprite.height//2),sprite)
    if overlay: overlay(im,f)
    heart=Image.open(A/'heart.png').convert('RGBA');heart=heart.crop(heart.getbbox()).resize((25,25),N)
    d=ImageDraw.Draw(im);font=ImageFont.truetype(str(A/'DejaVuSans-Bold.ttf'),26)
    msg=f"{f['hp']}/{trace.get('max_hp',400)}";w=d.textlength(msg,font=font);left=round(max(7,min(W-w-36,pos[0]-(w+30)/2)));liney=round(max(29,min(1005,pos[1]-54)))
    im.paste(heart,(left,liney-23),heart);d.text((left+30,liney),msg,font=font,fill='#fffdf2',stroke_width=2,stroke_fill='#17222a',anchor='ls')
    if f["mode"]==0:
        d.rectangle((87,915,392,971),fill='#14242a');d.rectangle((87,915,90,971),fill='#64c6b7')
        d.text((240,943),'Коснись, чтобы бросить',fill='#fff6e2',font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',20),anchor='mm')
    return im

if __name__=="__main__":
    trace=json.loads((O/'gameplay-trace-0.2.1.json').read_text())
    grid={(x,y):(kind,name) for x,y,kind,name in trace['grid']}
    frame=trace['frames'][0];ready=draw_state(frame)
    ready.save(O/'Natural-world-0.2.1-ready-reconstruction.png')
    reference=Image.open(O/'proposals/natural-world-assets/natural-world-map-preview.png').convert('RGB')
    # The earlier approved map preview has illustrative HP and different tool;
    # only compare background, terrain/decor away from HUD/tool/prompt.
    diff=ImageChops.difference(ready,reference)
    mask=ImageDraw.Draw(diff)
    mask.rectangle((130,420,420,577),fill=(0,0,0))
    mask.rectangle((80,909,400,978),fill=(0,0,0))
    changed=sum(p!=(0,0,0) for p in diff.get_flattened_data())
    print('Terrain/background/decor pixel differences outside HUD/pick/READY prompt:',changed)
    assert changed==0, f'Unexpected layout reconstruction diff: {changed}'
