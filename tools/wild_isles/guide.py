"""Build the offline field guide from the actual local Blender previews."""
import base64, io, json, os, sys
from pathlib import Path
from html import escape
sys.path.insert(0,str(Path(os.getenv('OCEAN_ROOT','E:/Projects/RobloxOcean'))/'tools/python_vendor'))
from PIL import Image

out=Path(sys.argv[1])
pirates="--pirates" in sys.argv
designs=json.loads(Path(__file__).with_name('pirates.json' if pirates else 'design.json').read_text(encoding="utf-8"))
sizes={'Small':'Малый','Medium':'Средний','Large':'Большой'}
colors=['#ffbb6e','#75ecff','#f2a6ff']
roles={'Cutthroat':'Головорез · сабля','Bosun':'Боцман · револьвер','Captain':'Капитан · сабля',
       'Gunner':'Канонир · револьвер','Quarter':'Квартирмейстер · сабля',
       'Swab':'Юнга · револьвер','Deckhand':'Палубный · сабля'}
def patrols(design):
    # Project actual route markers with the same 36 mm camera and Roblox Y-up as review.py.
    import numpy as np
    spec=json.loads((out/design['key']/'spec.json').read_text(encoding="utf-8"))
    eye,aim,lens=spec['views']['above']
    def norm(a): return a/np.linalg.norm(a)
    direction=norm(np.subtract(aim,eye))
    right=norm(np.cross(direction,[0,1,0]))
    up=np.cross(right,direction)
    def project(p):
        ray=np.subtract(p,eye)
        factor=lens*1184/36/np.dot(ray,direction)
        x,y=592+np.dot(ray,right)*factor,333-np.dot(ray,up)*factor
        assert 0<x<1184 and 0<y<666
        return f'{x:.2f}',f'{y:.2f}'
    svg='<svg class="route guard" style="display:none" viewBox="0 0 1184 666" aria-label="Маршруты двух патрулей">'
    for idx,(post,path) in enumerate(spec['posts'].items()):
        color=['#ffce57','#a4fff2'][idx]
        pts=[project(spec['markers']['Pt_'+post+('_Way'+str(i) if i else '')]) for i in range(len(path))]
        xy=' '.join(x+','+y for x,y in pts)
        svg+=f'<polygon points="{xy}" fill="none" stroke="#092e38" stroke-width="9" stroke-linejoin="round"/>'
        svg+=f'<polygon points="{xy}" fill="none" stroke="{color}" stroke-width="5" stroke-dasharray="11 7"/>'
        for i,(x,y) in enumerate(pts):
            svg+=f'<circle cx="{x}" cy="{y}" r="{21 if i==0 else 6}" fill="{color}" stroke="#092e38" stroke-width="4"/>'
        x,y=pts[0]
        svg+=f'<text x="{x}" y="{y}" dy=".35em" font-size="26" text-anchor="middle" fill="#092e38" font-weight="800">{idx+1}</text>'
    svg+='</svg>'
    if not spec.get('site'): return svg
    x,y,z=spec['site']
    def quad(w,d,shift):
        return ' '.join(','.join(project([x+dx,y,z+shift+dz])) for dx,dz in ((-w,-d),(w,-d),(w,d),(-w,d)))
    floor=quad(40,33,0)
    building=quad(23,16,-6)
    svg+=f'<svg class="route yard" viewBox="0 0 1184 666" aria-label="Схема двора, корпуса и движения рабочих">'
    svg+=f'<polygon points="{floor}" fill="#113b3e" fill-opacity=".51" stroke="#fff4cc" stroke-width="3" stroke-dasharray="9 6"/>'
    svg+=f'<polygon points="{building}" fill="#112e3c" fill-opacity=".9" stroke="#fff4cc" stroke-width="3.5"/>'
    u,v=project([x,y,z-6])
    svg+=f'<text x="{u}" y="{v}" dy=".35em" font-size="24" font-weight="700" fill="#ffffec" text-anchor="middle">46 × 32</text>'
    for i,job in enumerate(('Intake','Dispatch','Work')):
        dots=[project(pt) for pt in spec['stations'][job]]
        path='M'+' L'.join(' '.join(d) for d in dots)+' Z'
        shade=colors[i]
        svg+=f'<path d="{path}" fill="none" stroke="{shade}" stroke-width="3.2" stroke-linejoin="round"/>'
        for u,v in dots:
            svg+=f'<circle cx="{u}" cy="{v}" r="4.3" fill="{shade}" stroke="#132f3f" stroke-width="1.6"/>'
        # Dwell at each work station, then move to the next at constant speed.
        # The guide is illustrative only and cannot drive the server NPCs.
        stops=np.array(dots+[dots[0]],dtype=float)
        length=np.linalg.norm(np.diff(stops,axis=0),axis=1)
        dist=np.r_[0,np.cumsum(length)] / length.sum()
        seconds=[0.]
        at=[0.]
        for k,delta in enumerate(length):
            seconds.extend((seconds[-1]+1.15, seconds[-1]+1.15+delta/24))
            at.extend((dist[k],dist[k+1]))
        times=';'.join(f'{t/seconds[-1]:.5f}' for t in seconds)
        keys=';'.join(f'{t:.5f}' for t in at)
        svg+=f'<circle r="9" stroke="#0c2537" stroke-width="3" fill="{shade}"><animateMotion dur="{seconds[-1]:.2f}s" calcMode="linear" repeatCount="indefinite" keyTimes="{times}" keyPoints="{keys}" path="{path}"/></circle>'
    return svg+'</svg>'

