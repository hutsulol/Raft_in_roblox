-- Одна раскладка для Studio, проверок и плоского предпросмотра.
local G=if script then require(script.Parent.GunDefs) else require("./GunDefs")
local B=if script then require(script.Parent.AllyBoatDefs) else require("./AllyBoatDefs")
local Names=if script then require(script.Parent.ResourceNamesRu) else require("./ResourceNamesRu")
local S=if script then require(script.Parent.StarCrewDefs) else require("./StarCrewDefs")
local D=G.defense
local UI={width=732,height=363}
local sides={"Впереди","Справа","Сзади","Слева"}
local orders={{"Охранять","ходит вокруг плота","q_patrol"},{"За мной","плывёт рядом с тобой","q_person"},
	{"Нападать","сам ищет и бьёт пиратов","q_spiti"},{"Стоять","ждёт у плота","q_raft"}}
local desc={Cannon="ядром по одному катеру",IceCannon="замедляет катер",Ballista="тянет катер к себе",
	Deffender="сбивает снаряды",Mortar="бьёт по площади",Pulemet_lvl_1="очередь по экипажу",
	Pulemet_lvl_2="длинная очередь",MagmaCannon="поджигает катер",Big_Magma_Cannon="сильный взрыв",
	StormBeacon="молния по трём катерам",FireworkBattery="веер ракет",Bofors="огонь двух стволов",
	Phalanx="перехватывает снаряды",Rockets="залп по площади",Battleship="тяжёлый удар с плота"}
local ammo={Cannon="Ядра",Pulemet_lvl_1="Патроны",Pulemet_lvl_2="Патроны II",Mortar="Мины",Deffender="Зенитные",
	Ballista="Гарпуны",MagmaCannon="Магма",Big_Magma_Cannon="Тяжёлые ядра",IceCannon="Лёд",
	FireworkBattery="Ракеты",StormBeacon="Заряды"}
local function keys(t)
	local a={}
	for k in t do table.insert(a,k) end
	table.sort(a)
	return a
end
local function gun(id) return G.byId[id].title end
local function capacity(g) return D.guns[g.id].rounds*(g.extra and 3 or 2) end
local function shortage(g)
	return g.broken and "сломан" or g.ammo<capacity(g)*.3 and "мало снарядов" or nil
end
function UI.index(state)
	local s=state.data
	local function down(post)
		local who=state.roster[s.crew[post]]
		return who and who.down and "без сознания" or nil
	end
	local a={sides={{},{},{},{}},issue={},users={},at={},count=0,boats={},where={}}
	for uid,g in s.items do
		if not g.place then continue end
		a.at[g.place]=uid
		local pos=state.coords[uid]
		local id=g.place:match("^(%w+)/")
		if pos then
			local side=D.side(pos.x,pos.z,state.bounds)
			table.insert(a.sides[side],uid)
			a.count+=1
			a.issue[uid]=g.broken and "сломан" or down(g.place) or not s.crew[g.place] and "нет стрелка" or D.RAFT_AMMO and shortage(g) or nil
		end
		if id=="raft" and not D.RAFT_AMMO then continue end
		local key=D.ammoKey(g.id)
		a.users[key]=a.users[key] or {}
		local name=pos and gun(g.id) or B.byId[id].title
		if id=="Patrol" then name..=g.place:match("2$") and " · зад" or " · нос" end
		table.insert(a.users[key],{uid=uid,name=name,left=g.ammo,max=capacity(g)})
	end
	for _,group in a.sides do
		table.sort(group,function(x,y)
			if not a.issue[x]~=not a.issue[y] then return a.issue[x]~=nil end
			return x<y
		end)
	end
	for _,list in a.users do
		table.sort(list,function(x,y)
			local f,g=x.left/x.max,y.left/y.max
			return f<g or f==g and x.uid<y.uid
		end)
	end
	for _,id in B.order do
		local boat=state.boats[id]
		if not boat then continue end
		table.insert(a.boats,id)
		local line=down(id.."/driver") or down(id.."/gunner") or not s.crew[id.."/driver"] and "нет рулевого" or not s.crew[id.."/gunner"] and "нет стрелка"
			or boat.hp<B.byId[id].hull*.4 and "сломан" or nil
		for i=1,B.byId[id].mounts do
			local g=s.items[a.at[id.."/"..B.slots[i]]]
			line=line or (if g then shortage(g) else "нет пушки")
		end
		a.issue[id]=line
	end
	table.sort(a.boats,function(x,y)
		if not state.out[x]~=not state.out[y] then return state.out[x]==true end
		return x<y
	end)
	for post,uid in s.crew do
		local id=post:match("^(%w+)/")
		a.where[uid]=post=="master" and "мастерская" or id=="raft" and "на плоту" or B.byId[id].title
	end
	return a
