--------------------------------------------------------------------
-- ClassMenuUI.client.lua (лобби)
-- Витрина классов. Камера показывает выбранную модель, ClassAction ведёт покупку и уровни.

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer     = game:GetService("StarterPlayer")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera    = workspace.CurrentCamera

local COIN_IMG = "rbxassetid://91804834134790"

---------------------------------------------------------------- токены (px эталона)

local C = {
	panelBg = Theme.panelBottom, itemBg = Theme.card, itemSel = Theme.selected,
	iconBg = Theme.panelBottom, footerBg = Theme.panelBottom,
	perkOn = Color3.fromHex("183d36"), perkOff = Theme.card, perkTextOff = Theme.secondary,
	black = Color3.fromHex("081728"), white = Theme.white, gold = Theme.gold,
	nameMuted = Theme.secondary, iconMuted = Theme.secondary, iconSel = Theme.white,
	blueLabel = Theme.title, muted = Color3.fromHex("a8bcca"), itemRed = Theme.error,
	greenBright = Theme.success, reqPlate = Theme.card, bonusBg = Color3.fromHex("352e27"),
	orange = Theme.card, orangeHov = Theme.selected,
}
local FONT_CYR = Theme.numberFont
local FONT_BODY = Theme.numberFont
local FONT_800 = Theme.bodyFont

---------------------------------------------------------------- геометрия

local LEFT_W   = 312
local RIGHT_W  = 370
local L_HEAD_H = 52
local L_FOOT_H = 44
local R_HEAD_H = 50
local ROW_H    = 70
local ROW_GAP  = 8
local PERK_H   = 60
local PERK_GAP = 7
local BONUS_H  = 88
local PROGRESS_H = 102
local DIVER_CAMERA_ADVANCE = 0.075
local PANEL_H  = R_HEAD_H + 8 + 3 * PERK_H + 2 * PERK_GAP + 12 + BONUS_H + 14

---------------------------------------------------------------- хелперы

local function stroke(inst, thickness, color)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or C.black
	s.ApplyStrokeMode = inst:IsA("TextLabel") and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

-- текст с чёрной обводкой и жёсткой тенью (text-shadow 0/Npx)
local function displayText(parent, p)
	local main = Instance.new("TextLabel")
	main.BackgroundTransparency = 1
	main.FontFace = p.font
	main.Text = p.text
	main.TextSize = p.textSize
	main.TextColor3 = p.color
	main.Size = p.size
	main.Position = p.pos
	main.AnchorPoint = p.anchor or Vector2.new(0, 0)
	main.TextXAlignment = p.xAlign or Enum.TextXAlignment.Center
	main.TextYAlignment = p.yAlign or Enum.TextYAlignment.Center
	main.TextWrapped = p.wrapped or false
	main.ZIndex = p.zIndex or 4
	if p.scaled then
		main.TextScaled = true
		local cap = Instance.new("UITextSizeConstraint")
		cap.MaxTextSize = p.textSize
		cap.Parent = main
	end
	if p.shadowY and p.shadowY > 0 then
		local sh = main:Clone()
		sh.TextColor3 = C.black
		sh.Position = p.pos + UDim2.fromOffset(0, p.shadowY)
		sh.ZIndex = main.ZIndex - 1
		sh.Name = "Shadow"
		if p.strokeT then stroke(sh, p.strokeT, C.black) end
		sh.Parent = parent
	end
	if p.strokeT then stroke(main, p.strokeT, C.black) end
	main.Parent = parent
	return main
end

-- зелёная галочка «выполнено» из фреймов (глиф ✔ в Roblox — неперекрашиваемое эмодзи)
local function drawCheck(parent, cx, cy, scale, z)
	scale = scale or 1
	local function bar(x, y, len, thick, rot, color, zz)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(cx + x * scale, cy + y * scale)
		f.Size = UDim2.fromOffset(len * scale, thick * scale)
		f.Rotation = rot
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.ZIndex = zz
		f.Parent = parent
		return f
	end
	bar(-4, 6, 16, 11, 45, C.black, z)
	bar(4, 0, 26, 11, -50, C.black, z)
	bar(-4, 5, 12, 6, 45, C.greenBright, z + 1)
	bar(4, -1, 22, 6, -50, C.greenBright, z + 1)
end

local function fmtNum(n)
	local s, out, count = tostring(math.floor(n)), "", 0
	for i = #s, 1, -1 do
		out = s:sub(i, i) .. out
		count += 1
		if count % 3 == 0 and i > 1 then out = " " .. out end
	end
	return out
end

-- монетка + число (замена «⚙︎ N» из эталона на пират-монету лобби)
local function coinAmount(parent, x, y, coinSize, textSize, color, z)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(x, y)
	holder.Size = UDim2.fromOffset(200, coinSize)
	holder.ZIndex = z
	holder.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = holder
	local coin = Instance.new("ImageLabel")
	coin.BackgroundTransparency = 1
	coin.Image = COIN_IMG
	coin.ScaleType = Enum.ScaleType.Fit
	coin.Size = UDim2.fromOffset(coinSize, coinSize)
	coin.LayoutOrder = 1
	coin.ZIndex = z
	coin.Parent = holder
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.FontFace = FONT_CYR
	lbl.Text = ""
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.fromOffset(0, coinSize)
	lbl.LayoutOrder = 2
	lbl.ZIndex = z
	lbl.Parent = holder
	stroke(lbl, 1, C.black)
	return holder, lbl
end

-- рекурсивный поиск инстанса по имени
local function findFirstNamed(root, name)
	local direct = root:FindFirstChild(name)
	if direct then return direct end
	return root:FindFirstChild(name, true)
end

-- поиск модели класса среди вероятных контейнеров по списку имён
local function findClassModel(names)
	local roots = { workspace, ReplicatedStorage, StarterPlayer }
	for _, r in ipairs(roots) do
		for _, nm in ipairs(names) do
			local m = r:FindFirstChild(nm)
			if m and m:IsA("Model") then return m end
		end
	end
	for _, r in ipairs(roots) do
		for _, d in ipairs(r:GetDescendants()) do
			if d:IsA("Model") then
				for _, nm in ipairs(names) do
					if d.Name == nm then return d end
				end
			end
		end
	end
	return nil
end

---------------------------------------------------------------- данные классов

local classes = {
	{
		id = "diver",
		name = "ДАЙВЕР",
		icon = "\u{2693}\u{FE0F}", -- ⚓ (эмодзи-стиль → гарантированно рисуется)
		stars = 1,
		models = { "StarterCharacter", "Diver", "diver", "DiverCharacter" },
		perks = {
			"Полная защита от радиации океана",
			"Дольше находишься под водой",
			"2× шанс редких сокровищ от дайверов",
		},
		quests = {
			{ "Погрузиться на глубину", "0/50" },
			{ "Собрать жемчуг", "0/100" },
		},
	},
	{
		id = "survivor",
		name = "ВЫЖИВШИЙ",
		icon = "\u{1F480}", -- 💀 (эмодзи → гарантированно рисуется)
		stars = 2,
		models = { "survivor", "Survivor", "SurvivorCharacter" },
		perks = {
			"Медленнее расходуются голод и жажда",
			"Повышенный урон от оружия",
			"2× к населению при освобождении островов",
		},
		quests = {
			{ "Прожить дней подряд", "0/7" },
			{ "Одолеть акул", "0/25" },
		},
	},
}

-- состояние приходит с сервера (RemoteFunction "ClassAction"):
--   classLevels[id] = уровень 0..3 (0 = не куплен, >=1 = куплен),
--   selectedClassId = id активного класса. selected — просто индекс
--   подсвеченной строки в списке.
local selected        = 1
local classLevels     = { diver = 0, survivor = 0 }
local selectedClassId = ""
local actionMode      = "buy" -- режим большой кнопки: buy/select/upgrade/max
local classRemote     = ReplicatedStorage:WaitForChild("ClassAction")