titles={'above':'Вид сверху','sea':'С моря','beach':'У берега','reef':'Риф','lookout':'С уступа','scale':'Масштаб'}
html="""<!doctype html><html lang="ru"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Три берега • Лоция</title>
<style>
*{box-sizing:border-box}body{margin:0 auto;width:min(1240px,93%);font:17px/1.53 "Segoe UI",sans-serif;background:#f8f6ed;color:#153a3c}
header,footer,.index,nav{display:flex;align-items:center;justify-content:space-between;gap:14px;flex-wrap:wrap}
header{margin:28px 0 2vw;border-bottom:1px solid #aac2b8;padding-bottom:14px}
small,.index,.tag{font:bold 12px/1.4 "Segoe UI",sans-serif;text-transform:uppercase;letter-spacing:.14em;color:#177068}
a{color:inherit;text-decoration:none}a:hover{text-decoration:underline}
h1,h2{font:normal clamp(38px,5.4vw,82px)/1.04 Georgia,serif;letter-spacing:-.043em;margin:.2em 0}
h2{font-size:clamp(34px,3.8vw,57px)}h1+p{margin:10px 0 34px;font-size:19px}
section{padding:24px 0 38px;border-top:2px solid #174b4b}
.index{margin-bottom:20px}.tag{color:#964828}
.layout{display:grid;grid-template-columns:1.55fr 1fr;gap:3vw}
figure{margin:0;min-width:0}img{background:#a5d5e6;display:block;width:100%;aspect-ratio:16/9;object-fit:cover;border-radius:4px}
button{color:#153a3c;background:none;border:0;border-bottom:3px solid transparent;padding:9px 5px;cursor:pointer;font:600 15px "Segoe UI",sans-serif}
button[aria-pressed=true]{color:#16685f;border-color:#1d8880}button:hover{background:#e2eee6}
.tabs{display:flex;gap:5px;flex-wrap:wrap}p{margin:.75em 0}
.idea{margin-top:24px;border-left:3px solid #da814d;padding-left:17px}
.idea p{margin:4px 0 0;color:#624838}footer{margin:0 0 42px;border-top:1px solid #aac2b8;padding-top:18px;font-size:14px}
@media(max-width:850px){.layout{grid-template-columns:1fr}section{padding:20px 0}.tabs{gap:0}article{padding:0 5px}}
.plate{position:relative}.route{position:absolute;inset:0;width:100%;height:100%;pointer-events:none}
[hidden]{display:none!important}.key{display:inline-block;font-size:14px;color:#0b373d;padding-right:12px;margin:6px 0}
.key b{border-radius:50%;display:inline-block;text-align:center;line-height:24px;width:24px;margin-right:4px}
.switch{border:1px solid #afbfbb;border-radius:20px;padding:4px 12px;font-size:14px;cursor:pointer;white-space:nowrap;margin-left:auto}
input{accent-color:#16685f;vertical-align:middle}nav{font-size:15px}
.routes{display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin:8px 0}
.routes .switch{margin:0}.roles[hidden]{display:none}
.work{padding:10px 12px;border-radius:6px;color:#eff8ed;background:#163844;font-size:15px}
.work div{display:flex;align-items:center;gap:8px;margin:5px}
.work i{width:11px;height:11px;min-width:11px;border-radius:50%}
output{font:500 19px/1.35 "Segoe UI",sans-serif;color:#23655d}
article h2{margin-bottom:14px}
</style></head><body>
<header id="top"><small>Пират &nbsp; / &nbsp; Лоция архипелага</small><nav>"""
if pirates: html=html.replace('Три берега • Лоция','Островные промыслы • Лоция')
for i,d in enumerate(designs):
    html+=f'<a href="#{d["key"]}">{i+1:02} &nbsp;{d["name"]}</a>'
if pirates:
    html+='</nav></header><main><h1>Островные промыслы</h1><p>На каждом острове есть ровная площадка 80 × 66 студов. На схемах показаны будущий цех и три рабочих маршрута. В игре пока есть только земля и пиратские дозоры.</p>'
