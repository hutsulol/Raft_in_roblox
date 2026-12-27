-- Подбор персональный. Флаг HasBackpack открывает инвентарь и скрывает
-- модель только у владельца. Список на плоту хранит историю первых подборов.
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")

local MODEL_NAME = "BackPack"
local ATTR = "HasBackpack"
local WORLD_TAKEN = "BackpackTaken"
local TAKEN_BY = "BackpackTakenBy"
local function hasTaken(userId)
	local list = Workspace:GetAttribute(TAKEN_BY)
	if type(list) ~= "string" then return false end
	for id in list:gmatch("%d+") do
		if tonumber(id) == userId then return true end
	end
	return false
end
local function markTaken(userId)
	local list = Workspace:GetAttribute(TAKEN_BY)
	list = (type(list) == "string" and list ~= "") and (list .. "," .. userId) or tostring(userId)
	Workspace:SetAttribute(TAKEN_BY, list)
end

local pickupEvent = ReplicatedStorage:FindFirstChild("BackpackPickup")
if not pickupEvent then
	pickupEvent = Instance.new("RemoteEvent")
	pickupEvent.Name = "BackpackPickup"
	pickupEvent.Parent = ReplicatedStorage
end

pickupEvent.OnServerEvent:Connect(function(player, action)
	if action == "HideUpgradeHint" and player:GetAttribute(ATTR) then
		player:SetAttribute("BackpackHintHidden", true)
	end
end)

-- Модель рюкзака — РЕКУРСИВНЫЙ поиск сразу (FindFirstChild с true ищет в глубину).
-- Раньше тут стоял Workspace:WaitForChild(имя, 10): он ждёт ТОЛЬКО прямого ребёнка
-- Workspace, и когда рюкзак переехал внутрь другой модели (например, приварен в
-- составе плота), скрипт выжигал весь таймаут впустую — кнопка «E» появлялась с
-- опозданием в несколько секунд. Теперь модель находится мгновенно, где бы ни лежала.
local function findBackpackModel()
	for _ = 1, 40 do -- до ~10с на случай, если модель реплицируется с задержкой
		local m = Workspace:FindFirstChild(MODEL_NAME, true)
		if m then return m end
		task.wait(0.25)
	end
	return nil
end

-- Самый крупный парт модели — носитель промпта. Парт "BillboardGui" не
-- подходит: он прозрачный и качается вверх-вниз (Gui22Bob).
local function findPromptPart(model)
	if model:IsA("BasePart") then return model end
	local best, bestVolume = nil, 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "BillboardGui" then
			local s = d.Size
			local v = s.X * s.Y * s.Z
			if v > bestVolume then
				best, bestVolume = d, v
			end
		end
	end
	return best
end

-- Тихая выдача (без звука/уведомления) — для карт без рюкзака.
local function grantSilently(player)
	if not player:GetAttribute(ATTR) then
		player:SetAttribute(ATTR, true)
	end
end

