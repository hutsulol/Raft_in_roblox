-- Из корня: ./bin/lune.exe run tests/balance_30_days.luau (Lune + локальный Node без пакетов).
-- Новый плот, 9 досок, 1/2 живых игрока без классов, сна, доната и перезапуска.
-- Общий бюджет на постройки. Берём профиль «Обычный» (36% моря, ×1.4 в дуэте,
-- два спада ×0.75), +2 п.п. за сеть, разгрузка раз в день. С дня 2 рубим
-- 2 дерева в соло и 3 в дуэте ежедневно, камни для топора и первая картофелина найдены на берегу.
-- 60/90 с на ручной пресс, запас 50 листьев и пластика. Одна грядка на человека,
-- один урожай в день, пересев, едим сырым. Остаток потребности покрывает поиск еды.
-- Рыбак с вечера первого визита, 18 с накладных расходов на попытку поверх ожидания.
-- Ферма с дня 9 при наличии ресурсов, 3 ухоженные овцы ур. 1, обычный фермер.
-- Быстрая зачистка раз в 6 дней. Островные предприятия не строим. Излишки
-- выгружаем между сборами, место в рюкзаке и на складе не моделируем.
-- Покупаем в конце дня, улучшения в порядке data.plan при наличии денег.
-- Ночной дроп показан отдельно как потолок при полной зачистке, в кошелёк не входит.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local serde, process, rb = require("@lune/serde"), require("@lune/process"), require("@lune/roblox")
local S, R = "src/ServerScriptService/", "src/ReplicatedStorage/"
local function server(name)
	return fs.readFile(S .. name .. ".server.lua")
end
local function between(source, first, last)
	local a = assert(source:find(first, 1, true), first)
	return source:sub(a, assert(source:find(last, a, true), last) - 1)
end
local function load(code, env)
	return luau.load(code, {environment = env or rb})()
end
local function number(source, pattern)
	return assert(tonumber(source:match(pattern)), pattern)
end
local function constant(source, name)
	return number(source, "local " .. name .. "%s*=%s*([%d%.]+)")
end
local function json(name)
	return serde.decode("json", fs.readFile("gamedesign/plan30/" .. name .. ".json"))
end
local data, saved = json("data"), json("sim")