else:
    html+='</nav></header><main><h1>Три берега</h1><p>На косе море оставило песок, в скалах пробило проход, а на высокой суше сохранило следы старых приливов.</p>'
for i,d in enumerate(designs):
    k=d['key']
    report=json.loads((out/k/'validate.json').read_text())
    area=f'{report["dry"]:,}'.replace(',',' ')
    views=[v for v in titles if v in d['views']]
    html+=f"""<section id="{k}"><div class="index"><span>0{i+1} &nbsp; / &nbsp; {sizes[d["size"]]} остров</span>
    <span>{area} студов² суши</span></div><div class="layout"><figure><div class="plate">"""
    for v in views:
        jpeg=io.BytesIO()
        with Image.open(out/k/(v+'.png')) as im:
            im.convert("RGB").save(jpeg,"JPEG",quality=90,optimize=True)
        encoded=base64.b64encode(jpeg.getvalue()).decode()
        html+=f'<img alt="{escape(d["name"])} · {titles[v]}" src="data:image/jpeg;base64,{encoded}" style="display:{"block" if v=="above" else "none"}">'
    if pirates: html+=patrols(d)
    html+='</div><div class="tabs">'
    for v in views:
        html+=f'<button aria-pressed="{str(v=="above").lower()}">{titles[v]}</button>'
    html+='</div>'
    if pirates:
        html+='<div class="routes"><label class="switch"><input type="checkbox" data-layer=".yard" checked> План двора</label><label class="switch"><input type="checkbox" data-layer=".guard"> Дозоры</label><button class="pause" aria-pressed="false">Пауза</button></div><div class="roles" hidden>'
        for j,crew in enumerate(d['crew']):
            tint=['#ffce57','#a4fff2'][j]
            html+=f'<span class="key"><b style="background:{tint}">{j+1}</b> {roles[crew]}</span>'
        html+='</div>'
    industry=f'<output>{escape(d["business"])} · {escape(d["product"])}</output>' if pirates else ''
    html+=f"""</figure><article><h2>{escape(d['name'])}</h2>{industry}<p>{escape(d['history'])}</p>
    <p>{escape(d['routeText'])}</p>"""
    if pirates:
        html+='<div class="work">' + ''.join(f'<div><i style="background:{c}"></i>{escape(job)}</div>' for c,job in zip(colors,d['jobs']))+'</div>'
        html+=f'<p><small>Дозор</small> &nbsp;{escape(d["details"])}</p>'
    else:
        html+=f'<p>{escape(d["details"])}</p><div class="idea"><span class="tag">Замысел на будущее</span><p>{escape(d["future"])}</p></div>'
    html+='</article></div></section>'
html+="""</main><footer><span>Рендеры Blender. Фигура для масштаба есть только на иллюстрациях. Будущие находки в игру не добавлены.</span>
<a href="#top">Наверх ↑</a></footer>
<script>
document.querySelectorAll('figure').forEach(f=>{
const buttons=f.querySelectorAll('.tabs button'),images=f.querySelectorAll('img')
const controls=f.querySelector('.routes'),yard=f.querySelector('.yard')
if(controls){
 const pause=controls.querySelector('.pause')
 function paused(value){
  if(value)yard.pauseAnimations()
  else yard.unpauseAnimations()
  pause.setAttribute('aria-pressed',String(value))
  pause.textContent=value?'Продолжить':'Пауза'
 }
 pause.onclick=()=>paused(!yard.animationsPaused())
 if(matchMedia('(prefers-reduced-motion: reduce)').matches)paused(true)
 controls.querySelectorAll('input').forEach(box=>{
  box.onchange=()=>{
   f.querySelector(box.dataset.layer).style.display=box.checked?'block':'none'
   if(box.dataset.layer==='.guard') f.querySelector('.roles').hidden=!box.checked
   else pause.hidden=!box.checked
  }
 })
}
buttons.forEach((b,i)=>b.onclick=()=>{
if(controls){
 controls.hidden=i!==0
 f.querySelector('.roles').hidden=i!==0||!f.querySelector('[data-layer=".guard"]').checked
 f.querySelectorAll('.route').forEach(e=>e.style.visibility=i===0?'visible':'hidden')
}
buttons.forEach((e,j)=>e.setAttribute('aria-pressed',j===i))
images.forEach((e,j)=>e.style.display=j===i?'block':'none')
})
})
</script></body></html>"""
if pirates: html=html.replace('Будущие находки в игру не добавлены.','Дозорные появляются в игре при загрузке острова.')
(out/('PirateCoasts.html' if pirates else 'Islands.html')).write_text(html,encoding='utf8')