-- предварительное объявление (используются в замыканиях строк ниже)
local refreshAll
local spawnPreview
local frameClass
local displayLayout

---------------------------------------------------------------- GUI: корень

local gui = Instance.new("ScreenGui")
gui.Name = "ClassMenuGui"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
gui.DisplayOrder = 110
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

print("[ClassMenuUI] script started")

-- корень прозрачный и не перехватывает ввод (центр показывает 3D-персонажа)
local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundTransparency = 1
root.Active = false
root.Visible = false
root.Parent = gui

-- по кнопке каждой панели свой UIScale (масштаб от своего AnchorPoint),
-- чтобы левый/правый/верх/низ оставались приклеены к краям
-- телефон определяем так же, как в LobbyMainUI: касания есть, мыши нет

local scalers = {}
local function attachScale(inst)
	local sc = Instance.new("UIScale")
	sc.Parent = inst
	table.insert(scalers, sc)
	return sc
end

---------------------------------------------------------------- шапка панели (общая)

local function panelHeader(parent, w, h, text)
	Theme.heading(parent, text, 32, UDim2.fromOffset(8, 0), UDim2.fromOffset(w - 16, h))
end

local leftPanel = Instance.new("Frame")
leftPanel.Name = "ClassList"
leftPanel.AnchorPoint = Vector2.new(0, 0.5)
leftPanel.Position = UDim2.new(0, 24, 0.5, 0)
local listHeight = L_HEAD_H + 18 + #classes * ROW_H + (#classes - 1) * ROW_GAP
leftPanel.Size = UDim2.fromOffset(LEFT_W, listHeight + PROGRESS_H + L_FOOT_H)
leftPanel.BackgroundColor3 = C.panelBg
leftPanel.BorderSizePixel = 0
leftPanel.ZIndex = 3
leftPanel.Parent = root
Theme.panel(leftPanel)
local leftScale = attachScale(leftPanel)

panelHeader(leftPanel, LEFT_W, L_HEAD_H, "ПЕРСОНАЖИ")

-- строки классов
local rowRefs = {}
local function buildClassRow(i)
	local cls = classes[i]
	local y = L_HEAD_H + 8 + (i - 1) * (ROW_H + ROW_GAP)
	local x = 14
	local w = LEFT_W - 28

	local row = Instance.new("TextButton")
	row.Name = "Class" .. i
	row.Position = UDim2.fromOffset(x, y)
	row.Size = UDim2.fromOffset(w, ROW_H)
	row.BackgroundColor3 = C.itemBg
	row.BorderSizePixel = 0
	row.Text = ""
	row.AutoButtonColor = false
	row.ZIndex = 4
	row.Parent = leftPanel
	local rowStroke = stroke(row, 2, Theme.cardEdge)

	-- иконка
	local iconBox = Instance.new("Frame")
	iconBox.Size = UDim2.fromOffset(56, 56)
	iconBox.Position = UDim2.fromOffset(8, (ROW_H - 56) / 2)
	iconBox.BackgroundColor3 = C.iconBg
	iconBox.BorderSizePixel = 0
	iconBox.ZIndex = 5
	iconBox.Parent = row
	Theme.artTile(iconBox, cls.id == "diver" and Theme.rim or Theme.gold)
	local icon = Instance.new("TextLabel")
	icon.BackgroundTransparency = 1
	icon.Text = cls.icon
	icon.FontFace = FONT_CYR
	icon.TextSize = 36
	icon.TextColor3 = C.iconMuted
	icon.Size = UDim2.fromScale(1, 1)
	icon.ZIndex = 6
	icon.Parent = iconBox

	-- имя
	local nameLbl = displayText(row, {
		text = cls.name, font = FONT_CYR, textSize = 26, color = C.nameMuted,
		size = UDim2.fromOffset(w - 76 - 52, 30), pos = UDim2.fromOffset(78, 7),
		xAlign = Enum.TextXAlignment.Left, strokeT = 1, shadowY = 2, zIndex = 6,
	})

	-- подстрока: «Куплено» или цена
	local ownedLbl = Instance.new("TextLabel")
	ownedLbl.BackgroundTransparency = 1
	ownedLbl.FontFace = FONT_BODY
	ownedLbl.Text = "КУПЛЕНО"
	ownedLbl.TextSize = 17
	ownedLbl.TextColor3 = C.greenBright
	ownedLbl.TextXAlignment = Enum.TextXAlignment.Left
	ownedLbl.Position = UDim2.fromOffset(78, 39)
	ownedLbl.Size = UDim2.fromOffset(140, 20)
	ownedLbl.ZIndex = 6
	ownedLbl.Visible = false
	ownedLbl.Parent = row
	stroke(ownedLbl, 1, C.black)

	local priceHolder, priceLbl = coinAmount(row, 78, 37, 24, 22, C.gold, 6)

	-- звёзды
	local starsLbl = Instance.new("TextLabel")
	starsLbl.BackgroundTransparency = 1
	starsLbl.FontFace = FONT_CYR
	starsLbl.Text = string.rep("\u{2605}", cls.stars)
	starsLbl.TextSize = 19
	starsLbl.TextColor3 = C.gold
	starsLbl.TextXAlignment = Enum.TextXAlignment.Right
	starsLbl.AnchorPoint = Vector2.new(1, 0)
	starsLbl.Position = UDim2.fromOffset(w - 12, 12)
	starsLbl.Size = UDim2.fromOffset(80, 22)
	starsLbl.ZIndex = 6
	starsLbl.Parent = row
	stroke(starsLbl, 1, C.black)

	rowRefs[i] = {
		row = row, rowStroke = rowStroke, icon = icon, name = nameLbl,
		ownedLbl = ownedLbl, priceHolder = priceHolder, priceLbl = priceLbl,
	}

	row.MouseEnter:Connect(function()
		if selected ~= i then row.BackgroundColor3 = C.itemSel end
	end)
	row.MouseLeave:Connect(function()
		if selected ~= i then row.BackgroundColor3 = C.itemBg end
	end)
	row.Activated:Connect(function()
		if selected == i then return end
		selected = i
		refreshAll()
		spawnPreview()
		if _G.LobbyCameraOwner == "Classes" then frameClass(0.25) end
	end)
end

local progress = Instance.new("Frame")
progress.Name = "ClassProgress"
progress.Position = UDim2.fromOffset(14, listHeight)
progress.Size = UDim2.fromOffset(LEFT_W - 28, PROGRESS_H - 10)
progress.BackgroundColor3 = Theme.card
progress.BorderSizePixel = 0
progress.ZIndex = 4
progress.Parent = leftPanel

local progressTitle = displayText(progress, {
	text = "", font = Theme.headingFont, textSize = 20, color = Theme.title,
	pos = UDim2.fromOffset(10, 4), size = UDim2.new(1, -20, 0, 24),
	xAlign = Enum.TextXAlignment.Left, zIndex = 5,
})
local steps = {}
local stepWidth = (LEFT_W - 48 - (Config.MAX_CLASS_LEVEL - 1) * 5) / Config.MAX_CLASS_LEVEL
for stage = 1, Config.MAX_CLASS_LEVEL do
	local step = Instance.new("TextLabel")
	step.Size = UDim2.fromOffset(stepWidth, 22)
	step.Position = UDim2.fromOffset(10 + (stage - 1) * (stepWidth + 5), 33)
	step.FontFace = FONT_BODY
	step.TextSize = 16
	step.Text = tostring(stage)
	step.BorderSizePixel = 0
	step.ZIndex = 5
	step.Parent = progress
	steps[stage] = step
end
local nextUpgrade = displayText(progress, {
	text = "", font = FONT_800, textSize = 16, color = Theme.secondary,
	pos = UDim2.fromOffset(10, 60), size = UDim2.new(1, -20, 0, 24),
	xAlign = Enum.TextXAlignment.Left, zIndex = 5,
})

