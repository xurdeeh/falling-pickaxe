"""Simulated-device layout diagnostic from actual Godot trace + safe-area JSON.
This is explicitly not an Android screenshot, GPU render or performance test.
"""
from pathlib import Path
import json
from PIL import Image,ImageDraw,ImageFont
import render_natural_state as art
P=Path(__file__).resolve().parents[1]
A=P/'artifacts'
trace=json.loads((A/'gameplay-trace-0.3.0.json').read_text())
layouts=json.loads((A/'stage3-layout-test.json').read_text())
art.grid={(x,y):(kind,name) for x,y,kind,name in trace['grid']}
art.trace=trace
frame=trace['frames'][0].copy();frame['mode']=1 # suppress original fixed prompt; layout data supplies runtime computed card
logical=art.draw_state(frame)
fontpath='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
def font(n,b=False):
    return ImageFont.truetype(str(P/'assets/DejaVuSans-Bold.ttf') if b else fontpath,n)
def rebuild(spec,label):
    bg=logical.copy();d=ImageDraw.Draw(bg)
    x,y,w,h=spec['ready']
    d.rectangle((round(x),round(y),round(x+w)-1,round(y+h)-1),fill='#14242a')
    d.rectangle((round(x),round(y),round(x)+3,round(y+h)-1),fill='#64c6b7')
    d.text((round(x+w/2),round(y+28)),label,font=font(20),fill='#fff6e2',anchor='mm')
    W,H=map(int,spec['size']);cx,cy,cw,ch=spec['content']
    phone=Image.new('RGB',(W,H),'#111518')
    phone.paste(bg.resize((round(cw),round(ch)),Image.Resampling.NEAREST),(round(cx),round(cy)))
    sx,sy,sw,sh=map(round,spec['physical_safe'])
    # Overpaint only explicitly simulated physical system inset zones.
    if sy or sx or sx+sw<W or sy+sh<H:
        d=ImageDraw.Draw(phone)
        d.rectangle((0,0,W-1,sy-1),fill='#111518')
        d.rectangle((0,sy+sh,W-1,H-1),fill='#111518')
        if sx:d.rectangle((0,sy,sx-1,sy+sh-1),fill='#111518')
        if sx+sw<W:d.rectangle((sx+sw,sy,W-1,sy+sh-1),fill='#111518')
        if H-(sy+sh)>=10:
            b=min(70,W//5)
            d.rounded_rectangle((W//2-b//2,H-10,W//2+b//2,H-6),radius=2,fill='#dce1e0')
    return phone
examples=[(layouts[0],'320 × 568','Короткий экран','Коснись, чтобы бросить'),
          (layouts[1],'360 × 800','Обычный экран','Коснись, чтобы бросить'),
          (layouts[4],'360 × 800','Имитация выреза и жестов','Коснись, чтобы продолжить')]
sheet=Image.new('RGB',(1120,920),'#151c1d');d=ImageDraw.Draw(sheet)
d.text((20,16),'ЭТАП 3  /  АДАПТИВНЫЙ ЭКРАН',font=font(27,True),fill='#e8f1ec')
d.text((20,55),'Диагностическая реконструкция из состояний и координат Godot, не скриншоты Android.',font=font(15),fill='#b0c5bf')
for i,(spec,title,sub,label) in enumerate(examples):
    src=rebuild(spec,label)
    x=20+366*i
    d.text((x,88),title,font=font(19,True),fill='#8dd4c7')
    d.text((x,117),sub,font=font(15),fill='#d5dfdc')
    src.thumbnail((344,765),Image.Resampling.NEAREST)
    sheet.paste(src,(x+(344-src.width)//2,148+(765-src.height)//2))
sheet.save(A/'Stage3-responsive-diagnostic.png',optimize=True)
print('Wrote diagnostic',A/'Stage3-responsive-diagnostic.png')
