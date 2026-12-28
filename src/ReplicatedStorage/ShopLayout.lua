-- Одно дерево размеров для ScreenGui и офлайн-предпросмотра в docs/shop.
local C = if script then require(script.Parent.ShopConfig) else require("./ShopConfig")
local L = {}

local function box(parent,x,y,w,h,top,bottom,radius,edge,stroke)
	local node = {x=x,y=y,w=w,h=h,top=top,bottom=bottom,radius=radius,edge=edge,stroke=stroke,children={}}
	if parent then table.insert(parent.children,node) end
	return node
end

local function text(p,x,y,w,h,value,size,color)
	local node = box(p,x,y,w,h)
	node.text, node.size, node.color = value, size, color
	return node
end

local function art(p,x,y,w,h,key,id,fallback)
	local node = box(p,x,y,w,h)
	node.art, node.image, node.fallback = key,id,fallback
	return node
end

function L.number(amount)
	local n = tostring(math.floor(amount))
	return (n:reverse():gsub("(%d%d%d)","%1 "):reverse():gsub("^ ",""))
end

local function green(p,x,y,w,caption,action,sold)
	local b = box(p,x,y,w,44,sold and "5D7D9E" or "5EE07A",sold and "45627F" or "34B84E",11,
		sold and "345D82" or "1F7A33",2)
	b.action = action
	text(b,3,0,w-6,43,caption,14)
	return b
end

local function event(p,y,state)
	local w, h = p.w,174
	local mid = w/2
	local narrow, tiny = w < 620, w < 540
	local side = math.min(205,w*.30)
	local banner = box(p,0,y+28,w,h,"111113","302B38",16,"71603E",1)
	banner.key = "event"
	local right = box(banner,w-side-6,0,side+6,h)
	right.clip = true
	art(right,0,0,side+6,math.max(h,side+5),"pirate",C.images.pirate,"⚓").motion = "idle"
	local product = art(banner,5,3,side-10,137,"product",C.images.product,"▣  ✦  ▤")
	product.motion = "float"
	text(banner,4,137,side-8,17,"2–3 карточки внутри",tiny and 9 or 12,"FFE9A7")
	text(banner,4,154,side-8,13,"Награды выпадают случайно",tiny and 7 or 9,"DBCFE7")
	art(banner,mid-125,-43,250,83,"badge",C.images.badge,"✦ LIMITED OFFER ✦")
	local titleW = math.min(210,w*.37)
	art(banner,mid-titleW/2,19,titleW,60,"title",C.images.title,"SWAP 7\nPIRATE EVENT")
	for i=1,tiny and 0 or 6 do
		text(banner,mid+(i<=3 and -1 or 1)*(90+i%3*12)-6,24+i%3*19,12,15,"✦",10,"FFE9A7").motion = "twinkle"
	end
	local bw = math.min(252,w*.39)
	local button = box(banner,mid-bw/2,83,bw,56)
	button.action = "event"
	local pending, sold = state.pending, state.left == 0
	if not C.valid(C.images.plaque) or sold then
		box(button,3,6,bw-6,44,sold and "556070" or "895D9B","3C2759",17,"D8AE51",2).fallbackOnly = not sold
	end
	if not sold or pending then art(button,0,0,bw,56,"plaque",C.images.plaque).stretch = true end
	local title = pending and "ОТКРЫТЬ КУПЛЕННЫЙ ПАК" or sold and "ЛИМИТ НА СЕГОДНЯ" or "КУПИТЬ ПАК"
	if not pending and not sold then
		text(button,10,0,bw*.54-10,56,title,narrow and 11 or 13,"FFEFCE")
		art(button,bw*.55,17,22,22,"coin",C.coin)
		text(button,bw*.55+23,0,bw*.45-33,56,L.number(C.pack.price),13,"FFEFCE")
	else
		text(button,8,0,bw-16,56,title,12,"FFEFCE")
	end
	local block = math.min(272,w*.45)
	local stockX = mid-block/2+(tiny and 14 or 0)
	for i=1,C.pack.limit do
		local slot = art(banner,stockX+(i-1)*10,145,9,16,"pack",C.images.pack,"▣")
		slot.faded = i > state.left
	end
	text(banner,stockX+50,143,block*.34,20,("Осталось: %d / %d"):format(state.left,C.pack.limit),tiny and 8 or 10,"FFF2D4")
	text(banner,stockX+52+block*.34,143,block*.66-52,20,"Сброс через 00:00:00",tiny and 8 or 9,"D1CCE1").key = "reset"
	return y+214
