--------------------------------------------------------------------
-- PirateShopUI.client.lua
-- Меню покупки донат-валюты «Пират» по референсу
-- «Покупка Пиратов.dc.html» (воспроизведение 1:1). Пока БЕЗ
-- механики покупки: открытие по тестовой кнопке, кнопки цены —
-- только визуальное «вдавливание».
-- Крестик — единый арт Config.CLOSE_ICON (как во всех меню лобби).
-- Иконка монеты и декор — заглушки: заменить на ImageLabel с
-- rbxassetid (assets/pirate-coin.png), когда будут ассеты.
--------------------------------------------------------------------

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config     = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local shopRemote = ReplicatedStorage:WaitForChild("PirateShopAction")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera    = workspace.CurrentCamera

---------------------------------------------------------------- tokens

local C = {
	pageDark   = Color3.fromHex("0d0d0d"),
	panelBg    = Color3.fromHex("161616"),
	sectionBg  = Color3.fromHex("1c1c1c"),
	dot        = Color3.fromHex("2e2e2e"),
	cardBg     = Color3.fromHex("1d1d1d"),
	black      = Color3.fromHex("000000"),
	white      = Color3.fromHex("ffffff"),
	gold       = Color3.fromHex("f2b524"),
	goldDark   = Color3.fromHex("a86f0d"),
	xOrange    = Color3.fromHex("e2571f"),
	xOrangeHov = Color3.fromHex("f06a30"),
	xText      = Color3.fromHex("3d1205"),
	buyGreen   = Color3.fromHex("33b23d"),
	robuxDark  = Color3.fromHex("1a5c20"),
	giftBlue   = Color3.fromHex("3fa7e8"),
}

local FONT_DISPLAY = Font.fromEnum(Enum.Font.GothamBlack)

local ASSETS = {
	coin    = "rbxassetid://91804834134790",
	flag    = "rbxassetid://75502190537385",
	skull   = "rbxassetid://121038162929387",
	anchor  = "rbxassetid://95198724422571",
	compass = "rbxassetid://97349366084909",
}

---------------------------------------------------------------- геометрия (px эталона)

local PANEL_W  = 620
local HEADER_H = 82
local LINE_H   = 6
local LIST_PAD = 20
local CARD_GAP = 18
local CARD_W   = PANEL_W - LIST_PAD * 2 -- 580
local CARD_H   = 186
local LIST_Y   = HEADER_H + LINE_H
local PANEL_H  = LIST_Y + LIST_PAD * 2 + CARD_H * 4 + CARD_GAP * 3

---------------------------------------------------------------- данные (визуальные, без сервера)

-- заголовки/декор — локально; количество и цена — из общего конфига
-- (Config.SHOP_PACKS), те же цифры проверяет сервер при начислении
local PACKS = {
	{ title = "СУНДУК ПИРАТОВ",  titleColor = Color3.fromHex("e0641f"), decor = "flag",    decorOp = 0.5 },
	{ title = "МНОГО ПИРАТОВ",   titleColor = Color3.fromHex("e86bc7"), decor = "skull",   decorOp = 0.30 },
	{ title = "КУЧА ПИРАТОВ",    titleColor = Color3.fromHex("3fa7e8"), decor = "anchor",  decorOp = 0.26 },
	{ title = "НЕМНОГО ПИРАТОВ", titleColor = Color3.fromHex("9a9a9a"), decor = "compass", decorOp = 0.22 },
}
for i, p in ipairs(PACKS) do
	local cfg = Config.SHOP_PACKS[i]
	p.amount = cfg and cfg.amount or 0
	p.price = cfg and cfg.robux or 0
end

---------------------------------------------------------------- helpers

local function fmtNum(n)
	local s, out, count = tostring(n), "", 0
	for i = #s, 1, -1 do
		out = s:sub(i, i) .. out
		count += 1
		if count % 3 == 0 and i > 1 then out = " " .. out end
	end
	return out
end

local function stroke(inst, thickness, color)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or C.black
	s.ApplyStrokeMode = inst:IsA("TextLabel") and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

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
	main.ZIndex = p.zIndex or 3

	if p.scaled then
		main.TextScaled = true
		local sizeCap = Instance.new("UITextSizeConstraint")
		sizeCap.MaxTextSize = p.textSize
		sizeCap.Parent = main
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

