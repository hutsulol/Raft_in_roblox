-- Lune: сервер создаёт подсказки, клиент выбирает цель по первому попаданию.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, P, Enum = R.Vector3, R.Vector2, R.Enum
local function loadModule(name, env)
	return luau.load(fs.readFile("src/ReplicatedStorage/" .. name .. ".lua"), {environment = env})()
end
local oil = loadModule("OilCanister", {Color3 = R.Color3})
local aim = loadModule("InteractionAim", {Enum = Enum, RaycastParams = {new = function() return {} end}})
local function new(kind, name, parent)
	local obj = R.Instance.new(kind)
	obj.Name, obj.Parent = name, parent
	return obj
end
R.implementMethod("Instance", "WaitForChild", function(self, name) return self:FindFirstChild(name) end)

local source = fs.readFile("src/ServerScriptService/OilCanisterSystem.server.lua")
local function section(first, last)
	local start = assert(source:find(first, 1, true))
	return source:sub(start, assert(source:find(last, start, true)) - 1)
end
local makePrompt, setupTank = luau.load(section("local function makePrompt", "local function setupSource")
	.. section("local function setupTank", "local dst = tankVessel(tank)")
	.. "return prompt end\nreturn makePrompt, setupTank", {environment = {
		Instance = R.Instance, Vector2 = P, OilCanister = oil,
	}})()
local raft = new("Model", "Raft")
local tank = new("Model", "OilBarrel_SCENE", raft)
local funnel = new("Part", "Oil_funnel", tank)
local shell = new("MeshPart", "Shell", new("Model", "Barrel", tank))
local mill = new("Model", "TideMill", raft)
local motor = new("Part", "Motor", mill)
local press = new("Part", "Body", mill)
local purifier = new("Part", "Bowl", new("Model", "Purifier", raft))
local planter = new("Part", "Base", new("Model", "Raft_planter", raft))
local wall = new("Part", "Wall", raft)
local barrelPrompt = setupTank(tank)
local motorPrompt = setupTank(new("Folder", "OilTank", raft))
local boatPrompt = makePrompt(new("Part", "Cargo_Fuel"), oil.PROMPT_TEXT, oil.PROMPT_OBJECT)
local tag = oil.TANK_PROMPT_TAG
assert(barrelPrompt:HasTag(tag) and barrelPrompt.Parent == funnel)
assert(motorPrompt:HasTag(tag) and motorPrompt.Parent == motor and motor.CanQuery)
assert(not boatPrompt:HasTag(tag))
barrelPrompt:RemoveTag(tag)
funnel.CanQuery = false
setupTank(tank)
assert(barrelPrompt:HasTag(tag) and funnel.CanQuery and #funnel:GetChildren() == 1)

local function signal()
	return {Connect = function(self, fn) self.fire = fn end}
end
local render, tap, added, removed = signal(), signal(), signal(), signal()
local tags = {}
function tags:GetTagged(key) assert(key == tag) return {barrelPrompt} end
function tags:GetInstanceAddedSignal(key) assert(key == tag) return added end
function tags:GetInstanceRemovedSignal(key) assert(key == tag) return removed end
local character = new("Model", "Character")
local root = new("Part", "HumanoidRootPart", character)
root.Position, funnel.Position, motor.Position = V.zero, V.xAxis * 12, V.zAxis * 6
local tool = new("Tool", oil.TOOL_NAME, character)
local pointer, last, hit = P.new(140, 212), Enum.UserInputType.MouseMovement, shell
local input = {TouchTapInWorld = tap}
function input:GetMouseLocation() return pointer end
function input:GetLastInputType() return last end
local camera = {ViewportSize = P.new(1024, 768)}
local world = {CurrentCamera = camera}
local point
function camera:ViewportPointToRay(x, y)
	point = P.new(x, y)
	return {Origin = V.zero, Direction = V.zAxis}
end
function world:Raycast(_, direction, params)
	assert(direction == V.zAxis * 250 and params.FilterType == Enum.RaycastFilterType.Exclude)
	assert(#params.FilterDescendantsInstances == 1 and params.FilterDescendantsInstances[1] == character)
	return hit and {Instance = hit}
end
local services = {
	Players = {LocalPlayer = {Character = character}},
	RunService = {RenderStepped = render, IsServer = function() return false end},
	CollectionService = tags, UserInputService = input,
	ReplicatedStorage = {WaitForChild = function(_, name) return name end},
}
local modules = {OilCanister = oil, InteractionAim = aim, GamepadInput = loadModule("GamepadInput", {
	game = {GetService = function() return input end}, Enum = Enum,
})}
luau.load(fs.readFile("src/StarterPlayerScripts/OilTankScreen.client.lua"), {environment = {
	game = {GetService = function(_, name) return services[name] end}, workspace = world, Enum = Enum,
	require = function(name) return assert(modules[name]) end,
	task = {spawn = function() end}, -- экран с литрами здесь не нужен
}})()
local function check(prompt, part, expected)
	hit = part
	render.fire()
	assert(prompt.Enabled == expected, part and part.Name or "промах")
end
assert(not barrelPrompt.Enabled)
check(barrelPrompt, shell, true)
assert(point == pointer and barrelPrompt.ActionText == oil.TANK_PROMPT)
for _, neighbour in {purifier, planter, wall, press} do
	check(barrelPrompt, neighbour, false)
	check(barrelPrompt, funnel, true)
end
check(barrelPrompt, nil, false)
tank:SetAttribute("PlacementGhost", true)
check(barrelPrompt, shell, false)
tank:SetAttribute("PlacementGhost", nil)
root.Position = -V.xAxis
check(barrelPrompt, funnel, false)
root.Position = V.zero
tool.Name = "Cup"
check(barrelPrompt, purifier, false)
check(barrelPrompt, funnel, false)

-- Клик с пустой кружкой по чаше с пресной водой доходит до действия очистителя.
source = fs.readFile("src/StarterPlayerScripts/CupPurifier.client.lua")
tool:SetAttribute("CupState", "empty")
purifier.Parent:SetAttribute("WaterType", "fresh")
purifier.Parent:SetAttribute("WaterLevel", 1)
check(barrelPrompt, purifier, false)
local collected
luau.load(section("local function findPurifier", "local function onToolEquipped")
	.. section("function onPlaceClick()", "GamepadInput.onPrimary") .. "onPlaceClick()", {environment = {
		currentTool = tool, mouse = {Target = hit}, workspace = world,
		cupActionEvent = {FireServer = function(_, action, part)
			assert(action == "collectWater" and part == purifier)
			collected = true
		end},
	}})()
assert(collected)
tool.Parent = nil
check(barrelPrompt, shell, true)
check(barrelPrompt, planter, false)
removed.fire(barrelPrompt)
added.fire(motorPrompt)
check(motorPrompt, motor, false)
tool.Parent = character
check(motorPrompt, motor, false)
tool.Name = "Flamethrower"
last = Enum.UserInputType.Gamepad1
check(motorPrompt, motor, true)
assert(point == camera.ViewportSize / 2 and motorPrompt.ActionText == "Заправить огнемёт")
check(motorPrompt, press, false)
check(motorPrompt, purifier, false)
last = Enum.UserInputType.Touch
tap.fire(P.zero, true)
check(motorPrompt, motor, false)
tap.fire(P.new(42, 75), false)
check(motorPrompt, motor, true)
assert(point == P.new(42, 75))
tap.fire(P.zero, true)
check(motorPrompt, motor, true)
tap.fire(P.new(90, 90), false)
check(motorPrompt, planter, false)
print("PASS: fuel tank and motor aim, neighbours, reach, tools, mouse/gamepad/touch")