end

function UI.scale(w,h)
	return math.min(w/UI.width,h/UI.height,1.65)
end

local function rect(p,x,y,w,h,style,action)
	local node={x=x,y=y,w=w,h=h,style=style,action=action,children={}}
	table.insert(p.children,node)
	return node
end
local function text(p,x,y,w,h,value,size,color,left)
	local n=rect(p,x,y,w,h)
	n.text,n.size,n.color,n.left=tostring(value),size or 13,color or "FFFFFF",left
	return n
end
local function art(p,x,y,w,h,key)
	if key then rect(p,x,y,w,h).art=key end
end
local function btn(p,x,y,w,h,label,action,style,size)
	local n=rect(p,x,y,w,h,style or "blue",action)
	if label then text(n,3,1,w-6,h-2,label,size or 14,style=="gold" and "68430C" or nil) end
	return n
end
local function bar(p,x,y,w,v)
	rect(p,x,y,w,8,"bed")
	if v>0 then rect(p,x,y,math.max(2,w*v),8,v<.3 and "red" or "green") end
end
local function scroll(p,x,y,w,h,key)
	local n=rect(p,x,y,w,h)
	n.scroll,n.canvas=key,h
	return n
end
local function row(list,name,line,icon,action,selected,h)
	local y=list.next or 2
	h=h or 52
	local n=btn(list,2,y,list.w-8,h,nil,action,selected and "chosen" or "blue")
	art(n,3,4,43,h-8,icon)
	text(n,49,2,n.w-53,22,name,14,nil,true)
	text(n,49,24,n.w-53,h-26,line,12,"DBEEFF",true)
	list.next=y+h+6
	list.canvas=math.max(list.canvas,list.next)
	return n
end
local function header(p,title)
	btn(p,0,0,46,46,"‹",{"back"},"blue",28)
	text(p,54,0,194,46,title,16,nil,true)
end