-- Паттерн из двух сеток крупных тёмных точек (как в шапке макета)
local function addDots(parent, w, h)
	parent.ClipsDescendants = true
	local d = 14
	local grids = { { 35, 37 }, { 64, 66 } }
	for _, g in ipairs(grids) do
		local ox = g[1] % 58
		local oy = g[2] % 58
		for y = oy - 58, h + 58, 58 do
			for x = ox - 58, w + 58, 58 do
				local dot = Instance.new("Frame")
				dot.Size = UDim2.fromOffset(d, d)
				dot.Position = UDim2.fromOffset(x - d / 2, y - d / 2)
				dot.BackgroundColor3 = C.dot
				dot.BorderSizePixel = 0
				dot.ZIndex = 2
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0.5, 0)
				corner.Parent = dot
				dot.Parent = parent
			end
		end
	end
end

local function hover(btn, normal, hovered)
	btn.MouseEnter:Connect(function() btn.BackgroundColor3 = hovered end)
	btn.MouseLeave:Connect(function() btn.BackgroundColor3 = normal end)
end

-- кнопка с жёсткой чёрной тенью 0/4px и «вдавливанием» при нажатии
local function pressable(btn, shadow, x, y)
	btn.MouseButton1Down:Connect(function()
		btn.Position = UDim2.fromOffset(x, y + 4)
		shadow.Visible = false
	end)
	local function release()
		btn.Position = UDim2.fromOffset(x, y)
		shadow.Visible = true
	end
	btn.MouseButton1Up:Connect(release)
	btn.MouseLeave:Connect(release)
end

local function brightnessHover(btn, base)
	btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = Color3.new(
			math.min(base.R * 1.15, 1), math.min(base.G * 1.15, 1), math.min(base.B * 1.15, 1))
	end)
	btn.MouseLeave:Connect(function() btn.BackgroundColor3 = base end)
end

---------------------------------------------------------------- корневой GUI

local gui = Instance.new("ScreenGui")
gui.Name = "PirateShopGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 102
gui.Parent = playerGui

print("[PirateShopUI] script started")

local overlay = Instance.new("Frame")
overlay.Name = "Overlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = C.black
overlay.BackgroundTransparency = 0.45
overlay.BorderSizePixel = 0
overlay.Active = true
overlay.Visible = false
overlay.Parent = gui

---------------------------------------------------------------- тестовая кнопка открытия

local testBtn = Instance.new("TextButton")
testBtn.Name = "OpenPirateShop"
testBtn.Size = UDim2.fromOffset(170, 56)
testBtn.AnchorPoint = Vector2.new(0, 0.5)
testBtn.Position = UDim2.new(0, 24, 0.5, 32) -- левая колонка, 3 из 3
testBtn.BackgroundColor3 = C.xOrange
testBtn.BorderSizePixel = 0
testBtn.Text = ""
testBtn.AutoButtonColor = false
testBtn.Parent = gui
stroke(testBtn, 4, C.black)
hover(testBtn, C.xOrange, C.xOrangeHov)

displayText(testBtn, {
	text = "ПИРАТЫ",
	font = FONT_DISPLAY, textSize = 22, color = C.white,
	size = UDim2.fromOffset(170 - 24, 56 - 16), pos = UDim2.fromOffset(12, 8),
	strokeT = 2, shadowY = 2, zIndex = 2, scaled = true,
})

testBtn.Activated:Connect(function()
	overlay.Visible = not overlay.Visible
end)

-- Вход теперь один — нижняя панель лобби (LobbyMainUI). Свою кнопку
-- прячем, а открытие отдаём наружу одной функцией.
-- «Пиратов» в нижней панели нет: покупка валюты висит на плюсике кристалла.
testBtn.Visible = false
_G.OpenLobbyMenu_Pirates = function() overlay.Visible = true end
_G.CloseLobbyMenu_Pirates = function() overlay.Visible = false end

---------------------------------------------------------------- панель

local holder = Instance.new("Frame")
holder.Name = "PanelHolder"
holder.AnchorPoint = Vector2.new(0.5, 0.5)
holder.Position = UDim2.fromScale(0.5, 0.5)
holder.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
holder.BackgroundTransparency = 1
holder.Parent = overlay

local uiScale = Instance.new("UIScale")
uiScale.Parent = holder

local function updateScale()
	local vp = camera.ViewportSize
	uiScale.Scale = math.min(0.72, (vp.X * 0.65) / PANEL_W, (vp.Y * 0.85) / PANEL_H)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
