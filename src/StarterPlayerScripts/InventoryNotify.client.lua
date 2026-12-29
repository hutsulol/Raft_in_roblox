local ironArt = require(game:GetService("ReplicatedStorage"):WaitForChild("IronArt"))
-- InventoryNotify.client.lua
-- Generic "+N item" notification stack — listens on the
-- InventoryNotify RemoteEvent and renders a bottom-right card for
-- every inventory add the server reports. Used by tree chopping,
-- stone mining, ocean pulls, shovel digging, floor pickups, fishing —
-- anything that routes through _G.AddResourceToInventory.
-- Container takeouts (SmallContainerSystem / PlasticContainerSystem /
-- MercenaryEquipment) pass silent=true so chest extraction doesn't
-- spam this stack.
--
-- Редизайн «Вариант А — плашки с панелью» (палитра «Океан»):
--   • карточка = градиентная панель #54A7EC→#3A7FD0, рамка #1C4F8F, скругление;
--   • слева иконка в светлом слот-боксе #A9D6F7, затем «+N» золотом и имя белым;
--   • ширина адаптивна под текст (AutomaticSize.X);
--   • стопка в правом нижнем углу, новые снизу; повторный подбор того же
--     предмета суммирует счётчик и продлевает жизнь карточки;
--   • ПЕРВОЕ попадание предмета в инвентарь — золотая рамка + бейдж «NEW!».

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local notifyEvent = ReplicatedStorage:WaitForChild("InventoryNotify")

-- ─── Название предмета ───────────────────────────────────────────
-- Здесь стоял свой список АНГЛИЙСКИХ подписей («Iron Ore», «Stone Axe»), из-за
-- чего карточки «+1 предмет» говорили с игроком по-английски. Общий словарь
-- ItemNamesRu даёт русское название и сам прогоняет его через переводчик Roblox.
local ItemNamesRu = require(ReplicatedStorage:WaitForChild("ItemNamesRu"))

-- Заглушка на время загрузки иконки предмета: незагруженная картинка рисует

local function displayName(rawName)
	return ItemNamesRu.display(rawName) or rawName
end

local function iconFor(rawName)
	-- _G.GetItemIcon публикует InventoryUI; "" — карточка остаётся валидной.
	if typeof(_G.GetItemIcon) == "function" then
		return _G.GetItemIcon(rawName) or ""
	end
	return ""
end

-- ─── Палитра «Океан» ──────────────────────────────────────────────
local STRIP       = Color3.fromHex("143C6E") -- полоса, вправо тает
local FRAME_NAVY  = Color3.fromHex("1C4F8F")
local SLOT_LIGHT  = Color3.fromHex("A9D6F7")
local GOLD        = Color3.fromHex("FFD95A")
local GOLD_NEW    = Color3.fromHex("F5B73C") -- рамка карточки «новый предмет»

-- ─── HUD root ────────────────────────────────────────────────────
local hud = Instance.new("ScreenGui")
hud.Name = "InventoryNotify"
hud.DisplayOrder = 60
hud.IgnoreGuiInset = true
hud.ResetOnSpawn = false
hud.Parent = playerGui

local NOTIF_LIFETIME = 3.0
local NOTIF_FADE     = 0.45
local NOTIF_HEIGHT   = 56
local NOTIF_GAP      = 8

--[[ ⚠️ МОДУЛЬ БЕРЁМ ЗДЕСЬ, А НЕ ПЕРЕД САМЫМ МАСШТАБИРОВАНИЕМ.
     Он нужен уже для высоты стопки строкой ниже; объяви его позже — имя тут
     разрешилось бы как глобальное, то есть nil, и позиция считалась бы от
     ошибки. ]]
local Hud = require(game:GetService("ReplicatedStorage"):WaitForChild("HudScale"))

