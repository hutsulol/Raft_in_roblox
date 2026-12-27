-- ./bin/lune.exe run tests/skip_days.luau
local fs, luau, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Skip = require("../src/ServerScriptService/SkipDays")
local clock = require("../src/ReplicatedStorage/OceanClock")
local bad = { 0, -1, 1.5, 51, 1e99, math.huge, -math.huge, 0/0, "29", "1e1", {}, true, false }
assert(not Skip.target(1, nil))
for _, n in bad do assert(not Skip.target(1, n)) end
assert(Skip.target(1, 29) == 30 and Skip.target(1, 49) == 50)
assert(Skip.target(949, 50) == 999 and not Skip.target(950, 50))
for start = 0, 23 do
	local hours, payments, last = 0, 0
	Skip.hours(7, start + .75, 50, function(day, hour)
		hours += 1
		if hour == 23 then payments += 1 end
		last = { day, hour }
	end)
	assert(hours == 1200 and payments == 50 and last[1] == 57 and last[2] == start)
end
print("OK границы, плохой ввод, 24 начальных часа и смена дня в 06:00")

-- Настоящие обработчики сервера, вместо Roblox — атрибуты, часы и сигнал RemoteEvent.
local function source(name, from, untilText)
	local s = fs.readFile("src/ServerScriptService/" .. name .. ".server.lua")
	local first = from and assert(s:find(from, 1, true)) or 1
	local last = untilText and assert(s:find(untilText, first, true)) or #s + 1
	return s:sub(first, last - 1)
end
local function object(t)
	function t:GetAttribute(k) return self[k] end
	function t:SetAttribute(k, v) self[k] = v end
	return t
end
local function config(name)
	return luau.load(fs.readFile("src/ReplicatedStorage/" .. name .. ".lua"), {
		environment = { CFrame = roblox.CFrame, Color3 = roblox.Color3 },
	})()
end
local api, now, changed, value = {}, 10, 0, 1
local dc = setmetatable(object({}), {
	__index = function(_, k) if k == "Value" then return value end end,
	__newindex = function(t, k, v)
		if k ~= "Value" then rawset(t, k, v) return end
		assert(t.Skipped, "рекорд должен быть отключён до Changed")
		changed += 1
		value = v
	end,
})
local admin = object({ Name = "Admin", UserId = 12, Parent = true, RaftSaveApplied = true })
local guest = object({ Name = "Guest", UserId = 34, Parent = true, RaftSaveApplied = true })
local players = { GetPlayers = function() return { admin, guest } end }
local signal = { Connect = function(self, fn) self.fire = fn end }
players.PlayerAdded, players.PlayerRemoving = signal, signal
local remote = { OnServerEvent = { Connect = signal.Connect } }
local storage = {
	WaitForChild = function(_, name) return name end,
	FindFirstChild = function(_, name) return if name == "DayCount" then dc else remote end,
}
local lighting = { ClockTime = 6.25 }
local services = { Players = players, ReplicatedStorage = storage, RunService = { IsStudio = function() return false end } }
local game = { GetService = function(_, name) return services[name] end, CreatorId = 99, CreatorType = roblox.Enum.CreatorType.User }
local farm = { id = 1, model = { Parent = true }, owner = admin }
local hut, sheep = object({ Parent = true, StoredCoins = 100 }), object({ Satiety = 80, Hydration = 80 })
local raftFarm = { hut = hut, blocks = { true }, worker = object({}), feederModel = object({ Hay = 40 }),
	sheep = { [sheep] = 1 }, payHour = 6 }
local hunger = { [admin] = 100, [guest] = 100 }
local env = {
	_G = api, SkipDays = Skip, clock = clock, dayCount = dc, Lighting = lighting, cycleTime = clock.secondsAt(6.25),
	Players = players, ReplicatedStorage = storage, game = game, Enum = roblox.Enum,
	os = { clock = function() return now end }, print = function() end, warn = function() end,
	require = function() return { ADMIN_USER_IDS = {12}, isLobby = function() return true end } end,
	Workspace = { FindFirstChild = function() return object({ BeaconIncome = 2 }) end },
	Defs = config("FarmDefs"), farms = {farm}, C = config("RaftFarmConfig"), BL = config("BuildingLevels"),
	refreshFarm = function() return {sheep} end,
	hungerData = hunger, hungerEvent = { FireClient = function() end },
	Config = { activeClassLevel = function(p) return p == guest and 1 or 0 end },
}
local function run(code) return luau.load(code, { environment = env })() end
run(source("PirateCurrency"))
run(source("SettingsMenuActions"))
run(source("RaftSaveSystem", "_G.RaftEconomyReady =", "local function restoreWorldData"))
run(source("DaysRecord", "local joinDay =", "local function recordOf")
	.. source("DaysRecord", "_G.SetRunDaysBase =", "--[[ ⚠️ СЧЁТЧИК ДНЕЙ"))
