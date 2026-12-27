-- VillagersCurrency.server.lua
-- Валюта «жители/наёмники» (Villagers): население острова, которое тратится на
-- постройку/прокачку пассивных ферм. Пока системы захвата островов нет — у каждого
-- игрока по стандарту START_VILLAGERS (20).
--
-- Хранится как АТРИБУТ игрока player:GetAttribute("Villagers") — он автоматически
-- реплицируется на клиент (HUD читает его). Глобальный API для других серверных
-- систем (борд фермы и т.п.):
--   _G.GetVillagers(player)        -> number
--   _G.AddVillagers(player, n)     -> новое значение
--   _G.SpendVillagers(player, n)   -> true, если хватило и списали; иначе false

local Players = game:GetService("Players")

local START_VILLAGERS = 20

local function ensure(player)
	if player:GetAttribute("Villagers") == nil then
		player:SetAttribute("Villagers", START_VILLAGERS)
	end
end

Players.PlayerAdded:Connect(ensure)
for _, p in ipairs(Players:GetPlayers()) do
	ensure(p)
end

_G.GetVillagers = function(player)
	return player:GetAttribute("Villagers") or 0
end

-- NaN/inf в жителях = бесконечная валюта (у NaN проверка `have < n` ложна)
local function finite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

_G.AddVillagers = function(player, n)
	if n ~= nil and not finite(n) then return player:GetAttribute("Villagers") or 0 end
	local v = (player:GetAttribute("Villagers") or 0) + (n or 0)
	player:SetAttribute("Villagers", v)
	return v
end

_G.SpendVillagers = function(player, n)
	n = n or 0
	if not finite(n) or n < 0 then return false end
	local have = player:GetAttribute("Villagers") or 0
	if not finite(have) then return false end
	if have < n then
		return false
	end
	player:SetAttribute("Villagers", have - n)
	return true
end

--====================================================
-- Награда за зачистку острова (+жители)
--====================================================
--[[ ⚠️ ПРАВО НА НАГРАДУ ДАЁТ СЕРВЕР, КЛИЕНТ ВЫБИРАЕТ ТОЛЬКО МОМЕНТ (аудит 2026-11-22, п.3).
     Было: клиент слал IslandClearedReward, и сервер начислял +5 жителей раз в 20 с
     любому, кто попросит, — бесконечные жители без всякой зачистки.
     Стало: IslandClearSystem в момент НАСТОЯЩЕЙ зачистки зовёт
     _G.ArmIslandClearReward() — каждому игроку на сервере заводится одна
     неполученная награда. Клиентская катсцена по-прежнему просит её в нужный
     кадр (так жители прибавляются вместе с карточкой), но запрос без заведённой
     награды ничего не даёт. Не попросил (вышел из катсцены, ошибка клиента) —
     через ISLAND_REWARD_AUTOGRANT секунд сервер начислит сам. ]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local ISLAND_REWARD_VILLAGERS = 5
local ISLAND_REWARD_AUTOGRANT = 75   -- дольше страховки катсцены (CUTSCENE_MAX = 60)

local rewardRemote = ReplicatedStorage:FindFirstChild("IslandClearedReward")
if not rewardRemote then
	rewardRemote = Instance.new("RemoteEvent")
	rewardRemote.Name = "IslandClearedReward"
	rewardRemote.Parent = ReplicatedStorage
end

local owed = {}   -- [player] = сколько зачисток ещё не начислено

local function payIslandReward(player)
	if (owed[player] or 0) <= 0 then return false end
	owed[player] -= 1
	-- ВЫЖИВШИЙ (3 ур.): 2× к населению при освобождении островов
	local amount = ISLAND_REWARD_VILLAGERS
	if Config.activeClassLevel(player, "survivor") >= 3 then amount = amount * 2 end
	_G.AddVillagers(player, amount)
	return true
end

_G.ArmIslandClearReward = function()
	for _, player in ipairs(Players:GetPlayers()) do
		owed[player] = (owed[player] or 0) + 1
		task.delay(ISLAND_REWARD_AUTOGRANT, function()
			-- клиент так и не попросил — начисляем сами (одна награда за этот вызов)
			if player.Parent then payIslandReward(player) end
		end)
	end
end

rewardRemote.OnServerEvent:Connect(function(player)
	if not payIslandReward(player) then
		warn(("[Villagers] %s просит награду за остров без зачистки — отказ"):format(player.Name))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	owed[player] = nil
end)