--[[ ⚠️ НА КОМПЬЮТЕРЕ СТОПКА ОПУСКАЕТСЯ К ХОТБАРУ, НА ТЕЛЕФОНЕ ОСТАЁТСЯ ВЫШЕ.
     110 пикселей от низа задумывались как «над хотбаром», когда тот был ниже и
     мельче. Сейчас ряд слотов поднят, и карточки висели заметно выше него —
     взгляд метался между двумя разными уровнями.
     На компьютере ставим их на уровень низа хотбара: слоты и «+1 Листва»
     читаются одной строкой.
     На телефоне низ занят кнопкой прыжка и джойстиком, поэтому там прежняя
     высота — опускать стопку туда значило бы класть её под палец. ]]
local NOTIF_BOTTOM_PC    = 30    -- вровень с нижним краем ряда слотов
local NOTIF_BOTTOM_PHONE = 110

local container = Instance.new("Frame")
container.Name = "Stack"
container.AnchorPoint = Vector2.new(1, 1)
container.Position = UDim2.new(1, -16, 1,
	-(Hud.isPhone() and NOTIF_BOTTOM_PHONE or NOTIF_BOTTOM_PC))
container.Size = UDim2.fromOffset(340, 420)
container.BackgroundTransparency = 1
container.Parent = hud
-- Телефон: вверху правее центра, одной тонкой строкой, новые — ниже прежних.
local thin = Hud.phoneLayout
if thin then
	container.AnchorPoint = Vector2.zero
	hud.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local function place()
		local view = hud.AbsoluteSize
		local r = thin.phone(view.X, view.Y).items
		container.Position = UDim2.fromOffset(r.x, r.y)
	end
	hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
end

-- ⚠️ НА ТЕЛЕФОНЕ КАРТОЧКИ «+дерево» СЖИМАЕМ ЦЕЛИКОМ.
-- Ширина 340 подбиралась на мониторе: на телефоне это почти треть экрана, и стопка
-- накрывала пол-игры. Здесь один UIScale на контейнер, а не пересчёт каждого числа:
-- внутренняя вёрстка карточки (иконка, отступы, анимация выезда) остаётся прежней.
-- ⚠️ ВЕШАЕМ НА КОНТЕЙНЕР, А НЕ НА КАРТОЧКИ: они создаются и удаляются на ходу, и
-- каждой пришлось бы отдельно выдавать масштаб — забыли бы в первой же новой ветке.
-- applyScaleLive — чтобы поворот телефона пересчитывался.
-- ⚠️ pickupFactor, а не factor(): всплывашка «+2 Дерево» на телефоне была вдвое
-- мельче компьютерной. Подробности — у самого множителя в HudScale.
Hud.applyScaleLive(container, thin and function()
	return thin.phoneScale(hud.AbsoluteSize.Y + 58)
end or Hud.pickupFactor)   -- функцией: пересчитывается при повороте

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
layout.VerticalAlignment   = Enum.VerticalAlignment.Bottom
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding   = UDim.new(0, NOTIF_GAP)
if thin then
	NOTIF_HEIGHT = 34
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
end
layout.Parent = container

-- ─── «Новый предмет» ──────────────────────────────────────────────
-- NEW показываем при ПЕРВОМ попадании предмета в инвентарь. «Уже есть» сидируем
-- из опубликованной инвентарём раскладки (_G.InventorySlotData): всё, что лежит
-- в слотах на момент загрузки, новым не считается.
local seenItems = {}
task.spawn(function()
	local t0 = os.clock()
	while not _G.InventorySlotData and os.clock() - t0 < 10 do
		task.wait(0.25)
	end
	local slots = _G.InventorySlotData
	if typeof(slots) ~= "table" then return end
	task.wait(1) -- дать слотам заполниться первым снапшотом сервера
	for _, data in pairs(slots) do
		if typeof(data) == "table" then
			local nm = data.name or data.toolName
			if nm then seenItems[nm] = true end
		end
	end
end)

