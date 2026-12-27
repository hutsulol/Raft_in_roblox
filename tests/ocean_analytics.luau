-- ./bin/lune.exe run tests/ocean_analytics.luau
local fs, luau = require("@lune/fs"), require("@lune/luau")
local roblox = require("@lune/roblox")
local Enum, Vector3 = roblox.Enum, roblox.Vector3
local shared = require("../src/ReplicatedStorage/RaftSaveShared")
local base = "src/ServerScriptService/"

local function signal()
	local listeners = {}
	return {
		Connect = function(_, fn) table.insert(listeners, fn) end,
		fire = function(...)
			for _, fn in ipairs(listeners) do fn(...) end
		end,
	}
end
local function get(self, k) return self[k] end
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return {} end }
local saved, rafts, pending, calls, warnings = {}, {}, {}, {}, {}
local now, writes, reads, failures = 0, 0, 0, 0
local function run()
	while #pending > 0 do table.remove(pending, 1)() end
end
local function key(id) return "player_" .. id end
local store = {}
function store:UpdateAsync(k, fn)
	writes += 1
	-- Повтор callback, в том числе с уже обновлённым значением.
	local function copy() return saved[k] and table.clone(saved[k]) end
	fn(copy())
	if self.race then self.race(k) self.race = nil end
	local value = fn(copy())
	if value then saved[k] = value end
	if self.lost then self.lost = false error("ответ потерян") end
	return value
end
local service = {}
local function log(kind, ...)
	if failures > 0 then failures -= 1 error("сервис недоступен") end
	table.insert(calls, { kind, ... })
end
function service:LogOnboardingFunnelStepEvent(...) log("step", ...) end
function service:LogEconomyEvent(...) log("currency", ...) end
function service:LogCustomEvent(...) log("custom", ...) end
local game = {
	Players = players, AnalyticsService = service, GetService = get,
	ReplicatedStorage = { RaftSaveShared = shared, FindFirstChild = get },
	DataStoreService = { GetDataStore = function(_, name)
		assert(name == shared.STORE_NAME)
		return { GetAsync = function(_, k)
			reads += 1
			if rafts.fail then error("нет доступа") end
			return rafts[k]
		end }
	end },
	BindToClose = function(self, fn) self.close = fn end,
}
local g = {
	GetRunDays = function(p) return p.day end,
	RaftFarmList = function() return { { worker = { Parent = true } }, {} } end,
	RaftFishingList = function() return { { npc = { Parent = true } }, { npc = {} } } end,
}
local env = {
	game = game, _G = g, require = function(m) return m end, os = { clock = function() return now end },
	task = { defer = function(fn) table.insert(pending, fn) end, wait = function() end },
	Enum = Enum,
	warn = function(message) table.insert(warnings, message) end,
}
local function load(name)
	return luau.load(fs.readFile(base .. name .. ".lua"), { environment = env })()
end
load("OceanAnalytics").start(players, store, key)
load("PirateCurrency.server")
local record = g.OceanAnalytics
local function join(id, day)
	local p = { UserId = id, Parent = players, day = day or 1, RaftSaveApplied = true,
		GetAttribute = get, SetAttribute = function(self, k, v) self[k] = v end }
	players.PlayerAdded.fire(p)
	return p
end
local function profile(p, fresh)
	record(p, "NewQuests", fresh)
	record(p, "Profile", saved[key(p.UserId)])
	run()
end
local function leave(p)
	players.PlayerRemoving.fire(p)
	p.Parent = nil