-- футер баланса
local footer = Instance.new("Frame")
footer.AnchorPoint = Vector2.new(0, 1)
footer.Position = UDim2.new(0, 0, 1, 0)
footer.Size = UDim2.fromOffset(LEFT_W, L_FOOT_H)
footer.BackgroundColor3 = C.footerBg
footer.BorderSizePixel = 0
footer.ZIndex = 4
footer.Parent = leftPanel
local footerLine = Instance.new("Frame")
footerLine.Size = UDim2.fromOffset(LEFT_W, 1)
footerLine.BackgroundColor3 = Theme.cardEdge
footerLine.BorderSizePixel = 0
footerLine.ZIndex = 5
footerLine.Parent = footer

local balLabel = Instance.new("TextLabel")
balLabel.BackgroundTransparency = 1
balLabel.FontFace = FONT_BODY
balLabel.Text = "БАЛАНС:"
balLabel.TextSize = 16
balLabel.TextColor3 = C.blueLabel
balLabel.TextXAlignment = Enum.TextXAlignment.Left
balLabel.Position = UDim2.fromOffset(18, 0)
balLabel.Size = UDim2.fromOffset(140, L_FOOT_H)
balLabel.ZIndex = 5
balLabel.Parent = footer

local balHolder = Instance.new("Frame")
balHolder.BackgroundTransparency = 1
balHolder.AnchorPoint = Vector2.new(1, 0.5)
balHolder.Position = UDim2.new(1, -18, 0.5, 0)
balHolder.Size = UDim2.fromOffset(200, 30)
balHolder.ZIndex = 5
balHolder.Parent = footer
local balLayout = Instance.new("UIListLayout")
balLayout.FillDirection = Enum.FillDirection.Horizontal
balLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
balLayout.VerticalAlignment = Enum.VerticalAlignment.Center
balLayout.SortOrder = Enum.SortOrder.LayoutOrder
balLayout.Padding = UDim.new(0, 6)
balLayout.Parent = balHolder
local balCoin = Instance.new("ImageLabel")
balCoin.BackgroundTransparency = 1
balCoin.Image = COIN_IMG
balCoin.ScaleType = Enum.ScaleType.Fit
balCoin.Size = UDim2.fromOffset(26, 26)
balCoin.LayoutOrder = 1
balCoin.ZIndex = 5
balCoin.Parent = balHolder
local balValue = Instance.new("TextLabel")
balValue.BackgroundTransparency = 1
balValue.FontFace = FONT_CYR
balValue.Text = "0"
balValue.TextSize = 24
balValue.TextColor3 = C.gold
balValue.TextXAlignment = Enum.TextXAlignment.Right
balValue.AutomaticSize = Enum.AutomaticSize.X
balValue.Size = UDim2.fromOffset(0, 30)
balValue.LayoutOrder = 2
balValue.ZIndex = 5
balValue.Parent = balHolder
stroke(balValue, 1, C.black)

local function refreshBalance()
	balValue.Text = fmtNum(player:GetAttribute(Config.BALANCE_ATTR) or 0)
end
player:GetAttributeChangedSignal(Config.BALANCE_ATTR):Connect(refreshBalance)

for i = 1, #classes do buildClassRow(i) end

---------------------------------------------------------------- ПРАВАЯ панель: ПРЕИМУЩЕСТВА

local rightPanel = Instance.new("Frame")
rightPanel.Name = "Perks"
rightPanel.AnchorPoint = Vector2.new(1, 0.5)
rightPanel.Position = UDim2.new(1, -24, 0.5, 0)
rightPanel.Size = UDim2.fromOffset(RIGHT_W, PANEL_H)
rightPanel.BackgroundColor3 = C.panelBg
rightPanel.BorderSizePixel = 0
rightPanel.ZIndex = 3
rightPanel.Parent = root
Theme.panel(rightPanel)
local rightScale = attachScale(rightPanel)

panelHeader(rightPanel, RIGHT_W, R_HEAD_H, "ПРЕИМУЩЕСТВА")

--[[ ⚠️ КРЕСТИК ЗАКРЫТИЯ — ЕДИНЫЙ АРТ, БЕЗ СВОИХ РАМОК.
     Во всех окнах лобби кнопка закрытия обязана выглядеть одинаково, эталон —
     модал «Создать пати» в Lobby/LobbyMainUI. Раньше здесь был оранжевый
     TextButton с буквой «X», обводкой и подпоркой-UIPadding — своя, ни на что
     не похожая кнопка.
     Теперь берём готовую картинку Config.CLOSE_ICON: подложка, белая обводка и
     сам крест уже НАРИСОВАНЫ НА НЕЙ. Поэтому под неё нельзя класть ни UICorner,
     ни UIStroke, ни UIGradient, ни UIPadding, ни текстовую «X» — любая своя
     рамка ляжет второй поверх нарисованной и разъедется с ней.
     Ховер сделан через Size, а НЕ через UIScale: UIScale растит кадр вместе с
     детьми от левого верхнего угла, и кнопка при наведении уезжала бы вбок.
     Size же меняется вокруг AnchorPoint (0.5, 0.5), то есть строго из центра. ]]
local CROSS_IMAGE = Config.CLOSE_ICON
local CROSS_BASE  = 62
local CROSS_SIZE  = CROSS_BASE   -- пересчитывается в updateScale
local CROSS_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local closeBtn = Instance.new("ImageButton")
closeBtn.Name = "Close"
--[[ ⚠️ КРЕСТИК ЖИВЁТ В УГЛУ ЭКРАНА, А НЕ НА ПАНЕЛИ. ЭТО ОБЩЕЕ ПРАВИЛО.
     Раньше он висел на правой панели: панели у меню разные по размеру и
     положению, поэтому при переключении арсенал ↔ классы кнопка прыгала с
     места на место. Теперь координаты и родитель одинаковые во всех меню —
     полноэкранный слой и (1, -10, 0, 10), — и крестик стоит там же, куда
     игрок только что целился.
     Заодно ушла причина прежнего исключения: над панелью его поднимали, чтобы
     не накрыть заголовок «ПРЕИМУЩЕСТВА», а в углу экрана накрывать нечего. ]]
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10)
closeBtn.Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE)
closeBtn.BackgroundTransparency = 1
closeBtn.Image = CROSS_IMAGE
closeBtn.ScaleType = Enum.ScaleType.Fit
closeBtn.AutoButtonColor = false
closeBtn.ZIndex = 12
-- родитель — полноэкранный корень: панели масштабируются каждая своим
-- UIScale, и крестик на панели ездил бы вместе с ней
closeBtn.Parent = root
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER, { Size = UDim2.fromOffset(CROSS_SIZE * 1.08, CROSS_SIZE * 1.08) }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER, { Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE) }):Play()
end)

