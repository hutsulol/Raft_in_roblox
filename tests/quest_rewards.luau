-- Награды квестов: что предскажет QuestRewards в разные дни и не ломает ли это
-- экономику. Доходы игры и плана берём из docs/balance-gap.md, цены — из кода.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local R = require("../src/ServerScriptService/Quests/QuestRewards")
local g = {}
luau.load(fs.readFile("src/ServerScriptService/Quests/QuestCatalog.server.lua"), { environment = { _G = g } })()
local catalog = g.QuestCatalog
local show = table.find(require("@lune/process").args, "table") ~= nil

local function text(b)
	local t = {}
	for _, it in ipairs(b.items) do table.insert(t, it.name .. " " .. it.count) end
	if b.coins > 0 then table.insert(t, b.coins .. " монет") end
	return table.concat(t, ", ") .. " " .. b.why
end
local function pay(id, ctx) return R.predict(assert(catalog.get(id), id), ctx) end
local function ctx(day, extra)
	local c = { day = day, owner = true, stock = {}, has = {}, levels = {}, coins = 0 }
	for k, v in pairs(extra or {}) do c[k] = v end
	return c
end

-- ── Цены шагов совпадают с игрой ──
do
	local craft = fs.readFile("src/ServerScriptService/InventoryCrafting.server.lua")
	local function recipe(name)
		local i = assert(craft:find('name = "' .. name .. '"', 1, true), name)
		local body = assert(craft:sub(i, i + 900):match("costs%s*=%s*(%b{})"), "нет цены " .. name)
		local t = {}
		for k, n in body:gmatch("([%w_]+)%s*=%s*(%d+)") do t[k] = tonumber(n) end
		return t
	end
	local function same(step, ...)
		local sum = {}
		for _, name in ipairs({ ... }) do
			for k, n in pairs(recipe(name)) do sum[k] = (sum[k] or 0) + n end
		end
		for k, n in pairs(R.COSTS[step]) do assert(sum[k] == n, step .. " " .. k) end
		for k in pairs(sum) do assert(R.COSTS[step][k], step .. " лишнее " .. k) end
	end
	same("Hammer", "Hammer"); same("Garden", "Garden"); same("Water", "Cup", "Destitalor")
	same("Harpoon", "Harpoon"); same("Bed", "Bed"); same("Box", "SmallContainer")
	local levels = require("../src/ReplicatedStorage/BuildingLevels")
	for i = 0, 2 do assert(levels.Costs[i] == R.UPGRADES[i]) end
	for _, b in ipairs(R.BUILDINGS) do
		assert(levels.KINDS[b[1]] and catalog.get("order_up_" .. b[1]), b[1])
	end
end

-- ── Дни 1, 3, 5, 10, 20, 30 ──
local early = { Hammer = true, Tiles = true, Garden = true }
local d1 = pay("onboarding_logs", ctx(1))
assert(d1.key == "Hammer" and d1.items[1].name == "Log" and d1.items[1].count == 4 and d1.coins == 0)
local raftGift = pay("onboarding_raft", ctx(1, { has = { Hammer = true } }))
assert(raftGift.items[1].name == "Beet" and raftGift.items[1].count == 2 and raftGift.key == "Garden",
	"без свёклы следующий квест невыполним")
