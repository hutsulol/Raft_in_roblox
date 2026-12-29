--[[
	НАГРАДЫ КВЕСТОВ: чего игроку не хватает на следующий шаг и какую часть этого
	шага оплатит задание. Чистый модуль: ни Instance, ни часов, ни DataStore, —
	всё приходит в ctx, поэтому правило целиком проверяется в tests/quest_rewards.

	Как считается награда:
	  1. steps(ctx) — что сейчас улучшать, по порядку пользы для этого дня;
	  2. берём первый шаг, на который ещё не хватает и который не обещан другим
	     заданием;
	  3. платим долю его цены (25–60 %).
	QuestState считает её ПРИ ВЫДАЧЕ и кладёт в запись квеста: сколько обещали на
	карточке, столько и заплатим, даже если день успел смениться.

	⚠️ МОНЕТЫ — ТОЛЬКО КАПИТАНУ И ТОЛЬКО С COINS_FROM ДНЯ.
	Баланс монет общий на аккаунт. Иначе их можно было бы добывать новыми играми
	(первый день сто раз подряд) или прыжками гостем по чужим плотам. Гость
	получает материалы на тот же плот.

	ctx = { day, owner, stage, levels = {имя постройки = уровень},
	        has = {Hammer = true, …}, stock = {Log = n}, coins, taken = {ключ = true} }
]]
local Rewards = {}

Rewards.COINS_FROM = 4
Rewards.SHARE = 0.35       -- обычная доля следующего шага
Rewards.SMALL_SHARE = 0.6  -- мелочь первых дней: доля больше, иначе выходит одно бревно
Rewards.GUEST = 0.6        -- гостю на чужом плоту
Rewards.MAX_COUNT = 99
Rewards.MAX_COINS = 1000

-- Те же цены, что в InventoryCrafting, BuildingSystem и MerchantStory (сверяет тест).
Rewards.COSTS = {
	Hammer  = { Log = 4 },
	Tiles   = { Log = 4, Plastic = 4 },            -- две клетки, верёвка из листвы — сама
	Garden  = { Log = 4, Compost = 3 },
	Water   = { Plastic = 6 },                     -- кружка 2 + очиститель 4
	Harpoon = { Log = 4, Plastic = 2, Rope = 1 },
	Bed     = { Log = 5, Leaves = 3 },
	Box     = { Log = 6 },
	Farm    = { Log = 48, Compost = 24, Leaves = 12 },
}
Rewards.UPGRADES = { [0] = 400, [1] = 700, [2] = 1600 }   -- BuildingLevels.Costs
Rewards.BUILDINGS = {
	{ "Raft_fishing_spot", "на улучшение рыбацкого места" },
	{ "Raft_farmer_hut",   "на улучшение домика фермера" },
	{ "IslandHall",        "на улучшение таверны" },
}
-- С какого по какой день вещь вообще кому-то нужна в награду. После пятого дня
-- «три бревна на лежанку» — насмешка, даже если лежанки до сих пор нет.
local SMALL = {
	{ "Hammer",  "на молоток",             1 },
	{ "Tiles",   "на новые клетки плота",  1 },
	{ "Garden",  "на грядку",              1 },
	{ "Water",   "на очиститель воды",     1 },
	{ "Harpoon", "на острогу",             2 },
	{ "Bed",     "на лежанку",             1 },
	{ "Box",     "на ящик для вещей",      2 },
}
local SMALL_LAST_DAY = 5
local FARM_STAGES = { fishing = true, fisher_wait = true, fisher = true, farm = true }

function Rewards.coinCap(day) return 130 + 14 * day end
-- Сколько клеток пола оплачивает «строительный» набор: плот растёт с днями.
function Rewards.tilePack(day) return 2 + day // 5 end
function Rewards.residentPrice(day) return day < 10 and 450 or day < 25 and 1000 or 2200 end

-- Ближайшее улучшение, на которое ещё копить. То, на что денег уже хватает,
-- пропускаем и вычитаем: следующая награда должна вести дальше.
function Rewards.upgrade(ctx)
	local wallet, list = ctx.coins or 0, {}
	for order, b in ipairs(Rewards.BUILDINGS) do
		local level = ctx.levels and ctx.levels[b[1]]
		while level and Rewards.UPGRADES[level] do
			table.insert(list, { building = b[1], why = b[2], level = level, coins = Rewards.UPGRADES[level], order = order })
			level += 1
		end
	end
	table.sort(list, function(a, b)
		if a.coins ~= b.coins then return a.coins < b.coins end
		return a.order < b.order
	end)
	local ready
	for _, step in ipairs(list) do
		if wallet < step.coins then return step, ready, wallet end
		ready = ready or step
		wallet -= step.coins
	end
	return nil, ready, wallet
end

