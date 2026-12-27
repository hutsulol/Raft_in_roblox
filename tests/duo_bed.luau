local fs, luau = require("@lune/fs"), require("@lune/luau")
local source = fs.readFile("src/ServerScriptService/BedCrafting.server.lua")
local first = assert(source:find("local function setupBedBehavior", 1, true))
local last = assert(source:find("cupActionEvent.OnServerEvent", first, true))
local threads, sleeping = {}, { Value = 0 }
local function noop() end
local function connect() return { Disconnect = noop } end
local night, cleared, warnings = true, nil, 0
local day = { Value = 3 }
local setup = luau.load(source:sub(first, last - 1) .. "\nreturn setupBedBehavior", { environment = {
	Players = { GetPlayerFromCharacter = function(_, char) return char.owner end },
	isNight = function() return night end, getSleepingCount = function() return sleeping end,
	lieCFrame = noop, standCFrame = noop,
	setIdleAnimations = function(char, on) char.Sleeping = not on end,
	Instance = { new = function() return { Destroy = function(self) self.Parent = nil end } end },
	game = { Debris = { AddItem = noop } }, workspace = { FindFirstChild = noop,
		GetAttribute = function(_, k) assert(k == "WaveClearedNight") return cleared end },
	rs = { FindFirstChild = function(_, k) assert(k == "DayCount") return day end },
	_G = { NotifyPlayer = function(_, msg) assert(msg.title == "Сначала отбей волну") warnings += 1 end },
	BED_COOLDOWN = 3,
	Vector3 = { zero = {} }, Enum = { HumanoidStateType = {} },
	task = { wait = coroutine.yield, spawn = function(fn)
		local t = coroutine.create(fn)
		table.insert(threads, t)
		assert(coroutine.resume(t))
	end },
} })()
local function get(self, k) return self[k] end
local function sleeper()
	local char = {
		Parent = true, HumanoidRootPart = { Parent = true },
		Humanoid = { Parent = true, Health = 100, Changed = { Connect = connect }, ChangeState = noop },
		FindFirstChild = get, FindFirstChildOfClass = get, GetAttribute = get,
	}
	char.owner = { Parent = true, Character = char }
	return char
end
local function bed()
	local part = { Parent = true, FindFirstChild = get, FindFirstAncestorOfClass = noop,
		GetAttribute = get, SetAttribute = function(self, k, v) self[k] = v end }
	part.Touched = { Connect = function(_, fn) part.touch = function(char) fn({ Parent = char }) end end }
	setup(part)
	return part
end
local a, b = sleeper(), sleeper()
local one, two = bed(), bed()
one.touch(a)
cleared = 2
one.touch(a)
two.touch(b)
assert(sleeping.Value == 0 and not a.Sleeping and not b.Sleeping and warnings == 2)
cleared = 3
one.touch(a)
two.touch(a)
assert(sleeping.Value == 1)
two.touch(b)
assert(sleeping.Value == 2)
a.Humanoid.Health = 0
assert(coroutine.resume(threads[1]))
assert(sleeping.Value == 1 and b.Sleeping)
one.touch(a)
assert(sleeping.Value == 1)
b.owner.Parent, b.Parent = false, false
assert(coroutine.resume(threads[2]))
assert(sleeping.Value == 0)
local nextChar = sleeper()
two.touch(nextChar)
assert(sleeping.Value == 1)
night = false
while coroutine.status(threads[3]) ~= "dead" do assert(coroutine.resume(threads[3])) end
assert(sleeping.Value == 0 and not nextChar.Sleeping and not nextChar.Humanoid.PlatformStand)
print("PASS duo_bed: смерть, выход, повторное занятие и рассвет")
