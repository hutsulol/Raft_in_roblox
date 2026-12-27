local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local function section(path, first, last)
	local src = fs.readFile("src/" .. path .. ".lua")
	local i = assert(src:find(first, 1, true))
	return src:sub(i, assert(src:find(last, i, true)) - 1)
end
local function module(name)
	return luau.load(fs.readFile("src/ReplicatedStorage/" .. name .. ".lua"),
		{ environment = { Color3 = R.Color3, ColorSequence = R.ColorSequence, CFrame = R.CFrame, Vector3 = R.Vector3 } })()
end
local oil, flame = module("OilCanister"), module("FlamethrowerDefs")
local function new(kind, name, parent)
	local o = R.Instance.new(kind)
	o.Name, o.Parent = name, parent
	return o
end
local world = new("Folder", "World")
local player = new("Player", "Player", world)
player.Character = new("Model", "Character", world)
local root = new("Part", "HumanoidRootPart", player.Character)
local bag = new("Backpack", "Backpack", player)
local can = new("Tool", oil.TOOL_NAME, bag)
local tank = new("Folder", "OilTank", world)
local motor = new("Part", "Motor", world)
motor.Position, root.Position = R.Vector3.zero, R.Vector3.zero
local source = new("Model", "Cargo_Fuel", world)
local boat = new("ProximityPrompt", "OilPrompt", new("Part", "Mesh", source))
local pump = new("ProximityPrompt", "OilPrompt", motor)
pump:AddTag(oil.TANK_PROMPT_TAG)
local prompts = {}
for _, name in { "PromptShown", "PromptHidden", "PromptButtonHoldBegan", "PromptButtonHoldEnded" } do
	prompts[name] = { Connect = function(self, fn) self.fire = fn end }
end
local now, thread = 0, nil
local env = {
	OilCanister = oil, Flame = flame, prompts = prompts, player = player, workspace = world,
	notifyEvent = { FireClient = function() end }, os = { clock = function() return now end },
	task = { wait = coroutine.yield, spawn = function(fn)
		thread = coroutine.create(fn)
		assert(coroutine.resume(thread))
	end },
}
local refresh = luau.load(section("StarterPlayerScripts/CanisterStatusUI.client", "local function duration", "local acc =")
	.. "return function() for p, holding in shown do if not holding then refresh(p) end end end",
	{ environment = env })()
source:SetAttribute(oil.SOURCE_LEFT_ATTR, 900)
prompts.PromptShown.fire(boat)
assert(boat.HoldDuration == 2.25)
prompts.PromptButtonHoldBegan.fire(boat)
can:SetAttribute(oil.ATTR_FILL, 2800)
refresh()
assert(boat.HoldDuration == 2.25)
prompts.PromptButtonHoldEnded.fire(boat)
refresh()
assert(boat.HoldDuration == 0.5)
prompts.PromptHidden.fire(boat)
can.Parent = player.Character
can:SetAttribute(oil.ATTR_FILL, 3000)
tank:SetAttribute(oil.TANK_ATTR, 0)
prompts.PromptShown.fire(pump)
assert(pump.HoldDuration == 7.5)
tank:SetAttribute(oil.TANK_ATTR, oil.TANK_CAPACITY - 50)
refresh()
assert(pump.HoldDuration == 0.125)
can.Parent = bag
local gun = new("Tool", flame.TOOL_NAME, player.Character)
refresh()
assert(pump.HoldDuration == 7.5)
gun:SetAttribute(flame.ATTR_FUEL, 2300)
refresh()
assert(pump.HoldDuration == 1.75)
tank:SetAttribute(oil.TANK_ATTR, 300)
refresh()
assert(pump.HoldDuration == 0.75)

local start, stop, vessel, reservoir = luau.load(section("ServerScriptService/OilCanisterSystem.server",
	"local function canisterVessel", "local function makePrompt")
	.. "return startPour, stopPour, canisterVessel, tankVessel", { environment = env })()
gun.Parent, can.Parent = bag, player.Character
local function check(fill, stored)
	assert(can:GetAttribute(oil.ATTR_FILL) == fill and oil.tankStored(tank) == stored)
end
local function begin() start(pump, player, motor, vessel(can), reservoir(tank), {}) end
tank:SetAttribute(oil.TANK_ATTR, 0)
begin()
check(3000, 0)
now = 2
assert(coroutine.resume(thread))
check(2200, 800)
now = 7.41
assert(coroutine.resume(thread))
now = 7.5
stop(pump, player)
stop(pump, player)
check(0, 3000)
can:SetAttribute(oil.ATTR_FILL, 3000)
for _ = 1, 10 do begin() stop(pump, player) end
check(3000, 3000)
begin()
now += 0.25
stop(pump, player)
check(2900, 3100)
begin()
root.Position = R.Vector3.xAxis * 20
now += 1
assert(coroutine.resume(thread))
check(2900, 3100)
root.Position = R.Vector3.zero
tank:SetAttribute(oil.TANK_ATTR, oil.TANK_CAPACITY - 37)
begin()
now += 10
stop(pump, player)
check(2863, oil.TANK_CAPACITY)
print("OK oil_pour")