end

local function hourly(p,y,hour,compact)
	local w = p.w
	local ch = compact and 206 or math.clamp(p.h-y-56,196,239)
	local cw = (w-20)/3
	local refresh = box(p,0,y,math.min(153,w*.38),44,"2E6BB4",nil,10,"1C4F8F",2)
	refresh.action = "refresh"
	text(refresh,4,0,refresh.w-8,44,"↻ Обновить покупки",11)
	text(p,w*.39,y,w*.61-80,44,"Обновление товаров через",11,"DEEEFF").right = true
	text(p,w-79,y,79,44,"◷ 00:00",16,"FFD95A").key = "hour"
	y += 52
	for i=1,3 do
		local o = hour and hour.offers[i] or {name="Загрузка…",locked="…",stars=1}
		local sold, person, building = o.bought,o.kind == "resident",o.kind == "decor"
		local card = box(p,(i-1)*(cw+10),y,cw,ch,sold and "5988AF" or "6FB5EE",nil,14,
			sold and "6D9ABA" or building and "FFDA65" or "99D2FF",2)
		card.drop = i
		local stage = box(card,9,9,cw-18,ch-101,sold and "749BB9" or person and "D9B6FF" or building and "FFF1B0" or "D2EDFF",
			not sold and (person and "719DDA" or building and "C68F38" or "8DC9F4") or nil,9)
		stage.clip, stage.hint = true,o.bonus
		if not sold and (person or building) then stage.rays = true end
		local model = art(stage,3,8,stage.w-6,stage.h-10,o.id or "loading",nil,"")
		model.offer,model.faded = o,sold
		local tier = ({"ОБЫЧНЫЙ","НЕОБЫЧНЫЙ","РЕДКИЙ","ЭПИЧЕСКИЙ","ЛЕГЕНДАРНЫЙ"})[o.stars]
		text(stage,6,3,stage.w-12,16,person and "ПЕРСОНАЖ" or tier,9,"21476B").left = true
		if person then
			text(stage,0,stage.h-24,stage.w,23,string.rep("★",o.stars),17,"FFDA59")
		else
			text(stage,stage.w-44,stage.h-22,38,20,o.id == "Log" and "×10" or "×1",12).right = true
		end
		if sold then
			local mark = box(stage,stage.w/2-20,stage.h/2-20,40,40,"274F73",nil,20,"D0EFFF",2)
			text(mark,0,0,40,40,"✓",26)
		end
		text(card,4,ch-91,cw-8,36,o.name:gsub(" ×10$",""),14)
		local caption = sold and "✓ Продано" or o.locked or "◉ "..L.number(o.price)
		green(card,9,ch-53,cw-18,caption,"hour"..i,sold or o.locked).hint = o.bonus
	end
	return y+ch+14
end

local function sale(p,x,y,w,h,item,sold)
	local full = item.full and (C.valid(item.image) or p.sample)
	local card = box(p,x,y,w,h,not full and "6FB5EE" or nil,nil,17,not full and "2E6BB4" or nil,3)
	card.clip = true
	if full or item.background then
		art(card,0,0,w,h,item.id,item.image).crop = true
	elseif not item.full then
		local icon = art(card,w*.66,43,w*.32,h-103,item.id,item.image,item.icon)
		if item.card then icon.offer = {id=item.card} end
	end
	if not full then
		local pill = box(card,10,10,math.min(w-60,24+utf8.len(item.name)*7+(item.stars and 48 or 0)),23,"1C4F8F",nil,12)
		local sw = item.stars and 54 or 0
		text(pill,6,0,pill.w-12-sw,23,item.name,w<270 and 9 or 11)
		if item.stars then text(pill,pill.w-sw-5,0,sw,23,"★★★★★",9,"FFE27A") end
		local rw = math.floor((w-20)*.64)
		local panel = box(card,10,44,rw,h-57,"A9D6F7",nil,12,"2E6BB4",2)
		local function reward(index,symbol,count,color)
			local x0 = (index-1)*rw/2
			text(panel,x0,4,rw/2,panel.h-52,symbol,27,color)
			text(panel,x0,panel.h-50,rw/2,22,count,12,color)
		end
		if item.card then reward(1,item.icon,"×1","583B86")
		else reward(1,"🪙",L.number(item.coins),"965D08") end
		if item.pirate then reward(2,"🏴‍☠️",tostring(item.pirate),"AD4816")
		else reward(2,"🪙",L.number(item.coins),"965D08") end
		local limit = box(panel,1,panel.h-25,rw-2,24,"6FB5EE",nil,9)
		local period = item.weekly and "неделю" or "день"
		text(limit,2,0,rw-6,24,"Лимит: "..item.limit..(item.limit==1 and " раз/" or " раза/")..period,10,"163D70")
		local ribbon = box(card,w-108,13,150,25,"FF7D4D","CF2118")
		ribbon.rotation = 38
		text(ribbon,0,0,150,25,"−"..item.discount.."%",15)
	end
	local bx = full and w*.64 or w*.64+13
	local b = green(card,bx,h-(full and h*.12 or 12)-44,w-bx-(full and w*.05 or 9),
		sold and "Куплено" or "⬡ "..item.price,item.id,sold)
	b.hint = item.name.." · "..(item.card and "карточка ×1 · " or "").."+"..L.number((item.coins or 0)+(item.pirate or 0)).." Pirate"