-- ─── Per-item dedup ───────────────────────────────────────────────
-- Повторный подбор того же предмета, пока карточка жива, суммирует счётчик
-- и продлевает её жизнь (никаких дублей в стопке).
local activeCards = {}    -- [itemName] = { card, countLabel, total, bumpedAt }
local notifOrder  = 0

local function showNotif(rawName, count)
	if (count or 0) <= 0 then return end

	local existing = activeCards[rawName]
	if existing and existing.card.Parent then
		existing.total = existing.total + count
		existing.countLabel.Text = "+" .. tostring(existing.total)
		existing.bumpedAt = tick()
		existing.pop()
		return
	end

	local isNew = not seenItems[rawName]
	seenItems[rawName] = true
	if isNew and Hud.topLayout and not player:GetAttribute("BackpackVisible") then
		require(game:GetService("ReplicatedStorage"):WaitForChild("HudGlyph")).setAlert("BackpackButton", true)
	end

	notifOrder = notifOrder + 1

	-- Обычный Frame + РУЧНОЕ растворение по списку свойств: GroupTransparency у
	-- CanvasGroup гасил только фон (рамка/иконка/бокс оставались плотными).
	local card = Instance.new("Frame")
	card.Name = "Drop_" .. rawName
	card.AutomaticSize = Enum.AutomaticSize.X     -- ширина адаптивна под текст
	card.Size = UDim2.fromOffset(0, NOTIF_HEIGHT)
	card.BackgroundTransparency = 1
	card.LayoutOrder = notifOrder
	card.Parent = container

	--[[ Образец владельца (2026-12-28): предмет в квадрате, от него вправо
	     полоса, которая к правому краю становится прозрачной. ]]
	local H = NOTIF_HEIGHT
	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.AnchorPoint = Vector2.new(0, 0.5)
	strip.Position = UDim2.new(0, H - 4, 0.5, 0)
	strip.AutomaticSize = Enum.AutomaticSize.X
	strip.Size = UDim2.fromOffset(0, math.round(H * 0.84))
	strip.BackgroundColor3 = STRIP
	strip.BorderSizePixel = 0
	strip.Parent = card

	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(0.6, 0.2),
		NumberSequenceKeypoint.new(1, 1) })
	grad.Parent = strip

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft   = UDim.new(0, math.round(H * 0.3))
	pad.PaddingRight  = UDim.new(0, H)   -- запас, где полоса тает
	pad.Parent = strip

	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Padding = UDim.new(0, math.round(H * 0.18))
	row.Parent = strip

	-- иконка в светлом слот-боксе
	local iconBox = Instance.new("Frame")
	iconBox.AnchorPoint = Vector2.new(0.5, 0.5)
	iconBox.Position = UDim2.fromOffset(H / 2, H / 2)
	iconBox.Size = UDim2.fromOffset(H, H)
	iconBox.ZIndex = 2
	iconBox.BackgroundColor3 = SLOT_LIGHT
	iconBox.BorderSizePixel = 0
	iconBox.Parent = card

	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(0, math.round(H * 0.16))
	iconCorner.Parent = iconBox

	local iconStroke = Instance.new("UIStroke")
	iconStroke.Color = isNew and GOLD_NEW or FRAME_NAVY
	iconStroke.Thickness = thin and 2 or 3
	iconStroke.Parent = iconBox

	-- подобрали (ещё раз) — квадрат подпрыгивает
	local iconScale = Instance.new("UIScale")
	iconScale.Parent = iconBox
	local function pop()
		iconScale.Scale = 1.22
		game:GetService("TweenService"):Create(iconScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	pop()

	local icon = Instance.new("ImageLabel")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.8, 0.8)
	icon.BackgroundTransparency = 1
	icon.ImageContent = ironArt(iconFor(rawName))
	icon.ScaleType = Enum.ScaleType.Fit
	icon.ZIndex = 3
	icon.Parent = iconBox

	-- «+N» — золотым жирным
	local countLabel = Instance.new("TextLabel")
	countLabel.AutomaticSize = Enum.AutomaticSize.X
	countLabel.Size = UDim2.new(0, 0, 1, 0)
	countLabel.BackgroundTransparency = 1
	countLabel.Text = "+" .. tostring(count)
	countLabel.TextColor3 = GOLD
	countLabel.TextSize = 22
	countLabel.Font = Enum.Font.GothamBlack
	countLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	countLabel.TextStrokeTransparency = 0.6
	countLabel.TextYAlignment = Enum.TextYAlignment.Center
	countLabel.LayoutOrder = 2
	countLabel.Parent = strip

	-- имя предмета — белым жирным
	local nameLabel = Instance.new("TextLabel")
	nameLabel.AutomaticSize = Enum.AutomaticSize.X
	nameLabel.Size = UDim2.new(0, 0, 1, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = displayName(rawName)
	nameLabel.TextColor3 = Color3.new(1, 1, 1)
	nameLabel.TextSize = 20
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	nameLabel.TextStrokeTransparency = 0.6
	nameLabel.TextYAlignment = Enum.TextYAlignment.Center
	nameLabel.LayoutOrder = 3
	nameLabel.Parent = strip

	if thin then countLabel.TextSize, nameLabel.TextSize = 14, 15 end

	-- первый подбор: золотая рамка квадрата и слово «НОВОЕ» в той же полосе
	local newLabel
	if isNew then
		newLabel = nameLabel:Clone()
		newLabel.Text = "НОВОЕ"
		newLabel.TextColor3, newLabel.Font = GOLD, Enum.Font.GothamBlack
		newLabel.TextSize = thin and 10 or 13
		newLabel.LayoutOrder = 4
		newLabel.Parent = strip
	end

	-- Всё, что растворяем при уходе карточки: {объект, свойство, базовое значение}.
	local fadeItems = {
		{ strip,      "BackgroundTransparency", 0 },
		{ iconBox,    "BackgroundTransparency", 0 },
		{ iconStroke, "Transparency",           0 },
		{ icon,       "ImageTransparency",      0 },
		{ countLabel, "TextTransparency",       0 },
		{ countLabel, "TextStrokeTransparency", 0.6 },
		{ nameLabel,  "TextTransparency",       0 },
		{ nameLabel,  "TextStrokeTransparency", 0.6 },
	}
	if newLabel then
		table.insert(fadeItems, { newLabel, "TextTransparency", 0 })
		table.insert(fadeItems, { newLabel, "TextStrokeTransparency", 0.6 })
	end

	local rec = {
		card       = card,
		pop        = pop,
		countLabel = countLabel,
		total      = count,
		bumpedAt   = tick(),
	}
	activeCards[rawName] = rec

	task.spawn(function()
		-- Жизнь меряем от последнего подбора (bumpedAt), затем плавное растворение.
		while card.Parent do
			local since = tick() - rec.bumpedAt
			if since >= NOTIF_LIFETIME then break end
			task.wait(NOTIF_LIFETIME - since)
		end
		if not card.Parent then return end
		local steps = 10
		for i = 0, steps do
			if not card.Parent then return end
			local a = i / steps
			for _, item in ipairs(fadeItems) do
				local obj, prop, base = item[1], item[2], item[3]
				obj[prop] = base + (1 - base) * a
			end
			task.wait(NOTIF_FADE / steps)
		end
		if card.Parent then card:Destroy() end
		if activeCards[rawName] == rec then
			activeCards[rawName] = nil
		end
	end)
end

if Hud.topLayout then
	player:GetAttributeChangedSignal("BackpackVisible"):Connect(function()
		if player:GetAttribute("BackpackVisible") then
			require(game:GetService("ReplicatedStorage"):WaitForChild("HudGlyph")).setAlert("BackpackButton", false)
		end
	end)
end

notifyEvent.OnClientEvent:Connect(function(itemName, count)
	if typeof(itemName) ~= "string" or itemName == "" then return end
	if (tonumber(count) or 0) <= 0 then return end
	showNotif(itemName, count)
end)