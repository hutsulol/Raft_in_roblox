local Players = game:GetService("Players")
local rs = game:GetService("ReplicatedStorage")

local Config = require(rs:WaitForChild("WeaponUpgradeConfig"))
local RaftShake = require(rs:WaitForChild("RaftShake"))
local damageWithSource = require(script.Parent:WaitForChild("DamageWithSource"))

-- ─── Config ───
local MAX_HUNGER = 100
local HUNGER_DRAIN_AMOUNT = 2
-- ⚠️ ГОЛОД ИДЁТ РОВНО С ТОЙ ЖЕ СКОРОСТЬЮ, ЧТО И ЖАЖДА.
-- Держать равным THIRST_DRAIN_INTERVAL в ThirstSystem: 100 единиц уходят за один
-- световой день (380с), то есть 100/2 = 50 тиков по 7.6 секунды. Раньше здесь
-- стояло 58 секунд — полный запас таял почти шесть суток, и шкала сытости просто
-- не участвовала в игре: жажда мучила каждый день, голод не мучил никогда.
-- Меняешь одну — меняй и вторую, иначе они снова разъедутся.
--
-- Чем это оплачено: еды теперь нужно примерно столько же, сколько воды. Глоток
-- даёт 25 (DRINK_RESTORE), приём пищи — 20 (EAT_RESTORE ниже), значит за день
-- нужно около пяти порций. Класс «Выживший» так же вдвое замедляет расход.
local HUNGER_DRAIN_INTERVAL = 7.6 -- lose 2 hunger every 7.6s → ~100 за день
local EAT_RESTORE = 20
local HUNGER_DAMAGE = 0.625 -- damage per tick at 0 hunger (5 / 8)
local HP_REGEN_AMOUNT = 5 -- HP restored when eating
local GRAPE_REGROW_TIME = 20

local HP_REGEN_INTERVAL = 1 -- base: regen every 1 second
local HP_REGEN_PER_TICK = 1 -- heal 1 HP per tick (1% of 100 max)
local HP_REGEN_SLOW_MULT = 5 -- 5x slower when hunger < 50%

-- ─── Remote Events ───
local function getOrCreate(name)
	local e = rs:FindFirstChild(name)
	if not e then
		e = Instance.new("RemoteEvent")
		e.Name = name
		e.Parent = rs
	end
	return e
end

local hungerEvent = getOrCreate("HungerUpdate")
local bushActionEvent = getOrCreate("BushAction")

-- ─── Player Hunger Data ───
local hungerData = {}

-- Expose drain function for other systems (e.g. radiation)
_G.DrainHunger = function(player, amount)
	if hungerData[player] then
		hungerData[player] = math.max(0, hungerData[player] - amount)
		hungerEvent:FireClient(player, hungerData[player], MAX_HUNGER)
	end
end

-- Public helper for consumable systems (FoodSystem, future cookware…)
-- to refill hunger + optionally regen a slice of HP, mirroring the
-- effect the grape-eat path applies inline below.
_G.RestoreHunger = function(player, hungerAmount, hpAmount)
	hungerAmount = tonumber(hungerAmount) or 0
	if hungerData[player] and hungerAmount > 0 then
		hungerData[player] = math.min(MAX_HUNGER, hungerData[player] + hungerAmount)
		hungerEvent:FireClient(player, hungerData[player], MAX_HUNGER)
	end
	hpAmount = tonumber(hpAmount) or 0
	if hpAmount > 0 then
		local char = player.Character
		local hum  = char and char:FindFirstChildWhichIsA("Humanoid")
		if hum then
			hum.Health = math.min(hum.MaxHealth, hum.Health + hpAmount)
		end
	end
end

local function initPlayer(player)
	hungerData[player] = MAX_HUNGER
	hungerEvent:FireClient(player, hungerData[player], MAX_HUNGER)
end

