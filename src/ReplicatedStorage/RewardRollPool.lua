--[[ RewardRollPool — призы рулетки после волны (общие для клиента и сервера).

     ⚠️ ПОБЕДИТЕЛЯ ВЫБИРАЕТ СЕРВЕР (аудит 2026-11-22, п.2).
     Раньше рулетку крутил клиент и сам называл серверу выигрыш (RewardClaim),
     а сервер верил: пушки и пулемёты выдавались по любому запросу, сколько угодно
     раз. Теперь RewardCrate при доставке ящика зовёт _G.RollRewardCrate — он
     роллит здесь же, запоминает выигрыш и шлёт его клиенту вместе с номером ночи.
     Клиент только проигрывает анимацию и приземляется на присланный приз; таблица
     шансов одна на обе стороны, чтобы показанный % совпадал с настоящим.

     `stars`   — рейтинг под призом (0..5, шаг .5 — полузвезда).
     `chance`  — БАЗОВЫЙ вес выпадения; показывается в % и по нему же ролл.
     `antiAir` — ПВО (Deffender).
     БАЛАНС по дням:
       • НОЧЬ 1: РОВНО 50/50 — Пушка или Пулемёт, больше ничего.
       • НОЧЬ 2+: полный рандом по базовым шансам (в сумме 100).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UpgradeConfig = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))

local Pool = {}

Pool.ITEMS = {
	{ name = "Cannon",           label = "Пушка",               img = "rbxassetid://118236242385241", stars = 0.5, chance = 38 },
	{ name = "Deffender",        label = "ПВО",                 img = "rbxassetid://86928740553428",  stars = 0.5, chance = 24, antiAir = true },
	{ name = "Pulemet_lvl_1",    label = "Пулемёт",             img = "rbxassetid://106277044945645", stars = 1.5, chance = 14 },
	{ name = "MagmaCannon",      label = "Магма-пушка",         img = "rbxassetid://97658619335375",  stars = 0.5, chance = 12 },
	{ name = "Big_Magma_Cannon", label = "Большая магма-пушка", img = "rbxassetid://90669361199026",  stars = 2,   chance = 7 },
	-- ЭПИЧЕСКИЙ: самый редкий в пуле, урон вдвое выше обычного пулемёта (см. TurretSystem)
	{ name = "Pulemet_lvl_2",    label = "Пулемёт II",          img = "rbxassetid://79105833790080",  stars = 3,   chance = 5 },
}

-- Веса прежних шести призов сохраняются. Дополнительные участвуют только после разблокировки.
for _, id in UpgradeConfig.Guns.order do
	local d = UpgradeConfig.Guns.byId[id]
	if d.extra and not d.receiptOnly then
		table.insert(Pool.ITEMS, {name=id,label=d.title,img=d.icon,stars=d.stars,chance=d.robux and 5 or 9})
	end
end

-- что может выпасть в ПЕРВУЮ ночь (поровну между этими)
Pool.FIRST_NIGHT = { Cannon = true, Pulemet_lvl_1 = true }

function Pool.byName(name)
	for _, it in ipairs(Pool.ITEMS) do
		if it.name == name then return it end
	end
	return nil
end

-- Пул ночи для игрока: заблокированные пушки (не куплены в лобби) не попадают.
function Pool.build(player, night)
	local n = tonumber(night)
	local firstDay
	if n then
		firstDay = n <= 1
	else
		local dayCount = ReplicatedStorage:FindFirstChild("DayCount")
		firstDay = dayCount and dayCount.Value <= 1
	end
	local pool = {}
	if UpgradeConfig.Guns.defense.enabled and n and n<=5 then firstDay=true end
	if not firstDay and UpgradeConfig.Guns.defense.enabled then
		return {
			{name="Part",label="Деталь орудия",img="rbxassetid://86928740553428",stars=1,chance=77},
			{name="Plan",label="Чертёж или деталь",img="rbxassetid://118236242385241",stars=2,chance=21},
			{name="Cannon",label="Бульдог",img=UpgradeConfig.Guns.icons.Cannon,stars=.5,chance=1},
			{name="Pulemet_lvl_1",label="Трещотка",img=UpgradeConfig.Guns.icons.Pulemet_lvl_1,stars=1.5,chance=1},
		}
	end
	if not firstDay then
		for _, it in ipairs(Pool.ITEMS) do
			if UpgradeConfig.isUnlocked(player, it.name) then pool[#pool + 1] = it end
		end
		return pool
	end
	for _, it in ipairs(Pool.ITEMS) do
		if Pool.FIRST_NIGHT[it.name] and UpgradeConfig.isUnlocked(player, it.name) then
			local entry = {}
			for k, v in pairs(it) do entry[k] = v end
			entry.chance = 50
			pool[#pool + 1] = entry
		end
	end
	return pool
end

-- Взвешенный выбор победителя (серверная сторона).
function Pool.pick(pool, rng)
	rng = rng or Random.new()
	local total = 0
	for _, it in ipairs(pool) do total += (it.chance or 0) end
	if #pool == 0 then return nil end
	if total <= 0 then return pool[rng:NextInteger(1, #pool)] end
	local r = rng:NextNumber() * total
	local acc = 0
	for _, it in ipairs(pool) do
		acc += (it.chance or 0)
		if r <= acc then return it end
	end
	return pool[#pool]
end

return Pool
