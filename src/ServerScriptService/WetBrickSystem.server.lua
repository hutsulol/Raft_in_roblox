local RS = game:GetService("ReplicatedStorage")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local Tween = game:GetService("TweenService")
local Bricks = require(RS:WaitForChild("Bricks"))
local PlaceCheck = require(RS:WaitForChild("PlaceCheck"))
local action = RS:FindFirstChild("WetBrickAction") or Instance.new("RemoteEvent")
action.Name = "WetBrickAction"
action.Parent = RS
local raft = workspace:WaitForChild("Raft")
local deck = raft:WaitForChild("OceanDeck")
local tracked = setmetatable({}, {__mode="k"})

local function liveRoot(player)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health<=0 or hum.Sit then return end
	return ch:FindFirstChild("HumanoidRootPart")
end

local function markReady(model)
	if model.Parent ~= raft then return end
	model.Name = "Dry_Brick"
	model:SetAttribute("IsDry", true)
	model:SetAttribute("DryAt", nil)
	for _,part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Material = Enum.Material.Sandstone
			part.Color = Bricks.finish(part,1)
		end
	end
	local handle = model.PrimaryPart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TakeBrick"
	prompt.ActionText, prompt.ObjectText = "Забрать", "Сухой кирпич"
	prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.R, Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight, prompt.HoldDuration = 8, false, 0
	prompt.Parent = handle
	prompt.Triggered:Connect(function(player)
		local root = liveRoot(player)
		if not prompt.Enabled or model.Parent~=raft or not root or (root.Position-handle.Position).Magnitude>8.5 then return end
		if not _G.GetInventoryCapacity or not _G.AddResourceToInventory then return end
		if _G.GetInventoryCapacity(player, "Dry_Brick") < 1 then
			RS.OceanGear.Trade:FireClient(player,"Notice","Освободи место в рюкзаке для кирпича")
			return
		end
		prompt.Enabled = false
		if _G.AddResourceToInventory(player,"Dry_Brick",1,handle.Position)==1 then
			model:Destroy()
		else
			prompt.Enabled = true
		end
	end)
end

-- Save restoration also adds a model to the raft. DryAt is a Unix timestamp
-- so the drying period can finish while the player is away.
local function watch(model)
	if not model:GetAttribute("IsWetBrick") or tracked[model] or not model:IsA("Model") or not model.PrimaryPart then return end
	tracked[model] = true
	local remaining = math.clamp((model:GetAttribute("DryAt") or 0)-workspace:GetServerTimeNow(),0,Bricks.dryTime)
	if model:GetAttribute("IsDry") or remaining<=0 then markReady(model) return end
	local tween = TweenInfo.new(remaining, Enum.EasingStyle.Linear)
	for _,part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = Bricks.finish(part,1-remaining/Bricks.dryTime)
			Tween:Create(part,tween,{Color=Bricks.finish(part,1)}):Play()
		end
	end
	task.delay(remaining,markReady,model)
end
raft.ChildAdded:Connect(watch)
for _,model in raft:GetChildren() do watch(model) end

local last = setmetatable({}, {__mode="k"})
action.OnServerEvent:Connect(function(player, verb, offset, turn)
	if verb~="placeWetBrick" or typeof(offset)~="Vector3" or typeof(turn)~="number" or turn%1~=0 or turn<0 or turn>3 then return end
	local root = liveRoot(player)
	if not root or player:GetAttribute("HeldCargo")~="Wet_Brick" or player.Character:FindFirstChildOfClass("Tool") then return end
	local now = workspace:GetServerTimeNow()
	if now < (last[player] or 0) then return end
	last[player] = now+.16
	local pose = Bricks.pose(raft,deck.CFrame:PointToWorldSpace(offset),turn,root)
	if not pose or not _G.RemoveResourceFromInventory then return end
	local model = Bricks.model(false)
	model:PivotTo(pose)
	if PlaceCheck.refuseIfBlocked(model,raft,player) then return end
	if _G.RemoveResourceFromInventory(player,"Wet_Brick",1)~=1 then model:Destroy() return end
	model:SetAttribute("IsWetBrick",true)
	model:SetAttribute("IsDry",false)
	model:SetAttribute("DryAt",now+Bricks.dryTime)
	for _,part in model:GetChildren() do
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = deck, part, part
		part.Anchored = false
	end
	model.Parent = raft
	_G.SendInventory(player)
	action:FireClient(player,"placed")
end)