local function coinStep(ctx)
	if not ctx.owner or ctx.day < Rewards.COINS_FROM then return nil end
	local step = Rewards.upgrade(ctx)
	if step then
		return { key = step.building .. step.level, why = step.why, coins = step.coins }
	end
	-- Построек ещё нет — копить на них рано, пусть будут материалы.
	if not next(ctx.levels or {}) then return nil end
	return { key = "Resident", why = "на нового жителя", coins = Rewards.residentPrice(ctx.day) }
end

-- Шаги по порядку. prefer = "coins" — у ежедневного дела сначала улучшения: без
-- этого два потока наград платили бы за одно и то же.
function Rewards.steps(ctx, prefer)
	local steps = {}
	local coins = coinStep(ctx)
	if coins and prefer == "coins" then table.insert(steps, coins) end
	if ctx.day <= SMALL_LAST_DAY then
		for _, s in ipairs(SMALL) do
			local owned = ctx.has and ctx.has[s[1]]
			if ctx.day >= s[3] and not owned then
				table.insert(steps, { key = s[1], why = s[2], cost = Rewards.COSTS[s[1]], small = true })
			end
		end
	end
	if FARM_STAGES[ctx.stage or ""] then
		table.insert(steps, { key = "Farm", why = "на ферму торговца", cost = Rewards.COSTS.Farm })
	end
	if coins and prefer ~= "coins" then table.insert(steps, coins) end
	-- Плот расширяют всегда: последний шаг не кончается.
	local n = Rewards.tilePack(ctx.day)
	table.insert(steps, { key = "Deck", why = "на новые клетки плота", cost = { Log = 4 * n, Plastic = 4 * n }, endless = true })
	return steps
end

local function missing(step, stock)
	if step.endless then return true end
	for name, need in pairs(step.cost) do
		if (stock and stock[name] or 0) < need then return true end
	end
	return false
end

--[[ Посчитать награду. def — запись каталога:
       skip  = {ключ = true}  — шаги, которые этот же квест и просит сделать;
       share = число          — доля, если задание крупнее обычного;
       only  = "Deck"         — платить именно за этот шаг;
       extra = {{"Beet", 2}}  — без чего следующий квест невыполним. ]]
