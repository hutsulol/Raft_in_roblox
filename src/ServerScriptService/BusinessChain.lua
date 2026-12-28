-- Деньги храним в тысячных монеты. Цена и зарплата фиксируются при фасовке.
local Chain = {buyerPercent = 85, capacity = 18, loading = 40, posts = {"Work","Intake","Dispatch"}}
Chain.labels = {Work="Мастер", Intake="Приёмщик", Dispatch="Отгрузка"}
Chain.order = {"smoked","salt","plank","rope","juice","stone","tool","pearl"}
Chain.defs = {
	smoked = {name="Рыбная коптильня", island="JawsIsle_SCENE", raw="Рыба", goods="Копчёная рыба",
		from=8, cost=450, day=120, items={"Blue_Fish","Carp_Fish","Seabass_Fish","Tilapia_Fish"},
		clips={"Fillet","HookFish","FeedFire","Unhook"}, steps={"Чистим рыбу","Вешаем на крюки","Коптим","Снимаем улов"}},
	salt = {name="Солеварня", island="EbbIsle_SCENE", raw="Рассол", goods="Соль",
		from=12, cost=800, day=190,
		clips={"DipBrine","FillPan","RakeSalt","BagSalt"}, steps={"Черпаем рассол","Наполняем чан","Сгребаем соль","Набиваем мешок"}},
	plank = {name="Лесопилка", raw="Бревно", goods="Доски", from=6, cost=300, day=90, items={"Log"},
		clips={"RollLog","ClampLog","Saw","SlideBoard"}, steps={"Катим бревно","Зажимаем","Пилим","Сдвигаем доску"}},
	rope = {name="Канатная мастерская", island="NeckIsle_SCENE", raw="Пальмовое волокно",goods="Канаты",
		from=10,cost=600,day=150,clips={"Comb","DrawStrand","Twist","Coil"},steps={"Чешем волокно","Вытягиваем прядь","Скручиваем","Сматываем бухту"}},
	juice = {name="Соковарня",island="MangoBowlIsle_SCENE",raw="Манго",goods="Бутылки сока",press=true,
		from=14,cost=1000,day=210,clips={"TipFruit","PressLeft","PressRight","Bottle"},steps={"Засыпаем манго","Вращаем пресс","Отжимаем сок","Разливаем"}},
	stone = {name="Каменоломня",island="FangsIsle_SCENE",raw="Глыба",goods="Тёсаный камень",
		from=17,cost=1300,day=240,clips={"Sling","Crank","Chisel","Polish"},steps={"Крепим стропы","Поднимаем блок","Тешем камень","Шлифуем"}},
	tool = {name="Кузница",raw="Морской хлам",goods="Инструменты",items={"Rubbish"},
		from=20,cost=1700,day=280,clips={"Shovel","Bellows","Forge","Quench"},steps={"Загружаем печь","Раздуваем мехи","Куём","Закаляем"}},
	pearl = {name="Жемчужная ферма",raw="Ракушки",goods="Жемчуг",shore=true,
		from=24,cost=2400,day=330,clips={"Dive","HaulShells","OpenShell","InspectPearl"},steps={"Ныряем","Тянем раковины","Открываем створки","Сортируем жемчуг"}},
}

function Chain.limit(day)
	return day <= 12 and 3 or day <= 20 and 4 or 6
end

-- Бюджет скупщика один на весь плот, непроданные ящики остаются на причале.
function Chain.budget(day)
	return day <= 20 and 440 or day <= 25 and 800 or 1350
end

function Chain.allowed(def, island, shallow)
	return def and (not def.island or island == def.island) and (not def.shore or shallow)
end

function Chain.price(levels, site, id, action, day, count, funds)
	local def = Chain.defs[id]
	if not site.cleared or not site.near or not site.captain then return nil,"Нужен капитан у доски на зачищенном острове" end
	if not Chain.allowed(def,site.island,site.shallow) then return nil,"Не подходит место" end
	local cost
	if action == "buy" and not site.state then
		if day < def.from then return nil,"Откроется на день "..def.from end
		if count >= Chain.limit(day) then return nil,"Достигнут предел промыслов" end
		cost = def.cost
	elseif action == "upgrade" and site.state and id == site.state.id then
		cost = levels.Costs[site.state.level]
	end
	if not cost then return nil,"Покупка недоступна" end
	if funds < cost then return nil,"Не хватает монет" end
	return cost
