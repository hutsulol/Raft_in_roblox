-- Одна смерть тратит одну общую жизнь. Три атрибута команды сохраняет RaftSaveSystem.
-- Выдачу за Robux подтверждает только реестр ProcessReceipt в WoodBoostProducts.
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local RunService         = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local Workspace          = game:GetService("Workspace")

local LOG = "[Смерть]"

local CFG = {
	-- { до какого дня (не включая), штраф }
	--[[ ⚠️ ЖИЗНИ — ОТ ЧИСЛА ИГРОКОВ, ОБЩИЕ НА СЕССИЮ (владелец).
	     Привязка к игроку обходилась бы перезаходом с другого аккаунта, поэтому
	     пул один на весь забег: [число игроков] → жизней. Считаем по МАКСИМУМУ
	     игроков, замеченному в окно посадки (COUNT_WINDOW секунд от старта
	     сервера): вышедший игрок жизней не уносит, а зашедший позже «твинк» их не
	     прибавляет. В сейв уходят три числа: максимум игроков, потрачено, куплено. ]]
	LIVES_BY_PLAYERS = { 3, 4, 5, 6, 7 },
	COUNT_WINDOW = 120,
	-- ⚠️ ВПИСАТЬ id девпродукта «экстра-жизнь». Пока 0 — кнопки «Купить» у
	-- игроков нет (в Studio покупка условная и бесплатная, чтобы проверить сцену).
	EXTRA_LIFE_PRODUCT_ID = 0,
	EXTRA_LIFE_PRICE = 49,      -- число на кнопке; должно совпадать с ценой продукта
	OFFER_TIMEOUT = 30,         -- секунд на решение, потом лобби
}

local remote = ReplicatedStorage:FindFirstChild("DeathScene")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "DeathScene"
	remote.Parent = ReplicatedStorage
end
local action = ReplicatedStorage:FindFirstChild("DeathSceneAction")
if not action then
	action = Instance.new("RemoteEvent")
	action.Name = "DeathSceneAction"
	action.Parent = ReplicatedStorage
end

local serverT0 = os.clock()

local function attr(name, default)
	local v = Workspace:GetAttribute(name)
	if type(v) ~= "number" then v = default end
	return v
end

