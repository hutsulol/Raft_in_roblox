local fs, luau = require("@lune/fs"), require("@lune/luau")
local spawn = require("../src/ServerScriptService/SurvivalSpawn")
local island = require("../src/ServerScriptService/IslandOccupancy")

local function character(x, z)
	local hum = { Health = 160, MaxHealth = 160 }
	local root = { Position = { X = x, Y = 77, Z = z } }
	return {
		hum = hum,
		WaitForChild = function(_, name) assert(name == "Humanoid") return hum end,
		SetAttribute = function(self, key, value) self[key] = value end,
		FindFirstChild = function(_, name) if name == "HumanoidRootPart" then return root end end,
	}
end

local function player(initial)
	local callbacks = {}
	local p = { Character = initial, CharacterAdded = {
		Connect = function(_, fn) table.insert(callbacks, fn) end,
	} }
	function p:appear(char)
		self.Character = char
		for _, fn in callbacks do fn(char) end
	end
	function p:GetAttribute(k) return self[k] end
	spawn.bind(p, 100, function(n) p.food = n end, true)
	spawn.bind(p, 100, function(n) p.water = n end)
	return p
end

local a, b = player(nil), player(character(500, 300))
a.UserId, b.UserId = 1, 5
local c, d = { UserId = 9 }, { UserId = 13 }
local occupied = {}
for _, p in { a, b, c, d } do
	local place = spawn.slot(p)
	assert(not occupied[place])
	occupied[place] = p
end
local free, stable = spawn.slot(a), spawn.slot(b)
spawn.release(a)
assert(spawn.slot(b) == stable and spawn.slot({ UserId = 17 }) == free)
a:appear(character(500, 300))
assert(a.food == 100 and a.water == 100 and a.Character.hum.Health == 160)
a.food, a.water = 62, 18
b:appear(character(100, 300))
assert(b.food == 25 and b.water == 25 and b.Character.hum.Health == 40 and b.Character.Respawned)
assert(a.food == 62 and a.water == 18 and a.Character.hum.Health == 160)
local hurt = character(500, 300)
hurt.hum.Health = 10
a:appear(hurt)
assert(a.food == 25 and a.water == 25 and hurt.hum.Health == 10)

-- Остров под углом 45°, угол суши дальше радиуса половины стороны.
local r = math.sqrt(0.5)
local bounds = island.bounds({
	Position = { X = 100, Z = 300 }, RightVector = { X = r, Z = r },
	LookVector = { X = -r, Z = r }, UpVector = { X = 0, Z = 0 },
}, { X = 100, Y = 15, Z = 100 })
b.Character = character(170, 300)
b.Character.hum.Health = 0
assert(island.occupied(bounds, { a, b }) and island.occupied(bounds, { b, a }))
b.Character = nil
assert(not island.occupied(bounds, { a, b }))
assert(not island.occupied(bounds, { a }))

local setting
local permission = luau.load(fs.readFile("src/ServerScriptService/RaftPermission.lua"), { environment = {
	_G = { IsRaftOwner = function(p) return p == a end },
	workspace = { GetAttribute = function(_, key) assert(key == "GuestsCanDemolish") return setting end },
} })()
assert(permission.mayDemolish(b) and not permission.isCaptain(b))
setting = true
assert(permission.mayDemolish(b))
setting = false
assert(permission.mayDemolish(a) and not permission.mayDemolish(b))
b.DevLogs = true
assert(permission.mayDemolish(b))
print("PASS duo_survival: первый спавн, повторный спавн, берег, права капитана и гостя")
