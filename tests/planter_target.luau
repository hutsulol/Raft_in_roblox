-- Lune: обработчики клиента и серверная посадка на заглушках Roblox.
local fs, luau, R = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, P, Enum = R.Vector3, R.Vector2, R.Enum
local Target = require("../src/ReplicatedStorage/PlanterTarget")
local defs = require("../src/ReplicatedStorage/CropDefs")
assert(Target.cropForSeed(defs, "Potato") == "Potato")
assert(Target.cropForSeed(defs, "Beet") == "Beet")
assert(not Target.cropForSeed(defs, "Beet_Cooked"))

local function part(kind, name, parent)
	local obj = R.Instance.new(kind)
	obj.Name, obj.Parent = name, parent
	return obj
end
local bed = part("Model", "Raft_planter")
local base = part("MeshPart", "Base", bed)
local crop = part("MeshPart", "Crop", bed)
local wall = part("Part", "Wall")
local root = part("Part", "HumanoidRootPart")
root.Position, base.Position = V.zero, V.new(14, 0, 0)
assert(Target.inReach(bed, root) and not Target.inReach(bed, nil))
assert(Target.fromHit(base) == bed and Target.fromHit(crop) == bed)
assert(not Target.fromHit(wall))
bed:SetAttribute("PlacementGhost", true)
assert(not Target.fromHit(base))
bed:SetAttribute("PlacementGhost", nil)
bed.Name = "Garden"
bed:SetAttribute("IsPlanter", true)
assert(Target.fromHit(crop) == bed)

local now, eats, calls = 10, 0, {}
local tool = {}
function tool:GetAttribute(k) return self[k] end
function tool:SetAttribute(k, v) self[k] = v end
function tool:Activate() eats += 1 end
function tool:Deactivate() end
function tool:Destroy() self.destroyed = true end
local char = {}
function char:FindFirstChild(name) if name == "HumanoidRootPart" then return root end end
function char:FindFirstChildWhichIsA(kind) if kind == "Tool" then return tool end end
local player = {Character = char, Name = "Gardener"}
function player:WaitForChild() return {WaitForChild = function() return nil end} end
-- Флаг должен быть выставлен до выдачи тула, без ожидания первого наведения.
local food = fs.readFile("src/ServerScriptService/FoodSystem.server.lua")
local equip = assert(food:find('tool:SetAttribute("FoodResource"', 1, true))
local give = assert(food:find("tool.Parent = backpack", equip, true))
local setup = luau.load("return function(tool, foodName)\n" .. food:sub(equip, give - 1) .. "end", {
	environment = {player = player, CropDefs = defs, PlanterTarget = Target, ensureEatAnimation = function() end},
})()
setup(tool, "Beet_Cooked")
assert(not tool.ManualActivationOnly)
setup(tool, "Beet")
assert(tool.ManualActivationOnly)
local function signal()
	return {Connect = function(self, fn) self.fire = fn end}
end
local render, tap, cas = signal(), signal(), {}
function cas:BindActionAtPriority(_, fn, _, _, mouse, pad)
	assert(mouse == Enum.UserInputType.MouseButton1 and pad == Enum.KeyCode.ButtonR2)
	self.fire = fn
end
local pointer, last = P.new(170, 216), Enum.UserInputType.MouseMovement
local input = {TouchTapInWorld = tap}
function input:GetMouseLocation() return pointer end
function input:GetLastInputType() return last end
local remote = {}
function remote:FireServer(action, model, intent)
	assert(action == "planterAct" and model == bed)
	table.insert(calls, intent)
end
local services = {
	Players = {LocalPlayer = player}, UserInputService = input, ContextActionService = cas,
	RunService = {RenderStepped = render, IsServer = function() return false end},
	ReplicatedStorage = {WaitForChild = function(_, name) return name == "GardenAction" and remote or name end},
}
local camera = {ViewportSize = P.new(1024, 768)}
local world = {CurrentCamera = camera}
function camera:ViewportPointToRay(x, y)
	return {Origin = P.new(x, y), Direction = V.zAxis}