Players.PlayerAdded:Connect(function(player)
	initPlayer(player)
	player.CharacterAdded:Connect(function()
		hungerData[player] = MAX_HUNGER
		hungerEvent:FireClient(player, MAX_HUNGER, MAX_HUNGER)
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	hungerData[player] = nil
end)

for _, player in Players:GetPlayers() do
	initPlayer(player)
	player.CharacterAdded:Connect(function()
		hungerData[player] = MAX_HUNGER
		hungerEvent:FireClient(player, MAX_HUNGER, MAX_HUNGER)
	end)
end

-- ─── Hunger Drain Loop ───
local function drainTicks(player, ticks)
	-- ВЫЖИВШИЙ (1 ур.): голод расходуется в 2 раза медленнее
	local drain = HUNGER_DRAIN_AMOUNT
	if Config.activeClassLevel(player, "survivor") >= 1 then drain = drain * 0.5 end
	_G.DrainHunger(player, drain * ticks)
end

-- При перемотке списываем сытость за полные сутки одним обновлением.
-- Урон от голодания остаётся только в живом цикле.
local skippedSeconds = 0
_G.SkipHungerTime = function(seconds)
	skippedSeconds += seconds
	local ticks = math.floor(skippedSeconds / HUNGER_DRAIN_INTERVAL)
	skippedSeconds -= ticks * HUNGER_DRAIN_INTERVAL
	for _, player in Players:GetPlayers() do
		drainTicks(player, ticks)
	end
end

task.spawn(function()
	while true do
		task.wait(HUNGER_DRAIN_INTERVAL)
		for _, player in Players:GetPlayers() do
			if hungerData[player] then
				drainTicks(player, 1)

				if hungerData[player] <= 0 then
					local char = player.Character
					if char then
						local hum = char:FindFirstChildWhichIsA("Humanoid")
						if hum and hum.Health > 0 then
							local sick = player:GetAttribute("RadiationSick")
							damageWithSource(hum, HUNGER_DAMAGE, sick and "голод при лучевой болезни" or "голод")
						end
					end
				end
			end
		end
	end
end)

-- ─── Disable default Roblox health regen ───
-- Remove the default "Health" script from each character
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(char)
		local defaultHealth = char:WaitForChild("Health", 3)
		if defaultHealth and defaultHealth:IsA("Script") then
			defaultHealth:Destroy()
		end
	end)
end)
for _, player in Players:GetPlayers() do
	player.CharacterAdded:Connect(function(char)
		local defaultHealth = char:WaitForChild("Health", 3)
		if defaultHealth and defaultHealth:IsA("Script") then
			defaultHealth:Destroy()
		end
	end)
	-- Also handle current character
	if player.Character then
		local defaultHealth = player.Character:FindFirstChild("Health")
		if defaultHealth and defaultHealth:IsA("Script") then
			defaultHealth:Destroy()
		end
	end
end

-- ─── Health Regen Loop (slowed when hunger < 50%) ───
task.spawn(function()
	while true do
		task.wait(HP_REGEN_INTERVAL)
		for _, player in Players:GetPlayers() do
			local char = player.Character
			if not char then continue end
			local hum = char:FindFirstChildWhichIsA("Humanoid")
			if not hum or hum.Health <= 0 or hum.Health >= hum.MaxHealth then continue end

			local hunger = hungerData[player] or 0
			local hungerRatio = hunger / MAX_HUNGER
			--[[ ⚠️ БЕЗ ЕДЫ ИЛИ БЕЗ ВОДЫ ЗДОРОВЬЕ НЕ ВОССТАНАВЛИВАЕТСЯ.
			     Раньше смотрели только на голод: с пустой шкалой воды игрок всё
			     равно отхиливался (владелец). Жажда живёт в ThirstSystem — берём
			     через _G.GetThirst; пока модуль не поднялся, считаем воду полной. ]]
			local thirst = (typeof(_G.GetThirst) == "function" and _G.GetThirst(player)) or 100
			local thirstRatio = thirst / 100

			-- пустой голод ИЛИ пустая жажда — регена нет вовсе
			if hunger <= 0 or thirst <= 0 then continue end

			-- Below 50% hunger or thirst: regen 5x slower (only heal every 5th tick)
			if hungerRatio < 0.5 or thirstRatio < 0.5 then
				-- Use a counter attribute to track slow ticks
				local counter = (player:GetAttribute("_regenCounter") or 0) + 1
				if counter < HP_REGEN_SLOW_MULT then
					player:SetAttribute("_regenCounter", counter)
					continue
				end
				player:SetAttribute("_regenCounter", 0)
			end

			hum.Health = math.min(hum.MaxHealth, hum.Health + HP_REGEN_PER_TICK)
		end
	end
end)

