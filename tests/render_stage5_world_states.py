"""Visual diagnostic: actual Godot headless world state rendered with approved
PNG pixels. NOT an in-engine screenshot or device-performance benchmark."""
from pathlib import Path
import math,json
from PIL import Image,ImageDraw,ImageFont,ImageEnhance
p=Path(__file__).resolve().parents[1]; a=p/'assets'; out=p/'artifacts'; N=Image.Resampling.NEAREST; W,H=480,1040; C=60
font=lambda n:ImageFont.truetype(str(a/'DejaVuSans-Bold.ttf'),n)
def render(state):
    cy=round(state['camera_y']);scroll=round(min(state['camera_y']*.026,72));im=Image.open(a/state['background']).convert('RGB').resize((W,H+scroll),Image.Resampling.BILINEAR).crop((0,scroll,W,H+scroll));grid={(x,y):(kind,name) for x,y,kind,name in state['grid']};cache={}
    def tex(name):
        if name not in cache:cache[name]=Image.open(a/name).convert('RGB')
        return cache[name]
    for (x,y),(kind,name) in grid.items():
        px=x*C;py=y*C-cy;t=tex(name)
        if py>H+4 or py<-C-4:continue
        if (x,y-1) not in grid:
            strip=ImageEnhance.Brightness(t.crop((0,0,t.width,14*t.height/64)).resize((C,4),N)).enhance(1.16)
            for i in range(4):im.paste(strip.crop((0,i,C,i+1)),(px+4-i,py-4+i))
        if (x+1,y) not in grid:
            strip=ImageEnhance.Brightness(t.crop((50*t.width/64,0,t.width,t.height)).resize((4,C),N)).enhance(.74)
            for i in range(4):im.paste(strip.crop((i,0,i+1,C)),(px+C+i,py-i))
    for (x,y),(kind,name) in grid.items():
        px=x*C;py=y*C-cy
        if py>H+4 or py<-C-4:continue
        t=tex(name).resize((C,C),N);d=ImageDraw.Draw(t)
        for q in range(C):
            d.point((q,C-1),tuple(round(v*.76) for v in t.getpixel((q,C-1))))
            d.point((C-1,q),tuple(round(v*.79) for v in t.getpixel((C-1,q))))
        im.paste(t,(px,py))
    for x,y,hp,stage in state.get('damage',[]):
        px=x*C;py=y*C-cy
        if stage<0 or (x,y) not in grid or py>H or py<-C:continue
        mask=Image.open(a/f'cracks/crack_stage_{stage+1:02}.png').convert('RGBA').resize((C,C),N)
        im.paste(mask,(px,py),mask.getchannel('A'))
    for d in state['decorations']:
        t=Image.open(a/d['texture']).convert('RGBA').crop(tuple(map(int,d['crop']))).resize((d['width'],d['height']),N);im.paste(t,(d['x']*C+(C-d['width'])//2+2,d['y']*C-d['height']-cy),t)
    pos=(round(state['pick']['p'][0]),round(state['pick']['p'][1]-cy));sprite=Image.open(a/state['pickaxe']).convert('RGBA');sprite=sprite.crop(sprite.getbbox()).resize((69,69),N).rotate(-math.degrees(state['pick']['r']),N,expand=True);im.paste(sprite,(pos[0]-sprite.width//2,pos[1]-sprite.height//2),sprite)
    for c in state['chips']:
        x,y,w,h=map(int,c['src']);sz=round(c['size']);face=tex(c['texture']);frag=face.crop((x*face.width/64,y*face.height/64,(x+w)*face.width/64,(y+h)*face.height/64)).resize((sz,sz),N);at=(round(c['p'][0]),round(c['p'][1]-cy));im.paste(frag,at,Image.new('L',(sz,sz),round(255*min(1,c['t']/.11))))
    d=ImageDraw.Draw(im);heart=Image.open(a/'heart.png').convert('RGBA');heart=heart.crop(heart.getbbox()).resize((25,25),N);msg=f"{state['hp']}/{state['max_hp']}";w=d.textlength(msg,font=font(26));left=round(max(7,min(W-w-36,pos[0]-(w+30)/2)));liney=round(max(29,min(1005,pos[1]-54)));im.paste(heart,(left,liney-23),heart);d.text((left+30,liney),msg,font=font(26),fill='#fffdf2',stroke_width=2,stroke_fill='#17222a',anchor='ls');return im
panel=Image.new('RGB',(3*W+80,H+110),'#182022');d=ImageDraw.Draw(panel)
for i,(key,label) in enumerate([('ordinary','Верхний мир · деревянная'),('fire','Огненный мир · огненно-обсидиановая'),('void','Пустота · пустотная')]):
    s=json.loads((out/f'stage5-{key}-state.json').read_text());x=20+i*(W+20);panel.paste(render(s),(x,58));d.text((x+W/2,28),label,font=font(18 if len(label)>30 else 21),fill='#e8f1dc',anchor='mm')
d.text((panel.width/2,panel.height-25),'Реконструкция из реального состояния Godot · не скриншот устройства',font=font(19),fill='#bed0ce',anchor='mm');panel.save(out/'Stage5-worlds-gameplay-diagnostic.png')