end
function world:Raycast(origin, _, params)
	assert(params.FilterDescendantsInstances[1] == char)
	if origin == P.new(170, 216) or origin == P.new(512, 384) or origin == P.new(81, 92) then
		return {Instance = base}
	end
	return {Instance = wall}
end
local objects = {}
local aim = luau.load(fs.readFile("src/ReplicatedStorage/InteractionAim.lua"), {environment = {
	Enum = Enum, RaycastParams = {new = function() return {} end},
}})()
luau.load(fs.readFile("src/StarterPlayerScripts/PlanterInteract.client.lua"), {environment = {
	game = {GetService = function(_, name) return services[name] end}, workspace = world,
	Instance = {new = function(kind) objects[kind] = {} return objects[kind] end},
	Enum = Enum, Color3 = R.Color3, Vector2 = P, UDim2 = R.UDim2, RaycastParams = {new = function() return {} end},
	os = {clock = function() return now end},
	require = function(name)
		if name == "GamepadInput" then return {active = function() return last == Enum.UserInputType.Gamepad1 end} end
		if name == "PlanterTarget" then return Target end
		if name == "InteractionAim" then return aim end
		if name == "HudDock" then return {keepAbove = function() end} end
	end,
}})()
local function press(key)
	now += 1
	return cas.fire("PlanterClick", Enum.UserInputState.Begin, {KeyCode = key})
end
-- Клик до первого кадра, наведение с кружкой и смена цели между кадрами.
assert(press() == Enum.ContextActionResult.Sink and calls[1] == "water")
tool.CupState = "fresh"
render.fire()
assert(objects.Highlight.Adornee == bed and objects.ImageLabel.Visible)
assert(objects.ImageLabel.Position == R.UDim2.fromOffset(170, 216))
tool.CupState = nil
pointer = P.new(170, 180)
press()
assert(eats == 1 and #calls == 1)
render.fire()
assert(not objects.Highlight.Enabled and not objects.ImageLabel.Visible)
bed:SetAttribute("Watered", true)
pointer = P.new(170, 216)
press()
assert(calls[2] == "plant" and eats == 1)
render.fire()
assert(objects.TextLabel.Text == "Посадите что-то в грядку")
-- Нажатие по грядке не переходит в еду даже при отказе или повторе.
cas.fire("PlanterClick", Enum.UserInputState.Begin, {})
base.Position = V.new(14.1, 0, 0)
press()
base.Position = V.zero
bed:SetAttribute("Crop", "Beet")
press()
assert(#calls == 2 and eats == 1)
bed:SetAttribute("Ripe", true)
pointer, last = P.zero, Enum.UserInputType.Gamepad1
render.fire()
assert(objects.Highlight.Adornee == bed)
press(Enum.KeyCode.ButtonR2)
assert(calls[3] == "harvest")
last, now = Enum.UserInputType.Touch, now + 1
bed:SetAttribute("Crop", nil)
tap.fire(P.zero, true)
tap.fire(P.new(81, 92), false)
assert(calls[4] == "plant" and #calls == 4 and eats == 1)
tap.fire(P.zero, false)
assert(eats == 2 and #calls == 4)

-- Прогоняем именно ветку сервера: нельзя повторно списать уже съеденное семя.
local source = fs.readFile("src/ServerScriptService/PlanterService.server.lua")
local start = assert(source:find("local function intentAllows", 1, true))
local stop = assert(source:find("gardenActionEvent.OnServerEvent", start, true))
local state, credits = {watered = true}, 0
local interact = luau.load(source:sub(start, stop - 1) .. "\nreturn PlanterInteract", {environment = {
	planters = {[bed] = state}, Target = Target, Defs = defs, LOG_TAG = "[Test]",
	publishState = function() end, isRipe = function() return false end,
	_G = {OnQuestEvent = function(p, key, count)
		if p == player and key == "planted:Beet" then credits += count end
	end},
}})()
tool.Consumed = true
interact(bed, player, "plant")
assert(not state.crop and not tool.destroyed and credits == 0)
tool.Consumed = nil
interact(bed, player, calls[4])
interact(bed, player, calls[4])
assert(state.crop == "Beet" and tool.Consumed and tool.destroyed and credits == 1)
print("PASS: planter aim, click/tap/R2, seed activation and server quest credit")