end

local function number(n, max)
	return type(n) == "number" and n >= 0 and n <= max and n or 0
end

function Chain.restore(data)
	if type(data) ~= "table" or not Chain.defs[data.id] or type(data.key) ~= "string"
		or #data.key > 48 or not data.key:match("^[%w%-]+$") then return end
	local owner = tonumber(data.owner) or 0
	local s = {id=data.id, key=data.key, owner=math.abs(owner)<=1e15 and owner or 0, level=math.floor(number(data.level,3)),
		progress=number(data.progress,1), nextSale=math.floor(number(data.nextSale,1e9)),
		helpDay=number(data.helpDay,1e9), boost=number(data.boost,1), made=number(data.made,1e9),
		remainder=number(data.remainder,999), stock={}}
	for _, value in ipairs(type(data.stock)=="table" and data.stock or {}) do
		if #s.stock >= Chain.capacity then break end
		table.insert(s.stock,math.floor(number(value,100000)))
	end
	s.sold = math.max(0,s.made-#s.stock)
	s.received = s.made+(s.progress>0 and 1 or 0)
	return s
end

function Chain.rate(s, jobs, levels)
	if not jobs.Work then return 0,0 end
	local boxes, wages = 8,0
	for role, job in jobs do
		if role ~= "Work" then boxes += 1 end
		wages += job.wage or 0
	end
	return boxes, math.max(0, math.round(Chain.defs[s.id].day * levels.Mults[s.level] * Chain.buyerPercent - wages*1000/boxes))
end

function Chain.help(s, day, staffed)
	if not staffed or s.helpDay >= day or s.boost > 0 or #s.stock >= Chain.capacity then return false end
	s.helpDay, s.boost = day, 1
	return true
end

-- Смена идёт даже без зрителей. Подвоз сырья ускоряет следующую партию.
function Chain.advance(s, jobs, levels, dt, duration)
	local boxes, value = Chain.rate(s,jobs,levels)
	if boxes == 0 or dt <= 0 or #s.stock >= Chain.capacity then return end
	local work = dt*boxes/(duration-Chain.loading)
	while work > 0 and #s.stock < Chain.capacity do
		if s.progress==0 then s.received+=1 end
		local speed = s.boost > 0 and 2 or 1
		local used = math.min(work,(1-s.progress)/speed,s.boost > 0 and s.boost or math.huge)
		s.progress += used*speed
		work -= used
		if work<1e-10 then work=0 end
		s.boost = math.max(0,s.boost-used)
		if s.progress >= 1-1e-8 then
			s.made += 1
			table.insert(s.stock,value)
			s.progress = 0
		end
	end
end

function Chain.quote(s, budget)
	local n, total = 0,s.remainder
	for _, v in s.stock do
		if math.floor((total+v)/1000) > budget then break end
		n += 1
		total += v
	end
	return n,math.floor(total/1000),total%1000
end

function Chain.sell(s, day, budget, book)
	if s.nextSale > day then return 0,0 end
	local n,pay,rest = Chain.quote(s,budget)
	if pay > 0 and not book(pay) then return 0,0 end
	for _=1,n do table.remove(s.stock,1) end
	s.nextSale,s.remainder = day+1,rest
	s.sold+=n
	return n,pay
end

-- У одного предмета и места всегда один исполнитель. Замена мастером без ожидания второго ресурса.
function Chain.phase(s, jobs, loading)
	local p = s.progress
	if not jobs.Work then return {name="Нужен мастер"} end
	if loading then return {name="Погрузка", role=jobs.Dispatch and "Dispatch" or "Work", object="shipment"} end
	if #s.stock >= Chain.capacity then return {name="Склад полон"} end
	if p < .25 then return {name="Приём сырья", role=jobs.Intake and "Intake" or "Work", object="raw"} end
	if p >= .75 then return {name="На склад", role=jobs.Dispatch and "Dispatch" or "Work", object="box"} end
	local step = math.floor((p-.25)*8)+1
	local def = Chain.defs[s.id]
	return {name=def.steps[step],clip=def.clips[step],role="Work",object="machine",step=step}
end
return Chain
