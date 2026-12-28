import fs from 'node:fs'
const rows=JSON.parse(fs.readFileSync('out/measurements.json','utf8'))
const byKey = new Map()
for(const r of rows){
    if (!byKey.has(r.id)) byKey.set(r.id,[])
    byKey.get(r.id).push(r)
    r.url='data:audio/ogg;base64,'+fs.readFileSync('out/audio/'+r.file).toString('base64')
}
const ui = `<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Арсенал • Прослушивание</title>
<style>
*{box-sizing:border-box}body{background:#0d2029;color:#f5efd9;font:16px/1.45 system-ui;margin:0}main,header{max-width:1160px;margin:auto;padding:28px}h1{font-size:clamp(29px,4vw,48px);letter-spacing:-.03em;line-height:1.04;margin:8px 0 16px}
small,.meta{color:#8edbc9;font-size:13px;font-weight:650;letter-spacing:.1em}section{border-top:1px solid #335361;display:grid;grid-template-columns:20% 1fr;gap:14px;padding:24px 0}h2{font-size:21px;margin:0 0 6px}
button{color:#f3f6eb;background:#223c49;font:inherit;font-weight:550;cursor:pointer;border:1px solid #385968;border-radius:7px;padding:8px 13px;margin:0 5px 7px 0}button:hover,button:focus-visible,button.on{color:#132833;background:#f6cb70}
.fire{background:#144844;border-color:#23625e}nav{background:#122c38;position:sticky;top:0;box-shadow:0 6px 12px #0002}nav>div{max-width:1160px;padding:13px 28px 8px;display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin:auto}#status{font-size:14px;color:#c5dedc}p{color:#c2d0d2;max-width:770px;margin:0}main{padding-top:0}audio{max-width:100%;height:35px;margin-bottom:5px}@media(max-width:670px){section{display:block}main,header{padding:18px}nav>div{padding:10px 18px 5px}h2{margin-bottom:14px}}
</style>
<header><small>ПАЛУБА &nbsp; / &nbsp; ЗВУКОВАЯ ПРОБА</small><h1>Ручное оружие</h1><p>11 моделей, четыре варианта выстрела для каждой. Зелёные кнопки переключают выстрелы. Можно слушать весь банк подряд или повторять отдельную запись.</p></header>
<nav><div><button id="all">▶ Весь банк</button><button id="stop">■ Стоп</button><audio controls id="player"></audio><span id="status">Выберите звук</span></div></nav><main>`
let html=ui, i=0, j=0
for(const list of byKey.values()){
    html+='<section><div><small>'+String(++j).padStart(2,'0')+'</small><h2>'+list[0].title+'</h2></div><div>'
    for(const r of list){
        if(r.event==='click')html+='<br>'
        html+='<button class="'+(r.event.startsWith('fire')?'fire':'')+'" data-index="'+i+++'">'+r.label+'</button>'
    }
    html+='</div></section>'
}
html+='</main><script>const rows='+JSON.stringify(rows)+';'+`
const $=id=>document.getElementById(id), a=$('player')
let index=-1, next=false,timer
function play(i){
 clearTimeout(timer)
 document.querySelectorAll('.on').forEach(b=>b.classList.remove('on'))
 if(i>=rows.length){next=false;return}
 index=i
 const r=rows[i]
 document.querySelector('[data-index="'+i+'"]').classList.add('on')
 $('status').textContent=r.title+' • '+r.label+'   /   '+r.peak+' dBFS   /   '+r.attack+' мс'
 a.src=r.url;a.play().catch(()=>{$('status').textContent='Браузер не поддерживает OGG Vorbis'})
}
document.querySelectorAll('[data-index]').forEach(b=>b.onclick=()=>{next=false;play(+b.dataset.index)})
$('all').onclick=()=>{next=true;play(0)}
$('stop').onclick=()=>{next=false;clearTimeout(timer);a.pause();a.currentTime=0}
a.onended=()=>{if(next)timer=setTimeout(()=>play(index+1),240)}
</script></html>`
fs.writeFileSync('out/sounds.html',html)
