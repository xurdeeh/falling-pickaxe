"""Diagnostic reconstruction of two actual Godot frame states. Not GPU capture."""
from pathlib import Path
import json
from PIL import Image,ImageDraw,ImageFont
import render_natural_state as art
P=Path(__file__).resolve().parents[1];A=P/'artifacts'
trace=json.loads((A/'gameplay-trace-0.4.0.json').read_text())
N=Image.Resampling.NEAREST;cache={}
def font(n,b=False):
    return ImageFont.truetype(str(P/'assets/DejaVuSans-Bold.ttf') if b else '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',n)
def draw_fx(im,f):
    cy=round(f['camera_y'])
    for c in f['chips']:
        x,y=c['p'];y-=cy
        if not (-8<=x<488 and -8<=y<1048):continue
        resource=c['tex']
        if resource not in cache:cache[resource]=Image.open(P/'assets'/resource).convert('RGBA')
        sx,sy,sw,sh=map(round,c['src']);sz=round(c['size'])
        face=cache[resource]
        fragment=face.crop((sx*face.width/64,sy*face.height/64,(sx+sw)*face.width/64,(sy+sh)*face.height/64)).resize((sz,sz),N)
        alpha=round(255*min(1,max(0,c['t']/.11)))
        fragment.putalpha(fragment.getchannel('A').point(lambda a:round(a*alpha/255)))
        im.paste(fragment,(round(x),round(y)),fragment)
def render(idx):
    art.trace=trace;art.grid={(x,y):(kind,name) for x,y,kind,name in trace['grid']}
    for f in trace['frames'][:idx+1]:
        for x,y in f['removed']:art.grid.pop((x,y),None)
    return art.draw_state(trace['frames'][idx],overlay=draw_fx)
def visible(f):
    cy=f['camera_y']
    return [c for c in f['chips'] if 20<c['p'][0]<460 and 100<c['p'][1]-cy<960 and c['t']>.12]
indices=[i for i,f in enumerate(trace['frames']) if 4<=len(visible(f))<=16 and not any('ore' in c['tex'] for c in visible(f))]
idx=indices[0] if indices else 31
ore=[i for i,f in enumerate(trace['frames']) if i>idx+10 and 4<=len(visible(f))<=18 and any('ore' in c['tex'] for c in visible(f))]
idx2=ore[0] if ore else idx+20
panels=[(render(idx),idx,'Обычные осколки'),(render(idx2),idx2,'Осколки руды')]
sheet=Image.new('RGB',(1000,1400),'#151c1d');d=ImageDraw.Draw(sheet)
d.text((20,13),'ЭТАП 4  /  ТЕКСТУРНЫЕ ОСКОЛКИ',font=font(27,True),fill='#e8f1ec')
d.text((20,50),'Реконструкция двух реальных кадров Godot. Без чисел у ударов, вспышек и колец.',font=font(15),fill='#b0c5bf')
for i,(im,idx,label) in enumerate(panels):
    f=trace['frames'][idx];x=14+i*492
    d.text((x,79),f'{label} · {f["time"]:.2f} с',font=font(16,True),fill='#8dd4c7')
    sheet.paste(im,(x,106))
    cs=visible(f)
    if cs:
        focus=next((c for c in cs if 'ore' in c['tex']),cs[0])
        px=round(focus['p'][0]);py=round(focus['p'][1]-f['camera_y'])
        cx=max(0,min(480-120,px-60));cy=max(0,min(1040-70,py-35))
        crop=im.crop((cx,cy,cx+120,cy+70))
        d.text((x,1155),'Увеличение фрагментов ×3',font=font(15),fill='#b0c5bf')
        sheet.paste(crop.resize((360,210),N),(x+50,1178))
sheet.save(A/'Stage4-texture-fragments-diagnostic.png',optimize=True)
print('Trace-derived frames:',idx,idx2)
