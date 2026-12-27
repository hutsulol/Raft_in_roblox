-- Only the highlighted middle whorl can be taken. Stalks and reef grass stay put.
local RS = game:GetService("ReplicatedStorage")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local trade = RS:WaitForChild("OceanGear"):WaitForChild("Trade")
local REACH, CONTACT, RECOVERY = 5.5, .36, .65
local busy = {}

local function isWhorl(part)
	local reef = part.Parent
	return part.Name == "CanopyKelp" and part:IsA("MeshPart") and reef and reef.Name == "Reef"
		and reef.Parent and reef.Parent.Name == "Vegetation" and part:IsDescendantOf(workspace)
		and part.Transparency < 1
end

local function reachable(player, character, part, reach)
	if not character or player.Character ~= character or not isWhorl(part) then return false end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local head = character:FindFirstChild("Head")
	local water = workspace:GetAttribute("WaterY")
	if not water or not root or not head or not hum or hum.Health <= 0 or hum.Sit then return false end
	if part.Position.Y >= water or root.Position.Y > water + .5 then return false end
	if (part.Position - root.Position).Magnitude > reach then return false end
	local lines = workspace:FindFirstChild("FishingLines")
	if lines and lines:FindFirstChild(tostring(player.UserId)) then return false end
	local test = RaycastParams.new()
	test.FilterDescendantsInstances = {character}
	test.IgnoreWater = true
	test.RespectCanCollide = true
	return not workspace:Raycast(head.Position, part.Position - head.Position, test)
end

local function room(player)
	if not _G.GetInventoryCapacity or not _G.AddResourceToInventory then return false end
	if _G.GetInventoryCapacity(player, "Seaweed") >= 1 then return true end
	trade:FireClient(player, "Notice", "В рюкзаке нет места для водорослей")
	return false
end

local function install(part)
	if part.Name ~= "CanopyKelp" or not isWhorl(part) or part:FindFirstChild("PickSeaweed") then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickSeaweed"
	prompt.KeyboardKeyCode = Enum.KeyCode.R
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ObjectText = "Водоросли"
	prompt.ActionText = "Собрать"
	prompt.RequiresLineOfSight = false -- the authoritative ray ignores the water volume
	prompt.MaxActivationDistance = REACH
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		if busy[player] or player:GetAttribute("ReefMining") or not prompt.Enabled or not reachable(player, character, part, REACH + .5) then return end
		if not room(player) then return end
		-- Reserve before the reach. Two swimmers cannot take the same leaves.
		busy[player] = true
		player:SetAttribute("PickingKelp", true)
		prompt.Enabled = false
		local token = workspace:GetServerTimeNow()
		trade:FireAllClients("KelpReach", player, token, part, CONTACT)
		task.delay(CONTACT, function()
			local ok = false
			-- Allow a little drift, without pinning a swimmer to the seabed.
			if player.Parent and reachable(player, character, part, REACH + 2) and room(player) then
				ok = _G.AddResourceToInventory(player, "Seaweed", 1, part.Position) == 1
			end
			trade:FireAllClients("KelpGrip", player, token, ok)
			if ok then
				part:Destroy()
			elseif prompt.Parent then
				prompt.Enabled = true
			end
			task.delay(RECOVERY, function()
				busy[player] = nil
				if player.Parent then player:SetAttribute("PickingKelp", nil) end
			end)
		end)
	end)
	prompt.Parent = part
end

workspace.DescendantAdded:Connect(install)
for _,island in workspace:GetChildren() do
	local plants = island:FindFirstChild("Vegetation")
	local reef = plants and plants:FindFirstChild("Reef")
	if reef then
		for _,part in reef:GetChildren() do install(part) end
	end
end
