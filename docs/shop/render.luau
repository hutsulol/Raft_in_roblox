-- Запуск из корня: ./bin/lune.exe run docs/shop/render.luau
local fs = require("@lune/fs")
local Layout = require("../../src/ReplicatedStorage/ShopLayout")
local art = {
	badge="limited-offer-badge", title="swap7-title", pirate="event-pirate-hq", product="event-product-authentic",
	coin="pirate-coin", pack="event-pack", plaque="event-buy-plaque", captain="ghy43eg", kraken="pasted-1786553247157-0",
	stack="pirate-coins-500-glow", bag="pirate-coins-2000-glow", Log="item-wood", rose="character-rose",
}
local style = [[<!doctype html><html lang="ru"><meta charset="utf-8"><title>Магазин · Ocean UI</title>
<style>
@font-face{font-family:Shop;src:url(art/Montserrat.ttf);font-weight:100 900}
body{margin:0;color:white;background:radial-gradient(ellipse at 50% 8%,#accbd5,#6a9bb2 38%,#315a72 72%,#264356);font:900 14px Shop,Arial,sans-serif;overflow:hidden}
main{position:relative}div,button{box-sizing:border-box;position:absolute;display:flex;align-items:center;justify-content:center;text-align:center;padding:0;border:0;background:transparent;color:inherit;font:inherit;line-height:1.04}
button{cursor:pointer}button:hover{filter:brightness(1.06)}button:active{translate:0 2px}
img{width:100%;height:100%;object-fit:contain;pointer-events:none}
.scroll{display:block;overflow-x:hidden;overflow-y:auto;scrollbar-color:#2e6bb4 transparent;scrollbar-width:thin}
.scroll::-webkit-scrollbar{width:7px}.scroll::-webkit-scrollbar-thumb{background:#2e6bb4;border-radius:4px}
.rays:before{content:"";position:absolute;inset:-40%;background:repeating-conic-gradient(#fff6c64f 0 12deg,transparent 12deg 32deg);mask-image:radial-gradient(closest-side,black,transparent);animation:spin 36s linear infinite}
@keyframes spin{to{transform:rotate(360deg)}}@keyframes float{to{translate:0 -4px;rotate:1deg}}@keyframes shine{to{opacity:.2}}
.float,.idle{animation:float 3s ease-in-out infinite alternate}.twinkle{animation:shine 1.3s infinite alternate}
[hidden]{display:none}#note{position:fixed;bottom:15px;left:50%;transform:translateX(-50%);background:#143a6b;padding:12px;border-radius:12px;font-size:13px}
</style>]]
local function node(n)
	local tag = n.action and "button" or "div"
	local scroll = n.key=="scroll"
	local css = ("left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;"):format(n.x,n.y,n.w+(scroll and 13 or 0),n.h)
	if n.top then css ..= "background:"..(n.bottom and "linear-gradient(#"..n.top..",#"..n.bottom..")" or "#"..n.top)..";" end
	if n.radius then css ..= "border-radius:"..n.radius.."px;" end
	if n.edge then css ..= "box-shadow:inset 0 0 0 "..n.stroke.."px #"..n.edge..";" end
	if n.rotation then css ..= "transform:rotate("..n.rotation.."deg);" end
	if n.clip then css ..= "overflow:hidden;" end
	if n.faded then css ..= "opacity:.4;" end
	if n.text then
		css ..= "font-size:"..n.size.."px;"
		if n.color then css ..= "color:#"..n.color..";" else css ..= "text-shadow:0 1.5px #294e70;" end
		if n.left then css ..= "justify-content:start;text-align:left;" end
		if n.right then css ..= "justify-content:end;text-align:right;" end
	end
	local class = scroll and "scroll" or n.rays and "rays" or n.motion or ""
	local result = {'<'..tag..' class="'..class..'" style="'..css..'"'..(n.action and ' data-id="'..n.action..'"' or '')..'>'}
	if n.text then
		table.insert(result,({hour="◷ 41:24",reset="Сброс через 06:41:23"})[n.key] or n.text)
	elseif art[n.art] then
		local path = "art/"..art[n.art]..".png"
		assert(fs.isFile("docs/shop/"..path),path)
		table.insert(result,'<img alt="" src="'..path..'" style="object-fit:'..(n.crop and "cover" or n.stretch and "fill" or "contain")..'">')
	elseif n.art=="RaftDecor_wheel" then
		table.insert(result,[[<svg width="100%" height="100%" viewBox="-60 -60 120 120" xmlns="http://www.w3.org/2000/svg">
<defs><linearGradient id="oak" x2="1" y2="1"><stop stop-color="#f6bf66"/><stop offset="1" stop-color="#843c20"/></linearGradient></defs>
<g stroke="#552e18" stroke-linejoin="round" fill="url(#oak)">]])
		for i=0,7 do
			table.insert(result,('<path transform="rotate(%d)" d="M-3 0L-3 -42Q-8 -55 0 -56Q8 -55 3 -42L3 0Z" stroke-width="2"/>'):format(i*45))
		end
		table.insert(result,[[<circle r="36" fill="none" stroke-width="14"/><circle r="36" fill="none" stroke="url(#oak)" stroke-width="10"/>
<circle r="13" stroke-width="3"/><circle r="6" fill="#ffdb7b" stroke-width="2"/></g></svg>]])
	elseif n.fallback then
		table.insert(result,'<span style="font-size:36px">'..n.fallback..'</span>')
	end
	for _, child in n.children do
		if not child.fallbackOnly then table.insert(result,node(child)) end
	end
	if scroll then table.insert(result,'<div style="left:0px;width:1px;height:1px;top:'..(n.canvas-1)..'px"></div>') end
	table.insert(result,"</"..tag..">")
	return table.concat(result)
end

local state = {sample=true,preview=true,packAllowed=true,balance=11475,now=1,nextFree=0,freeAdUntil=0,left=4,cards={},sold={}}
local hour = {offers={
	{id="RaftDecor_wheel",kind="decor",stars=4,name="Штурвал",price=400},
	{id="Log",kind="material",stars=1,name="Брёвна ×10",price=25},
	{id="rose",kind="resident",stars=5,name="Капитан Роза",price=5000},
}}
for _, size in {{1120,620},{844,390},{667,375}} do
	local w,h = table.unpack(size)
	local sections = {style,('<body style="width:%dpx;height:%dpx">'):format(w,h)}
	for tab=1,4 do
		for _, offer in hour.offers do offer.bought = tab==4 end
		local tree = Layout.build(w,h,tab==4 and 1 or tab,state,hour)
		table.insert(sections,("<main hidden style='width:%dpx;height:%dpx'>"):format(w,h)..node(tree).."</main>")
	end
	table.insert(sections,[[<output id="note" hidden></output><script>
	const pages=[...document.querySelectorAll('main')],params=new URLSearchParams(location.search);
	function show(i){pages.forEach((p,j)=>p.hidden=j!==i-1)}
	show(Number(params.get('tab'))||1);
	document.fonts.ready.then(()=>{for(const p of pages){
		const hidden=p.hidden;p.hidden=false;
		for(const label of p.querySelectorAll('div[style*="font-size"]')){
			let size=parseFloat(label.style.fontSize);
			while(size>7 && (label.scrollWidth>label.clientWidth+1 || label.scrollHeight>label.clientHeight+1))
				label.style.fontSize=(--size)+'px';
		}
		p.hidden=hidden;
	}});
	const pane=document.querySelector('main:not([hidden]) .scroll');
	if(params.has('bottom'))pane.scrollTop=pane.scrollHeight;
	else pane.scrollTop=Number(params.get('y'))||0;
	let timer;
	document.onclick=e=>{const key=e.target.closest('button')?.dataset.id;if(!key)return;
	if(key.startsWith('tab'))show(+key[3]);else if(key==='close')show(0);else{
	const toast=document.querySelector('output');toast.hidden=false;toast.textContent='Предпросмотр · без покупок';
	clearTimeout(timer);timer=setTimeout(()=>toast.hidden=true,1600)}};
	document.onkeydown=e=>{if(e.key==='Escape')show(1)};
	</script></body></html>]])
	local path = ("docs/shop/%dx%d.html"):format(w,h)
	fs.writeFile(path,table.concat(sections,"\n"))
	print("OK",path)
end