-- строки преимуществ
local perkRefs = {}
local function buildPerkRow(i)
	local y = R_HEAD_H + 8 + (i - 1) * (PERK_H + PERK_GAP)
	local x = 16
	local w = RIGHT_W - 32

	local prow = Instance.new("Frame")
	prow.Position = UDim2.fromOffset(x, y)
	prow.Size = UDim2.fromOffset(w, PERK_H)
	prow.BackgroundColor3 = C.perkOff
	prow.BorderSizePixel = 0
	prow.ZIndex = 4
	prow.Parent = rightPanel
	stroke(prow, 1, Theme.cardEdge)

	-- блок уровня
	local lvlCap = Instance.new("TextLabel")
	lvlCap.BackgroundTransparency = 1
	lvlCap.FontFace = FONT_BODY
	lvlCap.Text = "УРОВЕНЬ"
	lvlCap.TextSize = 13
	lvlCap.TextColor3 = C.blueLabel
	lvlCap.Position = UDim2.fromOffset(8, 4)
	lvlCap.Size = UDim2.fromOffset(60, 16)
	lvlCap.ZIndex = 5
	lvlCap.Parent = prow
	local lvlNum = Instance.new("TextLabel")
	lvlNum.BackgroundTransparency = 1
	lvlNum.FontFace = FONT_CYR
	lvlNum.Text = tostring(i)
	lvlNum.TextSize = 36
	lvlNum.TextColor3 = C.muted
	lvlNum.Position = UDim2.fromOffset(8, 18)
	lvlNum.Size = UDim2.fromOffset(60, 38)
	lvlNum.ZIndex = 5
	lvlNum.Parent = prow
	stroke(lvlNum, 1, C.black)

	-- текст преимущества
	local ptext = Instance.new("TextLabel")
	ptext.BackgroundTransparency = 1
	ptext.FontFace = FONT_800
	ptext.Text = ""
	ptext.TextSize = 17
	ptext.TextColor3 = C.perkTextOff
	ptext.TextXAlignment = Enum.TextXAlignment.Left
	ptext.TextYAlignment = Enum.TextYAlignment.Center
	ptext.TextWrapped = true
	ptext.Position = UDim2.fromOffset(74, 3)
	ptext.Size = UDim2.fromOffset(w - 74 - 50, PERK_H - 6)
	ptext.ZIndex = 5
	ptext.Parent = prow

	-- индикатор справа: замок (заблокировано) / галочка (открыто)
	local lockBox = Instance.new("Frame")
	lockBox.AnchorPoint = Vector2.new(1, 0.5)
	lockBox.Position = UDim2.new(1, -10, 0.5, 0)
	lockBox.Size = UDim2.fromOffset(36, 36)
	lockBox.BackgroundColor3 = C.iconBg
	lockBox.BorderSizePixel = 0
	lockBox.ZIndex = 5
	lockBox.Parent = prow
	stroke(lockBox, 2, C.black)
	local lockGlyph = Instance.new("TextLabel")
	lockGlyph.BackgroundTransparency = 1
	lockGlyph.FontFace = FONT_CYR
	lockGlyph.Text = "\u{1F512}"
	lockGlyph.TextSize = 20
	lockGlyph.TextColor3 = C.blueLabel
	lockGlyph.Size = UDim2.fromScale(1, 1)
	lockGlyph.ZIndex = 6
	lockGlyph.Parent = lockBox

	local checkHolder = Instance.new("Frame")
	checkHolder.BackgroundTransparency = 1
	checkHolder.AnchorPoint = Vector2.new(1, 0.5)
	checkHolder.Position = UDim2.new(1, -12, 0.5, 0)
	checkHolder.Size = UDim2.fromOffset(34, 34)
	checkHolder.ZIndex = 6
	checkHolder.Visible = false
	checkHolder.Parent = prow
	drawCheck(checkHolder, 17, 15, 1.0, 6)

	perkRefs[i] = {
		row = prow, lvlNum = lvlNum, text = ptext,
		lockBox = lockBox, lockGlyph = lockGlyph, check = checkHolder,
	}
end
for i = 1, 3 do buildPerkRow(i) end

-- бонусное преимущество (низ правой панели)
local bonus = Instance.new("Frame")
bonus.AnchorPoint = Vector2.new(0.5, 1)
bonus.Position = UDim2.new(0.5, 0, 1, -14)
bonus.Size = UDim2.fromOffset(RIGHT_W - 32, BONUS_H)
bonus.BackgroundColor3 = C.bonusBg
bonus.BorderSizePixel = 0
bonus.ZIndex = 5
bonus.Parent = rightPanel
stroke(bonus, 3, C.gold)
local bonusTitle = Instance.new("TextLabel")
bonusTitle.BackgroundTransparency = 1
bonusTitle.FontFace = FONT_BODY
bonusTitle.Text = "БОНУСНОЕ ПРЕИМУЩЕСТВО"
bonusTitle.TextSize = 18
bonusTitle.TextColor3 = C.gold
bonusTitle.Position = UDim2.fromOffset(0, 3)
bonusTitle.Size = UDim2.fromOffset(RIGHT_W - 32, 22)
bonusTitle.ZIndex = 6
bonusTitle.Parent = bonus
stroke(bonusTitle, 1, C.black)
local bonusDesc = Instance.new("TextLabel")
bonusDesc.BackgroundTransparency = 1
bonusDesc.FontFace = FONT_800
bonusDesc.Text = "Дополнительное преимущество из любого случайного класса!"
bonusDesc.TextSize = 17
bonusDesc.TextColor3 = C.nameMuted
bonusDesc.TextWrapped = true
bonusDesc.TextYAlignment = Enum.TextYAlignment.Top
bonusDesc.Position = UDim2.fromOffset(14, 26)
bonusDesc.Size = UDim2.fromOffset(RIGHT_W - 60, 38)
bonusDesc.ZIndex = 6
bonusDesc.Parent = bonus
local bonusReq = Instance.new("TextLabel")
bonusReq.BackgroundTransparency = 1
bonusReq.FontFace = FONT_BODY
bonusReq.Text = "\u{1F512}  Нужен уровень 3"
bonusReq.TextSize = 18
bonusReq.TextColor3 = C.white
bonusReq.AnchorPoint = Vector2.new(0.5, 1)
bonusReq.Position = UDim2.new(0.5, 0, 1, -2)
bonusReq.Size = UDim2.fromOffset(RIGHT_W - 32, 24)
bonusReq.ZIndex = 6
bonusReq.Parent = bonus
stroke(bonusReq, 1, C.black)

---------------------------------------------------------------- ЦЕНТР: имя, требования, действие

-- имя выбранного класса (верх центра)
-- ⚠️ ОПУЩЕНО ОТ ВЕРХНЕЙ КРОМКИ. На 22 пикселях надпись упиралась в верх окна
-- и её срезало: у неё крупный кегль (58) плюс обводка с тенью, которые в
-- высоту холдера не входят.
local nameHolder = Instance.new("Frame")
nameHolder.AnchorPoint = Vector2.new(0.5, 0)
nameHolder.Position = UDim2.new(0.5, 0, 0, 64)
nameHolder.Size = UDim2.fromOffset(370, 62)
nameHolder.BackgroundTransparency = 1
nameHolder.ZIndex = 6
nameHolder.Parent = root
attachScale(nameHolder)
Theme.heading(nameHolder, "КЛАССЫ", 46, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
local selName = Theme.heading(nameHolder, "", 34, UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, 42), Theme.white)

-- требования (под именем)
local REQ_W = 620
local Q_W   = 520
local Q_X   = (REQ_W - Q_W) / 2  -- центрируем колонку заданий
-- требования держим ВНИЗУ, прямо над кнопкой ВЫБРАТЬ: сверху они
-- загораживали лицо персонажа
local reqHolder = Instance.new("Frame")
reqHolder.AnchorPoint = Vector2.new(0.5, 1)
reqHolder.Position = UDim2.new(0.5, 0, 1, -102)
reqHolder.Size = UDim2.fromOffset(REQ_W, 118)
reqHolder.BackgroundTransparency = 1
reqHolder.ZIndex = 6
reqHolder.Parent = root
attachScale(reqHolder)

-- плашка заголовка требований — по центру колонки
local reqPlate = Instance.new("Frame")
reqPlate.AnchorPoint = Vector2.new(0.5, 0)
reqPlate.BackgroundColor3 = C.reqPlate
reqPlate.BorderSizePixel = 0
reqPlate.AutomaticSize = Enum.AutomaticSize.X
reqPlate.Size = UDim2.fromOffset(0, 46)
reqPlate.Position = UDim2.new(0.5, 0, 0, 0)
reqPlate.ZIndex = 7
reqPlate.Parent = reqHolder
stroke(reqPlate, 3, C.black)
local reqTitle = Instance.new("TextLabel")
reqTitle.BackgroundTransparency = 1
reqTitle.FontFace = FONT_BODY
reqTitle.Text = "Требования на уровень 2:"
reqTitle.TextSize = 26
reqTitle.TextColor3 = C.white
reqTitle.TextXAlignment = Enum.TextXAlignment.Center
reqTitle.AutomaticSize = Enum.AutomaticSize.X
reqTitle.Size = UDim2.fromOffset(0, 46)
reqTitle.ZIndex = 8
reqTitle.Parent = reqPlate
stroke(reqTitle, 1, C.black)
local reqPad = Instance.new("UIPadding")
reqPad.PaddingLeft = UDim.new(0, 26)
reqPad.PaddingRight = UDim.new(0, 26)
reqPad.Parent = reqPlate

