--------------------------------------------------------------------
-- ShopPrompts.client.lua (лобби)
-- Открытие меню лобби подходом к лавке: ProximityPrompt в мире вместо
-- (точнее, вдобавок к) кнопки на нижней панели.
--
-- Промпт ставится РУКАМИ в Studio, скрипт только доводит его до
-- рабочего вида и вешает открытие меню. Имя промпта решает, какое меню
-- он открывает — см. таблицу PROMPTS ниже; добавить новую лавку это
-- одна строка, править код не нужно.
--
-- ⚠️ ПРОМПТ ЖИВЁТ ТОЛЬКО НА BasePart ИЛИ Attachment.
-- Положенный в Model (а именно так его и кладут: перетащил на лавку в
-- Explorer — попал в модель) он не показывается ВООБЩЕ, молча. Ошибки
-- нет, промпт «есть», а на экране пусто. Поэтому ниже он при нужде
-- переносится на подходящую деталь модели.
-- Перенос локальный, у себя на клиенте: серверу он не нужен, меню всё
-- равно клиентское. Правильнее поправить и в Studio — тогда эта ветка
-- просто не сработает.
--
-- ⚠️ ЛИНИЯ ВИДИМОСТИ ВЫКЛЮЧЕНА НАРОЧНО.
-- По умолчанию промпт прячется, если между камерой и деталью что-то
-- есть, — а деталь лавки стоит за прилавком, навесом и самим торговцем.
-- Со стороны это опять «промпта нет».
--------------------------------------------------------------------

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local Windows = require(game:GetService("ReplicatedStorage"):WaitForChild("LobbyWindows"))

--[[ Имя промпта → какое меню открыть. Ключ меню тот же, что у кнопок
     нижней панели: меню сами выставляют _G.OpenLobbyMenu_<ключ>.
       Weapons — АРСЕНАЛ (прокачка пушек)
       Shop    — МАГАЗИН (покупка пушек)
       Classes — КЛАССЫ
       Rewards — НАГРАДЫ
       Pirates — покупка пиратов
       Load    — ЗАГРУЗИТЬ ИГРУ ]]
local PROMPTS = {
	Arsenal = { menu = "Weapons", action = "Арсенал" },
	Shop = { menu = "Shop", action = "Магазин" },
}

local HOLD_DURATION = 0.5   -- сек: «при зажатии», а не по короткому нажатию
local ACTIVATION_DIST = 12  -- студов: с какого расстояния виден промпт

local function opener(menuKey)
	local fn = _G["OpenLobbyMenu_" .. menuKey]
	return typeof(fn) == "function" and fn or nil
end

-- тот же путь, что у кнопки нижней панели: закрытый раздел покажет плашку
local function press(menuKey)
	local fn = _G["PressLobbyMenu_" .. menuKey]
	if fn then fn() else Windows.open(menuKey) end
end

-- деталь, на которой промпт может показаться
local function anchorFor(prompt)
	local parent = prompt.Parent
	if not parent then return nil end
	if parent:IsA("BasePart") or parent:IsA("Attachment") then return parent end
	if parent:IsA("Model") then
		-- прилавок предпочтительнее: промпт всплывает там, куда игрок подходит
		return parent.PrimaryPart
			or parent:FindFirstChild("shop_counter", true)
			or parent:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local wired = {}

