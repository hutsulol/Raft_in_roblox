-- RewardSystem.server.lua
-- Grants the building won in the post-wave reward roll (RewardRoll.client.lua).
-- The win is a placeable Tool (same shape CraftingSystem makes), handed over with
-- _G.GiveToolOrDrop — it slots into the hotbar, or drops/vanishes if there's no
-- room. The Cannon then places via the existing CanonPlacer; the AA via its placer.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UpgradeConfig = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))

-- name → hotbar icon for the granted tool
local PLACEABLES = UpgradeConfig.Guns.icons

local claimEvent = ReplicatedStorage:FindFirstChild("RewardClaim")
if not claimEvent then
	claimEvent = Instance.new("RemoteEvent")
	claimEvent.Name = "RewardClaim"
	claimEvent.Parent = ReplicatedStorage
end

-- Build the placeholder tool EXACTLY like CraftingSystem does, so it equips and
-- places through the same CanonPlacer / CanonSystem path as a crafted one.
local function makePlaceableTool(name, icon)
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.CanBeDropped = false
	if icon then tool.TextureId = icon end
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(1, 1, 1)
	handle.Transparency = 1
	handle.Parent = tool
	return tool
end

--[[ ⚠️ ВЫИГРЫШ РОЛЛИТ СЕРВЕР, КЛИЕНТ ЕГО ТОЛЬКО ЗАБИРАЕТ (аудит 2026-11-22, п.2).
     Здесь выдавалось всё, что клиент назвал: `RewardClaim:FireServer("Cannon")` в
     цикле давал бесконечные пушки без всякой волны. Теперь RewardCrate при
     доставке ящика зовёт _G.RollRewardCrate: победитель выбирается тут и
     ложится в очередь игрока; claim выдаёт только то, что в очереди, и вычёркивает.
     «Выбросить» на клиенте сервер не слышит — выигрыш остаётся в очереди до
     выхода игрока; забрать его второй раз всё равно нельзя. ]]
_G.MakeRewardWeapon = function(name)
	if UpgradeConfig.Guns.defense.supply[name] then return end
	if PLACEABLES[name] then return makePlaceableTool(name, PLACEABLES[name]) end
end

local RewardRollPool = require(ReplicatedStorage:WaitForChild("RewardRollPool"))
local rng = Random.new()
local pending = {}   -- [player] = { "Cannon", ... } — выигрыши, ещё не забранные

_G.RollRewardCrate = function(plr, night)
	if not plr:GetAttribute("RaftSaveApplied") then return end
	local winner = RewardRollPool.pick(RewardRollPool.build(plr, night), rng)
	if not winner then return nil end
	if UpgradeConfig.Guns.defense.enabled then
		-- Несколько кораблей одной волны и выход посреди анимации не дублируют награду.
		local save=_G.DefenseSave
		local n=tonumber(night) or 1
		if not save or (save.lastRoll or 0)>=n or not _G.DefenseReward then return end
		if not _G.DefenseReward(winner.name,plr) then return end
		save.lastRoll=n
		return winner.name
	end
	pending[plr] = pending[plr] or {}
	table.insert(pending[plr], winner.name)
	print(("[Reward] %s: ящик ночи %s → %s"):format(plr.Name, tostring(night), winner.name))
	return winner.name
end

Players.PlayerRemoving:Connect(function(plr) pending[plr] = nil end)

claimEvent.OnServerEvent:Connect(function(plr, itemName)
	if not plr:GetAttribute("RaftSaveApplied") then return end
	if type(itemName) ~= "string" then return end
	if UpgradeConfig.Guns.defense.enabled then return end
	local icon = PLACEABLES[itemName]
	if not icon then return end -- only the known buildings can be claimed
	local list = pending[plr]
	local idx = list and table.find(list, itemName)
	if not idx then
		warn(("[Reward] %s просит %s без выигрыша — отказ"):format(plr.Name, itemName))
		return
	end
	table.remove(list, idx)   -- вычёркиваем ДО выдачи: повторный запрос уже не пройдёт
	-- Заблокированную пушку выдать нельзя, даже если клиент попросил напрямую:
	-- разблокировка покупается в лобби (атрибут WUnlock_<id>), сервер — истина.
	if not UpgradeConfig.isUnlocked(plr, itemName) then
		warn(("[Reward] %s просит заблокированную %s — отказ"):format(plr.Name, itemName))
		return
	end
	local tool = makePlaceableTool(itemName, icon)
	if _G.GiveToolOrDrop then
		_G.GiveToolOrDrop(plr, tool) -- slots into the hotbar, or drops if there's no room
	else
		local bp = plr:FindFirstChildOfClass("Backpack")
		if bp then tool.Parent = bp else tool:Destroy() end
	end
	if _G.SendInventory then _G.SendInventory(plr) end -- refresh the hotbar/inventory
end)
