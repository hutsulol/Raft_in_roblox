"""Схема площадок по ортографическим видам из review.py."""
from pathlib import Path
import json,sys,os
sys.path.insert(0,str(Path(os.getenv('OCEAN_ROOT','E:/Projects/RobloxOcean'))/'tools/python_vendor'))
from PIL import Image,ImageDraw,ImageFont

root=Path(sys.argv[1])
keys=json.loads((root/'plans.json').read_text())
ink='#103442'
paper='#f7f4e9'
def font(size,bold=True):
    return ImageFont.truetype('arialbd.ttf' if bold else 'arial.ttf',size)
def text(d,x,y,label,size,color=ink,bold=True,anchor='lm'):
    d.text((x,y),label,font=font(size,bold),fill=color,anchor=anchor)
W,H=920,690
canvas=Image.new('RGB',(1960,3430),paper)
d=ImageDraw.Draw(canvas)
d.rectangle((0,0,1960,218),fill=ink)
text(d,42,49,'ОКЕАН    /    ПЛАНЫ ОСТРОВОВ                                         01 — 08',25,'#88ded0')
text(d,40,132,'Берега и площадки',68,paper)
text(d,1010,67,'Пунктир ведёт от высадки к площадке',31,paper)
text(d,1010,117,'Внутри рамки показано основание здания',29,paper,False)
text(d,1010,165,'Размеры в студах  ·  Север вверху',26,'#9bdbd6',False)
roles={'DenSite':('Логово','#ffad66'),'BusinessSite':('Бизнес','#76ebd3'),
       'Camp':('Стоянка','#ffe891'),'Home1':('Дом 1','#f9b9ee'),'Home2':('Дом 2','#f9b9ee')}
for i,k in enumerate(keys):
    folder=root/k
    s=json.loads((folder/'spec.json').read_text(encoding='utf8'))
    img=Image.open(folder/'above.png').convert('RGB').resize((W,H),Image.Resampling.LANCZOS)
    draw=ImageDraw.Draw(img,'RGBA')
    _,(cx,_,cz),span=s['views']['above']
    def pos(x,z): return round(W/2+(x-cx)*W/span),round(H/2+(z-cz)*W/span)
    for route in s['approaches']:
        path=route['path']
        for a,b in zip(path,path[1:]):
            x,y=pos(*a)
            u,v=pos(*b)
            n=max(1,int(((x-u)**2+(y-v)**2)**.5/11))
            for j in range(n):
                xx,yy=x+(u-x)*j/n,y+(v-y)*j/n
                draw.ellipse((xx-3,yy-3,xx+3,yy+3),fill='white',outline=ink)
        x,y=pos(*path[0])
        draw.ellipse((x-7,y-7,x+7,y+7),fill=ink,outline='white',width=3)
    for pad in s['pads']:
        x,y,z=pad['center']
        title,c=roles[pad['role']]
        w,b=pad['size']
        def rect(w,b,offset=0):
            return (*pos(x-w/2,z+offset-b/2),*pos(x+w/2,z+offset+b/2))
        draw.rectangle(rect(w,b),fill=(6,37,48,140),outline=c,width=4)
        if pad['role']!='Camp':
            draw.rectangle(rect(*pad['building'],pad['offset']),fill=(6,37,48,219),outline=c,width=2)
        else:
            draw.rectangle(rect(w-1,b-1),fill=(6,37,48,114))
        u,v=pos(x,z+pad['offset'])
        size=min(30,int((w*W/span-10)/4.3))
        text(draw,u,v-size*.46,title,size,'white',True,'mm')
        text(draw,u,v+size*.7,f'{w} × {b}',size-2,c,True,'mm')
    u,v=40+(i%2)*960,255+(i//2)*790
    canvas.paste(img,(u,v))
    text(d,u,v+727,f'{i+1:02d}   {s["name"]}',34)
    text(d,u+W,v+727,'Тип '+s['kind']+'   /   '+s.get('business',{'Е':'Три квартала','Б':'Логово','Г':'Стоянка'}.get(s['kind'],'')),26,ink,False,'rm')
canvas.save(root/'islands.jpg',quality=94,subsampling=0)

views=Image.new('RGB',(2020,5250),paper)
d=ImageDraw.Draw(views)
d.rectangle((0,0,2020,154),fill=ink)
text(d,42,73,'С плота',54,paper)
text(d,1026,73,'На подходе',54,paper)
for i,k in enumerate(keys):
    folder=root/k
    s=json.loads((folder/'spec.json').read_text(encoding='utf8'))
    y=205+630*i
    text(d,42,y,f'{i+1:02d}   {s["name"]}',34)
    for j,view in enumerate(('sea','beach')):
        img=Image.open(folder/(view+'.png')).convert('RGB')
        views.paste(img.resize((952,536),Image.Resampling.LANCZOS),(42+984*j,y+38))
views.save(root/'views.jpg',quality=92,subsampling=0)