updateScale()

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
panel.BackgroundColor3 = C.panelBg
panel.BorderSizePixel = 0
panel.Parent = holder
stroke(panel, 3, C.black)

--[[ ⚠️ ПОКУПКА ВЫКЛЮЧЕНА, И ЭТО НЕ КОСМЕТИКА.
     Паки начислялись сразу по нажатию, без Robux: любой игрок мог накрутить
     себе баланс, а база у лобби и игры общая — накрученное уезжало в мир.
     Настоящий запрет стоит на СЕРВЕРЕ (WeaponUpgradeService, SHOP_ENABLED):
     эта надпись — только объяснение игроку. Клиентская проверка ничего не
     защищает, её можно обойти, и полагаться на неё нельзя.
     Когда появится MarketplaceService.ProcessReceipt — снять оба замка. ]]
local notice = Instance.new("TextLabel")
notice.Name = "Notice"
notice.AnchorPoint = Vector2.new(0.5, 1)
notice.Position = UDim2.new(0.5, 0, 1, -16)
notice.Size = UDim2.fromOffset(PANEL_W - 60, 46)
notice.BackgroundColor3 = C.black
notice.BackgroundTransparency = 1
notice.BorderSizePixel = 0
notice.FontFace = FONT_DISPLAY
notice.TextSize = 22
notice.TextColor3 = C.gold
notice.TextTransparency = 1
notice.Text = "Покупка пиратов пока не введена"
notice.ZIndex = 40
notice.Parent = panel
stroke(notice, 3, C.black)

local noticeToken = 0
local function showNotice()
	noticeToken += 1
	local my = noticeToken
	notice.BackgroundTransparency = 0.25
	notice.TextTransparency = 0
	task.delay(2.2, function()
		if my ~= noticeToken then return end   -- за это время нажали ещё раз
		TweenService:Create(notice, TweenInfo.new(0.25),
			{ BackgroundTransparency = 1, TextTransparency = 1 }):Play()
	end)
end

---------------------------------------------------------------- шапка

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.fromOffset(PANEL_W, HEADER_H)
header.BackgroundColor3 = C.sectionBg
header.BorderSizePixel = 0
header.Parent = panel
addDots(header, PANEL_W, HEADER_H)

local headerLine = Instance.new("Frame")
headerLine.Size = UDim2.fromOffset(PANEL_W, LINE_H)
headerLine.Position = UDim2.fromOffset(0, HEADER_H)
headerLine.BackgroundColor3 = C.pageDark
headerLine.BorderSizePixel = 0
headerLine.Parent = panel

displayText(header, {
	text = "КУПИТЬ ПИРАТЫ",
	font = FONT_DISPLAY, textSize = 28, color = C.white,
	size = UDim2.fromOffset(PANEL_W - 120, HEADER_H), pos = UDim2.fromOffset(24, 0),
	xAlign = Enum.TextXAlignment.Left, shadowY = 3, zIndex = 4, scaled = true,
})

-- Кнопка закрытия — единый арт для всех меню лобби. Эталон: модал
-- «Создать пати» в Lobby/LobbyMainUI, картинка одна и та же
-- (Config.CLOSE_ICON из Shared/WeaponUpgradeConfig).
-- ⚠️ Под эту картинку НЕЛЬЗЯ класть свои рамки и текст: подложка,
-- чёрная обводка и сам крест уже нарисованы в арте. UICorner/UIStroke/
-- UIGradient дадут вторую кромку («квадрат под квадратом»), а буква «X»
-- — второй крест поверх нарисованного. Поэтому здесь голый ImageButton
-- без фона: ни stroke(), ни UIPadding.
-- Ховер сделан через Size, а не через UIScale: UIScale тянет ДЕТЕЙ от
-- левого верхнего угла, и кнопка с AnchorPoint (0.5, 0.5) при увеличении
-- уезжала бы вбок из угла панели.
local CROSS_IMAGE = Config.CLOSE_ICON
local CROSS_SIZE  = 62
local CROSS_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- родитель — сама панель окна (у неё нет ClipsDescendants), а не шапка:
-- шапке addDots() выставляет ClipsDescendants = true и крестик, торчащий
-- за угол, обрезало бы
local closeBtn = Instance.new("ImageButton")
closeBtn.Name = "Close"
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10) -- кнопка целиком ВНУТРИ панели, в правом верхнем углу с отступом 10 px
closeBtn.Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE)
closeBtn.BackgroundTransparency = 1
closeBtn.Image = CROSS_IMAGE
closeBtn.ScaleType = Enum.ScaleType.Fit
closeBtn.AutoButtonColor = false
closeBtn.ZIndex = 10
closeBtn.Parent = panel
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER, { Size = UDim2.fromOffset(CROSS_SIZE * 1.08, CROSS_SIZE * 1.08) }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER, { Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE) }):Play()
end)