-- ─── Setup ClickDetector on a bush for grape picking ───
local function setupBushClickDetector(bush)
	local cd = bush:FindFirstChildWhichIsA("ClickDetector", true)
	if not cd then
		cd = Instance.new("ClickDetector")
		cd.MaxActivationDistance = 8
		if bush.PrimaryPart then
			cd.Parent = bush.PrimaryPart
		elseif bush:FindFirstChildWhichIsA("BasePart") then
			cd.Parent = bush:FindFirstChildWhichIsA("BasePart")
		else
			cd.Parent = bush
		end
	end

	cd.MouseClick:Connect(function(clickPlayer)
		if bush:GetAttribute("GrapesAvailable") == false then return end

		-- Bush must be on a watered garden bed to produce fruit
		local garden = bush.Parent
		if garden and garden:GetAttribute("IsGarden") and not garden:GetAttribute("IsWatered") then
			return
		end

		-- Hide grapes
		bush:SetAttribute("GrapesAvailable", false)
		local grapes = bush:FindFirstChild("grapes") or bush:FindFirstChild("Grapes")
		if grapes then
			if grapes:IsA("BasePart") then
				grapes.Transparency = 1
			elseif grapes:IsA("Model") then
				for _, p in grapes:GetDescendants() do
					if p:IsA("BasePart") then p.Transparency = 1 end
				end
			end
		end

		-- Give grape tool
		local grapeTool = Instance.new("Tool")
		grapeTool.Name = "[GRAPES]"
		grapeTool.CanBeDropped = false
		grapeTool.TextureId = "rbxassetid://137478230275649"
		grapeTool:SetAttribute("IsGrape", true)

		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Size = Vector3.new(1, 1, 1)
		handle.Color = Color3.fromRGB(100, 0, 150)
		handle.Shape = Enum.PartType.Ball
		handle.Parent = grapeTool

		local backpack = clickPlayer:FindFirstChild("Backpack")
		if backpack then
			grapeTool.Parent = backpack
		end

		-- Regrow (only if garden is watered)
		task.delay(GRAPE_REGROW_TIME, function()
			if not bush or not bush.Parent then return end

			local g = bush.Parent
			local isWatered = g and g:GetAttribute("IsGarden") and g:GetAttribute("IsWatered") == true

			if isWatered then
				bush:SetAttribute("GrapesAvailable", true)
				if grapes then
					if grapes:IsA("BasePart") then
						grapes.Transparency = 0
					elseif grapes:IsA("Model") then
						for _, p in grapes:GetDescendants() do
							if p:IsA("BasePart") then p.Transparency = 0 end
						end
					end
				end
			else
				-- Garden is dry; poll until it's watered again
				task.spawn(function()
					while bush and bush.Parent do
						task.wait(3)
						local g2 = bush.Parent
						if g2 and g2:GetAttribute("IsGarden") and g2:GetAttribute("IsWatered") == true then
							bush:SetAttribute("GrapesAvailable", true)
							if grapes then
								if grapes:IsA("BasePart") then
									grapes.Transparency = 0
								elseif grapes:IsA("Model") then
									for _, p in grapes:GetDescendants() do
										if p:IsA("BasePart") then p.Transparency = 0 end
									end
								end
							end
							break
						end
					end
				end)
			end
		end)
	end)
end

-- Bush seeds (Pineapple_Bush_Seed today) → equip-to-hand mapping.
-- Each entry: { template = "<RS Tool template name>", toolName = "<runtime name>" }.
-- Reusing existing seed Tool art skips needing a new asset; the
-- runtime rename lets CupPurifier / placeBush above recognise it as a
-- bush-placement Tool rather than a tree seed.
local BUSH_SEEDS = {
	Pineapple_Bush_Seed = {
		template = "Pineapple_Seed",
		toolName = "Pineapple_Bush_Seed",
	},
}

