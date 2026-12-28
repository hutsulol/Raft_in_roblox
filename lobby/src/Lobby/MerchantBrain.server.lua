--[[
	MerchantBrain (сервер) — только общее для всех: что играет торговец, решает у
	КАЖДОГО игрока свой MerchantAnimClient (у каждого свой торговец, лобби общее).

	Здесь:
	  • ищем прилавок один раз и пишем в атрибут модели CounterTopY — чтобы позы у всех
	    клиентов совпадали с геометрией (руки на прилавке);
	  • пересылаем покупку/отказ ТОЛЬКО покупателю (kit.ShopSignal:FireClient);
	  • тестовое: промпт «Торговать» (DemoMenu) и появление перед лавкой (SpawnPlayers).

	Как подключить магазин:
	  • клиент, открывая/закрывая меню:   kit.MenuSignal:Fire("Open") / ("Close")  — локально
	  • сервер после УСПЕШНОЙ покупки:      kit.React:Fire("Purchase", player)
	  • сервер при отказе (нет денег):      kit.React:Fire("Decline", player)

	Где лежит набор: в тестовом плейсе — папка MerchantAnimKit в Workspace (скрипты внутри);
	в лобби — ReplicatedStorage.MerchantKit (модуль и события), а скрипты отдельно, в
	ServerScriptService / StarterPlayerScripts. Флаги (BoolValue в папке набора):
	  DemoMenu, SpawnPlayers — по умолчанию ВЫКЛЮЧЕНЫ (так в лобби).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local kit = script.Parent:FindFirstChild("MerchantAnim") and script.Parent
	or ReplicatedStorage:WaitForChild("MerchantKit")
local Anim = require(kit:WaitForChild("MerchantAnim"))

local model = Anim.findRig(kit)
if not model then
	warn("[MerchantAnim] Не нашёл торговца: положи набор внутрь модели или назови модель Merchant")
	return
end
local r, err = Anim.rig(model)
if not r then
	warn("[MerchantAnim] " .. err)
	return
end

local function flag(name, default)
	local v = kit:FindFirstChild(name)
	if v and v:IsA("BoolValue") then
		return v.Value
	end
	return default
end

-- прилавок ищем один раз и публикуем, чтобы все клиенты считали позы одинаково
local top = Anim.detectCounter(r)
if top then
	model:SetAttribute("CounterTopY", top)
else
	warn("[MerchantAnim] Прилавок перед торговцем не найден — анимации без опоры на прилавок."
		.. " Высоту можно задать атрибутом модели CounterTopY.")
end
model:SetAttribute("CounterChecked", true)

-- ── покупка/отказ — ТОЛЬКО тому, кто покупал ──
-- Что играть, решает клиент каждого игрока сам (у каждого свой торговец). Сервер лишь
-- подтверждает покупку: магазин зовёт kit.React:Fire("Purchase"/"Decline", player),
-- а сюда приходит и уходит одному этому игроку. Остальные в лобби ничего не видят.
local shopSignal = kit:WaitForChild("ShopSignal")
kit:WaitForChild("React").Event:Connect(function(kind, pl)
	if (kind == "Purchase" or kind == "Decline") and typeof(pl) == "Instance" and pl:IsA("Player") and pl.Parent then
		shopSignal:FireClient(pl, kind)
	end
end)

-- ── демо-кнопка «Торговать» ──
if flag("DemoMenu", false) then
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MerchantPrompt"
	prompt.ActionText = "Торговать"
	prompt.ObjectText = "Торговец"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	-- над головой, чтобы подсказка не закрывала руки с монетой
	local anchor = Instance.new("Attachment")
	anchor.Name = "PromptAnchor"
	anchor.Position = Vector3.new(0, 3.4 * r.s, 0)
	anchor.Parent = r.hrp
	prompt.Parent = anchor
end

-- ── игрок появляется перед прилавком (в тестовом плейсе автопоявление было выключено) ──
if flag("SpawnPlayers", false) then
	local function spawnPoint()
		local hrp = r.hrp.CFrame
		local fwd = hrp:VectorToWorldSpace(Vector3.zAxis)
		local flatFwd = Vector3.new(fwd.X, 0, fwd.Z).Unit
		local pos = hrp.Position + flatFwd * 11 * r.s
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { model }
		local hit = workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), params)
		local ground = hit and hit.Position.Y or (hrp.Y - 3.25 * r.s)
		local stand = Vector3.new(pos.X, ground + 3.5, pos.Z)
		return CFrame.lookAt(stand, Vector3.new(hrp.X, stand.Y, hrp.Z))
	end
	local function hook(pl)
		pl.CharacterAdded:Connect(function(char)
			task.defer(function()
				char:PivotTo(spawnPoint())
			end)
		end)
	end
	Players.CharacterAutoLoads = true
	Players.PlayerAdded:Connect(hook)
	-- кто зашёл до запуска скрипта, автопоявление уже пропустил — грузим вручную
	for _, pl in Players:GetPlayers() do
		hook(pl)
		if not pl.Character then
			task.spawn(pl.LoadCharacter, pl)
		end
	end
end
