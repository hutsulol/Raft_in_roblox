-- Охранник, прыжок и смерть пловца. Сигналы Roblox вызываем вручную.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local function section(name, first, last)
	local s = fs.readFile("src/ServerScriptService/" .. name .. ".server.lua")
	local a = assert(s:find(first, 1, true))
	return s:sub(a, assert(s:find(last, a, true)) - 1)
end

local function signal()
	local callbacks = {}
	return {
		Connect = function(_, fn)
			callbacks[fn] = true
			return { Disconnect = function() callbacks[fn] = nil end }
		end,
		fire = function(...)
			for fn in callbacks do fn(...) end
		end,
	}
end

local function get(self, k) return self[k] end
local function model()
	local root = { Position = r.Vector3.zero, CFrame = r.CFrame.identity, FindFirstChild = get }
	local hum = { Health = 37, MaxHealth = 144, RootPart = root, HealthChanged = signal(), Died = signal() }
	local m = {
		Head = {}, Humanoid = hum, HumanoidRootPart = root, Parent = true,
		GetAttribute = get, FindFirstChild = get, FindFirstChildWhichIsA = get,
		SetAttribute = function(self, k, v) self[k] = v end,
		IsA = function(_, k) return k == "Model" end,
		GetDescendants = function() return {} end,
		Destroy = function(self) self.Parent = nil end,
	}
	return m, hum
end

local coins, owners, cases, kills = {}, {}, 0, 0
local api = {
	SpawnPirateCoins = function(_, owner, amount) table.insert(coins, amount) table.insert(owners, owner.id) end,
	SpawnAmmoCase = function(cf, mode)
		assert(mode == "sea" and cf.Position == r.Vector3.yAxis)
		cases += 1
	end,
	NightSummary = { kill = function() kills += 1 end },
}
local function noop() end
local boat = { crew = {}, spec = { drop = 3 }, raid = {} }
local world = { GetServerTimeNow = os.clock }
local Pirate = { hideAim = noop, reveal = noop, die = function() error("смерть осталась у катера") end }
local rules = table.clone(require("../src/ServerScriptService/RaidRules"))
local env = {
	RaidRules = rules,
	_G = api, Vector3 = r.Vector3, CFrame = r.CFrame, active = {}, activeBoats = { boat },
	Pirate = Pirate, Workspace = world, task = { defer = noop }, dbg = noop,
	typeof = function(v) return if type(v) == "table" and v.Humanoid then "Instance" else typeof(v) end,
	game = { GetService = function() return { AddItem = noop } end },
	nearestPlayer = function() return { id = "рядом" } end,
	Players = { GetPlayerByUserId = function(_, id) return if id == 7 then { id = "добил" } else nil end }, warnOnce = noop,
	PIRATE_HP = 100, HarpoonFlight = { KILL_UNDER = 500 },
}
local ensure, wire = luau.load(
	section("SwimmingPirate", "local function findRig", "local function waterSurfaceAt")
	.. section("SwimmingPirate", "local function wireDeath", "local function setupPirate")
	.. section("SwimmingPirate", "_G.SwimBoarderFrom =", 'print("[SwimmingPirate] loaded")')
	.. section("PiratePatrolBoat", "function Pirate:setupHealth", "function Pirate:reveal")
	.. section("PiratePatrolBoat", "_G.PirateBoatOverboard =", 'print("[Патруль] PiratePatrolBoat готов")')
	.. "return ensureHumanoid, wireDeath", { environment = env })()

for _, landed in { false, true } do
	local guard, hum = model()
	local post = setmetatable({ hum = hum, model = guard, boat = boat }, { __index = Pirate })
	post:setupHealth()
	boat.crew = { post }
	local tracked
	boat.raid.onBoarder = function(m) assert(boat.crew[1] == post) tracked = m end
	rules.BOARDING = false
	assert(not api.PirateBoatOverboard(guard) and not tracked and boat.crew[1] == post)
	rules.BOARDING = true
	assert(api.PirateBoatOverboard(guard) and not api.PirateBoatOverboard(guard))
	assert(tracked == guard and #boat.crew == 0 and guard.Parent == world)
	if landed then
		ensure(guard)
		wire(guard, hum, hum.RootPart, 2)
	end
	assert(hum.Health == 37 and hum.MaxHealth == 144)
	if landed then guard:SetAttribute("LastHitBy", 7) end
	hum.Health = 0
	hum.HealthChanged.fire(0)
	hum.Died.fire()
end
assert(kills == 2 and #coins == 2 and coins[1] == 3 and coins[2] == 3 and cases == 0)
assert(owners[1] == "рядом" and owners[2] == "добил")

for _, retreat in { false, true } do
	local swimmer, hum = model()
	swimmer.AmmoCarrier, swimmer.Retreat = true, retreat
	wire(swimmer, hum, hum.RootPart, 2)
	hum.Health = 0
	hum.HealthChanged.fire(0)
	assert(cases == 1, "ящик должен выпасть без Died и только за убийство")
	hum.Died.fire()
	hum.HealthChanged.fire(0)
end
assert(kills == 3 and #coins == 3 and coins[3] == 2 and cases == 1)
print("OK здоровье охранника, смерть в прыжке и в воде, один дроп, отзыв без наград")