closeBtn.Activated:Connect(function()
	overlay.Visible = false
end)

---------------------------------------------------------------- паки

for i, p in ipairs(PACKS) do
	local cardY = LIST_Y + LIST_PAD + (i - 1) * (CARD_H + CARD_GAP)

	-- жёсткая тень карточки (box-shadow 0 4px 0 #000)
	local cardShadow = Instance.new("Frame")
	cardShadow.Size = UDim2.fromOffset(CARD_W, CARD_H)
	cardShadow.Position = UDim2.fromOffset(LIST_PAD, cardY + 4)
	cardShadow.BackgroundColor3 = C.black
	cardShadow.BorderSizePixel = 0
	cardShadow.Parent = panel

	local card = Instance.new("Frame")
	card.Name = "Pack" .. i
	card.Size = UDim2.fromOffset(CARD_W, CARD_H)
	card.Position = UDim2.fromOffset(LIST_PAD, cardY)
	card.BackgroundColor3 = C.cardBg
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.ZIndex = 2
	card.Parent = panel
	stroke(card, 4, C.black)

	-- декоративная картинка справа с наклоном -8° (как в макете).
	-- Обрезка повёрнутых элементов в Roblox не работает: по высоте
	-- повёрнутый габарит (164 × 1.129 ≈ 185) впритык вписан в
	-- карточку (186), а выступ за правый край прячет маска-полоса
	-- поверх правого поля панели (см. после цикла).
	local decor = Instance.new("ImageLabel")
	decor.Name = "Decor"
	decor.BackgroundTransparency = 1
	decor.Image = ASSETS[p.decor]
	decor.ImageTransparency = 1 - p.decorOp
	decor.ScaleType = Enum.ScaleType.Fit
	decor.AnchorPoint = Vector2.new(1, 0.5)
	decor.Position = UDim2.new(1, 8, 0.5, 0)
	decor.Size = UDim2.fromOffset(164, 164)
	decor.Rotation = -8
	decor.ZIndex = 2
	decor.Parent = card

	-- название пака
	displayText(card, {
		text = p.title,
		font = FONT_DISPLAY, textSize = 26, color = p.titleColor,
		size = UDim2.fromOffset(CARD_W - 40, 32), pos = UDim2.fromOffset(20, 16),
		xAlign = Enum.TextXAlignment.Left, shadowY = 3, zIndex = 4,
	})

	-- монета + количество
	local coinIcon = Instance.new("ImageLabel")
	coinIcon.Name = "CoinIcon"
	coinIcon.BackgroundTransparency = 1
	coinIcon.Image = ASSETS.coin
	coinIcon.ScaleType = Enum.ScaleType.Fit
	coinIcon.AnchorPoint = Vector2.new(0, 0.5)
	coinIcon.Position = UDim2.new(0, 20, 0, 82)
	coinIcon.Size = UDim2.fromOffset(48, 48)
	coinIcon.ZIndex = 3
	coinIcon.Parent = card
	displayText(card, {
		text = fmtNum(p.amount),
		font = FONT_DISPLAY, textSize = 38, color = C.white,
		size = UDim2.fromOffset(300, 48), pos = UDim2.fromOffset(80, 58),
		xAlign = Enum.TextXAlignment.Left, shadowY = 3, zIndex = 4,
	})

	-- кнопки: цена в Robux (зелёная) + подарок (синяя), справа
	local BTN_Y = 117
	local BTN_H = 46
	local giftW = 52
	local priceText = tostring(p.price)
	local priceW = 76 + 14 * #priceText
	local giftX = CARD_W - 20 - giftW
	local priceX = giftX - 12 - priceW

	local priceShadow = Instance.new("Frame")
	priceShadow.Size = UDim2.fromOffset(priceW, BTN_H)
	priceShadow.Position = UDim2.fromOffset(priceX, BTN_Y + 4)
	priceShadow.BackgroundColor3 = C.black
	priceShadow.BorderSizePixel = 0
	priceShadow.ZIndex = 3
	priceShadow.Parent = card

	local priceBtn = Instance.new("TextButton")
	priceBtn.Size = UDim2.fromOffset(priceW, BTN_H)
	priceBtn.Position = UDim2.fromOffset(priceX, BTN_Y)
	priceBtn.BackgroundColor3 = C.buyGreen
	priceBtn.BorderSizePixel = 0
	priceBtn.Text = ""
	priceBtn.AutoButtonColor = false
	priceBtn.ZIndex = 4
	priceBtn.Parent = card
	stroke(priceBtn, 3, C.black)
	brightnessHover(priceBtn, C.buyGreen)
	pressable(priceBtn, priceShadow, priceX, BTN_Y)

	-- Покупка выключена: сервер её всё равно отклонит (см. надпись выше),
	-- поэтому даже не дёргаем remote — просто объясняем игроку.
	priceBtn.Activated:Connect(showNotice)

	-- значок Robux: белый круг с тёмно-зелёной каймой и квадратом
	local rbx = Instance.new("Frame")
	rbx.Size = UDim2.fromOffset(22, 22)
	rbx.AnchorPoint = Vector2.new(0, 0.5)
	rbx.Position = UDim2.new(0, 16, 0.5, 0)
	rbx.BackgroundColor3 = C.white
	rbx.BorderSizePixel = 0
	rbx.ZIndex = 5
	rbx.Parent = priceBtn
	local rbxCorner = Instance.new("UICorner")
	rbxCorner.CornerRadius = UDim.new(0.5, 0)
	rbxCorner.Parent = rbx
	stroke(rbx, 3, C.robuxDark)

	local rbxSquare = Instance.new("Frame")
	rbxSquare.Size = UDim2.fromOffset(8, 8)
	rbxSquare.AnchorPoint = Vector2.new(0.5, 0.5)
	rbxSquare.Position = UDim2.fromScale(0.5, 0.5)
	rbxSquare.BackgroundColor3 = C.robuxDark
	rbxSquare.BorderSizePixel = 0
	rbxSquare.ZIndex = 6
	rbxSquare.Parent = rbx

	local priceLabel = Instance.new("TextLabel")
	priceLabel.BackgroundTransparency = 1
	priceLabel.FontFace = FONT_DISPLAY
	priceLabel.Text = priceText
	priceLabel.TextSize = 22
	priceLabel.TextColor3 = C.white
	priceLabel.TextXAlignment = Enum.TextXAlignment.Left
	priceLabel.Size = UDim2.fromOffset(priceW - 48, BTN_H)
	priceLabel.Position = UDim2.fromOffset(48, 0)
	priceLabel.ZIndex = 5
	priceLabel.Parent = priceBtn

	local giftShadow = Instance.new("Frame")
	giftShadow.Size = UDim2.fromOffset(giftW, BTN_H)
	giftShadow.Position = UDim2.fromOffset(giftX, BTN_Y + 4)
	giftShadow.BackgroundColor3 = C.black
	giftShadow.BorderSizePixel = 0
	giftShadow.ZIndex = 3
	giftShadow.Parent = card

	local giftBtn = Instance.new("TextButton")
	giftBtn.Size = UDim2.fromOffset(giftW, BTN_H)
	giftBtn.Position = UDim2.fromOffset(giftX, BTN_Y)
	giftBtn.BackgroundColor3 = C.giftBlue
	giftBtn.BorderSizePixel = 0
	giftBtn.FontFace = FONT_DISPLAY
	giftBtn.Text = "\u{1F381}"
	giftBtn.TextSize = 24
	giftBtn.AutoButtonColor = false
	giftBtn.ZIndex = 4
	giftBtn.Parent = card
	stroke(giftBtn, 3, C.black)
	brightnessHover(giftBtn, C.giftBlue)
	pressable(giftBtn, giftShadow, giftX, BTN_Y)
end

-- маска-полоса цвета фона панели поверх правого поля: прячет выступ
-- повёрнутого декора за краем карточек (имитация overflow:hidden)
local rightMask = Instance.new("Frame")
rightMask.Name = "RightMask"
rightMask.Position = UDim2.fromOffset(LIST_PAD + CARD_W + 4, LIST_Y)
rightMask.Size = UDim2.fromOffset(PANEL_W - (LIST_PAD + CARD_W + 4), PANEL_H - LIST_Y)
rightMask.BackgroundColor3 = C.panelBg
rightMask.BorderSizePixel = 0
rightMask.ZIndex = 5
rightMask.Parent = panel

print("[PirateShopUI] menu built OK")