api.SetRunDaysJoin(admin, 1)
api.SetRunDaysBase(admin, 8)
api.SetRunDaysJoin(guest, 1)
run(source("HungerSystem", "local MAX_HUNGER", "-- ─── Remote Events")
	.. source("HungerSystem", "_G.DrainHunger =", "-- Public helper")
	.. source("HungerSystem", "local function drainTicks", "task.spawn"))
run(source("FarmSystem", "local function farmerRecord", "local function despawnWorker")
	.. source("FarmSystem", "local function payFarmerIncome", "local function runFarm"))
api.HouseFarmers = function() return {{farm = 1}} end
-- В Lune игрок — таблица. Заменяем только проверку Instance на входе в пул.
env.typeof = function(v) return if v == admin or v == guest then "Instance" else typeof(v) end
admin.IsA, guest.IsA = function() return true end, function() return true end
run(source("PassiveIncome", "local pending =", "Players.PlayerRemoving")
	.. source("PassiveIncome", "local function payHour", "-- граница часа по общим часам"))
env.farms = { [hut] = raftFarm }
run(source("RaftFarmService", "local function setAttr", "local function night")
	.. source("RaftFarmService", "local function farmWage", "local function spawnWorker")
	.. source("RaftFarmService", "local function settleFarm", "-- ═══════════ жизнь дома"))
env.finish, env.publish = function() end, function() end
env.workspace = object({ WaveClearedNight = 5 })
local wave = env.workspace
run(source("DayNightCircle", "_G.StartNightNow =", "\npublish()"))
local fire = remote.OnServerEvent.fire
guest.CanSetDayTime = true
fire(guest, "skipDays", 29)
for _, n in bad do fire(admin, "skipDays", n) end
fire(admin, "skipDays")
guest.RaftSaveApplied = false
fire(admin, "skipDays", 29)
guest.RaftSaveApplied = true
assert(value == 1 and changed == 0 and not dc.Skipped and admin.Pirate == 0 and hunger[admin] == 100)
print("OK прямой вызов без прав, некорректные запросы и загрузка сейва")

api.PassiveIncomeAdd(admin, 3.5, 0)
fire(admin, "skipDays", 1)
assert(changed == 1 and value == 2 and lighting.ClockTime == 6.25)
assert(admin.Pirate == 3 + 48 + env.Defs.DAILY_PIRATES and guest.Pirate == 48)
assert(api.PassiveIncomePending(admin) == .5 and farm.paidDay == 1)
assert(hunger[admin] == 0 and hunger[guest] == 35)
assert(raftFarm.feederModel.Hay == 0 and sheep.Satiety == 0 and sheep.Hydration == 0)
assert(hut.StoredCoins > 100 - 24 and hut.StoredCoins < 100 and raftFarm.payHour == 6)
fire(admin, "skipDays", 1)
assert(changed == 1, "защита от двойного нажатия")
now += 3
fire(admin, "skipDays", 48)
assert(changed == 2 and value == 50 and farm.paidDay == 49)
assert(api.GetRunDays(admin) == 8 and api.GetRunDays(guest) == 1)
assert(hunger[guest] == 0 and hut.StoredCoins >= 0 and raftFarm.worker.Debt == 0)
assert(guest.Pirate == 49*48 and api.GetSessionEarnedPirate(admin) == 3 + 49*(48 + env.Defs.DAILY_PIRATES))
assert(api.GetSessionSpentPirate(admin) > 0)
print("OK день 50, выплаты, зарплата, корм, голод, один переход за команду и дни забега")

-- В 23:15 за текущие сутки уже заплатили. Пропуск должен захватить
-- следующие 23:00 и оставить ровно одну отметку выплаты в сейве.
api.SetDayClock(clock.secondsAt(23.25))
lighting.ClockTime = 23.25
farm.paidDay = 50
now += 3
local before = api.GetSessionEarnedPirate(admin)
fire(admin, "skipDays", 1)
assert(farm.paidDay == 51 and value == 51 and changed == 3)
assert(api.GetSessionEarnedPirate(admin) - before == 48 + env.Defs.DAILY_PIRATES)
api.SkipIslandFarmHour(51, 23)
assert(api.PassiveIncomePending(admin) == .5, "повторная выплата за 23:00")
api.HouseFarmers = function() return {} end
api.SkipIslandFarmHour(52, 23)
assert(farm.paidDay == 51 and api.PassiveIncomePending(admin) == .5, "выплата без фермера")