local questRefs = {}
for i = 1, 2 do
	local qy = 54 + (i - 1) * 32
	local qtext = Instance.new("TextLabel")
	qtext.BackgroundTransparency = 1
	qtext.FontFace = FONT_800
	qtext.Text = ""
	qtext.TextSize = 22
	qtext.TextColor3 = C.white
	qtext.TextXAlignment = Enum.TextXAlignment.Left
	qtext.Position = UDim2.fromOffset(Q_X, qy)
	qtext.Size = UDim2.fromOffset(Q_W - 130, 30)
	qtext.ZIndex = 7
	qtext.Parent = reqHolder
	stroke(qtext, 2, C.black)
	local qprog = Instance.new("TextLabel")
	qprog.BackgroundTransparency = 1
	qprog.FontFace = FONT_CYR
	qprog.Text = ""
	qprog.TextSize = 27
	qprog.TextColor3 = C.white
	qprog.TextXAlignment = Enum.TextXAlignment.Right
	qprog.AnchorPoint = Vector2.new(1, 0)
	qprog.Position = UDim2.fromOffset(Q_X + Q_W, qy - 2)
	qprog.Size = UDim2.fromOffset(120, 30)
	qprog.ZIndex = 7
	qprog.Parent = reqHolder
	stroke(qprog, 2, C.black)
	questRefs[i] = { text = qtext, prog = qprog }
end

-- кнопка действия (низ центра)
local ACT_W, ACT_H = 360, 68
local actionHolder = Instance.new("Frame")
actionHolder.AnchorPoint = Vector2.new(0.5, 1)
actionHolder.Size = UDim2.fromOffset(ACT_W, ACT_H)
actionHolder.BackgroundTransparency = 1
actionHolder.ZIndex = 6
actionHolder.Parent = root
attachScale(actionHolder)

local actionBtn = Instance.new("TextButton")
actionBtn.Size = UDim2.fromOffset(ACT_W, ACT_H)
actionBtn.BackgroundColor3 = Theme.white
actionBtn.BorderSizePixel = 0
actionBtn.Text = ""
actionBtn.AutoButtonColor = false
actionBtn.ZIndex = 6
actionBtn.Parent = actionHolder
local actionGradient = Theme.actionButton(actionBtn)
local actionLabel = displayText(actionBtn, {
	text = "КУПИТЬ", font = Theme.headingFont, textSize = 34, color = C.white,
	size = UDim2.fromOffset(ACT_W - 40, ACT_H - 18), pos = UDim2.fromOffset(20, 9),
	strokeT = 2, shadowY = 4, zIndex = 7, scaled = true,
})
actionBtn.MouseEnter:Connect(function()
	if actionMode ~= "max" then actionBtn.BackgroundColor3 = Color3.fromRGB(238, 255, 218) end
end)
actionBtn.MouseLeave:Connect(function() actionBtn.BackgroundColor3 = Theme.white end)

---------------------------------------------------------------- обновление визуала

refreshAll = function()
	local cls = classes[selected]
	local id  = cls.id
	local cfg = Config.ClassById[id]
	local level = classLevels[id] or 0
	local isOwned = level >= 1
	local isSelected = selectedClassId == id

	selName.Text = cls.name
	progressTitle.Text = ("%s  ·  %d/%d"):format(cls.name, level, Config.MAX_CLASS_LEVEL)
	for stage, step in ipairs(steps) do
		step.BackgroundColor3 = stage <= level and Theme.success or Theme.cardEdge
		step.TextColor3 = stage <= level and C.black or Theme.secondary
	end
	if level >= Config.MAX_CLASS_LEVEL then
		nextUpgrade.Text = "Все уровни открыты"
	else
		local cost = fmtNum(Config.classPriceFor(cfg, level))
		nextUpgrade.Text = level == 0 and ("Открытие класса · " .. cost .. " пиратов")
			or ("Уровень " .. (level + 1) .. " · " .. cost .. " пиратов")
	end
	bonusReq.Text = level >= 3 and "Доступно на уровне 3" or "\u{1F512}  Нужен уровень 3"
	bonusReq.TextColor3 = level >= 3 and Theme.success or Theme.secondary
	

	refreshBalance()

	-- строки классов
	for i, ref in ipairs(rowRefs) do
		local rid = classes[i].id
		local rowOwned = (classLevels[rid] or 0) >= 1
		local sel = i == selected
		ref.row.BackgroundColor3 = sel and C.itemSel or C.itemBg
		ref.rowStroke.Color = sel and Theme.rim or Theme.cardEdge
		ref.name.TextColor3 = sel and C.white or C.nameMuted
		ref.icon.TextColor3 = sel and C.iconSel or C.iconMuted
		ref.ownedLbl.Text = rid == selectedClassId and "ВЫБРАН" or "КУПЛЕНО"
		ref.ownedLbl.Visible = rowOwned
		ref.priceHolder.Visible = not rowOwned
		if not rowOwned then
			ref.priceLbl.Text = fmtNum(Config.classPriceFor(Config.ClassById[rid], 0))
		end
	end

	-- большая кнопка: КУПИТЬ → ВЫБРАТЬ → УЛУЧШИТЬ → МАКС
	if not isOwned then
		actionMode = "buy"
		actionLabel.Text = "КУПИТЬ — " .. fmtNum(Config.classPriceFor(cfg, 0))

	elseif not isSelected then
		actionMode = "select"
		actionLabel.Text = "ВЫБРАТЬ"

	elseif level < Config.MAX_CLASS_LEVEL then
		actionMode = "upgrade"
		actionLabel.Text = "УЛУЧШИТЬ — " .. fmtNum(Config.classPriceFor(cfg, level))

	else
		actionMode = "max"
		actionLabel.Text = "МАКС. УРОВЕНЬ"

	end
	actionGradient.Color = actionMode == "max" and Theme.inactive or Theme.action
	actionBtn.BackgroundColor3 = Theme.white
	local aShadow = actionBtn:FindFirstChild("Shadow")
	if aShadow then aShadow.Text = actionLabel.Text end

	-- блок «требований» отключён: прокачка теперь за пиратов (кнопкой),
	-- а не за задания
	reqHolder.Visible = false

	-- преимущества: открыты по уровню класса (уровень N открывает перк N)
	for i, pref in ipairs(perkRefs) do
		local text = cls.perks[i] or ""
		local unlocked = isOwned and level >= i
		pref.text.Text = text
		pref.row.BackgroundColor3 = unlocked and C.perkOn or C.perkOff
		pref.lvlNum.TextColor3 = unlocked and Theme.success or C.muted
		pref.text.TextColor3 = unlocked and C.white or C.perkTextOff
		pref.lockBox.Visible = not unlocked
		pref.lockGlyph.Visible = not unlocked
		pref.check.Visible = unlocked
	end
end

---------------------------------------------------------------- связь с сервером (ClassAction)

-- читаем актуальные уровни/выбор из атрибутов игрока (их ставит сервис)
local function syncFromAttributes()
	for _, c in ipairs(Config.Classes) do
		classLevels[c.id] = player:GetAttribute(Config.CLASS_LEVEL_PREFIX .. c.id) or 0
	end
	selectedClassId = player:GetAttribute(Config.CLASS_SELECTED_ATTR) or ""
end