end

local function faucet(p,y,ready)
	local w = p.w
	local row = box(p,0,y,w,92,"163D70","235D9A",17,ready and "F5C754" or "5084B5",2)
	row.action = "free"
	art(row,14,14,60,60,"coin",C.coin).key = "faucet"
	local plus = box(row,45,56,40,24,"FFDA59",nil,8,"9D6D1D",2)
	text(plus,0,0,40,24,"+"..C.free.amount,15,"68450E")
	text(row,95,16,w-270,30,"Бесплатные Pirate",17).left = true
	text(row,95,46,w-270,24,("%d монет каждые %d часов"):format(C.free.amount,C.free.cooldown/3600),11,"B9DFFF").left = true
	local b = box(row,w-166,17,150,40,ready and "FFDF71" or "163D70",ready and "F3B737" or nil,10,ready and "B17B18" or "5283B2",2)
	text(b,0,0,150,40,ready and "ЗАБРАТЬ +"..C.free.amount or "00:00:00",14,ready and "624410" or "C9E4FF").key = "claim"
	text(row,w-166,58,150,20,ready and "Бесплатно" or "До следующей награды",10,"CBE5FF")
	return y+101
end

local function pass(p,state)
	local w = p.w
	local row = box(p,0,3,w,211,"6FB5EE",nil,17,"2E6BB4",3)
	local x = math.floor(w*.41)
	local image = box(row,1,1,x-2,209,"A9D6F7",nil,14)
	art(image,0,0,x-2,209,"freeAd",C.pass.image,"🏴‍☠️").crop = true
	x += 12
	local width = w-x-12
	text(row,x,8,width-56,32,C.pass.name,19).left = true
	local tag = box(row,w-64,13,52,22,"FFD23A",nil,11)
	text(tag,0,0,52,22,"ПАСС",11,"5A3D00")
	text(row,x,42,width,57,"Без рекламы на 30 дней: награды забираются сразу, без просмотра роликов. Капитанская привилегия!",13).left = true
	local pos = x
	for i,v in {"⛔ 0 рекламы","⚡ Мгновенные награды","🗓 30 дней"} do
		local tw = (width-12)*({.26,.49,.25})[i]
		local chip = box(row,pos,106,tw,30,"1C4F8F",nil,15,"FFD23A",2)
		text(chip,2,0,tw-4,30,v,11,"FFDA59")
		pos += tw+6
	end
	local untilTime = state.freeAdUntil
	local caption = untilTime == 0 and "⬡ "..C.pass.price or untilTime > state.now and "Активен" or "Срок истёк"
	green(row,w-150,154,138,caption,C.pass.id,untilTime > 0)
	return 224
end