-- Прогоняем штатные сбор и восстановление extra без DataStore.
env.workspace = object({ FindFirstChild = function() return nil end })
env.WS_FLAGS, env.PLR_FLAGS = {}, {}
env.restoreInBackground = function(_, fn) fn() end
env.task = { wait = function() end, delay = function() end }
admin.Character = object({ WaitForChild = function() end, FindFirstChildWhichIsA = function() end })
api.GetHunger = function(p) return hunger[p] end
api.SetHunger = function(p, n) hunger[p] = n end
local collect, restore = run(source("RaftSaveSystem", "local function collectExtras", "-- ─── Collect raft data")
	.. "return collectExtras, restoreExtras")
local data, days = collect(admin, false), api.GetRunDays(admin)
assert(data.dayCount == 51 and data.dayClock == clock.secondsAt(23.25) and data.survival.hunger == 0)
value, hunger[admin] = 1, 100
api.SetDayClock(0)
api.SetRunDaysBase(admin, days)
restore(admin, data, true)
assert(value == 51 and api.GetDayClock() == data.dayClock and hunger[admin] == 0 and api.GetRunDays(admin) == 8)
print("OK 23:00, отсутствие фермера и восстановление дня, часов, сытости и зачёта забега")

local frost = 0
api.SetSecretWave = function(kind) assert(kind == "frost") frost += 1 return true end
dc.Skipped = nil
local oldDay, oldClock, oldChanges = value, api.GetDayClock(), changed
fire(admin, "startNight", 50)
fire(admin, "startNight", 67)
assert(not dc.Skipped and value == oldDay and api.GetDayClock() == oldClock and changed == oldChanges and frost == 0)
assert(wave.WaveClearedNight == 5)
api.SetDayClock(0)
for _, day in { -1, 0, 1.5, 1000, math.huge, 0/0, {}, "50" } do fire(admin, "startNight", day) end
fire(guest, "startNight", 50)
assert(value == oldDay and not dc.Skipped and api.GetDayClock() == 0)
local beforeGuest = api.GetRunDays(guest)
for _, day in { 67, 50, 3 } do
	api.SetDayClock(0)
	dc.Skipped = nil
	fire(admin, "startNight", day)
	assert(value == (day == 67 and 5 or day) and api.GetDayClock() == clock.day and dc.Skipped)
	assert(api.GetRunDays(admin) == days and api.GetRunDays(guest) == beforeGuest)
end
assert(frost == 1 and wave.WaveClearedNight == 0)
print("OK отказ ночью, секретная волна, перевод дня вперёд и назад без роста рекорда")

local due = env.Defs.payDue
assert(due(22.5, 0.5) and due(22.9, 23.95) and due(22, 23))
assert(due(23.1, 23.2) and not due(23.5, 0.5))
assert(not due(0.5, 1.5) and not due(5.5, 6.5) and not due(22, 22.9))
local hour, tick, paid = 22.5, nil, 0
env.clock = function() return hour end
env.farms, env.LOG, env.notify = { farm }, "[Ферма]", function() end
services.RunService.Heartbeat = signal
env.task = { wait = coroutine.yield, spawn = function(fn)
	tick = coroutine.wrap(fn)
	tick()
end }
api.HouseFarmers = function() return { { farm = farm.id, id = 7 } } end
api.FarmNameOf = function() return "Ферма" end
api.PassiveIncomeAdd = function(owner, amount) assert(owner == admin) paid += amount end
farm.worker, farm.farmerId = {}, 7
local runFarm = run(source("FarmSystem", "local function farmerRecord", "local function despawnWorker")
	.. source("FarmSystem", "local function payFarmerIncome", "local function registerFarm")
	.. "return runFarm")
runFarm(farm)
hour = 0.5
tick()
assert(farm.paidDay == value and paid == env.Defs.DAILY_PIRATES)
hour = 1.5
tick()
api.SkipIslandFarmHour(value, 23)
assert(paid == env.Defs.DAILY_PIRATES)
print("OK пересечение часа выплаты во сне и обычное окно фермы")
