local fs, luau = require("@lune/fs"), require("@lune/luau")
local zero = require("@lune/roblox").Vector3.zero
local function section(name, first, last)
	local source = fs.readFile("src/ServerScriptService/" .. name .. ".server.lua")
	local start = assert(source:find(first, 1, true))
	return source:sub(start, assert(source:find(last, start, true)) - 1)
end
local function player()
	return { Parent = true, count = 0, RaftSaveApplied = true, GetAttribute = function(p, k) return p[k] end, Character = {
		FindFirstChild = function() return { Position = zero } end,
	} }
end
local a, b = player(), player()
local callback
local remote = { OnServerEvent = { Connect = function(_, fn) callback = fn end } }
local item = { Parent = true, Position = zero, ResourceType = "Log", ResourceAmount = 5 }
function item:GetAttribute(key) return self[key] end
function item:SetAttribute(key, value) self[key] = value end
function item:IsDescendantOf() return self.Parent end
function item:IsA(t) return t == "Model" end
function item:GetPivot() return self end
function item:Destroy() self.Parent = false end
local globals = {}
local env = {
	_G = globals, pickupEvent = remote, openEvent = remote, PICKUP_DISTANCE = 12, OPEN_RANGE = 14,
	CollectionService = { HasTag = function() return true end },
	workspace = { FindFirstChild = function() return nil end },
	typeof = function(v) return if v == item then "Instance" else typeof(v) end,
}
local function add(p, kind, n)
	assert(kind == "Log")
	p.count += n
end
globals.AddResourceToInventory = add
globals.GetInventoryCapacity = function(p)
	if p == a then coroutine.yield() end
	return if p == b then 3 else 5
end
local drop = section("DropItem", "pickupEvent.OnServerEvent:Connect", 'game:GetService("Players").PlayerRemoving')
luau.load(drop, { environment = env })()
b.RaftSaveApplied = nil
callback(b, item)
assert(b.count == 0 and item.ResourceAmount == 5)
b.RaftSaveApplied = true
local thread = coroutine.create(callback)
assert(coroutine.resume(thread, a, item))
assert(coroutine.status(thread) == "suspended")
callback(b, item)
assert(item.ResourceAmount == 2 and b.count == 3)
assert(coroutine.resume(thread))
assert(a.count == 2 and not item.Parent)

-- Между началом исчезновения и Debris предмет видим обоим.
item.Parent = true
env.getModelPos = function() return zero end
env.playOpenAnimation = function() end
env.fadeAndDestroy = function() end
env.DEFAULT_MIN, env.DEFAULT_MAX, env.DEFAULT_DROP = 1, 1, "Log"
env.task = { delay = function(_, fn) fn() end }
luau.load(section("OpenableSystem", "openEvent.OnServerEvent:Connect", 'print("[OpenableSystem]'), { environment = env })()
callback(a, item)
callback(b, item)
assert(a.count == 3 and b.count == 3)

-- Два игрока держат одну кнопку. Первый отпустил, второй продолжает.
local threads = {}
env.task = { spawn = function(fn)
	local t = coroutine.create(fn)
	table.insert(threads, t)
	assert(coroutine.resume(t))
end, wait = coroutine.yield }
env.notifyEvent = { FireClient = function() end }
local now = 0
env.os = { clock = function() return now end }
env.OilCanister = luau.load(fs.readFile("src/ReplicatedStorage/OilCanister.lua"),
	{ environment = { Color3 = require("@lune/roblox").Color3 } })()
env.OilCanister.REACH, env.OilCanister.POUR_RATE, env.OilCanister.POUR_TICK = 8, 10, 1
local begin, finish = luau.load(section("OilCanisterSystem", "local pouring = {}", "local function makePrompt")
	.. "\nreturn startPour, stopPour", { environment = env })()
local function vessel(n)
	return { get = function() return n end, set = function(v) n = v end,
		room = function() return 100 - n end, alive = function() return true end }
end
local tank, first, second = vessel(50), vessel(0), vessel(0)
begin(item, a, item, tank, first, {})
begin(item, b, item, tank, second, {})
assert(tank.get() == 50)
now = 1
finish(item, a)
assert(coroutine.resume(threads[1]))
assert(coroutine.resume(threads[2]))
assert(tank.get() == 30 and first.get() == 10 and second.get() == 10)
now = 2
assert(coroutine.resume(threads[2]))
assert(tank.get() == 20 and first.get() == 10 and second.get() == 20)
b.Parent = false
assert(coroutine.resume(threads[2]) and coroutine.status(threads[2]) == "dead")
print("PASS duo_interactions: частичный подбор, исчезающий сундук, два игрока у бака")