function L.build(width,height,tab,state,hour)
	local compact = height < 480 or width < 800
	local w = math.min(960,width-(compact and 20 or 40))
	local h = math.min(650,math.floor(height*.9))
	if tab == 2 and not compact then h = math.min(h,next(state.cards) and 364 or 340) end
	local side = compact and math.clamp(math.floor(w*.21),128,174) or 218
	local gap,pad = compact and 7 or 10,compact and 12 or 18
	local root = box(nil,(width-w)/2,(height-h)/2,w,h)
	local nav = box(root,0,0,side,h,"54A7EC","3A7FD0",23,"1C4F8F",4)
	local main = box(root,side+gap,0,w-side-gap,h,"54A7EC","3A7FD0",23,"1C4F8F",4)
	local margin = compact and 10 or 16
	local nw = side-margin*2
	text(nav,0,compact and 8 or 17,side,30,"Магазин",compact and 16 or 18)
	local wallet = box(nav,margin,compact and 44 or 60,nw,compact and 55 or 72,"1C4F8F",nil,13)
	wallet.key = "wallet"
	text(wallet,0,compact and 4 or 10,nw,19,"БАЛАНС",11,"A9D6F7")
	text(wallet,4,compact and 21 or 29,nw-8,32,"◉ "..L.number(state.balance),compact and 18 or 22,"FFD95A").key = "balance"
	local th = compact and 44 or tab == 2 and 48 or 54
	for i,name in C.tabs do
		local active = i == tab
		local b = box(nav,margin,(compact and 108 or 146)+(i-1)*(th+8),nw,th,active and "FFD95A" or "2E6BB4",
			active and "F5B73C" or nil,14,active and "B07A14" or "1C4F8F",3)
		b.action = "tab"..i
		text(b,0,0,nw,th,name,compact and 13 or 15,not active and "CFE6FA" or nil)
	end
	if next(state.cards) then
		local b = box(nav,margin,h-52,nw,44,"1C4F8F",nil,11,"6FB5EE",2)
		b.action = "cards"
		text(b,2,0,nw-4,44,"Карточки",14)
	end
	local head = compact and 56 or 68
	text(main,pad,compact and 6 or 14,main.w-85,44,C.tabs[tab],20).left = true
	local close = box(main,main.w-pad-40,compact and 6 or 13,44,44,"FF7A6A","E84A3A",12,"A82E2E",3)
	close.action = "close"
	text(close,0,-1,44,44,"×",31)
	local p = box(main,pad,head,main.w-2*pad-13,h-head-(compact and 12 or 19))
	p.key, p.sample = "scroll",state.sample
	local y = 0
	local function visible(item) return C.ready(item) or state.preview end
	if tab == 1 then
		if state.packAllowed and visible(C.pack) then
			y = event(p,y,state)
		elseif state.pending then
			green(p,0,4,p.w,"Открыть купленный пак","event")
			y = 60
		end
		y = hourly(p,y,hour,compact)
		local visibleSales = {}
		for _, item in C.sales do
			if visible(item) then table.insert(visibleSales,item) end
		end
		local cw = (p.w-10)/2
		for i=1,#visibleSales,2 do
			local ch = math.max(186,visibleSales[i].full and cw*437/691 or cw*320/600)
			for j=0,1 do
				local item = visibleSales[i+j]
				if item then sale(p,(cw+10)*j,y,cw,ch,item,state.sold[item.id]) end
			end
			y += ch+12
		end
		if visible(C.free) then y = faucet(p,y+5,state.nextFree <= state.now) end
	elseif tab == 2 then
		local cw = (p.w-14)/2
		local ch = cw*.633
		local x = 0
		for _, item in C.currency do
			if not visible(item) then continue end
			local row = box(p,x,math.max(0,(p.h-ch)/2),cw,ch)
			if not C.valid(item.image) and not state.sample then
				local card = box(row,0,0,cw,ch,"FFDA59","19A182",16,"F8E8A6",2)
				text(card,5,6,cw-10,32,item.name,16)
				text(card,4,38,cw-8,ch-99,"◉ "..L.number(item.coins),24,"FFF3C9")
				green(row,cw*.61,ch-53,cw*.34,"⬡ "..item.price,item.id)
			else
				art(row,0,0,cw,ch,item.id,item.image)
				box(row,cw*.636,ch*.829-22,cw*.31,44).action = item.id
			end
			y = row.y+ch
			x += cw+14
		end
	elseif visible(C.pass) then
		y = pass(p,state)
	end
	if y == 0 then text(p,0,6,p.w,60,"Пока нет предложений",16,"DEEEFF") end
	p.canvas = math.max(y+3,p.h)
	return root
end

return L