local function scheme(p,u,state,a)
	local s=state.data
	local sea=rect(p,10,60,452,295,"sea")
	local deck=rect(sea,83,37,286,198,"deck")
	for i=1,8 do rect(deck,i*31,4,2,190,"line") end
	local function mark(x,y,w,key,title,icon,action)
		local n=rect(sea,x,y,w,87,nil,action or {"select",key})
		local problem=a.issue[key]
		if problem=="нет стрелка" and s.items[key] then
			n.action={"crewPick",s.items[key].place}
		end
		local circle=rect(n,(w-54)/2,1,54,54,"disc")
		circle.ring=u.sel==key and "FFD855" or problem and "FFB341" or icon and "59E182" or "FFFFFF"
		if icon then art(circle,2,2,50,50,icon)
		else text(circle,0,0,54,54,key=="empty" and "+" or title,22,"77EE98") end
		if problem then
			local badge=rect(n,w/2+12,0,21,21,"alert")
			text(badge,0,0,21,21,"!",16)
		end
		local label=rect(n,0,55,w,problem and 32 or 17,"label")
		text(label,0,0,w,16,title,12)
		if problem then text(label,0,16,w,16,problem=="нет стрелка" and "+ Стрелок" or problem,12,"FFDE69") end
	end
	for side,list in a.sides do
		local limit=({3,1,2,1})[side]
		local count=math.min(limit,#list)
		local more=#list>limit
		if more and limit>1 then count-=1 end
		for i=1,count do
			local uid=list[i]
			local x=side==1 and 226-(count+(more and 1 or 0))*50+(i-1)*100 or side==3 and 226-(count+(more and 1 or 0))*52+(i-1)*104 or side==2 and 258 or 98
			mark(x,side==1 and 6 or side==3 and 201 or 101,96,uid,gun(s.items[uid].id),"g_"..s.items[uid].id)
		end
		if more then
			local x=({278,380,226,2})[side]
			local y=({12,35,206,35})[side]
			btn(sea,x,y,side%2==0 and 70 or 95,54,"+"..(#list-count).."\n"..sides[side],{"side",side},"navy",12)
		end
	end
	if #a.sides[2]==0 then mark(258,101,96,"empty","Свободно") end
	local center=btn(sea,198,98,56,89,nil,{"fleet"},"navy")
	text(center,0,3,56,41,"Катера",12)
	text(center,0,46,56,39,#a.boats,23)
	for i=1,math.min(2,#a.boats) do
		local id=a.boats[i]
		mark(i==1 and 355 or 1,124,96,id,B.byId[id].title,"b_"..id)
	end
	btn(sea,5,241,108,48,"Свободных\nпо местам",{"auto",""},"gold",13)
	btn(sea,339,241,108,48,"Найти новых\nлюдей",{"hire"},"gold",13)
end

local function panel(p,u,state,a)
	local s,key,v=state.data,u.sel,u.view
	local boat=state.boats[key]
	local g=s.items[key]
	local function list(short) return scroll(p,0,51,248,short and 185 or 244,v) end
	local function foot(label,action) btn(p,0,245,248,48,label,action,"gold") end
	if v=="paid" then
		header(p,"Цены в Robux")
		local l=list()
		for _,id in D.paid do
			local def=G.byId[id]
			row(l,def.title.." · "..def.robux.." R$",def.productId==0 and "Пока не продаётся" or "Только просмотр","g_"..id,nil,false,54)
		end
	elseif v=="side" then
		header(p,sides[u.arg])
		local l=list()
		for i,uid in a.sides[u.arg] do
			local item=s.items[uid]
			local who=state.roster[s.crew[item.place]]
			local y=2+math.floor((i-1)/2)*80
			local n=btn(l,2+(i-1)%2*122,y,116,73,nil,{"select",uid},"blue")
			art(n,40,0,36,32,"g_"..item.id)
			text(n,1,32,114,19,gun(item.id),12)
			text(n,1,51,114,21,a.issue[uid] or who and who.name or "нет стрелка",12,a.issue[uid] and "FFE480" or "B7FFDF")
			l.canvas=math.max(l.canvas,y+76)
		end
	elseif v=="fleet" then
		header(p,"Катера")
		local l=list(true)
		for _,id in a.boats do
			row(l,B.byId[id].title,state.out[id] and (a.issue[id] or "на воде") or "в резерве","b_"..id,{"select",id})
		end
		foot("Построить катер",{"category","boat","OpenBoat"})
	elseif v=="orders" then
		header(p,"Что делать катеру?")
		local l=list()
		for i,ord in orders do
			local n=btn(l,2+(i-1)%2*122,2+math.floor((i-1)/2)*121,116,114,nil,
				{"command",key,B.commands[i]},(s.orders[key] or 1)==i and "chosen" or "blue")
			art(n,37,4,42,38,ord[3])
			text(n,2,43,112,23,ord[1],15)
			text(n,4,67,108,43,ord[2],12,"DBEEFF")
		end
	elseif v=="hire" then
		header(p,"Новые люди")
		local l=list()
		row(l,"Наём · торговый город","Закрой окно. У бойца в городе выбери «Нанять».", "q_tenti",nil,true,76)
		row(l,"За монеты","★ "..S.hire[1].."   ★★ "..S.hire[2].."   ★★★ "..S.hire[3].." · со дня "..(S.cityAfter+1).." для 2–3★","q_person",nil,false,70)
		row(l,"Спасти бойца","В воде ★, в лагерях ★★ и ★★★","q_cagei",nil,false,64)
		row(l,"★★★★","Большие лагеря и задания","q_person",nil,false,54)
		for _,k in {"order_boat","order_search"} do
			local q=S.quests[k]
			local d=S.byId[q.id]
			local title=k=="order_boat" and "Катер на дно" or "Чужие шкафы"
			row(l,d.name.." ★★★★★",title.." · "..(s.tasks and s.tasks[k] or 0).."/"..q.goal,d.portrait,nil,false,58)
		end
	elseif v=="crew" then
		header(p,u.arg=="master" and "Кто мастер?" or u.arg:match("driver$") and "Кто за рулём?" or "Кто стреляет?")
		local l=scroll(p,0,51,p.w,185,v)
		local wide=p.w>248
		if s.crew[u.arg] then
			if wide then btn(p,262,0,175,46,"Снять с поста",{"crew",u.arg},"navy")
			else row(l,"Освободить","снять с поста","q_person",{"crew",u.arg},false,46) end
		end
		local ids=keys(state.roster)
		table.sort(ids,function(x,y)
			local left,right=state.roster[x],state.roster[y]
			local sx,sy=left.soldier and left.level or 0,right.soldier and right.level or 0
			if sx~=sy then return sx>sy end
			if not a.where[x]~=not a.where[y] then return not a.where[x] end
			if left.level~=right.level then return left.level>right.level end
			return x<y
		end)
		local shown=0
		for _,uid in ids do
			local who=state.roster[uid]
			if wide then
				if u.arg=="master" and who.soldier then continue end
				local y=2+math.floor(shown/3)*91
				local n=btn(l,2+shown%3*237,y,230,84,nil,not who.down and {"crew",u.arg,uid} or nil,
					s.crew[u.arg]==uid and "chosen" or a.where[uid] and "navy" or "blue")
				art(n,4,8,62,64,who.portrait or "q_person")
				text(n,68,1,158,22,who.name,15,nil,true)
				text(n,68,23,158,18,string.rep("★",who.level),13,"FFDC56",true)
				text(n,68,41,158,20,who.short or "Команда плота",12,nil,true)
				text(n,68,61,158,20,who.down and "Без сознания" or a.where[uid] or "Свободен",12,
					who.down and "FFB5A1" or a.where[uid] and "DBEEFF" or "9BFFBC",true)
				shown+=1
				l.canvas=math.max(l.canvas,y+88)
				continue
			end
			if who.soldier then
				if u.arg=="master" then continue end
				local status=who.down and "Без сознания · арсенал" or a.where[uid] or "Свободен"
				local n=row(l,who.name,who.short,who.portrait,not who.down and {"crew",u.arg,uid} or nil,s.crew[u.arg]==uid,60)
				n.children[2].w=95
				n.children[3].h=16
				text(n,145,2,88,22,string.rep("★",who.level),14,"FFDD60")
				text(n,49,40,186,19,status,12,who.down and "FFBA9A" or "A5FFCE",true)
			else
				row(l,who.name,(a.where[uid] or "свободен").." · ★"..who.level,"q_person",{"crew",u.arg,uid},s.crew[u.arg]==uid)
			end
		end
		foot("Найти новых людей",{"hire"})
	elseif v=="store" or v=="guns" then
		local slot=v=="guns" and u.arg or "edge"
		local id,place=slot:match("^(%w+)/(%w+)$")
		local current=id and a.at[slot] or s.items[slot] and slot
		header(p,v=="store" and "Склад" or place=="GunMount" and "Пушка спереди" or place and "Пушка сзади" or "Какую пушку?")
		local l=list(true)
		if current then
			local item=s.items[current]
			row(l,gun(item.id),item.broken and "Починить" or "стоит здесь · на склад","g_"..item.id,
				item.broken and {"repair",current} or {"move",current,false,item.place},true)
		end
		local found=false
		for _,uid in keys(s.items) do
			local item=s.items[uid]
			if item.place or id and not D.fits(item.id,id,place) then continue end
			found=true
			row(l,gun(item.id),item.broken and "Починить" or desc[item.id],"g_"..item.id,
				item.broken and {"repair",uid} or {id and "move" or "place",uid,slot})
			if v=="store" and G.byId[item.id].robux and not item.broken then
				row(l,"Улучшить · "..gun(item.id),"7 деталей · уровень "..item.level,"r_hammer",{"level",uid})
			end
		end
		if not found then text(l,0,l.next or 3,240,40,"Свободных пушек нет",13) l.canvas=math.max(l.canvas,(l.next or 3)+44) end
		foot("Сделать новую",{"category","gun","Cannon"})
	elseif v=="ammo" then
		header(p,"Снаряды")
		local l=list(true)
		for _,uid in keys(s.items) do
			local item=s.items[uid]
			if item.place and (uid==key or item.place:match("^(%w+)/")==key) then
				local id=D.ammoKey(item.id)
				row(l,ammo[id].." · "..gun(item.id),not boat and not D.RAFT_AMMO and "расход отключён" or
					"Осталось "..item.ammo.." из "..capacity(item),"g_"..item.id,{"category","ammo",id})
			end
		end
		foot("Сделать снаряды",{"category","ammo"})
	elseif boat or g then
		local function tile(i,label,name,icon,action,warning)
			local n=btn(p,(i-1)%2*127,51+math.floor((i-1)/2)*72,121,66,nil,action,warning and "gold" or "blue")
			local color=warning and "68430C" or "FFFFFF"
			if icon then art(n,2,9,38,47,icon) else text(n,1,1,37,62,"+",27,color) end
			text(n,40,4,79,20,label,12,color,true)
			text(n,40,24,79,39,name,13,color,true)
		end
		local function crew(i,title,slot)
			local who=state.roster[s.crew[slot]]
			if who and who.soldier then
				local n=btn(p,(i-1)%2*127,51,121,66,nil,{"crewPick",slot},"navy")
				art(n,2,1,38,44,who.portrait)
				text(n,42,0,77,15,title.." ›",12,"99F8ED",true)
				text(n,42,15,77,16,who.name,13,nil,true)
				text(n,42,31,77,15,string.rep("★",who.level),12,"FFDC56",true)
				text(n,1,46,119,19,who.down and "Без сознания" or who.short,12,who.down and "FFB5A1" or "FFFFFF")
			else
				tile(i,title,who and who.name or "Выбрать",who and "q_person",{"crewPick",slot},not who)
			end
		end
		if boat then
			local def=B.byId[key]
			text(p,0,0,139,27,def.title,17,nil,true)
			bar(p,1,31,132,boat.hp/def.hull)
			if not state.out[key] then btn(p,141,0,107,46,"Вывести",{"launch",key})
			elseif boat.hp<def.hull then btn(p,141,0,107,46,"Починить",{"fix",key})
			elseif boat.stars<5 then btn(p,141,0,107,46,"★ "..boat.stars.." · "..boat.stars*100,{"stars",key}) end
			crew(1,"Рулевой",key.."/driver")
			crew(2,"Стрелок",key.."/gunner")
			local n,max=0,0
			for i=1,def.mounts do
				local post=key.."/"..B.slots[i]
				local item=s.items[a.at[post]]
				if item then n+=item.ammo max+=capacity(item) end
				tile(i+2,i==1 and "Спереди" or "Сзади",item and (item.broken and "Починить" or gun(item.id)) or "Поставить",
					item and "g_"..item.id,{"guns",post},not item or item.broken)
			end
			tile(3+def.mounts,"Снаряды",n.." из "..max,"q_cannoni",{"ammo"},n<max*.3)
			local ord=orders[s.orders[key] or 1]
			tile(4+def.mounts,"Приказ",ord[1],ord[3],{"orders"})
		else
			text(p,0,0,248,26,gun(g.id),18,nil,true)
			text(p,0,26,248,22,desc[g.id],13,"DBEEFF",true)
			crew(1,"Стрелок",g.place)
			tile(2,"Пушка","Сменить","g_"..g.id,{"guns",key})
			tile(3,"Снаряды",D.RAFT_AMMO and g.ammo.." из "..capacity(g) or "Без лимита","q_cannoni",{"ammo"})
			tile(4,"Убрать","На склад","q_chest",{"move",key,false,g.place})
			if not s.crew[g.place] then text(p,3,200,242,65,"Без стрелка пушка молчит. Нажми «Стрелок».",14,"FFEAB0",true) end
		end
	else
		text(p,0,0,248,30,"Пустое место",18,nil,true)
		text(p,0,31,248,55,"Поставь сюда пушку, и она будет стрелять по катерам.",14,"DBEEFF",true)
		btn(p,0,94,248,55,"Поставить пушку",{"guns","edge"},"green",17)
	end
end

local function workshop(root,u,state,a)
	local s,kind=state.data,u.kind
	if u.view=="crew" or u.view=="hire" then
		local p=rect(root,242,60,248,295)
		panel(p,u,state,a)
		return
	end
	local recipes=kind=="boat" and B.order or D.order
	local need,low
	for _,key in D.order do
		local first=a.users[key] and a.users[key][1]
		if first and (not low or first.left/first.max<low.left/low.max) then need,low=key,first end
	end
	if low and low.left<low.max and not s.queue[1] then
		btn(root,327,7,193,46,"Меньше всего · "..low.left.."/"..low.max.."\n"..ammo[need],{"category","ammo",need},"gold",13)
	end
	if kind=="ammo" then
		recipes=table.clone(recipes)
		table.sort(recipes,function(x,y)
			local f,g=a.users[x] and a.users[x][1],a.users[y] and a.users[y][1]
			local left,right=f and f.left/f.max or 2,g and g.left/g.max or 2
			return left<right or left==right and x<y
		end)
	end
	local id=u.id
	if not id then
		local fraction=2
		for _,k in recipes do
			local first=a.users[k] and a.users[k][1]
			if first and first.left/first.max<fraction then fraction,id=first.left/first.max,k end
		end
		id=id or recipes[1]
	end
	for i,cat in {{"gun","Пушки","g_Cannon"},{"ammo","Снаряды","q_cannoni"},{"boat","Катера","b_Launch"}} do
		local n=btn(root,10,60+(i-1)*65,112,59,nil,{"category",cat[1]},kind==cat[1] and "gold" or "navy")
		art(n,3,8,35,43,cat[3])
		text(n,38,0,72,59,cat[2],13,kind==cat[1] and "68430C" or nil)
	end
	local who=state.roster[s.crew.master]
	btn(root,10,256,112,47,who and "Мастер\n"..who.name or "Выбрать\nмастера",{"crewPick","master"},"blue",12)
	btn(root,10,308,112,47,"Уровень "..s.level,{"upgradeInfo"},"blue",13)
	local l=scroll(root,130,60,318,295,kind)
	local y,count=2,0
	for _,k in recipes do
		local cost,_,_,day=D.recipe(kind,k)
		if not cost then continue end
		local style=id==k and "chosen" or "blue"
		if kind=="ammo" then
			local users=a.users[k] or {}
			local h=math.max(88,#users*34+12)
			local n=btn(l,2,y,308,h,nil,{"item",k},style)
			art(n,18,3,55,49,k=="Cannon" and "q_cannoni" or "g_"..k)
			text(n,1,52,92,34,ammo[k],13)
			if #users==0 then text(n,96,12,207,75,"Пока никому не нужны",13) end
			for i,who in users do
				local top=5+(i-1)*34
				text(n,95,top,136,21,who.name,12,nil,true)
				text(n,231,top,76,21,who.left.." из "..who.max,12,who.left<who.max*.3 and "FFDA62" or "FFFFFF")
				bar(n,95,top+22,205,who.left/who.max)
			end
			y+=h+7
		else
			local n=btn(l,2+count%3*105,2+math.floor(count/3)*98,99,91,nil,{"item",k},style)
			art(n,5,0,89,60,(kind=="boat" and "b_" or "g_")..k)
			text(n,1,59,97,31,day>state.day and "с "..day.."-го дня" or (B.byId[k] or G.byId[k]).title,12)
			count+=1
			y=math.ceil(count/3)*98
		end
	end
	l.canvas=math.max(l.canvas,y)
	local p=rect(root,456,60,266,295,"teal")
	local cost,seconds,level,day=D.recipe(kind,id)
	local upgrade=u.view=="upgradeInfo"
	if upgrade then cost=D.levels[s.level+1] or {} end
	local title=upgrade and "Мастерская" or kind=="ammo" and ammo[id].." ×5" or (B.byId[id] or G.byId[id]).title
	local first=a.users[id] and a.users[id][1]
	local explanation=upgrade and (s.level==3 and "Высший уровень" or "Уровень "..(s.level+1)) or
		kind=="ammo" and ("Запас "..s.stock[id].." · для "..(first and first.name or "склада")) or
		kind=="boat" and (id=="Patrol" and "два орудия" or "место для одной пушки") or desc[id]
	art(p,6,4,91,85,upgrade and "r_hammer" or (kind=="boat" and "b_" or "g_")..id)
	text(p,100,3,162,36,title,16,nil,true)
	text(p,100,40,161,49,explanation,13,"C2FAEA",true)
	local missing
	for i,k in keys(cost) do
		local have,need=state.inv[k] or 0,cost[k]
		local name=D.names[k] or Names(k)
		if have<need and not missing then missing=name.." "..(need-have) end
		local n=rect(p,7+(i-1)%2*128,94+math.floor((i-1)/2)*44,124,39,"bed")
		text(n,2,0,120,20,name,12)
		text(n,1,20,122,18,have.."/"..need,12,have<need and "FFB69F" or "8BF0B0")
	end
	local reason
	if not upgrade then
		reason=day>state.day and "С "..day.."-го дня" or level>s.level and "Нужен уровень "..level or
			kind=="gun" and not s.blueprints[id] and "Нужен чертёж" or kind=="boat" and state.boats[id] and "Уже построен"
			or #s.queue>=3 and "Очередь заполнена"
	elseif s.level==3 then reason="Высший уровень" end
	if missing then reason=reason or "Не хватает · "..missing end
	btn(p,8,237,250,50,reason or (upgrade and "Улучшить" or kind=="ammo" and "Сделать 5 ящиков" or "Сделать"),
		not reason and (upgrade and {"upgrade",""} or {"order",kind,id}) or nil,reason and "navy" or "green",15)
end

function UI.build(state,u)
	local root={children={},w=732,h=363,x=0,y=0,style="window"}
	local a=UI.index(state)
	if not state.coords[u.sel] and not state.boats[u.sel] and u.sel~="empty" then
		u.sel=next(state.coords) or a.boats[1] or "empty"
		u.view=nil
	end
	for i,name in {"Оборона","Мастерская"} do
		local active=u.tab==i
		local n=btn(root,i==1 and 10 or 152,7,i==1 and 136 or 168,46,nil,{"tab",i},active and "gold" or "navy")
		art(n,6,7,33,32,i==1 and "q_raft" or "r_hammer")
		text(n,39,0,n.w-41,46,name,16,active and "68430C" or nil)
	end
	btn(root,675,7,47,46,"×",{"close"},"red",26)
	if u.tab==1 then
		btn(root,326,7,94,46,"Склад",{"store"},"navy")
		btn(root,426,7,96,46,"Экипаж +",{"hire"},"navy",13)
		if u.view=="crew" then
			panel(rect(root,10,60,712,295),u,state,a)
		else
			scheme(root,u,state,a)
			panel(rect(root,474,60,248,295),u,state,a)
		end
	else
		workshop(root,u,state,a)
		local q=state.data.queue[1]
		if q then
			local title=(G.byId[q.id] or B.byId[q.id]).title
			btn(root,327,7,193,46,title.." · "..math.ceil(q.left).." с\nВ очереди "..#state.data.queue,{"queue"},"navy",12)
		end
		if u.view=="queue" then
			local lines={}
			for i,v in state.data.queue do table.insert(lines,i..". "..(G.byId[v.id] or B.byId[v.id]).title.." · "..math.ceil(v.left).." с") end
			root.children={}
			header(rect(root,10,9,248,46),"Очередь")
			text(root,20,77,690,225,table.concat(lines,"\n"),19)
			return root
		end
	end
	if u.tab==1 and not u.notice then
		btn(root,529,7,137,46,"Пушки · R$",{"paid"},"navy",14)
	else
		text(root,525,6,146,47,u.notice or (state.owner and "" or "Управляет капитан"),12,"FFF4BA")
	end
	return root
end
return UI