function Rewards.predict(def, ctx)
	local step
	for _, s in ipairs(Rewards.steps(ctx, def.prefer)) do
		if (not def.only or def.only == s.key) and not (def.skip and def.skip[s.key]) and not (ctx.taken and ctx.taken[s.key] and not s.endless)
			and (s.coins or missing(s, ctx.stock)) then
			step = s
			break
		end
	end
	local out = { key = step.key, why = step.why, items = {}, coins = 0 }
	for _, e in ipairs(def.extra or {}) do table.insert(out.items, { name = e[1], count = e[2] }) end
	if step.coins then
		local share = math.clamp(def.share or Rewards.SHARE, 0.25, 0.6)
		-- Не урезаем до «сколько осталось»: за большое задание приходило бы 20 монет
		-- только потому, что игрок почти накопил сам. Лишнее уйдёт в следующий шаг.
		out.coins = math.round(math.min(step.coins * share, Rewards.coinCap(ctx.day)) / 5) * 5
		return out
	end
	local share = if step.small then math.max(def.share or 0, Rewards.SMALL_SHARE)
		else math.clamp(def.share or Rewards.SHARE, 0.25, 0.6)
	if not ctx.owner and not step.small then share *= Rewards.GUEST end
	-- Не больше двух видов: сначала то, чего не хватает сильнее. На карточке
	-- трёх иконок уже не прочесть, а рюкзак в начале маленький.
	local kinds = {}
	for name, need in pairs(step.cost) do
		local lack = math.max(0, need - (ctx.stock and ctx.stock[name] or 0)) / need
		table.insert(kinds, { name = name, need = need, lack = lack })
	end
	table.sort(kinds, function(a, b)
		if a.lack ~= b.lack then return a.lack > b.lack end
		if a.need ~= b.need then return a.need > b.need end
		return a.name < b.name
	end)
	for i = 1, math.min(#kinds, def.extra and 1 or 2) do
		table.insert(out.items, { name = kinds[i].name, count = math.max(1, math.ceil(kinds[i].need * share - 1e-6)) })
	end
	return out
end

--[[ НАХОДКА: к точной награде каждое дело добавляет одну случайную вещь. Шансы
     игрок видит заранее, а что выпало, решается при выдаче задания и лежит в
     сейве: перезаход бросок не меняет, клиент до награды его не знает.
     Монеты — по тому же правилу, что выше: капитану и с COINS_FROM дня.
     ⚠️ Оружия здесь нет, пока его нет в игре: обещать нечего. ]]
Rewards.FINDS_ENABLED = true
function Rewards.findTable(day, coins)
	coins = coins and day >= Rewards.COINS_FROM
	local few, many = 10 + 5 * (day // 5), 50 + 5 * (day // 2)   -- кратно пяти: всегда «монет»
	return {
		{ tier = "common", chance = 60, art = "rope", name = "Rope", count = 1 + day // 10, label = "Верёвка" },
		coins and { tier = "good", chance = 25, art = "coin", coins = few, label = few .. " монет" }
			or { tier = "good", chance = 25, art = "plastic", name = "Plastic", count = 3, label = "Пластик" },
		{ tier = "rare", chance = 12, art = "crate", name = "Plank", count = 6 + day // 5, label = "Доски" },
		coins and { tier = "gold", chance = 3, art = "chest", coins = many, label = many .. " монет" }
			or { tier = "gold", chance = 3, art = "chest", name = "Plank", count = 15, label = "Склад досок" },
	}
end
-- roll — целое 1…100
function Rewards.makeFind(ctx, roll)
	if not Rewards.FINDS_ENABLED then return nil end
	return { day = ctx.day, coins = ctx.owner == true, roll = roll }
end
function Rewards.openFind(find)
	local left = find.roll
	for _, row in ipairs(Rewards.findTable(find.day, find.coins)) do
		if left <= row.chance then return row end
		left -= row.chance
	end
end

-- Старая награда каталога (одна строка) в том же виде, что и новая.
function Rewards.fromLegacy(rw)
	if not (rw and rw.name) then return nil end
	return { items = { { name = rw.name, count = rw.count or 1 } }, coins = 0 }
end

-- Провал условия (QuestRewardHalf_<id>): половина от обещанного.
function Rewards.half(bundle)
	local out = { key = bundle.key, why = bundle.why, items = {}, paidCoins = bundle.paidCoins, find = bundle.find,   -- находку не режем
		coins = bundle.coins // 2, originalCoins = bundle.coins }
	for i, it in ipairs(bundle.items) do
		out.items[i] = { name = it.name, paid = it.paid, originalCount = it.count,
			count = math.max(1, it.count // 2) }
	end
	return out
end

Rewards.ICONS = {
	Log = "rbxassetid://116178347748793", Leaves = "rbxassetid://96691360298069",
	Compost = "rbxassetid://78760258555926", Plastic = "rbxassetid://132919988751848",
	Stone = "rbxassetid://96450657403376", Beet = "rbxassetid://80108091374305",
	Rope = "rbxassetid://78492721752628", Plank = "rbxassetid://118108820731466",
	Coins = "rbxassetid://93617165412571",
}
-- Для клиента: готовый список того, что нарисовать. Переводит имена вызывающий.
function Rewards.view(bundle, translate)
	local parts = {}
	for _, it in ipairs(bundle.items) do
		table.insert(parts, { name = it.name, label = translate and translate(it.name) or it.name,
			count = it.count, originalCount = it.originalCount, icon = Rewards.ICONS[it.name] or "" })
	end
	if bundle.coins > 0 then
		table.insert(parts, { name = "Coins", label = "Монеты", count = bundle.coins,
			originalCount = bundle.originalCoins, icon = Rewards.ICONS.Coins })
	end
	local finds
	if bundle.find and not bundle.find.paid then
		finds = {}   -- только шансы: что выпало, клиент узнает вместе с наградой
		for i, row in ipairs(Rewards.findTable(bundle.find.day, bundle.find.coins)) do
			finds[i] = { tier = row.tier, chance = row.chance, art = row.art, label = row.label, count = row.count,
				icon = Rewards.ICONS[row.name or "Coins"] }
		end
	end
	return { parts = parts, why = bundle.why, finds = finds }
end

local function whole(n, limit)
	n = tonumber(n)
	if not n or n ~= n or n < 1 or n > limit then return nil end
	return math.floor(n)
end

-- Запись из сейва. Битую часть выбрасываем, лишнего не доплачиваем.
function Rewards.clean(raw)
	if type(raw) ~= "table" or type(raw.items) ~= "table" then return nil end
	local out = { items = {}, coins = whole(raw.coins, Rewards.MAX_COINS) or 0,
		paidCoins = raw.paidCoins == true or nil,
		key = type(raw.key) == "string" and raw.key or nil,
		why = type(raw.why) == "string" and raw.why or nil }
	for _, it in ipairs(raw.items) do
		local count = type(it) == "table" and type(it.name) == "string" and whole(it.count, Rewards.MAX_COUNT)
		if count and #out.items < 4 then
			table.insert(out.items, { name = it.name, count = count, paid = it.paid == true or nil })
		end
	end
	local f = raw.find
	if type(f) == "table" and whole(f.day, 100000) and whole(f.roll, 100) then
		out.find = { day = whole(f.day, 100000), roll = whole(f.roll, 100), coins = f.coins == true, paid = f.paid == true or nil }
	end
	if #out.items == 0 and out.coins == 0 then return nil end
	return out
end

return Rewards