local function totalLives()
	local n = math.clamp(attr("TeamMaxPlayers", 1), 1, #CFG.LIVES_BY_PLAYERS)
	return CFG.LIVES_BY_PLAYERS[n] + attr("TeamLivesBonus", 0)
end

local function lives()
	local v = math.max(0, totalLives() - attr("TeamLivesSpent", 0))
	if Workspace:GetAttribute("TeamLives") ~= v then Workspace:SetAttribute("TeamLives", v) end
	return v
end

-- максимум игроков растёт только в окно посадки
local ending, leaving, generation = nil, false, 0
local function countPlayers()
	if ending or leaving then return end
	if os.clock() - serverT0 > CFG.COUNT_WINDOW then return end
	local n = #Players:GetPlayers()
	if n > attr("TeamMaxPlayers", 0) then
		Workspace:SetAttribute("TeamMaxPlayers", n)
		print(("%s игроков в забеге %d → жизней команды %d"):format(LOG, n, lives()))
	end
end
task.spawn(function()
	while os.clock() - serverT0 <= CFG.COUNT_WINDOW do
		countPlayers()
		task.wait(2)
	end
	lives()
end)
lives()


local TeleportService = game:GetService("TeleportService")
local retries, pending = {}, {}

local function failed(player)
	if leaving and player.Parent == Players and not retries[player] then
		retries[player] = os.clock() + 1
		remote:FireClient(player, {scene = "failed", generation = generation, studio = RunService:IsStudio()})
	end
end

TeleportService.TeleportInitFailed:Connect(failed)
Players.PlayerRemoving:Connect(function(player)
	retries[player], pending[player] = nil, nil
end)

local reviving = false
local function toLobby()
	while reviving do task.wait() end
	if not ending then return end
	leaving, ending = true, nil
	if _G.RebirthFinish and _G.RebirthFinish() then
		remote:FireAllClients({scene = "results"})
		return
	end
	remote:FireAllClients({scene = "lobby", generation = generation})
	task.delay(1.25, function()
		local ok, started = pcall(function() return _G.TeleportAllToLobby() end)
		if not ok or not started then
			for _,p in Players:GetPlayers() do failed(p) end
		end
	end)
end

local function grantExtraLife(buyer)
	if Workspace:GetAttribute("RebirthEnding") then
		if not ending or reviving then return false end
		reviving = true
		local ok = _G.RebirthRevive()
		reviving = false
		if not ok then return false end
	end
	Workspace:SetAttribute("TeamLivesBonus", attr("TeamLivesBonus", 0) + 1)
	lives()
	if ending then
		ending = nil
		table.clear(pending)
		remote:FireAllClients({scene = "revive", who = buyer.Name})
	end
	return true
end

local function showDeath(who, before, after, source)
	local now = Workspace:GetServerTimeNow()
	local data = {
		scene = "death", livesBefore = before, livesTotal = totalLives(), who = who,
		respawnAt = now + Players.RespawnTime,
		source = source,
	}
	if after == 0 then
		generation += 1
		data.generation = generation
		if _G.RebirthOffer then _G.RebirthOffer(CFG.OFFER_TIMEOUT) end
		ending = data
		data.deadline = Workspace:GetServerTimeNow() + CFG.OFFER_TIMEOUT
		if CFG.EXTRA_LIFE_PRODUCT_ID > 0 or RunService:IsStudio() then data.price = CFG.EXTRA_LIFE_PRICE end
		task.delay(CFG.OFFER_TIMEOUT, function()
			if ending == data then toLobby() end
		end)
	end
	remote:FireAllClients(data)
end

local firstDeath = require(script.Parent:WaitForChild("DeathOnce"))()
local function onDied(player, char)
	if not firstDeath(char) or ending or leaving or Workspace:GetAttribute("RebirthEnding") then return end
	local before = lives()
	if before > 0 then
		Workspace:SetAttribute("TeamLivesSpent", attr("TeamLivesSpent", 0) + 1)
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	showDeath(player.Name, before, lives(), hum and hum:GetAttribute("DeathSource"))
end

-- Проверяем только после восстановления всех трёх атрибутов, включая бонус.
_G.TeamLivesRestored = function()
	if lives() == 0 and not ending and not leaving and not Workspace:GetAttribute("RebirthEnding") then showDeath("", 0, 0) end
end
_G.TeamLivesRestored()

local function cancelPrompt(player)
	if pending[player] and pending[player] == ending then
		remote:FireClient(player, {scene = "cancel", generation = generation})
	end
	pending[player] = nil
end

action.OnServerEvent:Connect(function(player, what, id)
	if what == "ready" then
		if ending then remote:FireClient(player, ending)
		elseif leaving then failed(player) end
		return
	end
	if id ~= generation then return end
	if what == "retry" and leaving and retries[player] and os.clock() >= retries[player] then
		retries[player] = nil
		remote:FireClient(player, {scene = "lobby", generation = generation})
		local ok, started = pcall(function() return _G.TeleportPlayersToLobby({player}) end)
		if not ok or not started then failed(player) end
		return
	end
	if not ending or Workspace:GetServerTimeNow() >= ending.deadline then return end
	if what == "decline" then
		toLobby()
	elseif what == "buy" and ending.price and not pending[player] then
		if CFG.EXTRA_LIFE_PRODUCT_ID > 0 then
			pending[player] = ending
			local ok = pcall(function() MarketplaceService:PromptProductPurchase(player, CFG.EXTRA_LIFE_PRODUCT_ID) end)
			if not ok then cancelPrompt(player) end
		elseif RunService:IsStudio() then
			grantExtraLife(player)
		end
	end
end)

MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
	if productId ~= CFG.EXTRA_LIFE_PRODUCT_ID or purchased then return end
	local player = Players:GetPlayerByUserId(userId)
	if player then cancelPrompt(player) end
end)

if CFG.EXTRA_LIFE_PRODUCT_ID > 0 then
	task.spawn(function()
		local deadline = os.clock() + 30
		while _G.RegisterProductHandler == nil and os.clock() < deadline do task.wait(0.2) end
		if _G.RegisterProductHandler then
			_G.RegisterProductHandler(CFG.EXTRA_LIFE_PRODUCT_ID, function(buyer) return grantExtraLife(buyer) end)
		else
			warn(LOG .. " реестр продуктов не поднялся — экстра-жизнь не будет начисляться")
		end
	end)
end

local function bind(player)
	local function onChar(char)
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum then return end
		hum.HealthChanged:Connect(function(hp)
			-- После спасения следующий источник смерти будет другим.
			if hp > 0 and hum.Health > 0 and hum:GetAttribute("DeathSource") then
				hum:SetAttribute("DeathSource", nil)
			end
		end)
		hum.Died:Connect(function()
			local ok, err = pcall(onDied, player, char)
			if not ok then warn(LOG .. " " .. tostring(err)) end
		end)
	end
	player.CharacterAdded:Connect(onChar)
	if player.Character then task.spawn(onChar, player.Character) end
end
for _, p in ipairs(Players:GetPlayers()) do bind(p) end
Players.PlayerAdded:Connect(bind)

-- наружу: админ-кнопки и сейв
_G.GetTeamLives = lives
_G.SetTeamLives = function(n)
	-- тестовая ручка: подгоняем «потрачено» под нужный остаток
	n = math.clamp(math.floor(tonumber(n) or totalLives()), 0, totalLives())
	Workspace:SetAttribute("TeamLivesSpent", totalLives() - n)
	lives()
end

print(("%s готов: смерть = жизнь команды, пиратов не снимаем; жизней %d (по числу игроков: 3/4/5/6/7)"):format(LOG, lives()))
-- смерть, о которой Humanoid.Died не сообщит (вышел упавшим, тело пропало) — RescueSystem
_G.TeamDeath = onDied