assert(pay("plan_harpoon", ctx(3, { has = early })).key == "Water")
assert(pay("plan_harpoon", ctx(3, { has = early, stock = { Plastic = 6 } })).key == "Bed", "на очиститель уже хватает")
local d5 = pay("order_hook", ctx(5, { has = early, levels = { Raft_fishing_spot = 0 }, stage = "farm", coins = 100 }))
assert(d5.key == "Raft_fishing_spot0" and d5.coins == 140 and #d5.items == 0)
assert(pay("story_assign_fisher", ctx(5, { has = { Hammer = true, Tiles = true, Garden = true, Water = true, Harpoon = true,
	Bed = true, Box = true }, levels = { Raft_fishing_spot = 0 }, stage = "fisher" })).key == "Farm")
local all = { Raft_fishing_spot = 1, Raft_farmer_hut = 0, IslandHall = 0 }
local d10 = pay("order_press", ctx(10, { levels = all, stage = "done", coins = 80 }))
assert(d10.key == "Raft_farmer_hut0" and d10.coins == 140)
local d20 = pay("order_boat", ctx(20, { levels = { Raft_fishing_spot = 2, Raft_farmer_hut = 1, IslandHall = 1 }, stage = "done" }))
assert(d20.key == "Raft_farmer_hut1" and d20.coins == 350)
local d30 = pay("order_boat", ctx(30, { levels = { Raft_fishing_spot = 2, Raft_farmer_hut = 2, IslandHall = 3 }, stage = "done", coins = 1700 }))
assert(d30.key == "Raft_farmer_hut2" and d30.coins == 550, "на рыбака уже хватает — платим дальше")
assert(pay("order_hook", ctx(30, { levels = { Raft_fishing_spot = 3 }, stage = "done" })).key == "Resident")
assert(pay("order_up_IslandHall", ctx(20, { levels = all, stage = "done" })).coins == 0, "улучшение не оплачивает само себя")

-- ── Запреты ──
for day = 1, 3 do
	for id, def in pairs(catalog.all()) do
		assert(R.predict(def, ctx(day, { levels = all })).coins == 0, "монеты в первые дни: " .. id)
	end
end
for day = 1, 40 do
	for id, def in pairs(catalog.all()) do
		local b = R.predict(def, ctx(day, { owner = false, levels = all, stage = "done" }))
		assert(b.coins == 0 and #b.items > 0, "монеты гостю: " .. id)
		for _, owner in ipairs({ true, false }) do
			for _, stage in ipairs({ "intro", "farm", "done" }) do
				local r = R.predict(def, ctx(day, { owner = owner, levels = all, stage = stage }))
				assert(#r.items <= 2 and (#r.items > 0 or r.coins > 0) and type(r.why) == "string", id)
				for _, it in ipairs(r.items) do assert(it.count >= 1 and it.count <= 30, id .. " не влезет в стопку") end
				assert(r.coins <= R.MAX_COINS and R.clean(r) ~= nil)
			end
		end
	end
end
assert(pay("plan_hook_press", ctx(1, { taken = { Hammer = true } })).key == "Tiles", "два квеста платят за одно")

-- ── Половина и запись из сейва ──
local half = R.half({ items = { { name = "Log", count = 5 }, { name = "Rope", count = 1 } }, coins = 145, why = "x" })
assert(half.items[1].count == 2 and half.items[1].originalCount == 5 and half.items[2].count == 1 and half.coins == 72)
assert(not R.clean(nil) and not R.clean({ items = 5 }) and not R.clean({ items = {} }))
local fixed = R.clean({ items = { { name = "Log", count = 1e9 }, { name = 5, count = 1 }, { name = "Log", count = 0 / 0 },
	{ name = "Rope", count = 2.7, paid = true } }, coins = 1e9 })
assert(#fixed.items == 1 and fixed.items[1].count == 2 and fixed.items[1].paid and fixed.coins == 0)

-- ── Экономика на 30 дней ──
-- Прогон грубый и щедрый: каждый день закрыто дело плота, все сюжеты вовремя,
-- капитан покупает улучшение, как только хватает.
local gap = fs.readFile("docs/balance-gap.md")
local function income(title)
	local from = assert(gap:find("### " .. title, 1, true))
	local rows = {}
	for line in gap:sub(from):gmatch("[^\n]+") do
		local cells = {}
		for cell in line:gmatch("|([^|]+)") do table.insert(cells, (cell:gsub("%s", ""))) end
		local day = tonumber(cells[1])
		if day and #cells >= 12 then
			local gross, plan = cells[7]:match("(%d+)/(%d+)")
			local wage, planWage = cells[8]:match("(%d+)/(%d+)")
			rows[day] = { game = gross - wage, plan = plan - planWage }
			if day == 30 then break end
		end
	end
	assert(#rows == 30, title)
	return rows
end
local stories = { [6] = { "story_tavern_build" }, [9] = { "outpost_clear", "outpost_burn" }, [11] = { "plan_convoy" },
	[14] = { "plan_iron" }, [15] = { "plan_plantation" }, [18] = { "outpost_islands" } }
for _, who in ipairs({ "Соло", "Дуэт" }) do
	local rows = income(who)
	local levels, wallet, game, quest, plan, bought = {}, 0, 0, 0, 0, 0
	for day = 1, 30 do
		if day == 4 then levels.Raft_fishing_spot = 0 end
		if day == 6 then levels.Raft_farmer_hut = 0 end
		if day == 7 then levels.IslandHall = 0 end
		game += rows[day].game
		plan += rows[day].plan
		wallet += rows[day].game
		local stage = day < 3 and "intro" or day < 6 and "farm" or "done"
		local list, line = table.clone(stories[day] or {}), {}
		if day >= 4 then table.insert(list, 1, day % 6 == 3 and "order_boat" or "order_hook") end
		for _, id in ipairs(list) do
			local b = pay(id, ctx(day, { levels = levels, stage = stage, coins = wallet, has = early }))
			quest += b.coins
			wallet += b.coins
			table.insert(line, id .. ": " .. text(b))
			local step = b.coins > 0 and (b.key == "Resident" and R.residentPrice(day) or R.UPGRADES[tonumber(b.key:sub(-1))])
			-- Нижняя граница — самое дорогое улучшение, взятое раньше срока: держит coinCap.
			if step then assert(b.coins <= step * 0.6 and b.coins >= step * 0.17, text(b)) end
		end
		local _, ready = R.upgrade({ levels = levels, coins = wallet })
		if ready then
			wallet -= ready.coins
			levels[ready.building] += 1
			bought += 1
			table.insert(line, "куплено " .. ready.building .. " " .. ready.level + 1)
		end
		if show then print(("%s день %d | %s | квесты %d, игра %d, план %d"):format(who, day, table.concat(line, "; "), quest, game, plan)) end
		assert(game + quest <= plan or day < 4, ("%s, день %d: %d монет при плане %d"):format(who, day, game + quest, plan))
	end
	print(("%s: за 30 дней игра %d + квесты %d = %d%% плана, улучшений %d из 9"):format(who, game, quest, math.round((game + quest) / plan * 100), bought))
	assert(quest > 3000 and quest < plan * 0.45 and bought >= 7)
end
print("OK quest_rewards")