-- короткий тост об ошибке над кнопкой действия
local actionToast
local function showToast(text, color)
	if not actionToast then
		actionToast = Instance.new("TextLabel")
		actionToast.AnchorPoint = Vector2.new(0.5, 1)
		actionToast.Position = UDim2.new(0.5, 0, 0, -6)
		actionToast.Size = UDim2.fromOffset(ACT_W, 30)
		actionToast.BackgroundColor3 = C.panelBg
		actionToast.BorderSizePixel = 0
		actionToast.FontFace = Theme.bodyFont
		actionToast.TextSize = 18
		actionToast.TextScaled = true
		actionToast.ZIndex = 9
		actionToast.Visible = false
		actionToast.Parent = actionHolder
		local st = Instance.new("UIStroke")
		st.Thickness = 2
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = actionToast
		local cap = Instance.new("UITextSizeConstraint")
		cap.MaxTextSize = 18
		cap.Parent = actionToast
	end
	actionToast.Text = text
	actionToast.TextColor3 = color or C.itemRed
	local border = actionToast:FindFirstChildOfClass("UIStroke")
	if border then border.Color = color or C.itemRed end
	actionToast.Visible = true
	task.delay(2, function()
		if actionToast and actionToast.Text == text then actionToast.Visible = false end
	end)
end

local busyClient = false
local function invokeClass(action, id)
	if busyClient then return end
	busyClient = true
	task.spawn(function()
		local ok, res = pcall(function() return classRemote:InvokeServer(action, id) end)
		busyClient = false
		if ok and type(res) == "table" and res.ok then
			syncFromAttributes()
			if res.level then classLevels[id] = res.level end
			if type(res.selected) == "string" then selectedClassId = res.selected end
			refreshBalance()
			refreshAll()
		else
			local err = (ok and type(res) == "table" and res.err) or "ОШИБКА"
			showToast(tostring(err), C.itemRed)
		end
	end)
end

-- подтягиваем состояние при открытии: сразу из атрибутов + сверка через get
local function refreshClassState()
	syncFromAttributes()
	refreshBalance()
	refreshAll()
	task.spawn(function()
		local ok, res = pcall(function() return classRemote:InvokeServer("get") end)
		if ok and type(res) == "table" and res.ok then
			for _, c in ipairs(Config.Classes) do
				classLevels[c.id] = (res.levels and res.levels[c.id]) or classLevels[c.id]
			end
			if type(res.selected) == "string" then selectedClassId = res.selected end
			refreshAll()
		end
	end)
end

-- реагируем на изменения атрибутов (в т.ч. если баланс/класс поменялись извне)
player:GetAttributeChangedSignal(Config.CLASS_SELECTED_ATTR):Connect(function()
	syncFromAttributes(); refreshAll()
end)
for _, c in ipairs(Config.Classes) do
	player:GetAttributeChangedSignal(Config.CLASS_LEVEL_PREFIX .. c.id):Connect(function()
		syncFromAttributes(); refreshAll()
	end)
end

actionBtn.Activated:Connect(function()
	local id = classes[selected].id
	if actionMode == "buy" then
		invokeClass("buy", id)
	elseif actionMode == "select" then
		invokeClass("select", id)
	elseif actionMode == "upgrade" then
		invokeClass("upgrade", id)
	end
end)

---------------------------------------------------------------- камера + превью

local spawnHero, cameraClass

local previewFolder = Instance.new("Folder")
previewFolder.Name = "ClassMenuPreview"
previewFolder.Parent = workspace

-- ─── ДЫМ ПРИ СМЕНЕ КЛАССА ───
-- ⚠️ ЭТО ЧАСТИЦЫ, А НЕ КАРТИНКА-ФЛИПБУК. Не возвращать спрайт-лист.
-- Раньше здесь крутился спрайт-лист дыма в BillboardGui. Плоский кадр,
-- всегда развёрнутый к камере, читался именно как наклейка: у облака
-- был силуэт, а герой оказывался ЗА ним или ПЕРЕД ним, но не внутри.
-- ParticleEmitter решает обе проблемы разом: десятки полупрозрачных
-- клубов перекрываются (никаких границ), рождаются в объёме вокруг
-- фигуры (часть рисуется перед героем, часть за ним) и живут каждый
-- свою жизнь — это и читается как дым.
--
-- Текстура — встроенная в движок (rbxasset://), поэтому не требует
-- загрузки и модерации и не может отвалиться. Если захочется своей —
-- поменять SMOKE_TEXTURE на rbxassetid:// ОДИНОЧНОГО клуба (не на
-- спрайт-лист: эмиттер не умеет листать кадры).
local SMOKE_TEXTURE  = "rbxasset://textures/particles/smoke_main.dds"
local SMOKE_COUNT    = 13                         -- частиц в залпе
local SMOKE_UP       = 2.4                        -- студов выше верха SpawnHero (центр фигуры)
local SMOKE_VOLUME   = Vector3.new(2.2, 3.4, 2.2) -- объём, в котором рождаются частицы
local SMOKE_LIFE     = NumberRange.new(0.34, 0.58)
local SMOKE_SPEED    = NumberRange.new(4, 8)      -- начальная скорость разлёта
local SMOKE_DRAG     = 6                          -- торможение: рывок и зависание
local SMOKE_SPIN     = NumberRange.new(-110, 110)
local SMOKE_MIN_A    = 0.58                       -- прозрачность в самый плотный момент
local SMOKE_COVER    = 0.13                       -- сек: пока прячем модель

local smokePart, smokeEmitter

local function ensureSmoke()
	if smokePart and smokePart.Parent then return true end
	if not spawnHero then return false end

	smokePart = Instance.new("Part")
	smokePart.Name = "ClassSmoke"
	smokePart.Size = SMOKE_VOLUME
	smokePart.Transparency = 1
	smokePart.Anchored = true
	smokePart.CanCollide = false
	smokePart.CanQuery = false
	smokePart.CanTouch = false
	smokePart.CastShadow = false
	smokePart.CFrame = CFrame.new(spawnHero.Position + Vector3.new(0, spawnHero.Size.Y / 2 + SMOKE_UP, 0))
	smokePart.Parent = previewFolder

	local e = Instance.new("ParticleEmitter")
	e.Name = "Puff"
	e.Texture = SMOKE_TEXTURE
	e.Rate = 0                        -- только залпом, через Emit
	e.Lifetime = SMOKE_LIFE
	e.Speed = SMOKE_SPEED
	e.Drag = SMOKE_DRAG
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = SMOKE_SPIN
	e.Color = ColorSequence.new(Color3.new(1, 1, 1))
	e.LightEmission = 0.12
	e.LightInfluence = 0
	e.EmissionDirection = Enum.NormalId.Top
	-- частицы рождаются во всём объёме парта и летят наружу: облако
	-- обволакивает фигуру, а не висит перед ней одной стенкой
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	-- растут и расплываются, как настоящий клуб
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.45, 2.3),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	-- быстро проявляются, долго тают
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, SMOKE_MIN_A),
		NumberSequenceKeypoint.new(0.55, SMOKE_MIN_A + 0.20),
		NumberSequenceKeypoint.new(1, 1),
	})
	-- Enabled оставляем true, а поток гасим через Rate = 0: Emit() надёжно
	-- работает только у включённого эмиттера, при этом сам по себе он
	-- ничего не сыплет
	e.Enabled = true
	e.Parent = smokePart

	smokeEmitter = e
	return true
end

local function stopSmokePuff()
	if smokeEmitter then smokeEmitter:Clear() end
end

local function playSmokePuff()
	if not ensureSmoke() then return end
	smokeEmitter:Clear()
	smokeEmitter:Emit(SMOKE_COUNT)
end

local function setPreviewHidden(model, hidden)
	local m = hidden and 1 or 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = m
		end
	end
end

local currentPreview
local currentTrack
local function clearPreview()
	stopSmokePuff()
	if currentTrack then
		pcall(function() currentTrack:Stop() end)
		currentTrack = nil
	end
	if currentPreview then
		currentPreview:Destroy()
		currentPreview = nil
	end
end