local function setup(prompt)
	local spec = PROMPTS[prompt.Name]
	if not spec or wired[prompt] then return end
	wired[prompt] = true

	local anchor = anchorFor(prompt)
	if not anchor then
		warn(("[ЛавкиUI] промпт %q не на детали и подходящей детали рядом нет — показать нечем")
			:format(prompt:GetFullName()))
		return
	end
	if prompt.Parent ~= anchor then
		print(("[ЛавкиUI] промпт %q лежал в модели — перенёс на деталь %s")
			:format(prompt.Name, anchor.Name))
		prompt.Parent = anchor
	end

	prompt.ActionText = spec.action
	prompt.ObjectText = ""
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = HOLD_DURATION
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = math.max(prompt.MaxActivationDistance, ACTIVATION_DIST)
	prompt.Enabled = true
	--[[ ⚠️ СТИЛЬ ЗАДАЁМ ЯВНО.
	     При Custom движок не рисует промпт ВООБЩЕ — предполагается, что его
	     нарисует свой скрипт через ProximityPromptService.PromptShown. Такого
	     скрипта в проекте нет, а стиль легко приезжает вместе со скопированным
	     из другой модели промптом. Снаружи это ровно «промпт есть, кнопки нет». ]]
	prompt.Style = Enum.ProximityPromptStyle.Default

	prompt.Triggered:Connect(function(plr)
		if plr ~= player then return end
		local open = opener(spec.menu)
		if not open then
			--[[ Меню выставляет свою функцию, когда соберётся. Если её нет —
			     либо скрипт меню не доехал, либо ключ в PROMPTS написан не так,
			     как у кнопки панели. Молчать тут нельзя: снаружи это выглядит
			     как «промпт не работает». ]]
			warn(("[ЛавкиUI] нет _G.OpenLobbyMenu_%s — меню для промпта %q не открыть")
				:format(spec.menu, prompt.Name))
			return
		end
		press(spec.menu)
	end)

	print(("[ЛавкиUI] промпт %q → меню %s (зажать E, %d студов), деталь %s в %s")
		:format(prompt.Name, spec.menu, prompt.MaxActivationDistance,
			anchor:GetFullName(), tostring(anchor.Position)))

	--[[ Разовая подсказка о расстоянии: чаще всего «кнопки нет» означает, что
	     до детали дальше, чем MaxActivationDistance, или что деталь стоит не
	     там, где кажется. Пишем один раз, когда игрок подошёл, и умолкаем. ]]
	task.spawn(function()
		local told = false
		while anchor.Parent and not told do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local d = (hrp.Position - anchor.Position).Magnitude
				if d <= prompt.MaxActivationDistance then
					told = true
					print(("[ЛавкиUI] игрок в зоне промпта %q (%.1f студа) — кнопка должна быть видна")
						:format(prompt.Name, d))
				end
			end
			task.wait(1)
		end
	end)
end

for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("ProximityPrompt") then setup(d) end
end
-- лавка может приехать позже: стриминг, поздняя загрузка модели
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("ProximityPrompt") then
		task.defer(setup, d)
	end
end)

--------------------------------------------------------------------
-- Цветные коврики: зашёл на красный — арсенал, на синий — магазин.
-- Меню открывается один раз за заход: закрыл — стой сколько угодно,
-- снова откроется, когда сойдёшь с коврика и вернёшься.
--------------------------------------------------------------------
local PADS = { GunShop_stall = "Weapons", GeneralShop_stall = "Shop" }

-- коврик — полупрозрачная плоская деталь в Model лавки (рядом лежит совсем невидимая)
local function padOf(stall)
	local best
	for _, p in ipairs(stall:GetDescendants()) do
		if p:IsA("BasePart") and p.Size.Y < 0.1 and p.Transparency > 0.3 and p.Transparency < 0.95
			and p.Size.X * p.Size.Z > 40 and (not best or p.Size.X * p.Size.Z > best.Size.X * best.Size.Z) then
			best = p
		end
	end
	return best
end

local Prompts = game:GetService("ProximityPromptService")
local pads, inside = {}, {}
task.spawn(function()
	while true do
		task.wait(0.15)
		-- поверх открытого окна «E Арсенал» и «E Купить» не нужны
		local free = _G.LobbyCameraOwner == nil
		if Prompts.Enabled ~= free then Prompts.Enabled = free end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		for name, key in pairs(PADS) do
			local pad = pads[name]
			if not pad or not pad:IsDescendantOf(workspace) then
				local stall = workspace:FindFirstChild(name)
				pad = stall and padOf(stall)
				pads[name] = pad
			end
			local on = false
			if root and pad then
				local at = pad.CFrame:PointToObjectSpace(root.Position)
				on = math.abs(at.X) < pad.Size.X / 2 and math.abs(at.Z) < pad.Size.Z / 2 and math.abs(at.Y) < 8
			end
			if on and not inside[name] then
				-- пока открыто другое окно или меню ещё собирается, ждём
				if _G.LobbyCameraOwner == nil and opener(key) then
					inside[name] = true
					press(key)
				end
			elseif not on then
				inside[name] = nil
			end
		end
	end
end)

print("[ЛавкиUI] промпты лавок готовы")
