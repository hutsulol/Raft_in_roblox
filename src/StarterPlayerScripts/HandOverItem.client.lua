-- Одна локальная подсказка для ближайшего живого напарника.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Transfer = require(RS:WaitForChild("ItemTransfer"))
local GamepadInput = require(RS:WaitForChild("GamepadInput"))
local equip = require(RS:WaitForChild("OceanGear"):WaitForChild("Equip"))
local remote = RS:WaitForChild("HandOverItem")
local me = Players.LocalPlayer

local function held()
	if equip.busy() or not Transfer.liveRoot(me) then return nil end
	local tool = me.Character:FindFirstChildOfClass("Tool")
	if tool then return if Transfer.canDrop(tool) then tool else nil end
	local name, index = me:GetAttribute("HeldCargo"), me:GetAttribute("HeldCargoSlot")
	local slot = index and _G.InventorySlotData and _G.InventorySlotData[index]
	if name and slot and slot == equip.selectedStack and slot.name == name then return name, index end
	return nil
end

local function nearest()
	local root = Transfer.liveRoot(me)
	if not root then return nil end
	local best, distance = nil, Transfer.DISTANCE
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local other = char and char:FindFirstChild("HumanoidRootPart")
		if p == me or not other then continue end
		local d = (root.Position - other.Position).Magnitude
		-- Уступаем спасению даже когда рядом стоит ещё один, здоровый игрок.
		local rescue = other:FindFirstChild("RescuePrompt")
		if rescue and rescue.Enabled and d <= rescue.MaxActivationDistance then return nil end
		if d <= distance and Transfer.near(me, p) and p:GetAttribute("RaftSaveApplied")
			and not p:GetAttribute("LoadingGuestItems") then
			best, distance = p, d
		end
	end
	return best
end

local prompt, item, slot
local function refresh()
	local current, index = held()
	local target = current and me:GetAttribute("RaftSaveApplied") and not me:GetAttribute("LoadingGuestItems") and nearest()
	local root = target and target.Character:FindFirstChild("HumanoidRootPart")
	if prompt and prompt.Parent == root and root and current == item and index == slot then return end
	if prompt then prompt:Destroy() prompt = nil end
	if not root then return end

	local char, other = me.Character, target.Character
	item, slot = current, index
	local action = Instance.new("ProximityPrompt")
	action.Name = "HandOverPrompt"
	action.ActionText = "Передать"
	action.ObjectText = target.DisplayName
	action.KeyboardKeyCode = Enum.KeyCode.G
	action.GamepadKeyCode = Enum.KeyCode.DPadRight
	action.ClickablePrompt = true
	action.RequiresLineOfSight = false
	action.MaxActivationDistance = Transfer.DISTANCE
	action.HoldDuration = 0.35
	action.Triggered:Connect(function()
		-- Крестовина вправо в диалоге выбирает ответ.
		if _G.DialoguePadFocus and _G.DialoguePadFocus() and GamepadInput.active() then return end
		local now, i = held()
		if prompt == action and now == current and i == index and nearest() == target then
			remote:FireServer(char, other, current, index)
		end
	end)
	prompt = action
	action.Parent = root
end

local elapsed = 0
Run.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.1 then return end
	elapsed = 0
	refresh()
end)