-- ── крепление рюкзака к плоту: СВАРКА, БЕЗ ЯКОРЯ ──
-- Автор приварил рюкзак к плоту вручную в Studio — эту сварку уважаем и НЕ трогаем.
-- Якорить нельзя: заякоренный рюкзак, сваренный с плотом, останавливал ВСЮ сборку —
-- плот стоял на месте, а игрока сносило инерцией в воду. Скрипт лишь страхует:
--   • парты — «призраки» (Massless + без коллизий): не давят на буйность и не
--     толкают доски; промпту «Подобрать» коллизии не нужны (работает по дистанции);
--   • все парты модели свариваются с корнем (root), чтобы ничего не отвалилось;
--   • ДОБАВЛЯЕТСЯ страховочная сварка корня к PrimaryPart плота: если авторская
--     сварка держится за доску, которую rebuildRaft пересоздаст, страховка к
--     PrimaryPart (он пересборку переживает) не даст рюкзаку упасть;
--   • якоря снимаются ТОЛЬКО после того, как страховочная сварка встала.
local function secureBackpackOnRaft(model, root)
	local parts = {}
	local function ghost(p)
		p.Massless = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		parts[#parts + 1] = p
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then ghost(d) end
	end
	if model:IsA("BasePart") then ghost(model) end
	if root == nil or #parts == 0 then return end

	task.spawn(function()
		-- плот может ещё собираться при спавне — ждём его PrimaryPart
		local prim
		for _ = 1, 60 do
			local raft = Workspace:FindFirstChild("Raft")
			prim = raft and raft.PrimaryPart
			if prim then break end
			task.wait(0.5)
		end
		if not prim then return end -- плота нет (другая карта) — оставляем как авторски задано

		-- собрать рюкзак в одно целое вокруг корня (авторские сварки не трогаем)
		for _, p in ipairs(parts) do
			if p ~= root then
				local w = Instance.new("WeldConstraint")
				w.Part0 = root
				w.Part1 = p
				w.Parent = root
			end
		end
		-- страховочная сварка к PrimaryPart плота
		local w = Instance.new("WeldConstraint")
		w.Name = "BackpackSafetyWeld"
		w.Part0 = root
		w.Part1 = prim
		w.Parent = root
		-- теперь плоту ничего не мешает плыть, а рюкзак держат сварки
		for _, p in ipairs(parts) do p.Anchored = false end
	end)
end

local model = findBackpackModel()
local promptPart = model and findPromptPart(model)

if promptPart == nil then
	for _, player in ipairs(Players:GetPlayers()) do
		grantSilently(player)
	end
	Players.PlayerAdded:Connect(grantSilently)
	return
end

local ToolDurability = require(ReplicatedStorage:WaitForChild("ToolDurability"))
local hookTemplate = ReplicatedStorage:WaitForChild("PlasticHook")
local reveal = ReplicatedStorage:WaitForChild("RewardReveal")

-- RaftSaveSystem сохраняет изготовленные крюки отдельно. Бесплатный экземпляр
-- восстанавливаем из HasBackpack один раз за сессию. При смерти его переносит
-- KeepToolsOnDeath. Повторный подбор не возвращает выброшенный инструмент.
local function giveStarterHook(player)
	if player:GetAttribute("StarterHookIssued") then return end
	local bag = player:FindFirstChildOfClass("Backpack")
	if not bag then return end

	local maximum = ToolDurability.maxFor(hookTemplate.Name)
	local remaining = player:GetAttribute("StarterHookDurability") or maximum
	if remaining <= 0 then return end -- сломанный крюк заменяется крафтом
	local hook = hookTemplate:Clone()
	hook:SetAttribute(ToolDurability.ATTR_CUR, math.min(remaining, maximum))
	hook:SetAttribute("StarterSalvage", true)
	player:SetAttribute("StarterHookIssued", true)
	hook.Parent = bag
	return hook
end

local function watchBackpack(player)
	local function restore()
		if player:GetAttribute(ATTR) then giveStarterHook(player) end
	end
	player:GetAttributeChangedSignal(ATTR):Connect(restore)
	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then restore() end
	end)
	restore()
end
Players.PlayerAdded:Connect(watchBackpack)
for _, player in Players:GetPlayers() do watchBackpack(player) end

local prompt = Instance.new("ProximityPrompt")
prompt.Name = "BackpackPrompt"
prompt.ActionText = "Подобрать"
prompt.ObjectText = "Рюкзак"
prompt.KeyboardKeyCode = Enum.KeyCode.E
prompt.MaxActivationDistance = 9
prompt.RequiresLineOfSight = false
prompt.HoldDuration = 0
prompt.Parent = promptPart

-- закрепить рюкзак: авторская сварка + страховочная сварка к PrimaryPart, без якорей
secureBackpackOnRaft(model, promptPart)

prompt.Triggered:Connect(function(player)
	if not player:GetAttribute("RaftSaveApplied") then return end
	if player:GetAttribute(ATTR) then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end

	local firstPickup = not hasTaken(player.UserId)
	local hook = giveStarterHook(player)
	if not hook then return end
	if firstPickup then markTaken(player.UserId) end
	Workspace:SetAttribute(WORLD_TAKEN, true)
	player:SetAttribute(ATTR, true)
	if _G.OceanAnalytics then pcall(_G.OceanAnalytics, player, "Backpack") end

	pickupEvent:FireClient(player)
	if firstPickup then
		reveal:FireClient(player, {
			name = "ПЛАСТИКОВЫЙ КРЮК",
			itemName = hook.Name,
			icon = hook.TextureId,
		})
		if not humanoid.Sit and not character:FindFirstChildOfClass("Tool") then
			humanoid:EquipTool(hook)
		end
	end
	if _G.SendInventory then _G.SendInventory(player) end
	print(("[Рюкзак] %s получил крюк"):format(player.Name))
end)