spawnPreview = function()
	clearPreview()
	if not spawnHero then return end
	local cls = classes[selected]
	local src = findClassModel(cls.models)
	if not src then
		warn("[ClassMenuUI] модель класса не найдена: " .. table.concat(cls.models, "/"))
		return
	end
	src.Archivable = true
	local clone = src:Clone()
	if not clone then
		warn("[ClassMenuUI] Clone вернул nil (Archivable?) для " .. src.Name)
		return
	end

	-- запоминаем AnimationId ДО удаления скриптов: если Animation лежит
	-- внутри скрипта Animate, он удалится вместе с ним — а id нам нужен
	local animId
	do
		local a = clone:FindFirstChildWhichIsA("Animation", true)
		if a then animId = a.AnimationId end
	end

	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
			d:Destroy()
		end
	end
	local hum = clone:FindFirstChildWhichIsA("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.AutoRotate = false
	end

	local rootPart = clone:FindFirstChild("HumanoidRootPart")
		or clone.PrimaryPart
		or clone:FindFirstChildWhichIsA("BasePart")
	if not clone.PrimaryPart then clone.PrimaryPart = rootPart end

	-- якорим ТОЛЬКО корень (риг стоит на месте), остальные части — без якоря
	-- и невесомые, чтобы аниматор двигал их через Motor6D. Если заякорить всё,
	-- анимация не проигрывается (риг «замороженный»).
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if d == rootPart then
				d.Anchored = true
			else
				d.Anchored = false
				d.Massless = true
			end
		end
	end
	clone.Name = "ClassPreview"
	clone.Parent = previewFolder

	-- ориентируем лицом к камере, ставим ногами на верх SpawnHero
	local facePoint = cameraClass and cameraClass.Position
		or (spawnHero.Position + spawnHero.CFrame.LookVector * 10)
	local look = Vector3.new(facePoint.X, spawnHero.Position.Y, facePoint.Z)
	clone:PivotTo(CFrame.lookAt(spawnHero.Position, look))
	local bbcf, bbsize = clone:GetBoundingBox()
	local surfaceY = spawnHero.Position.Y + spawnHero.Size.Y / 2
	local lift = surfaceY - (bbcf.Position.Y - bbsize.Y / 2)
	clone:PivotTo(clone:GetPivot() + Vector3.new(0, lift, 0))
	currentPreview = clone

	-- Дым ровно в момент подмены: герой «выходит» из облака.
	playSmokePuff()

	-- Пока облако набирает плотность, новой модели ещё не видно — так
	-- подмена не бросается в глаза: герой выходит уже из дыма.
	if SMOKE_COVER > 0 then
		setPreviewHidden(clone, true)
		task.delay(SMOKE_COVER, function()
			if clone.Parent then setPreviewHidden(clone, false) end
		end)
	end

	-- анимация: берём Animation из модели, зацикливаем и играем
	if hum and animId and animId ~= "" then
		local animator = hum:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = hum
		end
		local animInst = Instance.new("Animation")
		animInst.AnimationId = animId
		local ok, track = pcall(function() return animator:LoadAnimation(animInst) end)
		if ok and track then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Idle
			track:Play(0.15)
			currentTrack = track
		else
			warn("[ClassMenuUI] не удалось загрузить анимацию (" .. animId .. "): " .. tostring(track))
		end
	elseif hum then
		warn("[ClassMenuUI] Animation внутри модели не найдена или пустой AnimationId")
	end
end

local savedCF
local camTween
local camTaken = false
local restoreToken = 0

frameClass = function(duration)
	if not cameraClass or not displayLayout then return end
	local target = cameraClass.CFrame
	if spawnHero and classes[selected].id == "diver" then
		local depth = -target:PointToObjectSpace(spawnHero.Position).Z
		target = target * CFrame.new(0, 0, -math.max(0, depth) * DIVER_CAMERA_ADVANCE)
	end
	-- The display marker was composed on a 1450 x 800 canvas. Preserve its
	-- portrait crop in the space left between the heading and the action.
	if spawnHero then
		local viewport, center = Layout.projection(displayLayout.previewCenter)
		local fit = math.min(displayLayout.previewSize.X / 460, displayLayout.previewSize.Y / 410)
		local depth = math.max(1, -target:PointToObjectSpace(spawnHero.Position).Z)
		local tangent = math.tan(math.rad(camera.FieldOfView / 2))
		local distance = depth * viewport.Y / (800 * fit)
		local perPixel = 2 * tangent * distance / viewport.Y
		target *= CFrame.new((viewport.X / 2 - center.X) * perPixel,
			0.0875 * tangent * depth + (center.Y - viewport.Y / 2) * perPixel, distance - depth)
	end
	if camTween then camTween:Cancel() end
	camTween = TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { CFrame = target })
	camTween:Play()
end

local function moveCameraToDisplay()
	if not cameraClass then return end
	camera = workspace.CurrentCamera -- живая камера (движок мог её заменить)
	-- запоминаем ТОЛЬКО позицию и только если камера была нормальной, чтобы
	-- случайно не сохранить «витринный» CFrame при повторном открытии
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		savedCF = camera.CFrame
	end
	restoreToken += 1 -- гасит любой отложенный возврат управления
	camera.CameraType = Enum.CameraType.Scriptable
	camTaken = true
	-- ⚠️ ОТМЕЧАЕМСЯ ХОЗЯИНОМ КАМЕРЫ (см. пояснение у restoreCamera ниже).
	_G.LobbyCameraOwner = "Classes"
	frameClass(0.7)
end

-- НАДЁЖНО вернуть камеру персонажу: всегда Custom + текущий живой Humanoid.
-- Не завязано на Completed твина (Cancel его НЕ вызывает — из-за этого раньше
-- камера могла залипнуть в Scriptable, если твин прерывался).
local function bindCameraToChar()
	camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local char = player.Character
	local hum = char and char:FindFirstChildWhichIsA("Humanoid")
	if hum then camera.CameraSubject = hum end
end

--[[ ⚠️ КАМЕРА ОДНА НА ВСЕ МЕНЮ — У НЕЁ ДОЛЖЕН БЫТЬ ХОЗЯИН.
     Переход из одного меню-витрины в другое шёл так: панель закрывала первое,
     то возвращало камеру персонажу отложенным вызовом (иначе она залипала в
     Scriptable), а второе тем временем уже увозило её к своей витрине. Через
     полсекунды срабатывал отложенный возврат ПЕРВОГО меню и утаскивал камеру
     обратно к игроку — при открытом втором меню.
     Поэтому у камеры теперь есть хозяин: кто её взял, тот и записан в
     _G.LobbyCameraOwner. Возвращать её имеет право только текущий хозяин;
     чужой отложенный возврат видит, что владелец сменился, и молчит. ]]
local function restoreCamera()
	if not camTaken then return end
	camTaken = false
	if _G.LobbyCameraOwner ~= "Classes" then
		-- камеру уже увело другое меню — не трогаем её вовсе
		camTaken = false
		return
	end
	_G.LobbyCameraOwner = nil
	camera = workspace.CurrentCamera
	if camTween then camTween:Cancel() end
	restoreToken += 1
	local myToken = restoreToken
	if savedCF then
		camTween = TweenService:Create(camera,
			TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ CFrame = savedCF })
		camTween:Play()
	end
	-- принудительно отдаём камеру персонажу через ~0.42с, ДОИГРАЛ твин или нет;
	-- токен отменяет возврат, если за это время меню открыли снова
	task.delay(0.42, function()
		if myToken ~= restoreToken then return end
		-- за эти полсекунды камеру мог забрать сосед — тогда возврат не наш
		if _G.LobbyCameraOwner ~= nil then return end
		bindCameraToChar()
	end)
end

-- заморозка передвижения (пока смотрим на витрину — чтобы персонаж не ушёл)
local savedWS, savedJP, savedJH, savedAuto
local function freezePlayer()
	local char = player.Character
	local hum = char and char:FindFirstChildWhichIsA("Humanoid")
	if not hum then return end
	savedWS, savedJP, savedJH, savedAuto = hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, hum.AutoRotate
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.JumpHeight = 0
	hum.AutoRotate = false