-- В sim.json нет дневника дуэта. Выполняем только определения до блока записи
-- sim.js. Два наблюдателя в памяти снимают состав волны до боя и источники дохода.
local result = process.exec("node", {"-e", [=[
const read = file => require('fs').readFileSync('gamedesign/plan30/'+file, 'utf8');
const js = read('sim.js'), D = JSON.parse(read('data.json'));
const body = js.slice(js.indexOf('const rng='), js.indexOf('const out={}'))
 .replace('const total=ships.length', 'if(o.inspect)return {ships,men};const total=ships.length')
 .replace('log.push({d,', 'log.push({hand,co,press:inc.press,fish:inc.fish,farm:inc.farm,island:inc.isl||0,d,');
const {run,fight,med,P,dmK,UP,MULT} = new Function('D',body+';return {run,fight,med,P,dmK,UP,MULT}')(D);
const profile='Обычный', count=Number(js.match(/const NN=(\d+)/)[1]);
const contact = Number(js.match(/const h=([\d.]+)\*dmK/)[1]);
function series(players) {
 const logs=Array.from({length:count},(_,i)=>run(profile,i*7919+13,{players}).log);
 return D.nights.map((night,i)=>{
  const rows=logs.map(log=>log[i]), d=i+1, r={d};
  for(const key of ['wood','coins','wage','C','hp','ppl','food','press','fish','farm','island','hand','co','fleet','men'])
   r[key]=med(rows.map(row=>row[key]));
  const fights=rows.map(row=>row.f).filter(Boolean);
  if(fights.length) {
   r.win=Math.round(100*fights.filter(f=>f.win).length/fights.length);
   r.loss=Math.round(100*med(fights.map(f=>f.loss)));
  }
  const {men,ships}=fight(d,{},()=>0,1,{players,inspect:true});
  const sum=(xs,k)=>xs.reduce((a,x)=>a+x[k],0);
  return {...r,boats:ships.length,p:men.length,boardHP:sum(men,'hp'),hull:sum(ships,'hp'),
   raftDps:sum(ships,'dps'),contact:men.length*contact*dmK(d)};
 });
}
console.log(JSON.stringify({days:[series(1),series(2),null,series(4)],profile:P[profile],UP,MULT,count}));
]=]})
assert(result.ok, result.stderr)
local plan = serde.decode("json", result.stdout)
assert(#data.nights == 30 and #saved["Обычный"].days == 30)
for d, row in saved["Обычный"].days do
	for _, k in {"d","wood","coins","wage","C","hp","ppl","food","men","fleet","win","loss"} do
		assert(row[k] == plan.days[1][d][k], ("sim.json ≠ sim.js, день %d, %s"):format(d,k))
	end
end
assert(#saved.ab["2 игрока"]==6)
for _, point in saved.ab["2 игрока"] do
	local day = plan.days[2][point.n]
	assert(day.win==point.win and day.loss==point.loss, "sim.json ≠ sim.js, дуэт")
end
print("OK plan30", plan.count, #plan.days[1], #plan.days[2])

local clock = require("../src/ReplicatedStorage/OceanClock")
local levels = require("../src/ReplicatedStorage/BuildingLevels")
local crop = require("../src/ReplicatedStorage/CropDefs").Potato
local fishing = require("../src/ReplicatedStorage/FishingConfig")
local weapons = require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local brain = require("../src/ServerScriptService/BoarderBrain")
local flight = require("../src/ReplicatedStorage/HarpoonFlight")
local patrol = load(fs.readFile(S.."PatrolLogic.lua"))
local farm = load(fs.readFile(R.."RaftFarmConfig.lua"))
local residents = load(fs.readFile(R.."SurvivorDefs.lua"))
local fish = load(fs.readFile(R.."FishData.lua"))
local bonus = residents.bonusAmount(residents.CATALOG.fisherman, "fishIncome")
local waves, boat, swimmer = server("WaveDirector"), server("PiratePatrolBoat"), server("SwimmingPirate")
local waveFor, siege, raidStep, raidPlan = load(between(waves, "local WAVES =", "local SPAWN_GAP")
	.. "return waveFor, SIEGE_FROM_DAY, RAID_DMG_PER_NIGHT, raidPlan", {_G={},RaidRules=require("../src/ServerScriptService/RaidRules")})
local l0 = load("return "..between(boat,"RaiderL0 = {","Patrol = {"):match("= (%b{})"), {
	Vector3=rb.Vector3, Enum=rb.Enum, Logic=patrol,
})
local combat = load(fs.readFile(S.."CombatBoat.lua"))
local shot, period = constant(boat,"RAID_SHOT_DAMAGE"), constant(boat,"RAID_SHOT_EVERY")
local attack, baseHP = constant(swimmer,"ATTACK_DAMAGE"), constant(swimmer,"PIRATE_HP")
local swing = number(fs.readFile(S.."BoarderBrain.lua"), '"player", target.id, ([%d%.]+)')
local coin = constant(server("ShipCombat"),"COIN_VALUE")
local function night(d, players)
	local wave = waveFor(d) or {}
	local scale = wave.hpMult or 1
	local p, mult = brain.wave(wave.pirates or 0, scale, players, wave.tutorial)
	local profile
	p, mult, profile = raidPlan(wave,p,mult,d,players)
	local b = wave.boats or 0
	local crew, hull, raftShots = 0, 0, 0
	for _,level in wave.levels or {} do
		local spec = combat.spec(level,{})
		local rifle = level >= 2 and 1 or 0
		crew += 2 + rifle
		hull += spec.hull*(profile.hullScale or 1)
		if profile.warningDistance then continue end
		raftShots += rifle/period + profile.rounds/(1.6 + (profile.rounds-1)*.18 + profile.pause)
	end
	assert(not wave.ships, "Новый тип волны требует отдельного расчёта")
	return {
		p=p, boats=b, boardHP=p*math.min(baseHP*mult, flight.KILL_UNDER),
		crewHP=crew*(profile.crewHP or 0)+hull, contact=p*attack/swing,
		raftDps=raftShots*shot*(1+raidStep*math.max(0,d-siege)),
		drop=(p*constant(swimmer,"PIRATE_DROP")+crew*l0.drop)*coin,
	}
end

local building, story, press = server("BuildingSystem.server"), server("Quests/MerchantStory"), server("OceanGear")
local floor = load("return "..assert(building:match("local RAFT_COSTS = (%b{})")))
local net = {[assert(building:match('local NET_COST_ITEM = "(%w+)"'))]=constant(building,"NET_COST")}
local recipes = {}
for _, recipe in load(between(server("InventoryCrafting"),"local recipes =", "local function currentDay")
	.. "return recipes", {rs={WaitForChild=function() return {TextureId=""} end},
	metalHook=require("../src/ReplicatedStorage/OceanGear/HookStats").MetalHook}) do
	recipes[recipe.name] = recipe.costs
end
local offers = load(between(story,"local OFFERS =", "local function visitKind").."return OFFERS")
local pack = {Coins=offers.farm.offer.price}
for _, pair in offers.farm.offer.costs do pack[pair[1]]=pair[2] end
local first = constant(story,"FIRST_DAY")
local iron = fs.readFile(R.."RaftReinforce.lua")
local plating = {[assert(iron:match('COST_TYPE%s*=%s*"(%w+)"'))]=number(iron,"COST%s*=%s*(%d+)")}
local raft = server("RaftHealth")
local tileHP, ironHP = constant(raft,"HP_PER_PART"), constant(raft,"HP_PER_PART_IRON")
local pressPay = constant(press,"PRESS_PAY")
local pressTime = number(press,"ClayPress.duration else ([%d%.]+)")
local hunger, food = server("HungerSystem"), server("FoodSystem")
local quest = server("IslandQuestSystem")
local clearBonus = constant(quest,"BONUS")
local tickTime, drain = constant(hunger,"HUNGER_DRAIN_INTERVAL"), constant(hunger,"HUNGER_DRAIN_AMOUNT")
local raw = constant(food,"VEG_HUNGER")*constant(food,"VEG_RAW_MULT")
local tree = load(between(server("StoneAxe"),"local DROP_BUDGETS_BY_TREE =", "local DROP_BUDGETS =")
	.. "return DROP_BUDGETS_BY_TREE.Tree")

-- Ожидание по бочкам, точный ритм остальных предметов с непрерывным счётчиком.
local spawn = server("ResourceSpawner")
local cargo = load("local Cargo={}\n"..between(fs.readFile(R.."OceanGear/Cargo.lua"),"Cargo.order=", "function Cargo.model").."return Cargo.types")
local cadence = number(spawn,"while task.wait%((%d+)%) do")
local barrelChance = 1/number(spawn,'math.random%(%) < 1/(%d+) then spawnResource%("Barrel"')
local capacity = number(spawn,"local NET_CAPACITY, NET_RANGE = (%d+)")
local extras = load("return "..assert(spawn:match("local extras = (%b{})")))
local function mean(a,b) return (a+b)/2 end
local barrel = load(between(spawn,"local function barrelContents()", "local function collect(")
	.. "return barrelContents()", {extras=extras, math={random=function(a,b) return if b then mean(a,b) else 1 end}})
local schedule = between(spawn, "local cycle = 0", "if math.random()")
local spawnCycle = load("return function(cycle,spawnResource)\n"
	..schedule:sub(assert(schedule:find('spawnResource("Log")',1,true)), -1)
	..'spawnResource("Barrel") end')
local function supply(d)
	local g = {Log=0, Leaves=0, Plastic=0, Compost=0}
	local start, stop = math.floor((d-1)*clock.duration/cadence), math.floor(d*clock.duration/cadence)
	local objects = 0
	local function add(k)
		if k=="Barrel" then
			for i, item in barrel do
				if i==#barrel then
					for _, extra in extras do
						if g[extra] then g[extra]+=item.amount*barrelChance/#extras end
					end
				else
					g[item.kind]+=item.amount*barrelChance
				end
			end
			objects+=barrelChance
		else
			g[k]+=cargo[k].units
			objects+=1
		end
	end
	if d==1 then for _, k in {"Log","Plastic","Leaves"} do add(k) end end
	for i=start+1,stop do spawnCycle(i,add) end
	return g, objects
end

-- Численное ожидание FishData.Roll: середина каждой корзины редкости,
-- равновероятные виды и 256 квантилей веса, с серверным округлением до сотых.
local function fishPrice(level)
	local price, offset = 0, 0
	for _, rarity in fish.Rarities do
		local x = (offset+rarity.chance/2)/100
		offset+=rarity.chance
		local size = 0
		for _, f in fish.Fish do if f.rarity==rarity.id then size+=1 end end
		for j=1,size do
			for i=1,256 do
				local n = 0
				local roll = fish.Roll({
					NextInteger=function() return j end,
					NextNumber=function()
						n+=1
						return if n==1 then x else (i-0.5)/256
					end,
				})
				local pay = math.round(roll.pay*levels.Mults[level]*(1+bonus)*100)/100
				price+=pay*rarity.chance/(100*size*256)
			end
		end
	end
	assert(math.abs(offset-100)<0.001)
	return price
end
local shift = clock.secondsAt(fishing.WorkEnd)-clock.secondsAt(fishing.WorkStart)
local waitTime = mean(fishing.WaitMin,fishing.WaitMax)
local catches = fishing.CatchChance*(shift/(waitTime+18)
	+ (clock.duration-shift)/(waitTime*fishing.NightWaitMultiplier+18))
local sales = {}
for i=0,levels.MAX do sales[i]=fishPrice(i)*catches end

local function simulate(players)
	local inv = {Log=0, Plastic=0, Leaves=0, Compost=0, Coins=constant(server("PirateCurrency"),"START")}
	local tiles, nets, plated, gardens = 9, 0, 0, 0
	local lv, when, days = {}, {}, {}
	local fishFraction, farmFraction = 0, 0
	local function buy(cost, count)
		local need = {}
		for k, amount in cost do
			if k=="Rope" then
				need.Leaves=(need.Leaves or 0)+amount*recipes.Rope.Leaves
			else
				need[k]=(need[k] or 0)+amount
			end
		end
		for k, amount in need do if inv[k]<amount*(count or 1) then return false end end
		for k, amount in need do inv[k]-=amount*(count or 1) end
		return true
	end
	for d, target in plan.days[players] do
		local g, objects = supply(d)
		local share = math.min(.95,target.hand*target.co+math.min(.02*nets,nets*capacity/objects))
		local trees = if d>=2 then players+1 else 0
		for k, amount in g do
			g[k]=amount*share+(if tree[k] then trees*mean(table.unpack(tree[k])) else 0)
			inv[k]+=g[k]
		end
		local fishGross = sales[lv.fish] or 0
		local sheep = if lv.farm then math.min(3, d-when.farm, 2*farm.SHEEP_PER_BLOCK) else 0
		local farmGross = sheep*farm.sheepIncome(1,100,100)*24*(levels.Mults[lv.farm] or 1)
		local wage = if sheep>0 then farm.WAGE*24 else 0
		fishFraction+=fishGross
		farmFraction+=farmGross-wage
		inv.Coins+=math.floor(fishFraction)+math.floor(farmFraction)
		fishFraction%=1
		farmFraction%=1
		local cycles = 0
		for _, k in {"Leaves","Plastic"} do
			local n = math.min(math.floor((30+30*players)/pressTime)-cycles,math.max(0,math.floor(inv[k]-50)))
			inv[k]-=n
			cycles+=n
		end
		local island = if d%6==0 then clearBonus else 0
		inv.Coins+=cycles*pressPay+island
		local demand = (math.floor(clock.duration*d/tickTime)-math.floor(clock.duration*(d-1)/tickTime))*drain*players
		local grown = gardens*(crop.yield-1)*raw*math.min(1,math.floor(clock.day/crop.growSeconds))
		if d==1 then
			assert(buy(recipes.Hammer) and buy(recipes.Cup) and buy(recipes.Destitalor))
		end
		if d==2 then assert(buy({Log=1,Rope=1}) and buy(recipes.Harpoon,players)) end
		while gardens<players and buy(recipes.Garden) do gardens+=1 end
		if d==first then
			assert(buy({Coins=offers.fishing.offer.price}))
			lv.fish, when.fish=0,d
		end
		if d>=9 and d>first and not lv.farm and tiles>=12+gardens+4 and buy(pack) then
			-- Один слиток на сеткомёт считаем найденным к покупке фермы.
			inv.Iron_Ingot=1
			assert(buy(recipes.Pirate_Net_Launcher) and buy(recipes.Raft_farm_trough))
			lv.farm, when.farm=0,d
		end
		while tiles<9+d*2.3 and buy(floor) do tiles+=1 end
		while d>=5 and nets<math.min(10,d-3) and buy(net) do nets+=1 end
		while d>=14 and plated<tiles*math.min(.6,(d-12)*.05) and inv.Log>160 and buy(plating) do plated+=1 end
		for _, goal in data.plan do
			local day, k, l = table.unpack(goal)
			if day<=d+1 and lv[k] and l==lv[k]+1 and buy({Coins=levels.Costs[l-1]}) then
				lv[k], when[k..l]=l,d
			end
		end
		local hp = (tiles+nets)*tileHP+plated*(ironHP-tileHP)
		local row = night(d,players)
		row.coins, row.wage, row.cash = cycles*pressPay+fishGross+farmGross+island, wage, inv.Coins
		row.island = island
		row.fish, row.farm, row.press = fishGross, farmGross, cycles*pressPay
		row.wood, row.hp, row.demand, row.grown = g.Log, hp, demand, grown
		row.nets, row.plated = nets, plated
		assert(inv.Coins>=0 and inv.Log>=0 and inv.Leaves>=0 and inv.Plastic>=0 and inv.Compost>=0)
		days[d]=row
	end
	assert(#days==30 and when.fish and when.farm)
	return {days=days,when=when}
end
local actual = {simulate(1),simulate(2)}
for players, run in actual do
	local ticks = math.floor(30*clock.duration/tickTime)
	local spent = pack.Coins+offers.fishing.offer.price
	for _, kind in {"fish","farm"} do
		for i=1,levels.MAX do
			if run.when[kind..i] then spent+=levels.Costs[i-1] end
		end
	end
	local balance, demand = constant(server("PirateCurrency"),"START")-spent, 0
	for d, row in run.days do
		assert(row.p>=0 and row.boats>=0 and row.hp>0 and row.cash>=0)
		assert(plan.days[players][d].p==data.nights[d].p)
		balance+=row.coins-row.wage
		demand+=row.demand
	end
	-- На двух счетах (рыбак и ферма) может остаться меньше двух целых монет.
	assert(balance-run.days[30].cash>=-1e-6 and balance-run.days[30].cash<2)
	assert(demand==ticks*drain*players)
end

-- Отчёт. Все суммы плана ниже — суммы дневных медиан, не медиана за забег.
local lines = {}
local function put(s, ...)
	table.insert(lines, if select("#",...)>0 then s:format(...) else s)
end
local function total(rows, key)
	local sum = 0
	for _, day in rows do sum+=day[key] end
	return sum
end
local function pair(a,b)
	return ("%d/%d"):format(math.round(a),math.round(b))
end
local function rate(a,b)
	return ("%.2f/%.2f"):format(a,b)
end
local function link(path, n)
	local name = path:match("([^/]+)%.lua$"):gsub("%.server$","")
	return ("[%s:%d](../%s#L%d)"):format(name,n,path,n)
end
local function s(name, n) return link(S..name..".server.lua",n) end
local function r(name, n) return link(R..name..".lua",n) end
local names = {"Соло","Дуэт"}
put("# Баланс первых 30 дней")
put("")
put("По умолчанию в парах **игра / план**. Игра — расчёт по коду при условиях ниже. План — «Обычный», %d прогонов на состав. Все суммы на плот, монеты округлены для показа.",plan.count)
put("")
put("| Состав | Валовой доход | Зарплаты | После зарплат | Брёвна | Ночей с боем | Враги (абордаж + суда) |")
put("|---|---:|---:|---:|---:|---:|---:|")
local gaps = {}
local function gap(title, a, b, where, value)
	table.insert(gaps,{title=title,a=a,b=b,loss=(b-a)/b,where=where,value=value})
end
local sums = {}
for i, name in names do
	local a, b = actual[i].days, plan.days[i]
	local an, bn = 0, 0
	for d=1,30 do
		if a[d].p+a[d].boats>0 then an+=1 end
		if b[d].p+b[d].boats>0 then bn+=1 end
	end
	local x,y = total(a,"coins"),total(b,"coins")
	local u,v = total(a,"wage"),total(b,"wage")
	put("| %s | %s | %s | %s | %s | %s | %s |", name,pair(x,y),pair(u,v),pair(x-u,y-v),
		pair(total(a,"wood"),total(b,"wood")),pair(an,bn),
		pair(total(a,"p")+total(a,"boats"),total(b,"p")+total(b,"boats")))
	for _, key in {"p","boats","fleet","men","food","fish","farm","press","island","wood","wage"} do
		local z = sums[key] or {0,0}
		z[1]+=if a[1][key] then total(a,key) else 0
		z[2]+=total(b,key)
		sums[key]=z
	end
end
put("")
for i, name in names do
	local a, b = actual[i].days, plan.days[i]
	local poorer, richer = 0, 0
	for d, x in a do
		local delta = math.round(x.coins-x.wage-b[d].coins+b[d].wage)
		if delta<0 then poorer+=1 elseif delta>0 then richer+=1 end
	end
	put("**%s.** После зарплат за 30 дней получаем %.1f%% плана. Дней беднее — %d, богаче — %d, на уровне плана — %d.",
		name,100*(total(a,"coins")-total(a,"wage"))/(total(b,"coins")-total(b,"wage")),poorer,richer,30-poorer-richer)
	put("")
end
put("Основной недобор монет дают рыбак и ручной пресс. В ночь 3 катер даёт предупредительные выстрелы. В ночи 5–9 осаду ведут катера без высадки. После дня 9 обычных волн нет. Возвращать поздние волны стоит вместе с защитой игрока и источниками дохода.")
put("")
put("## Десять крупнейших расхождений")
put("")
put("Из 12 показателей ниже выбраны 10 с наибольшим недобором относительно плана в своей единице. Для потоков и численности взяты суммы за 30 дней по обоим составам, для цен — одинаковая корзина. Равные доли упорядочены по названию. Низкая цена выгодна игроку. **Все значения только для обсуждения.** Ноль для флота и лимита еды обозначает отсутствие плановой механики. Знак + у ссылки означает место добавления логики, одной заменой числа задачу не решить.")
put("")
gap("Ночные противники, шт.",sums.p[1]+sums.boats[1],sums.p[2]+sums.boats[2],
	s("WaveDirector",37).." + "..link(S.."RaidRules.lua",3),
	"В плане есть абордажники. По решению владельца их не возвращаем. Для поздних осад расширить WAVES до индекса 26 (день 30). Состав по data.nights, включая 900/3000/6000 HP боссов и 4 рейса. Нужны маршрутизация типов, множители и отдельные конвои.")
gap("Флот и бойцы, единиц × суток",0,sums.fleet[2]+sums.men[2],s("BuildingSystem.server",161).." +",
	"Казарма 60 брёвен, 20 пластика, 6 верёвок и 4 койки. Верфь 90/30/8, один слот. Первый боец бесплатно, затем 200 + 80 × (число бойцов − 1). Экипаж по "..data.crew.." за место. Реализовать найм и флот.")
gap("Лимит еды команды, порций × суток",0,sums.food[2],r("SurvivorDefs",129).." +",
	"Ввести 12 базовых порций, расход 3 на работника или бойца. Огород и мясная ферма по "..table.concat(data.garden,"/").." на уровнях 0–3. Проверять при найме.")
gap("Рыбак, монет",sums.fish[1],sums.fish[2],r("FishingService",403).." +",
	("Множитель выручки только станции ×%.2f, цель 230,25 за сутки на ур. 0 при %.1f продажах. Сначала замерить SoldFish, затем пересчитать множитель."):format(230.25/sales[0],catches))
gap("Пресс, монет",sums.press[1],sums.press[2],s("OceanGear",205).." +",
	"Добавить оператора за 350 монет и 20 брёвен. База 45 до дня 8, затем 70 циклов в сутки. С оператором умножать базу на 1,6 и множитель здания. Оставить 3 монеты за единицу, списывать сырьё.")
gap("Овцы, монет",sums.farm[1],sums.farm[2],r("RaftFarmConfig",26),
	("Для 3 сытых овец SHEEP_INCOME %.2f → %.3f, цель 240 в сутки. При 6 овцах достаточно 1,667, сначала выбрать размер стада."):format(farm.SHEEP_INCOME,240/(24*3)))
gap("Зачистка, монет",sums.island[1],sums.island[2],s("IslandQuestSystem",31).." +",
	"Вместо фиксированных "..clearBonus.." за скорость ввести 150 + 10 × день за зачистку с дня 6, раз в 3 дня на плот, один раз за остров. Сохранить награду жителями.")
gap("Древесина, брёвен",sums.wood[1],sums.wood[2],s("ResourceSpawner",543).." + "..r("SurvivorDefs",130).." +",
	"После каждой из первых 5 зон +8% к базовому потоку, до ×1,40. Ловец за 350 + 150 × (номер − 1) и 15 брёвен, +10 п.п. сбора, до 4 ловцов. Базовый спавн не ускорять.")
gap("Обшивка 2 плит, брёвен",2*plating.Log,12,r("RaftReinforce",21).." + "..s("BuildingSystem.server",1517),
	"За 2 плиты 12 брёвен и 1 Iron_Ingot. Списывать парой, иначе половина слитка не представима целым предметом.")
gap("Сюжетная ферма, монет",pack.Coins,500,s("Quests/MerchantStory",103),
	"price = 500, убрать 24 Compost из costs на строке 105 для полного совпадения. Проверить доступность после правки дохода.")
gap("Зарплаты, монет",sums.wage[1],sums.wage[2],r("RaftFarmConfig",29).." + "..s("SurvivorService",429).." +",
	"Общий суточный расчёт по плану — 11 за здание и ловца, 8 за бойца и члена экипажа. Заменить почасовое списание фермера, исключить двойную оплату.")
local woodCost = 0
for _, w in data.upWood do woodCost+=w end
gap("Уровни одного здания, брёвен",0,woodCost,s("BuildingUpgradeServer",151).." + "..r("BuildingLevels",24),
	"Добавить upWood = {"..table.concat(data.upWood,", ").."} к монетам за уровни рыбака и фермы. Проверять и списывать оба ресурса вместе.")
table.sort(gaps,function(a,b) return if a.loss==b.loss then a.title<b.title else a.loss>b.loss end)
put("| № | Показатель | Игра/план | Дефицит | Где менять | Предложение |")
put("|---:|---|---:|---:|---|---|")
for j, g in gaps do
	if j==11 then
		put("")
		put("Оставшиеся показатели для сравнения")
		put("")
		put("| № | Показатель | Игра/план | Дефицит | Где менять | Предложение |")
		put("|---:|---|---:|---:|---|---|")
	end
	put("| %d | %s | %s | %.1f%% | %s | %s |",j,g.title,pair(g.a,g.b),100*g.loss,g.where,g.value)
end

put("")
put("## Цены, рецепты и выработка")
put("")
local function cost(t)
	local parts = {}
	for _, k in {"Coins","Log","Plastic","Leaves","Rope","Compost","Iron_Ingot"} do
		if t[k] then table.insert(parts,t[k].." "..k) end
	end
	return table.concat(parts,", ")
end
put("| Позиция | В коде | В плане |")
put("|---|---|---|")
put("| %s, верёвка | %s | 4 Leaves |",s("InventoryCrafting",399),cost(recipes.Rope))
put("| %s, доска и сеть | %s и %s | 2 Log + 2 Plastic + 4 Leaves и 8 Leaves |",s("BuildingSystem.server",161),cost(floor),cost(net))
put("| %s, усиление | %s, HP %d → %d, сеть тоже даёт %d HP | 6 Log + 0,5 железа, HP 10 → 25, сеть отдельно HP не даёт |",r("RaftReinforce",21),cost(plating),tileHP,ironHP,tileHP)
put("| %s, острога | %s, с дня 1, укол %d, бросок убивает при MaxHealth ≤ %d | %s, день %d, %d урона за удар |",s("InventoryCrafting",271),cost(recipes.Harpoon),flight.STAB_DAMAGE,flight.KILL_UNDER,data.weapons[2].who,data.weapons[2].d,data.weapons[2].dmg)
put("| %s, станция | %d монет, день %d, без назначения нет продаж | Подарок в день 3 |",s("Quests/MerchantStory",94),offers.fishing.offer.price,first)
put("| %s, ферма | %s. Вне сюжета %s задаёт %d монет с тем же сырьём | 500 монет, 48 Log, 12 Leaves |",s("Quests/MerchantStory",103),cost(pack),s("MerchantShop",62),number(between(server("MerchantShop"),"local FARMER_PACK =", "local function remote"),"price = (%d+)"))
put("| %s, грядка и очиститель | %s и %s, ручные | Огород 250 монет + 40 Log, станция 700 + 60 Log + 40 Plastic. Мясная ферма 900 + 80 Log + 20 Plastic. Автоматических аналогов в расчёте нет |",s("InventoryCrafting",324),cost(recipes.Garden),cost(recipes.Destitalor))
put("| %s, улучшения | %d/%d/%d монет, ×%g/%g/%g/%g | %s монет, ×%s и ещё %s Log |",r("BuildingLevels",23),levels.Costs[0],levels.Costs[1],levels.Costs[2],levels.Mults[0],levels.Mults[1],levels.Mults[2],levels.Mults[3],table.concat(plan.UP,"/"),table.concat(plan.MULT,"/"),table.concat(data.upWood,"/"))
put("| %s, оружие | %s при 0/1/2 звёздах стоит %d/%d/%d монет, +%g%% за звезду. Покупка в лобби | Общие улучшения +15%% за 350/500/650 монет и 4/8/12 железа |",r("WeaponUpgradeConfig",260),weapons.Weapons[1].id,weapons.priceFor(weapons.Weapons[1],0),weapons.priceFor(weapons.Weapons[1],1),weapons.priceFor(weapons.Weapons[1],2),100*weapons.DMG_PER_STAR)
for _, b in data.myBoats do
	put("| %s | Нет рецепта боевого флота | С дня %d по data, %d Log + %d Plastic + %d Rope + %d железа, экипаж %d, HP %d, урон/с %d |",b.n,b.from,b.log,b.plastic,b.rope,b.iron,b.crew,b.hull,b.dps)
end
put("")
put("В sim.js первый катер покупается через early уже с дня 6 в обход from. Очередь улучшений смотрит на день вперёд. Уровень в расчёте начинает приносить доход со следующих суток.")
put("")
local ocean = {Log=0,Leaves=0,Plastic=0,Compost=0}
for d=2,4 do
	local g = supply(d)
	for k in ocean do ocean[k]+=g[k]/3 end
end
put("- %s и %s дают за %.0f с в среднем %.2f/%.2f/%.2f/%.2f единицы Log/Leaves/Plastic/Compost против %d/%d/%d/%d. Включено содержимое бочек, исключён стартовый набор. В игре есть отказы спавна из-за геометрии. В плане после каждой пятой ночи поток растёт на 8%% базы, в цикле спавна такого роста нет.",s("ResourceSpawner",541),r("OceanGear/Cargo",8),clock.duration,ocean.Log,ocean.Leaves,ocean.Plastic,ocean.Compost,data.ocean.Log,data.ocean.Leaves,data.ocean.Plastic,data.ocean.Compost)
put("- %s даёт %d монеты за предмет как в плане, доступ через %.2f с. Компост даёт глину. Даже без пауз за сутки помещается %d циклов, план при прессе ур. 3 допускает 336. В модели игрок делает до %d/%d циклов соло/дуэт.",s("OceanGear",200),pressPay,pressTime,math.floor(clock.duration/pressTime),math.floor(60/pressTime),math.floor(90/pressTime))
put("- %s, %s и %s. Шанс %.0f%%, ожидание %g–%g с, ночью ×%g. С бонусом рыбака +%.0f%% выходит %.2f монеты за рыбу, %.1f продаж и %.2f монеты в сутки на уровне 0. План 307 × 0,75 = 230,25. Price=%d в FishingConfig не участвует. Даже при нулевых накладных расходах оценка %.1f монеты. Зарплата в карточке %d, отдельного списания за рыбака в цепочке продажи нет.",r("FishingConfig",4),r("FishData",64),r("FishingService",403),100*fishing.CatchChance,fishing.WaitMin,fishing.WaitMax,fishing.NightWaitMultiplier,100*bonus,sales[0]/catches,catches,sales[0],fishing.Price,sales[0]/catches*fishing.CatchChance*(shift+(clock.duration-shift)/fishing.NightWaitMultiplier)/waitTime,residents.CATALOG.fisherman.salary)
put("- %s и %s. Два блока вмещают %d овец. Три сытые овцы дают %.1f за сутки на уровне 0, шесть — %.1f против 240. Без еды и воды три дадут %.1f. Зарплата обычного фермера %g/ч при наличии овец. Принят стартовый Level=0 по %s, у %s запасное значение 1, что даёт ×%g. Атрибут модели и порядок инициализации надо проверить.",r("RaftFarmConfig",26),s("RaftFarmService",1385),farm.SHEEP_PER_BLOCK*2,72*farm.sheepIncome(1,100,100),144*farm.sheepIncome(1,100,100),72*farm.sheepIncome(1,0,0),farm.WAGE,s("BuildingUpgradeServer",46),s("RaftFarmService",1526),levels.Mults[1])
put("- %s начисляет %d жителей за зачистку без класса. %s даёт %d монет одному победителю за зачистку за %d с. В расчёте успеваем на днях 6/12/18/24/30. В плане с дня 6 каждые 3 дня шанс %.0f%% получить 210–450 монет. Бонус конвоя по sim.js на днях 11/16/21/26 при успехе — 60/120/180/240 монет и столько же брёвен, 7/10/13/16 железа. В дневные coins и wood он не входит.","`IslandReward.lua`",load(fs.readFile(S.."IslandReward.lua")).amount(0),s("IslandQuestSystem",31),clearBonus,constant(quest,"TIMER_SEC"),plan.profile.isl*100)
do
	local land = load(fs.readFile(R.."FarmDefs.lua"))
	local rig = load(fs.readFile(R.."OilRigDefs.lua"))
	local lumber = load(between(server("TreeFarm/System"),"local CFG =","local CATS =").."return CFG")
	local cans = rig.WORK_SECONDS/rig.DRILL_TIME
	put("- Вне маршрута есть другие источники. Островная ферма (%s) стоит %d %s и с фермером платит %d в сутки. Вышка (%s) при полной смене даёт около %.0f ходок × %d монеты и %d мл. За 20 смен обе вместе добавили бы около %.0f монет до расходов. У лесоруба (%s) без бонуса 1 бревно за цикл, %g с рубки и %g с отдыха, до %.1f брёвен в сутки без учёта пути. Сундук на острове фермеров (%s) даёт 40–80 монет.",r("FarmDefs",65),land.COST,land.COST_TYPE,land.DAILY_PIRATES,r("OilRigDefs",120),cans,rig.COINS_PER_CAN,rig.mlPerDay(),20*(land.DAILY_PIRATES+cans*rig.COINS_PER_CAN),s("TreeFarm/System",76),lumber.CHOP_BASE,lumber.REST_BASE,clock.duration/(lumber.CHOP_BASE+lumber.REST_BASE),s("IslandCrews",519))
end
put("")
put("## Экономика по дням")
put("")
put("Вал — дневной доход до зарплат от пресса, рыбака, овец и зачисток. Сумма медиан по источникам может отличаться от медианы суммарного дохода. Δ — разница после зарплат до покупок. Плюс означает богаче, минус беднее. Кошелёк на конец дня учитывает разные наборы покупок, в плане также ночные выплаты и конвои. Высокий остаток может означать, что деньги не на что потратить.")
put("")
put("Еда разделена по единицам. В игре показан недобор очков сытости игроков после урожая, без стартового запаса и прочей еды. %s снимает %d каждые %g с. %s даёт %d картофелины за %d с, одну оставляем на посадку. В %s сырой овощ даёт %g, приготовленный %d, рыба %d и мясо %d после готовки. В плане показаны порции команды и потребность 3 × ppl, без голода игроков. Серверного лимита найма по порциям в проверенных обработчиках нет.",s("HungerSystem",21),drain,tickTime,r("CropDefs",24),crop.yield,crop.growSeconds,s("FoodSystem",68),raw,constant(food,"VEG_HUNGER"),constant(food,"COOKED_FISH_HUNGER"),constant(food,"COOKED_MEAT_HUNGER"))
for i, name in names do
	local a, b = actual[i], plan.days[i]
	put("")
	put("### %s",name)
	put("")
	local function dates(k)
		local parts = {}
		for l=0,3 do table.insert(parts,tostring(a.when[k..(if l==0 then "" else tostring(l))] or "—")) end
		return table.concat(parts,"/")
	end
	put("Дни установки и улучшений 0/1/2/3 — рыбак %s, ферма %s. К дню 30 сетей %d, усилено плит %d.",dates("fish"),dates("farm"),a.days[30].nets,a.days[30].plated)
	put("")
	put("| День | Брёвна | Пресс | Рыбак | Овцы | Остров | Вал | Зарплаты | Δ | Кошелёк | HP плота | Не хватает сытости | План порций/нужно |")
	put("|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
	for d, x in a.days do
		local y = b[d]
		local diff = math.round(x.coins-x.wage-y.coins+y.wage)
		put("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %d | %s |",d,pair(x.wood,y.wood),pair(x.press,y.press),pair(x.fish,y.fish),pair(x.farm,y.farm),pair(x.island,y.island),pair(x.coins,y.coins),pair(x.wage,y.wage),if diff>0 then "+"..diff else tostring(diff),pair(x.cash,y.C),pair(x.hp,y.hp),math.max(0,x.demand-x.grown),pair(y.food,3*y.ppl))
	end
end

put("")
put("## Ночи по дням")
put("")
put("В %s действует учебная ночь 3 без урона и пять строк на дни 5–9. %s задаёт прочность и огонь с учётом числа живых игроков на закате. В sim.js число целей неизменно, у дуэта HP ×1,35 и огонь судов ×1,15. Базовый рост HP плана 6%% за день относительно дня 5, для боссов только множитель состава. Обычная ночь длится %d с, план даёт боссам 300 с.",s("WaveDirector",69),link(S.."RaidRules.lua",12),clock.night)
put("")
put("А — абордажники, К — катера и корабли, HP А — сумма здоровья абордажников. В столбце «Катера HP» слева сумма HP корпусов и боевого экипажа, справа плановая сумма HP корпусов. Механик и ремонт не входят. Для победы достаточно вывести из строя корпус или экипаж. Сравнение длительности и урона до и после отключения высадки приведено в [таблице осад](night-raids.md).")
put("")
put("В таблице учтены штатные модели L1–L3. В отсутствие модели выходит прежний патруль. Огонь — верхняя оценка урона по плоту за секунду, если все очереди турели направлены в настил. На L2 и L3 добавлен стрелок с интервалом %g с. Каждое попадание снимает %g с ростом %.0f%% за ночь. В бою часть огня уходит в игроков, при потере видимости наведение сбрасывается. Историческое сравнение волн с высадкой за минуту открытого боя воспроизводит `tests/combat_balance.luau`.",period,shot,100*raidStep)
put("")
put("Контакт в игре теперь нулевой. В отключённом режиме при непрерывных ударах по игроку %s и %s дают %d / %g с. В плане взята базовая ставка 9,2 × dmK до доли контакта 0,38 и защиты 0,8. Удары по незащищённой палубе в игре 2 / 2,5 с, в плане 0,7/с при выведенном из боя герое. Оба канала в таблице до потерь, без помощи после поражения и отвлечения флотом.",s("SwimmingPirate",28),link(S.."BoarderBrain.lua",157),attack,swing)
put("")
put("Тяжелее или легче — по двум каналам урона за секунду. Разницу до 1%% считаем несущественной. Если направления расходятся, указано «смешано». Это сравнение силы атаки, без расчёта вероятности выживания. Даже высокий HP абордажника не спасает от одного точного броска остроги. Плановые победы приведены отдельно. Дроп — потолок монет за всех убитых, без случайных ящиков. В игре по %d за абордажника и по %d за стрелка, в плане 3 за абордажника и pay × (1 + день/15) за обычное судно, фиксированный pay за босса.",constant(swimmer,"PIRATE_DROP")*coin,l0.drop*coin)
local function pressure(x,y,d)
	if data.nights[d].convoy then return "нет конвоя "..data.nights[d].convoy end
	if x.p+x.boats==0 and y.p+y.boats==0 then return "тихо" end
	local a,b = x.contact-y.contact, x.raftDps-y.raftDps
	if math.abs(a)<=y.contact*.01 then a=0 end
	if math.abs(b)<=y.raftDps*.01 then b=0 end
	if a*b<0 then return "смешано" end
	if a+b==0 then return "равно" end
	return if a+b>0 then "тяжелее" else "легче"
end
for i, name in names do
	put("")
	put("### Ночи · %s",name)
	put("")
	put("| День | А | К | HP А | Катера HP | Контакт | Огонь | Дроп | Атака | Победы плана |")
	put("|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|")
	for d, x in actual[i].days do
		local y = plan.days[i][d]
		local drop = y.p*3
		for kind, count in data.nights[d].b do
			local pay = data.boats[kind].pay
			drop+=count*pay*(if pay<100 then 1+d/15 else 1)
		end
		put("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |",d,pair(x.p,y.p),pair(x.boats,y.boats),
			pair(x.boardHP,y.boardHP),pair(x.crewHP,y.hull),rate(x.contact,y.contact),rate(x.raftDps,y.raftDps),
			pair(x.drop,drop),pressure(x,y,d),if y.win then y.win.."%" else "—")
	end
end

put("")
put("## Ребёрты")
put("")
put("Крушение в день N включает ночи по N−1. Шторм 0, игрок на плоту с первого дня. Справа отдельно показан первый зачётный забег. До третьего дня выплата нулевая.")
put("")
put("| Конец | Ночи | Капитаны | План | Игра | Впервые |")
put("|---|---:|---:|---:|---:|---:|")
do
	local D = require("../src/ReplicatedStorage/RebirthDefs")
	local L = require("../src/ServerScriptService/RebirthLedger")(D)
	local run = L.new("balance")
	local member = L.member(run,"solo")
	local expected = {[5]=1,[10]=5,[15]=20,[20]=30,[30]=70,[31]=93}
	for day=2,31 do
		L.dawn(run,day-1,{solo=true})
		if expected[day] then
			local p = D.result(member,0,false)
			assert(p.total == expected[day])
			put("| %s | %d | %d | %d | %d | %d |",day==31 and "Финал" or tostring(day),
				p.nights,p.bosses,expected[day],p.total,D.result(member,0,true).total)
		end
	end
end
put("")
put("У WaveDirector есть бои в ночи 3 и 5–9. После девятой ночи нет плановых осад и капитанов. За ночи 10, 20 и 30 начисляются 5, 10 и 20 за выживание. Поэтому сумма совпадает с планом, а получить её легче. После ночи 30 таблица не растёт.")
put("")
put("Шторм 1 / 3 / 5 даёт множители HP и урона 1,15 / 1,45 / 1,75 с дня 4. При максимумах урона и корпуса делим HP противника на 1,20, нагрузку на плот на 1,30. В combat_balance урон по игрокам учитывается отдельно и от усиления плота не уменьшается.")
put("")
do
	local rules = require("../src/ServerScriptService/WorkerRules")
	local rig = load(fs.readFile(R.."OilRigDefs.lua"))
	local field = load(fs.readFile(R.."FarmDefs.lua"))
	local map = load(fs.readFile(R.."MapDefs.lua"))
	local beacon = map.SOURCES_BY_SIZE.medium * map.INCOME_PER_SOURCE * 24
	local cans = rig.WORK_SECONDS / rig.DRILL_TIME
	local solo, duo, four = actual[1], actual[2], simulate(4)
	local start, every = constant(boat,"SPAWN_FIRST_DAY"), constant(boat,"SPAWN_EVERY_DAYS")
	local patrolDay, chance = constant(boat,"PATROL_FROM_DAY"),constant(boat,"PATROL_CHANCE")
	local dist, encounters = {[0] = 1},0
	local function encounter(mechanic)
		local nextDist = {}
		local function add(k,p) nextDist[k] = (nextDist[k] or 0) + p end
		for k,p in dist do
			add(k,p*.5)
			if k%100 + math.floor(k/100) < rules.limit then
				add(k+100,p*.5*mechanic)
				add(k+1,p*.5*(1-mechanic))
			else add(k,p*.5) end
		end
		encounters += 1
		dist = nextDist
	end
	put("## Освобождённые рабочие")
	put("")
	put("На весь плот один дневной катер раз в %d дня с дня %d, с дня %d шанс механика %.0f%%. В ночи 8 и 9 ещё один и два L3. После девятой ночи в WAVES нет строк. Без конвоя, пропусков и резервных катеров. Для открытого задания конвоя попытка ежедневная, только грузчик.",every,start,patrolDay,chance*100)
	put("")
	put("Сценарий, не статистика. В половине встреч спасаем рабочего, освобождает строитель. Распределение двух профессий считаем с лимитом %d. К началу 5-го дня есть островная ферма, с 10-го вышка с одной полной сменой, с 20-го горит общий маяк. На вышку первыми идут механики, на ферму и маяк грузчики. Считаем полные сутки по составу на рассвете. В базе доход симуляции плота и этих построек, без затрат, дропа и разовой компенсации. За маяк база каждому, бонус один раз. В последней тройке прирост монет за сутки и доля от базы для 1 / 2 / 4 игроков.",rules.limit)
	put("")
	put("| День | Встреч за день | Спасений в день в среднем с начала | Рабочих утром | +мл/сут | Соло | Дуэт | Четверо |")
	put("|---:|---:|---:|---:|---:|---:|---:|---:|")
	for d=1,30 do
		local count = d>=start and (d-start)%every==0 and 1 or 0
		local wave = waveFor(d)
		local nightCount = 0
		for _,level in wave and wave.levels or {} do if level==3 then nightCount+=1 end end
		if d==5 or d==10 or d==20 or d==30 then
			local money, oil, members = 0,0,0
			for k,prob in dist do
				local m,l = math.floor(k/100),k%100
				members += prob*(m+l)
				local function staff(kind,base,ml)
					local jobs = {}
					for _=1,rules.places do
						if m+l==0 then break end
						local mech = m>0 and (kind=="rig" or l==0)
						if mech then m-=1 else l-=1 end
						table.insert(jobs,{worker={trade=mech and "mechanic" or "loader"}})
					end
					local c,o = rules.bonus({kind=kind,jobs=jobs})
					money += prob*base*c/100
					oil += prob*ml*o/100
				end
				if d>=10 then staff("rig",cans*rig.COINS_PER_CAN,cans*(rig.ML_MIN+rig.ML_MAX)/2) end
				staff("farm",field.DAILY_PIRATES,0)
				if d>=20 then staff("light",beacon,0) end
			end
			local function bonusFor(run,n)
				local base = run.days[d].coins+field.DAILY_PIRATES+(d>=10 and cans*rig.COINS_PER_CAN or 0)+(d>=20 and beacon*n or 0)
				local percent = 100*money/base
				assert(percent<=15, ("день %d, %d игроков, %.2f%%"):format(d,n,percent))
				return ("+%.1f (%.1f%%)"):format(money,percent)
			end
			put("| %d | %d | %.2f | %.2f | %.1f | %s | %s | %s |",d,count+nightCount,(encounters+count+nightCount)*.5/d,members,oil,bonusFor(solo,1),bonusFor(duo,2),bonusFor(four,4))
		end
		if count>0 then encounter(d>=patrolDay and chance or 0) end
		for _=1,nightCount do encounter(1) end
	end
	put("")
end
do
	local loot = require("../src/ServerScriptService/HouseLoot")
	local places = require("../src/ServerScriptService/HouseLootPlaces")
	local groups = {}
	for name, slots in places do
		local budget, gross = loot.budget(name,10,1)
		local group = (budget/gross>.07 and "Б" or "А")..#slots
		groups[group] = groups[group] or {}
		table.insert(groups[group],name)
	end
	local order = {}
	for group, names in groups do table.sort(names) table.insert(order,group) end
	table.sort(order)
	put("## Обыск домов и тайников")
	put("")
	put("Один полный обход свежего острова в сутки на весь плот. В таблице ожидаемые монеты + стоимость материалов до округления выдачи. Группа А получает 6% вала, Б — 7,5%. Цифра обозначает число мест. Для четырёх игроков вал оценён как соло плюс три разницы между дуэтом и соло. День 1 приведён для ручного спавна с минимумом 3. После дня 30 бюджет заморожен.")
	put("")
	put("| Группа | Острова |")
	put("|---|---|")
	for _, group in order do put("| %s | %s |",group,table.concat(groups[group],", ")) end
	put("| — | Crater_Island и Sandy_Shoal_Island сохраняют свои сундуки. Добавка 0 + 0 каждый день. |")
	put("")
	put("Условная стоимость для сравнения с валом в монетах за штуку — Nail 1, Plastic, Plank и Iron_Ore по 3, Rope 6, Iron_Ingot 9. Это оценка, продать по этим ценам нельзя. Еда, вода, инструменты, семена и боеприпасы в монеты не переводятся. Таблица предполагает место в резерве. Без подходящего оружия вместо патронов даётся один гвоздь. Тест проверяет границы 5–10% в обоих случаях со второго дня. Существующие сундуки, зачистка и прочие награды исключены. При нескольких свежих островах за сутки прибавки складываются, повторный обход даёт ноль.")
	for _, players in {1,2,4} do
		put("")
		put("### Игроков на плоту — %d",players)
		put("")
		put("| День | Вал | "..table.concat(order," | ").." |")
		put("|---:|---:|"..string.rep("---:|",#order))
		for d=1,30 do
			local _, gross = loot.budget("Island_1",d,players)
			if actual[players] then assert(math.round(actual[players].days[d].coins)==gross,"Проверьте вал в HouseLoot за день "..d) end
			local row = {d,gross}
			for _, group in order do
				local name = groups[group][1]
				local slots = #places[name]
				local budget = loot.budget(name,d,players)
				local _, amount = loot.roll(places[name][1][2],name,d,players,slots,function() return .25 end)
				local coins = .08*slots*amount
				table.insert(row,("%.2f+%.2f"):format(coins,budget-coins))
			end
			put("| "..table.concat(row," | ").." |")
		end
	end
	put("")
end
do
	local chain = require("../src/ServerScriptService/BusinessChain")
	put("## Островные промыслы")
	put("")
	put("Проверка верхней границы, монеты за сутки на плот. База из расчёта выше, четверо по той же формуле (пресс 150 с). После — весь дневной бюджет скупщика, даже если на стройку ещё не хватило бы денег. Учитываем полные склады прошлых дней и любые улучшения. Это потолок сценария без ребёртов, а не прогноз покупок.")
	put("")
	put("| День | Мест | Скупщик | Соло до / после / план | Дуэт | Четверо |")
	put("|---:|---:|---:|---:|---:|---:|")
	local runs = {[1]=actual[1],[2]=actual[2],[4]=simulate(4)}
	for _,d in {5,10,15,20,25,30} do
		local budget = d<chain.defs.plank.from and 0 or chain.budget(d)
		local line = ("| %d | %d | %d |"):format(d,chain.limit(d),budget)
		for _,n in {1,2,4} do
			local before,target = runs[n].days[d],plan.days[n][d]
			local after = before.coins+budget
			assert(after<=target.coins and after-before.wage<=target.coins-target.wage, ("Бюджет дня %d, состав %d, %.1f / %.1f"):format(d,n,after,target.coins-target.wage+before.wage))
			line ..= (" %d / %d / %d |"):format(math.round(before.coins),math.round(after),math.round(target.coins))
		end
		put(line)
	end
	put("")
	put("Выпуск по data.json для полной смены. Скупщик берёт 85%, мастер один даёт 8 ящиков, с помощником 9, втроём 10. Уровень меняет стоимость новой партии. Зарплата жителя по SurvivorDefs за 24 часа, у спасённых с катеров оклада нет. Оплата после погрузки, остаток хранится в ящиках. В таблице ниже полный штат без оклада и без ограничения спроса.")
	put("")
	put("| Промысел | День | Цена | Выпуск | У скупщика | Окупаемость, суток |")
	put("|---|---:|---:|---:|---:|---:|")
	for _,id in chain.order do
		local def = chain.defs[id]
		local boxes,price = chain.rate({id=id,level=0},{Work={},Intake={},Dispatch={}},levels)
		local net = boxes*price/1000
		put("| %s | %d | %d | %d | %.1f | %.1f |",def.name,def.from,def.cost,def.day,net,def.cost/net)
	end
	put("")
end
put("## Как повторить и что проверить")
put("")
put("Из корня — `./bin/lune.exe run tests/balance_30_days.luau`. Нужен локальный Node без пакетов. Скрипт берёт [data.json](../gamedesign/plan30/data.json), выполняет расчётную часть [sim.js](../gamedesign/plan30/sim.js) в памяти с исходными семенами и сверяет 30 дней соло и победы и потери в 6 точках дуэта с [sim.json](../gamedesign/plan30/sim.json). Перезаписывает только этот отчёт. При переносе строк в исходниках проверить ссылки вручную.")
put("")
put("- Сутки %d + %d с, без сна, классов, доната и смерти. Один плот, новый бюджет, 9 плит. Дуэт передаёт добычу капитану. Излишки выгружаются, лимиты рюкзака и склада не моделируются. Ожидаемые доли ресурсов переносятся между днями. Подбор %.0f%%, в дуэте ×1,4, после дней 10 и 20 каждый раз ×0,75. Плюс 2 п.п. за сеть как ориентир из плана, не более %d предметов за одну разгрузку в сутки. Суммарно не более 95%%.",clock.day,clock.night,100*plan.profile.hook,capacity)
put("- С дня 2 рубим по 2 дерева в соло и 3 в дуэте ежедневно по %s, берём среднюю добычу. Покупаем молоток, кружку, очиститель, по грядке и остроге на игрока, один топор. Камни, семена и слиток для сеткомёта считаем найденными. По урожаю на игрока в сутки со следующего дня. Не моделируем жажду, износ инструментов, физику ловли, ремонт и потери. Остальной рацион добывается отдельно.",s("StoneAxe",68))
put("- На ручной пресс отводим 60 с в соло и 90 с в дуэте, оставляем по 50 единиц листвы и пластика. Сети и доски по целям sim.js, усиление с дня 14 при запасе более 160 брёвен. Рыбак с вечера дня %d, полные продажи со следующего дня, на анимации и перенос заложено 18 с на попытку. С дня 9 берём сюжетную ферму, сеткомёт и корыто, затем по одной овце в день до трёх. Капитан забирает целые монеты ежедневно. Сценарий предполагает доступные модели, воду, пастбище и свободное место.",first)
put("- Нет дохода от рекламы, квестов кроме быстрой зачистки, случайного лута, других островных предприятий и ночных убийств в бюджете игры. Отдельно показан возможный дроп. Плановый кошелёк сохранён из симулятора целиком. Разница отражает также выбранный маршрут и отсутствующие системы. Нельзя считать её чистым эффектом коэффициентов.")
put("- В Studio на свежем плоту с 1 и 2 игроками замерить SoldFish и баланс за полные сутки после назначения рыбака. Сверить цену сюжетной фермы, стартовый Level, StoredCoins и зарплату с 3 овцами. В ночи 3, 5, 6, 8, 9 и 10 записать тип судна, число постов, MaxHealth и потери HP плота.")
assert(#gaps==12 and #plan.days[2]==30)
fs.writeFile("docs/balance-gap.md", table.concat(lines,"\n").."\n")
print("OK docs/balance-gap.md", #lines, "строк")