-- ─── Handle Actions ───
bushActionEvent.OnServerEvent:Connect(function(player, action, target)
	local char = player.Character
	if not char then return end

	if action == "eatGrape" then
		-- Player has [GRAPES] tool equipped, eats it
		local tool = char:FindFirstChildWhichIsA("Tool")
		if not tool then return end
		if tool.Name ~= "[GRAPES]" and tool.Name ~= "Grapes" then return end

		-- Restore hunger
		if hungerData[player] then
			hungerData[player] = math.min(MAX_HUNGER, hungerData[player] + EAT_RESTORE)
			hungerEvent:FireClient(player, hungerData[player], MAX_HUNGER)
		end

		-- Regenerate HP
		local hum = char:FindFirstChildWhichIsA("Humanoid")
		if hum then
			hum.Health = math.min(hum.MaxHealth, hum.Health + HP_REGEN_AMOUNT)
		end

		-- Destroy the grape tool
		tool:Destroy()

	elseif action == "placeBush" then
		-- Player places a bush on a garden bed. Two kinds are accepted:
		--   * Berry bush — equipped Tool is the "bush" / "Bush" stub
		--     crafted from the workbench.
		--   * Pineapple bush — equipped Tool is a Pineapple_Seed (the
		--     same Tool the player drops into the leaf bag); planting
		--     it on a regular Garden grows a harvestable PineApple
		--     bush instead of starting tree growth.
		local tool = char:FindFirstChildWhichIsA("Tool")
		if not tool then return end

		local templateName, finalBushName, questEvent
		if tool.Name == "bush" or tool.Name == "Bush" then
			templateName  = "bush"
			finalBushName = "Bush"
			questEvent    = "planted:BerryBush"
		elseif tool.Name == "Pineapple_Bush_Seed" then
			templateName  = "PineApple leaves"
			finalBushName = "PineApple leaves"
			questEvent    = "planted:PineappleBush"
		else
			return
		end

		-- target is the garden bed instance (sent from client). Must be
		-- a regular Garden — tree beds carry IsGarden=true too (the
		-- watering pipeline is shared) so we explicitly reject them
		-- here. Bushes belong on the small flat Garden, never on the
		-- tree-sized Bed_T.
		if not target or not target:IsA("Model") or not target:GetAttribute("IsGarden") then return end
		if target:GetAttribute("IsBedGardenForTree") then return end

		local raft = workspace:FindFirstChild("Raft")
		if not raft or not raft.PrimaryPart then return end

		-- Check garden doesn't already have a bush
		for _, child in target:GetChildren() do
			if child:GetAttribute("IsBush") then return end
		end

		local template = rs:FindFirstChild(templateName)
			or rs:FindFirstChild(templateName, true)
		if not template then
			warn(("HungerSystem: bush template %q not found in ReplicatedStorage"):format(templateName))
			return
		end

		local gardenIsWatered = target:GetAttribute("IsWatered") == true

		local bush = template:Clone()
		bush.Name = finalBushName
		bush:SetAttribute("IsBush", true)
		bush:SetAttribute("PlacedBy", player.UserId)
		-- GrapesAvailable is berry-specific (drives the hidden-when-dry
		-- grape-mesh logic below). The pineapple bush is harvested
		-- through FruitBushSystem instead — it picks the model up via
		-- the HarvestableFruitBush tag, applied automatically on parent.
		if templateName == "bush" then
			bush:SetAttribute("GrapesAvailable", gardenIsWatered)
		end

		-- Remove any existing scripts inside the bush
		for _, desc in bush:GetDescendants() do
			if desc:IsA("Script") or desc:IsA("LocalScript") then
				desc:Destroy()
			end
		end

		-- If garden is dry, hide grape parts so the berry bush looks
		-- fruitless. Pineapple bushes get their fruit-visibility logic
		-- from FruitBushSystem's cooldown loop instead, so skip there.
		if templateName == "bush" and not gardenIsWatered then
			local grapes = bush:FindFirstChild("grapes") or bush:FindFirstChild("Grapes")
			if grapes then
				if grapes:IsA("BasePart") then
					grapes.Transparency = 1
				elseif grapes:IsA("Model") then
					for _, p in grapes:GetDescendants() do
						if p:IsA("BasePart") then p.Transparency = 1 end
					end
				end
			end
		end

		-- Reset WorldPivot to identity rotation
		if bush:IsA("Model") then
			local bbCF = bush:GetBoundingBox()
			bush.WorldPivot = CFrame.new(bbCF.Position)
		end

		-- Position bush planted in garden bed. PivotTo lands the bush's
		-- pivot on the target CFrame, so we raise by half the bush's
		-- height to put its BOTTOM on the bed's top surface (mirrors
		-- the client ghost's positioning — otherwise the bush ends up
		-- half-sunken on textured meshes whose pivot sits at bbox
		-- centre).
		local gardenCF, gardenSize = target:GetBoundingBox()
		local _, bushSize = bush:GetBoundingBox()
		local topY = gardenCF.Position.Y + gardenSize.Y / 2
		local restYaw = raft.PrimaryPart:GetAttribute("RestYaw") or 0

		-- Apply template rotation for bush (same as client ghost)
		local bushBBCF = bush:GetBoundingBox()
		local bushTemplateRot = bushBBCF.Rotation

		bush:PivotTo(CFrame.new(gardenCF.Position.X, topY + bushSize.Y / 2, gardenCF.Position.Z) * CFrame.Angles(0, restYaw, 0) * bushTemplateRot)
		bush.Parent = target -- parent bush to the garden bed

		-- Quest hook: questEvent string is picked per-kind at the top so
		-- "planted:BerryBush" / "planted:PineappleBush" can be tracked
		-- separately by quest objectives.
		if questEvent and typeof(_G.OnQuestEvent) == "function" then
			pcall(_G.OnQuestEvent, player, questEvent, 1)
		end

		-- T13/T15/T16: snapshot velocity, force-anchor (templates may
		-- be unanchored), weld while anchored, then unanchor.
		-- T32: also set CanCollide = false on bush parts. PivotTo
		-- positions the bush's bbox centre at the garden's top
		-- surface, so the bush's lower half sits INSIDE the garden
		-- bed's soil parts. With both bush and garden welded to the
		-- raft and both colliding (same Raft group), Roblox's solver
		-- applies separation forces through their welds — those
		-- propagate as torque on the raft. Bushes are decorative +
		-- pickup-only (player clicks grapes to harvest), so collision
		-- isn't needed.
		local primary = raft.PrimaryPart
		local linVel = primary.AssemblyLinearVelocity
		local angVel = primary.AssemblyAngularVelocity

		for _, part in bush:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
			end
		end
		for _, part in bush:GetDescendants() do
			if part:IsA("BasePart") then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = part
				weld.Part1 = raft.PrimaryPart
				weld.Parent = part
			end
		end
		for _, part in bush:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = false
			end
		end

		primary.AssemblyLinearVelocity  = linVel
		primary.AssemblyAngularVelocity = angVel
		-- игрока на палубе сервером не удержать — просим его клиент (RaftShake)
		RaftShake.notify()

		-- Setup click detector for grape picking — berry bush only.
		-- Pineapple bushes are harvested via E (FruitBushSystem).
		if templateName == "bush" then
			setupBushClickDetector(bush)
		end

		-- Mark Consumed before Destroy so BushSeedSystem's refund hook
		-- (AncestryChanged → AddResourceToInventory) doesn't return
		-- the seed once we've successfully used it for placement.
		tool:SetAttribute("Consumed", true)
		tool:Destroy()

	elseif action == "equipBushSeed" then
		-- Inventory click on a bush-seed resource (Pineapple_Bush_Seed
		-- today) — clone the matching seed Tool, drop it into Backpack
		-- and force-equip into the player's hand. Refund hook on the
		-- Tool returns the resource if the player unequips without
		-- placing. Same architecture as FoodSystem; lives here so it
		-- shares the BushAction RemoteEvent (already created by the
		-- berry-bush flow above) and no extra ServerScriptService file
		-- needs to be added.
		local resourceName = target  -- second arg carries the resource name
		local spec = type(resourceName) == "string" and BUSH_SEEDS[resourceName]
		if not spec then return end

		local backpack = player:FindFirstChild("Backpack")
		if not backpack then return end

		local inv = _G.GetInventory and _G.GetInventory(player) or {}
		if (inv[resourceName] or 0) <= 0 then return end

		-- Find the asset the user authored. Try the exact bush-seed
		-- toolName first (preferred — matches what we're about to
		-- equip), fall back to the older template name, then case-
		-- insensitive sweep so different spellings ("Pineapple_seed",
		-- "Pineapple_Seed", "Pineapple_Bush_Seed") all resolve.
		local function findAsset(name)
			local hit = rs:FindFirstChild(name) or rs:FindFirstChild(name, true)
			if hit then return hit end
			local lowerTarget = name:lower()
			for _, desc in rs:GetDescendants() do
				if (desc:IsA("Tool") or desc:IsA("Model"))
					and desc.Name:lower() == lowerTarget then
					return desc
				end
			end
			return nil
		end

		local source = findAsset(spec.toolName) or findAsset(spec.template)
		if not source then
			warn(("[HungerSystem] bush-seed asset %q / %q not found in RS"):format(spec.toolName, spec.template))
			return
		end

		-- Build (or clone) a Tool that wraps the asset. Roblox refuses
		-- to equip a Tool that has no BasePart named "Handle", and that
		-- silent rejection was the root cause of the last symptom —
		-- the slot icon flipped to the generic log fallback because
		-- the Tool sat in Backpack instead of moving into Character.
		local tool
		if source:IsA("Tool") then
			tool = source:Clone()
			tool.Name = spec.toolName
		else  -- Model
			tool = Instance.new("Tool")
			tool.Name = spec.toolName
			local cloned = source:Clone()
			for _, child in cloned:GetChildren() do
				child.Parent = tool
			end
			cloned:Destroy()
		end

		-- Ensure a Handle exists. Either rename the first BasePart, or
		-- synthesise an invisible one so EquipTool can't fail on this
		-- branch even for a parts-less placeholder asset.
		if not tool:FindFirstChild("Handle") then
			local firstPart = tool:FindFirstChildWhichIsA("BasePart", true)
			if firstPart then
				firstPart.Name = "Handle"
			else
				local handle = Instance.new("Part")
				handle.Name = "Handle"
				handle.Size = Vector3.new(0.5, 0.5, 0.5)
				handle.Transparency = 1
				handle.CanCollide = false
				handle.Parent = tool
			end
		end

		if _G.RemoveResourceFromInventory then
			_G.RemoveResourceFromInventory(player, resourceName, 1)
		end
		if _G.SendInventory then _G.SendInventory(player) end

		tool:SetAttribute("BushSeedResource", resourceName)
		tool:SetAttribute("OwnerUserId", player.UserId)
		tool.CanBeDropped = false
		tool.Parent = backpack

		local humanoid = char:FindFirstChildOfClass("Humanoid")
		if humanoid then
			pcall(function() humanoid:UnequipTools() end)
			pcall(function() humanoid:EquipTool(tool) end)
		end

		tool.Equipped:Once(function()
			tool:SetAttribute("Ready", true)
		end)
		tool.AncestryChanged:Connect(function(_, newParent)
			-- AncestryChanged fires multiple times during the rapid
			-- Character → Backpack → nil sequence triggered when the
			-- player hot-swaps Tools. Gate with a Refunded flag so the
			-- inventory only gets ONE seed back, not one per event.
			if tool:GetAttribute("Refunded") then return end
			if not tool:GetAttribute("Ready") then return end
			if tool:GetAttribute("Consumed") then return end
			if newParent == nil or (newParent and newParent:IsA("Backpack")) then
				tool:SetAttribute("Refunded", true)
				task.defer(function()
					if _G.AddResourceToInventory and player and player.Parent then
						_G.AddResourceToInventory(player, resourceName, 1, nil, true)
						if _G.SendInventory then _G.SendInventory(player) end
					end
					if tool.Parent then tool:Destroy() end
				end)
			end
		end)
	end
end)
-- СЕЙВ: голод переживает выход из игры
_G.GetHunger = function(player) return hungerData[player] end
_G.SetHunger = function(player, v)
	v = tonumber(v); if not v then return end
	hungerData[player] = math.clamp(v, 0, MAX_HUNGER)
	hungerEvent:FireClient(player, hungerData[player], MAX_HUNGER)
end