end
local function expectSteps(p, first, last)
	local names = { "Backpack", "ThreeLogs", "FirstBuilding", "FirstUpgrade", "Island", "Day5", "Return" }
	assert(#calls == last - first + 1, #calls)
	for i, call in ipairs(calls) do
		local n = first + i - 1
		assert(#call == 4 and call[1] == "step" and call[2] == p and call[3] == n and call[4] == names[n])
	end
	table.clear(calls)
end

-- Проверяем серверный обход островов. На мирном острове воронка
-- срабатывает, но квест зачистки по-прежнему получает только враждебный.
local source = fs.readFile(base .. "IslandQuestSystem.server.lua")
local first = assert(source:find("local function isHostileIsland", 1, true))
local last = assert(source:find("local DEAD =", first, true))
local island = { MapIsland = true, LandCenter = Vector3.zero, LandRadius = 30,
	IsA = function(_, class) return class == "Model" end, GetAttribute = get, FindFirstChild = get }
local under = luau.load(source:sub(first, last - 1) .. "return islandUnderPlayer", { environment = {
	Workspace = { GetChildren = function() return { island } end }, Vector3 = Vector3, _G = g, ENEMIES = "Enemies",
} })()

-- Старый аккаунт без метки, старые квесты, индекс слотов, доиндексный
-- плот, недоступная база. Ничего не записываем даже при новом забеге.
saved[key(1)] = { pirate = 0 }
rafts[shared.indexKey(3)] = { slots = { ["3"] = { savedAt = 123 } } }
rafts[shared.slotKey(4, 1)] = {}
for id = 1, 5 do
	local p = join(id)
	rafts.fail = id == 5
	profile(p, id ~= 2)
	record(p, "Backpack")
	run()
end
assert(writes == 0 and reads > 0 and #calls == 0)
rafts.fail = false

-- DaysRecord успел записать первый день, пока грузились задания.
local slow = join(9)
record(slow, "Profile", nil)
record(slow, "Backpack")
saved[key(9)] = { daysRecord = 1 }
record(slow, "NewQuests", true)
run()
expectSteps(slow, 1, 1)
assert(saved[key(9)].daysRecord == 1 and saved[key(9)].oceanFunnel.Backpack)
profile(join(9), false)
assert(#calls == 0)
local veteran = join(10)
saved[key(10)] = { daysRecord = 1 }
record(veteran, "Backpack")
profile(veteran, true)
assert(not saved[key(10)].oceanFunnel and #calls == 0)

-- Добыча до загрузки, остров раньше стройки, сохранение двух брёвен.
local a = join(6)
record(a, "Backpack")
record(a, "Quest", "resource:Log", 2)
record(a, "Quest", "crafted:Hammer", 1)
local root = { Position = Vector3.new(100, 0, 0) }
a.Character = { HumanoidRootPart = root, FindFirstChild = get }
assert(not under(a))
record(a, "Profile", nil)
run()
assert(#calls == 0)
record(a, "NewQuests", true)
run()
expectSteps(a, 1, 1)
assert(saved[key(6)].oceanFunnel.logs == 2 and not saved[key(6)].oceanFunnel.Island)
root.Position = Vector3.zero
assert(not under(a))
run()
assert(saved[key(6)].oceanFunnel.Island and #calls == 0)
island.Enemies = {}
assert(under(a) == island)
leave(a)
table.clear(calls)
saved[key(6)].pirate = 73
local b = join(6)
profile(b, false)
record(b, "Backpack")
record(b, "FirstBuilding")
run()
assert(#calls == 0)
record(b, "Quest", "resource:Log", 1)
run()
expectSteps(b, 2, 3)
record(b, "FirstUpgrade")
run()
expectSteps(b, 4, 5)
local count = writes
for _ = 1, 100 do
	record(b, "Island")
	record(b, "Quest", "resource:Log", 20)
	record(b, "FirstUpgrade")
end
run()
assert(#calls == 0 and writes == count and saved[key(6)].pirate == 73)
record(b, "Day", 5, true)
run()
assert(#calls == 0)
leave(b)
local c = join(6, 4)
profile(c, false)
record(c, "Day", 5, false)
run()
assert(#calls == 3 and calls[3][3] == 6)
table.clear(calls)
record(c, "Profile", saved[key(6)])
run()
assert(#calls == 0)
leave(c)
table.clear(calls)
local d = join(6)
profile(d, false)
expectSteps(d, 7, 7)
profile(join(6), true)
assert(#calls == 0)

-- Конкурирующая запись уже заняла шаг. Потеря ответа и ошибка аналитики
-- тоже не должны воспроизвести шаг при повторном входе.
local r = join(7)
profile(r, true)
store.race = function(k) saved[k].oceanFunnel.Backpack = true end
record(r, "Backpack")
run()
store.lost = true
record(r, "Quest", "resource:Log", 3)
run()
failures = 1
record(r, "Quest", "placed:FishingSpot", 1)
run()
assert(failures == 0 and #calls == 0 and #warnings == 1)
profile(join(7), false)
assert(#calls == 0)

-- Реальные ручки валюты, включая отказ и установку базы. Экономика
-- ветерана тоже учитывается, на 100 начислений приходится одна сумма.
local v = join(1, 9)
profile(v, false)
v.Pirate = 50
for _ = 1, 100 do g.AddPirate(v, 2) end
assert(not g.SpendPirate(v, 251))
assert(g.SpendPirate(v, 60) and g.SpendPirate(v, 10))
record(v, "Food")
record(v, "Food")
assert(#calls == 0)
record(v, "Day", 10, false)
record(v, "Day", 10, false)
assert(#calls == 4)
assert(calls[1][3] == Enum.AnalyticsEconomyFlowType.Source and calls[1][4] == "Pirate"
	and calls[1][5] == 200 and calls[1][6] == 250 and calls[1][7] == "Gameplay")
assert(calls[2][3] == Enum.AnalyticsEconomyFlowType.Sink and calls[2][5] == 70 and calls[2][6] == 180)
assert(calls[3][3] == "FoodEaten" and calls[3][4] == 2)
assert(calls[4][3] == "RaftWorkers" and calls[4][4] == 2)
for _, call in ipairs(calls) do
	local fields = call[#call]
	assert(fields.CustomField01 == "9" and fields.CustomField02 == "Dawn")
	for k in pairs(fields) do assert(k == "CustomField01" or k == "CustomField02") end
end
table.clear(calls)
failures = 1
g.AddPirate(v, 2)
leave(v)
leave(v)
assert(#calls == 2 and calls[1][4] == 0 and calls[1][5].CustomField02 == "Exit" and calls[1][5].CustomField01 == "10")
table.clear(calls)
now = 61
local p = join(8)
for i = 2, 80 do record(p, "Day", i, false) end
assert(#calls == 100)
now += 61
record(p, "Day", 101, false)
record(p, "Day", 102, false)
assert(#calls == 104 and calls[104][5].CustomField01 == "100+")
game.close()
local total = #calls
game.close()
assert(#calls == total and #warnings == 2)
print("OK воронка, старые сейвы, гонки, сбои, экономика по дням и лимит событий")
