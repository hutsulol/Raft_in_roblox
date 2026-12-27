-- ./bin/lune.exe run tests/night_summary.luau
-- Настоящие серверные часы и кошелёк. Подменяем только окружение Roblox.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Summary = require("../src/ServerScriptService/NightSummary")
local Layout = require("../src/ReplicatedStorage/NightSummaryLayout")
local clock = require("../src/ReplicatedStorage/OceanClock")
local function signal()
	return { Connect = function(self, f) self.fire = f end }
end
local function object(t)
	function t:SetAttribute(key, value) self[key] = value end
	function t:GetAttribute(key) return self[key] end
	function t:WaitForChild(key) return key end
	return t
end
local players = {PlayerAdded = signal(), PlayerRemoving = signal()}
local a = object({Parent = players, RaftSaveApplied = true, DaysRecord = 12})
local b = object({Parent = players, RaftSaveApplied = true, DaysRecord = 1})
function players:GetPlayers() return {a, b} end
local modules = {
	NightSummary = Summary, OceanClock = clock, SkipDays = require("../src/ServerScriptService/SkipDays"),
	WeaponUpgradeConfig = {DAYS_RECORD_ATTR = "DaysRecord"},
	BuildInfo = {isLobby = function() return false end},
	OceanSkyPalette = {installDefaultFog = function() end},
}
local beat, api, delayed, messages, instances = signal(), {}, {}, {}, {}
local services = {
	Players = players, Lighting = object({}), ReplicatedStorage = object({}),
	RunService = {Heartbeat = beat}, HttpService = {JSONEncode = function() return "" end},
}
local env = {
	_G = api, game = {GetService = function(_, k) return services[k] end},
	script = {Parent = object({})}, require = function(k) return assert(modules[k]) end,
	workspace = object({GetServerTimeNow = os.clock}),
	task = {delay = function(_, f, ...)
		local args = {...}
		table.insert(delayed, function() f(table.unpack(args)) end)
	end},
	Instance = {new = function()
		local obj = object({OnServerEvent = signal(), Value = 0})
		function obj:FireClient(player, data)
			assert(self.Name == "NightSummary")
			table.insert(messages, {player = player, data = data})
		end
		table.insert(instances, obj)
		return obj
	end},
}
local function flush()
	for _, f in delayed do f() end
	table.clear(delayed)
end
for _, name in {"PirateCurrency", "DayNightCircle"} do
	local path = "src/ServerScriptService/" .. name .. ".server.lua"
	luau.load(fs.readFile(path), {environment = env, debugName = path})()
end
api.AddPirate(a, 200)
beat.fire(clock.day - 0.125)
assert(not api.NightSummary)
beat.fire(0.125)
local night = assert(api.NightSummary)
assert(not night:forPlayer(a, 12))
local boat, pirate, lost = {}, {}, {}
night:ignore(lost)
night:kill(lost)
assert(not night:forPlayer(a, 12))
night:kill(pirate)
night:kill(pirate)
night:sink(boat)
night:sink(boat)
api.AddPirate(a, 8)
assert(api.SpendPirate(a, 30))
api.AddPirate(a, 30, true) -- возврат за невыданный товар
a:SetAttribute("Pirate", 3000)
api.ResetPirateSessionCounters(a)
api.AddPirate(a, 4)
api.AddPirate(b, 3)
beat.fire(clock.night)
assert(not api.NightSummary and #messages == 0)
api.AddPirate(b, 42) -- уже утро
b.DaysRecord = 2 -- обработчик DayCount.Changed
flush()
assert(#messages == 2)
for _, msg in messages do
	local data = msg.data
	assert(data.boats == 1 and data.pirates == 1)
	assert(data.earned == (msg.player == a and 12 or 3))
	assert(data.record == msg.player.DaysRecord)
	local fields = 0
	for _ in data do fields += 1 end
	assert(fields == 4)
end
print("OK общий бой без повторов, личные начисления без возвратов, рекорд на рассвете")

table.clear(messages)
beat.fire(clock.duration - 1)
beat.fire(1)
flush()
assert(#messages == 0, "пустая ночь")
api.SetDayCount(45)
api.SetDayClock(clock.secondsAt(23))
api.AddPirate(a, 11)
api.SetDayClock(0)
flush()
assert(#messages == 0, "загрузка и установка времени не рассвет")
assert(api.StartNightNow())
api.AddPirate(b, 7)
for _, item in instances do
	if item.Name == "SleepingPlayers" then item.Value = 1 end
end
beat.fire(clock.night / 20)
flush()
assert(#messages == 1 and messages[1].player == b and messages[1].data.earned == 7)
assert(messages[1].data.boats == 0 and messages[1].data.pirates == 0)
table.clear(messages)
assert(api.StartNightNow())
api.RaftEconomyReady = function() return true end
local function noop() end
api.PrepareRaftFarmSkip = function() return noop end
api.SkipIncomeHour = function() api.AddPirate(a, 10) end
api.SkipIslandFarmHour, api.SkipHungerTime, api.ExcludeSkippedDays = noop, noop, noop
api.PassiveIncomeAdd, api.HouseFarmers = noop, noop
assert(api.SkipDays(2))
beat.fire(clock.night / 20)
flush()
assert(#messages == 0, "выплаты за пропущенные дни")
print("OK сброс, пустая ночь, загрузка, сон и перемотка суток")

-- Нижняя граница — уже верх хотбара в координатах безопасной области.
local function fits(width, bottom, factor, obstacles)
	local x, y, scale = Layout.place(width, bottom, Layout.height, factor, obstacles)
	assert(x and x >= 0 and y >= 0 and scale <= factor)
	local right, base = x + Layout.width * scale, y + Layout.height * scale
	assert(right <= width and base <= bottom)
	for _, r in obstacles do
		assert(right <= r.x or x >= r.x + r.w or base <= r.y or y >= r.y + r.h)
	end
end
for _, size in {{568, 210}, {740, 243}, {852, 276}, {320, 495}, {360, 602}, {1280, 570}} do
	local width, bottom = table.unpack(size)
	fits(width, bottom, width < 1000 and .8 or 1, {
		{x = 14, y = 0, w = 238, h = 70}, {x = 14, y = 78, w = 195, h = 34},
		{x = width / 2 - 60, y = 0, w = 120, h = 34},
		{x = width / 2 - 161, y = 38, w = 322, h = 34},
	})
end
assert(not Layout.place(320, 140, Layout.height, .8, {{x = 0, y = 0, w = 320, h = 100}}))
print("OK границы панели, трекеры и хотбар на шести размерах, нет места")