end
local function unfreezePlayer()
	local char = player.Character
	local hum = char and char:FindFirstChildWhichIsA("Humanoid")
	if not hum then return end
	hum.WalkSpeed = savedWS or 16
	hum.JumpPower = savedJP or 50
	hum.JumpHeight = savedJH or 7.2
	hum.AutoRotate = savedAuto ~= false
end

---------------------------------------------------------------- открытие/закрытие

-- приводим найденный инстанс к BasePart (если это Model — берём PrimaryPart
-- или первый BasePart), чтобы .Position / .Size / .CFrame были доступны
local function asPart(inst)
	if not inst then return nil end
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function resolveWorldRefs()
	-- освежаем камеру: движок мог заменить workspace.CurrentCamera на старте,
	-- и закэшированный при загрузке аплинк указывал бы на «мёртвую» камеру
	camera = workspace.CurrentCamera
	-- ждём парты (первый вход может случиться до их репликации на клиент);
	-- fallback — рекурсивный поиск, если они вложены в модель/папку
	spawnHero = asPart(workspace:WaitForChild("SpawnHero", 5)) or asPart(findFirstNamed(workspace, "SpawnHero"))
	cameraClass = asPart(workspace:WaitForChild("Camera_Class", 5)) or asPart(findFirstNamed(workspace, "Camera_Class"))
	if not spawnHero then warn("[ClassMenuUI] SpawnHero не найден в Workspace") end
	if not cameraClass then warn("[ClassMenuUI] Camera_Class не найден в Workspace") end
end

-- орб AbilityOrb: буква E открывает меню; пока меню открыто — орб и ВСЕ
-- его потомки прячутся (Transparency=1 / Enabled=false), т.к. на его месте
-- (SpawnHero) стоит превью-персонаж
local abilityOrb, orbPrompt, orbVisState

local function setOrbVisible(visible)
	if orbVisState then
		for inst, s in pairs(orbVisState) do
			if inst and inst.Parent then
				if s.prop == "Transparency" then
					inst.Transparency = visible and s.val or 1
				else -- Enabled: частицы/лучи/гуи/свет
					inst.Enabled = visible and s.val or false
				end
			end
		end
	end
	if orbPrompt then orbPrompt.Enabled = visible end
end

local isOpen = false
-- id: открыть сразу на этом классе (нажали на персонажа в лобби)
local function pickClass(id)
	for i, c in ipairs(classes) do
		if c.id == id then selected = i end
	end
end
local function openMenu(id)
	if isOpen then
		if type(id) == "string" and classes[selected].id ~= id then
			pickClass(id)
			refreshAll()
			spawnPreview()
			frameClass(0.25)
		end
		return
	end
	if type(id) == "string" then pickClass(id) end
	isOpen = true
	resolveWorldRefs()
	refreshClassState()
	root.Visible = true
	freezePlayer()
	moveCameraToDisplay()
	spawnPreview()
	setOrbVisible(false)
end

local function closeMenu()
	if not isOpen then return end
	isOpen = false
	root.Visible = false
	clearPreview()
	restoreCamera()
	unfreezePlayer()
	setOrbVisible(true)
end

closeBtn.Activated:Connect(closeMenu)

---------------------------------------------------------------- кнопка открытия (слева)

local testBtn = Instance.new("TextButton")
testBtn.Name = "OpenClassMenu"
testBtn.Size = UDim2.fromOffset(170, 56)
testBtn.AnchorPoint = Vector2.new(1, 0.5)      -- якорь справа: кнопка ушла в ПРАВУЮ колонку
testBtn.Position = UDim2.new(1, -24, 0.5, -104) -- правая колонка, 1 из 2
testBtn.BackgroundColor3 = C.orange
testBtn.BorderSizePixel = 0
testBtn.Text = ""
testBtn.AutoButtonColor = false
testBtn.Parent = gui
stroke(testBtn, 4, C.black)
testBtn.MouseEnter:Connect(function() testBtn.BackgroundColor3 = C.orangeHov end)
testBtn.MouseLeave:Connect(function() testBtn.BackgroundColor3 = C.orange end)
displayText(testBtn, {
	text = "КЛАССЫ", font = FONT_CYR, textSize = 22, color = C.white,
	size = UDim2.fromOffset(170 - 24, 56 - 16), pos = UDim2.fromOffset(12, 8),
	strokeT = 2, shadowY = 2, zIndex = 2, scaled = true,
})
testBtn.Activated:Connect(function()
	if isOpen then closeMenu() else openMenu() end
end)

-- Вход теперь один — нижняя панель лобби (LobbyMainUI). Свою кнопку
-- прячем, а открытие отдаём наружу одной функцией.
testBtn.Visible = false
_G.OpenLobbyMenu_Classes = openMenu
--[[ ⚠️ ЗАКРЫТИЕ СНАРУЖИ — ЧТОБЫ ДВА МЕНЮ НЕ ВИСЕЛИ РАЗОМ.
     Меню-витрины (классы и арсенал) уводят камеру и замораживают персонажа.
     Открытое поверх открытого давало два интерфейса на экране и драку за
     камеру: одно меню возвращало её персонажу, пока второе держало на витрине.
     Нижняя панель зовёт эту ручку у всех соседей перед тем, как открыть своё. ]]
_G.CloseLobbyMenu_Classes = closeMenu

---------------------------------------------------------------- триггер по орбу (E)

task.spawn(function()
	local orb = workspace:WaitForChild("AbilityOrb", 20) or findFirstNamed(workspace, "AbilityOrb")
	if not orb then
		warn("[ClassMenuUI] AbilityOrb не найден в Workspace")
		return
	end
	abilityOrb = orb

	-- запоминаем исходную видимость орба и всех потомков (для восстановления)
	orbVisState = {}
	local function cap(inst)
		if inst:IsA("BasePart") or inst:IsA("Decal") or inst:IsA("Texture") then
			orbVisState[inst] = { prop = "Transparency", val = inst.Transparency }
		elseif inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam")
			or inst:IsA("SurfaceGui") or inst:IsA("BillboardGui") or inst:IsA("Light") then
			orbVisState[inst] = { prop = "Enabled", val = inst.Enabled }
		end
	end
	cap(orb)
	for _, d in ipairs(orb:GetDescendants()) do cap(d) end

	-- промпт «нажми E»
	local prompt = orb:FindFirstChildWhichIsA("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Классы"
		prompt.ObjectText = ""
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 14
		prompt.Parent = orb
	end
	orbPrompt = prompt

	-- если меню уже открыто к моменту инициализации — сразу прячем орб
	if isOpen then setOrbVisible(false) end

	prompt.Triggered:Connect(function(plr)
		if plr ~= player then return end
		if isOpen then closeMenu() else openMenu() end
	end)
end)

---------------------------------------------------------------- масштаб под экран

local function updateScale()
	if gui.AbsoluteSize.X < 2 or gui.AbsoluteSize.Y < 2 then return end
	displayLayout = Layout.showcase(gui.AbsoluteSize, false)
	local d = displayLayout
	leftPanel.Position = UDim2.fromOffset(d.left.X, d.left.Y)
	rightPanel.Position = UDim2.fromOffset(d.right.X, d.right.Y)
	nameHolder.Position = UDim2.fromOffset(d.axis, d.titleY)
	actionHolder.Position = UDim2.fromOffset(d.axis, d.actionY)
	for _, sc in ipairs(scalers) do
		sc.Scale = (sc == leftScale or sc == rightScale) and d.panelScale or d.scale
	end
	CROSS_SIZE = d.closeSize
	closeBtn.Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE)
	closeBtn.Position = UDim2.new(1, -d.closeInset, 0, d.closeInset)
	if _G.LobbyCameraOwner == "Classes" then frameClass(0.12) end
end
root:GetPropertyChangedSignal("Visible"):Connect(function()
	if root.Visible then updateScale() end
end)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(updateScale)
Layout.gamepad(root, function() return rowRefs[selected].row end, closeMenu, "Classes")
updateScale()

refreshAll()
print("[ClassMenuUI] menu built OK")
