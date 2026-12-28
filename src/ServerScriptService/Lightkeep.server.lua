-- Shared expedition progress lives on the island, not on the player carrying the lens.
local RS = game:GetService("ReplicatedStorage")
if require(RS:WaitForChild("BuildInfo")).isLobby() then return end
local Map = require(RS:WaitForChild("MapDefs"))
local HammerTabs = require(RS:WaitForChild("HammerTabs"))
local hourly = Map.SOURCES_BY_SIZE.medium * Map.INCOME_PER_SOURCE
local function mount(island)
	if not island:IsA("Model") then return end
	if island.Name == "SmugglerIsle_SCENE" then
		local function flag()
			local owned = island:GetAttribute("Cleared") == true
			for _, part in island.Crane.Pennant:GetChildren() do
				if part.Name == "Cloth" then
					part.Color = if owned then Color3.fromRGB(28, 180, 161) else Color3.fromRGB(48, 36, 47)
				elseif part.Name == "Cross" then
					part.Transparency = if owned then 1 else 0
				end
			end
		end
		island:GetAttributeChangedSignal("Cleared"):Connect(flag)
		flag()
		return
	end
	if island.Name ~= "LightkeepIsle_SCENE" then return end
	local tower, wreck = island.Lighthouse, island.Wreck
	require(script.Parent.WorkerSites).register(island, island, "light", nil, island:GetAttribute("WorkerSite"), function()
		local coins = island:GetAttribute("BeaconIncome") or 0
		if coins == 0 then return 0, 0, "Маяк не горит" end
		return coins, 0
	end)
	local chest = tower.Supplies
	local index = "LightkeepStage"
	local stage = island:GetAttribute(index) or 0
	local closed = chest.Lid:GetPivot()
	local lightColor = Color3.fromRGB(255, 202, 105)

	local apply
	local function prompt(target, title, action, hold, expected)
		local p = Instance.new("ProximityPrompt")
		p.Name = "LightkeepAction"
		p.Enabled = true
		p.ObjectText, p.ActionText = title, action
		p.KeyboardKeyCode = Enum.KeyCode.R
		p.HoldDuration, p.MaxActivationDistance = hold, 8
		p.RequiresLineOfSight = false
		p.Triggered:Connect(function(player)
			if not p.Enabled or stage ~= expected or island.Parent ~= workspace then return end
			local ch = player.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if not root or not hum or hum.Health <= 0 or (root.Position-target.Position).Magnitude > 9 then return end
			if stage == 2 and not (_G.AddResourceToInventory and _G.SpawnResourceDrop) then return end
			p.Enabled = false
			-- Commit before any inventory call. Two players may finish holding R together.
			stage += 1
			island:SetAttribute(index, stage)
			p:Destroy()
			apply()
			if stage == 3 then
				local drop = chest.Latch.Position + Vector3.new(0, 2, 0)
				_G.AddResourceToInventory(player, "Iron_Ore", 2, drop)
				_G.AddResourceToInventory(player, "Rope", 2, drop)
			end
		end)
		p.Parent = target
	end

	apply = function()
		if stage == 0 then
			prompt(wreck.Lens.Glass, "Линза маяка", "Забрать линзу", .35, 0)
			return
		end
		if wreck:FindFirstChild("Lens") then wreck.Lens:Destroy() end
		island:SetAttribute("MapSeen", true)
		if stage == 1 then
			island:SetAttribute("KeepAlive", true)
			prompt(tower.Socket, ("Маяк · +%d за игровой час"):format(hourly), "Установить линзу", .85, 1)
			return
		end
		tower.Installed.Transparency = 0
		tower.Lamp.Material = Enum.Material.Neon
		tower.Lamp.Color = lightColor
		tower.Lamp.Glow.Color = lightColor
		tower.Lamp.Glow.Enabled = true
		tower.Lamproom.Transparency = .78
		island:SetAttribute("Cleared", true)
		workspace:SetAttribute(HammerTabs.ISLAND, true)
		island:SetAttribute("BeaconIncome", hourly)
		chest.Lid:PivotTo(closed * CFrame.new(0, 0, -1.16) * CFrame.Angles(math.rad(-103), 0, 0) * CFrame.new(0, 0, 1.16))
		chest.Cargo.Transparency = if stage == 2 then 0 else 1
		if stage == 2 then
			prompt(chest.Latch, "Ящик смотрителя", "Забрать припасы", .32, 2)
		end
	end
	island:SetAttribute(index, stage)
	apply()
end
workspace.ChildAdded:Connect(mount)
for _, island in workspace:GetChildren() do mount(island) end
