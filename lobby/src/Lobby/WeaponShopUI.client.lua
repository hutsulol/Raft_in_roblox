--------------------------------------------------------------------
-- WeaponShopUI.client.lua
-- МАГАЗИН ОРУЖИЯ: разовая ПОКУПКА пушек, закрытых с начала игры
-- (Config.Unlocks). Дизайн — тот же язык, что и «ПРОКАЧКА ОРУЖИЯ»:
-- те же токены цветов, точки в шапке, диагональная штриховка плиток,
-- звёзды под плиткой, полосы УРОН/ТЕМП снизу, общий крестик закрытия.
-- Отличие одно: покупается доступность пушки, а не уровень прокачки.
--
-- После покупки пушка:
--   • начинает выпадать в ночной рулетке игры (проценты остальных
--     призов пересчитываются сами — см. RewardRoll.buildPool);
--   • появляется в меню «ПРОКАЧКА ОРУЖИЯ» (до покупки её там нет).
--
-- Сервер (WeaponUpgradeService) — истина: списывает пиратов и пишет
-- data.unlocks в общий DataStore PirateProgress_v1.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config        = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local upgradeRemote = ReplicatedStorage:WaitForChild("WeaponUpgradeAction")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera    = workspace.CurrentCamera

---------------------------------------------------------------- tokens (1:1 с меню прокачки)

local C = {
	pageDark   = Color3.fromHex("0d0d0d"),
	panelBg    = Color3.fromHex("161616"),
	sectionBg  = Color3.fromHex("1c1c1c"),
	dot        = Color3.fromHex("2e2e2e"),
	tileBg     = Color3.fromHex("1d1d1d"),
	stripe     = Color3.fromHex("242424"),
	chipBg     = Color3.fromHex("111111"),
	chipBorder = Color3.fromHex("333333"),
	black      = Color3.fromHex("000000"),
	white      = Color3.fromHex("ffffff"),
	gold       = Color3.fromHex("f2b524"),
	orangeX    = Color3.fromHex("ed6a1f"),
	orangeXHov = Color3.fromHex("f57b35"),
	xText      = Color3.fromHex("6e1c10"),
	gray888    = Color3.fromHex("888888"),
	gray555    = Color3.fromHex("555555"),
	barBg      = Color3.fromHex("111111"),
	dmgFill    = Color3.fromHex("e0641f"),
	rofFill    = Color3.fromHex("33b23d"),
	ownedGreen = Color3.fromHex("33b23d"),
	buyGold    = Color3.fromHex("e0a32a"),
	buyGoldHov = Color3.fromHex("f2b83c"),
	ownedGray  = Color3.fromHex("b8b8b8"),
	flashRed   = Color3.fromHex("d43535"),
}

local FONT_DISPLAY = Font.fromEnum(Enum.Font.GothamBlack)
local FONT_BOLD    = Font.fromEnum(Enum.Font.GothamBold)
local COIN_IMG     = "rbxassetid://91804834134790"
local STAR_FULL    = "rbxassetid://128165533748650"
local STAR_HALF    = "rbxassetid://104758515646132"

---------------------------------------------------------------- геометрия

local SHOP       = Config.Unlocks
local N          = #SHOP
local TILE       = 150
local GAP        = 24
local GRID_PAD   = 28
local STAR_ROW_H = 30 -- место под звёзды под плиткой
local COLS       = math.min(math.max(N, 1), 4)
local ROWS       = math.max(1, math.ceil(N / COLS))
local PANEL_W    = 860
local HEADER_H   = 92
local LINE_H     = 6
local GRID_Y     = HEADER_H + LINE_H
local GRID_H     = GRID_PAD * 2 + (TILE + STAR_ROW_H) * ROWS + GAP * (ROWS - 1)
local BOTTOM_Y   = GRID_Y + GRID_H + LINE_H
local BOTTOM_H   = 118
local PANEL_H    = BOTTOM_Y + BOTTOM_H
local BUY_W, BUY_H = 190, 52

-- блок характеристик снизу (между описанием и кнопкой покупки)
local STATS_X = 300
local BAR_X   = 348
local BAR_W   = 180

---------------------------------------------------------------- helpers (те же, что в меню прокачки)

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

local function addDots(parent, w, h)
	parent.ClipsDescendants = true
	local d = 14
	for _, g in ipairs({ { 35, 37 }, { 64, 66 } }) do
		local ox, oy = g[1] % 58, g[2] % 58
		for y = oy - 58, h + 58, 58 do
			for x = ox - 58, w + 58, 58 do
				local dot = Instance.new("Frame")
				dot.Size = UDim2.fromOffset(d, d)
				dot.Position = UDim2.fromOffset(x - d / 2, y - d / 2)
				dot.BackgroundColor3 = C.dot
				dot.BorderSizePixel = 0
				dot.ZIndex = 2
				Instance.new("UICorner", dot).CornerRadius = UDim.new(0.5, 0)
				dot.Parent = parent
			end
		end
	end
end

local function addStripes(parent, size)
	local period, thick = 28.28, 10
	local k = -size + period / 2
	while k < size do
		local chord = 1.414 * (size - math.abs(k)) - thick
		if chord > 4 then
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromOffset((size + k) / 2, (size - k) / 2)
			bar.Size = UDim2.fromOffset(chord, thick)
			bar.Rotation = 45
			bar.BackgroundColor3 = C.stripe
			bar.BorderSizePixel = 0
			bar.ZIndex = 2
			bar.Parent = parent
		end
		k += period
	end
end

local function hover(btn, normal, hovered)
	btn.MouseEnter:Connect(function() btn.BackgroundColor3 = hovered end)
	btn.MouseLeave:Connect(function() btn.BackgroundColor3 = normal end)
end

local function makeCoinIcon(parent, size, x, zIndex)
	local coin = Instance.new("ImageLabel")
	coin.Name = "PirateCoin"
	coin.BackgroundTransparency = 1
	coin.Image = COIN_IMG
	coin.ScaleType = Enum.ScaleType.Fit
	coin.Size = UDim2.fromOffset(size, size)
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.new(0, x, 0.5, 0)
	coin.ZIndex = zIndex
	coin.Parent = parent
	return coin
end

---------------------------------------------------------------- состояние

local function balance()
	return player:GetAttribute(Config.BALANCE_ATTR) or 0
end
local function isOwned(entry)
	return (player:GetAttribute(Config.UNLOCK_ATTR_PREFIX .. entry.id) or 0) >= 1
end
-- звёзды и характеристики берём из общего конфига прокачки: обе продаваемые
-- пушки описаны там же (Config.ById), дублировать цифры незачем
local function statsOf(entry)
	return Config.ById[entry.id]
end

---------------------------------------------------------------- корневой GUI

local gui = Instance.new("ScreenGui")
gui.Name = "WeaponShopGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 103
gui.Parent = playerGui

local overlay = Instance.new("Frame")
overlay.Name = "Overlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = C.black
overlay.BackgroundTransparency = 0.45
overlay.BorderSizePixel = 0
overlay.Active = true
overlay.Visible = false
overlay.Parent = gui

-- Кнопки меню разнесены в ДВЕ колонки, иначе пятая уезжала за нижний край экрана:
--   слева  (-104 / -36 / 32): НАГРАДЫ, ОРУЖИЕ, ПИРАТЫ
--   справа (-104 / -36):      КЛАССЫ, МАГАЗИН
local openBtn = Instance.new("TextButton")
openBtn.Name = "OpenWeaponShop"
openBtn.Size = UDim2.fromOffset(170, 56)
openBtn.AnchorPoint = Vector2.new(1, 0.5)
openBtn.Position = UDim2.new(1, -24, 0.5, -36) -- правая колонка, 2 из 2
openBtn.BackgroundColor3 = C.orangeX
openBtn.BorderSizePixel = 0
openBtn.FontFace = FONT_DISPLAY
openBtn.Text = "МАГАЗИН"
openBtn.TextSize = 22
openBtn.TextColor3 = C.white
openBtn.AutoButtonColor = false
openBtn.Parent = gui
stroke(openBtn, 4, C.black)
hover(openBtn, C.orangeX, C.orangeXHov)

openBtn.Activated:Connect(function()
	overlay.Visible = not overlay.Visible
end)

-- Вход теперь один — нижняя панель лобби (LobbyMainUI). Свою кнопку
-- прячем, а открытие отдаём наружу одной функцией.
openBtn.Visible = false
--[[ ⚠️ МАГАЗИН ВРЕМЕННО ЗАКРЫТ ПО ПРОСЬБЕ ВЛАДЕЛЬЦА.
     Кнопка «МАГАЗИН» в нижней панели будет отвечать за другое, а разблокировки
     пушек переехали в арсенал: там их и покупают, прямо на витрине.
     Меню собрано и живо — открывать его просто некому. Вернуть = раскомментировать
     строку ниже (она сохранена целиком, ничего восстанавливать не придётся). ]]
-- _G.OpenLobbyMenu_Shop = function() overlay.Visible = true end
_G.OpenLobbyMenu_Shop = function()
	warn("[WeaponShopUI] магазин закрыт: кнопка МАГАЗИН переназначена")
end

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
	uiScale.Scale = math.min(1, (vp.X * 0.74) / PANEL_W, (vp.Y * 0.82) / PANEL_H)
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

-- чип баланса: ширина ПЛАВАЮЩАЯ (AutomaticSize). При фиксированной ширине
-- длинный баланс вылезал поверх заголовка.
local chip = Instance.new("Frame")
chip.Name = "BalanceChip"
chip.AutomaticSize = Enum.AutomaticSize.X
chip.Size = UDim2.fromOffset(0, 46)
chip.AnchorPoint = Vector2.new(0, 0.5)
chip.Position = UDim2.new(0, 24, 0.5, 0)
chip.BackgroundColor3 = C.chipBg
chip.BorderSizePixel = 0
chip.ZIndex = 5
chip.Parent = header
stroke(chip, 3, C.chipBorder)
makeCoinIcon(chip, 26, 12, 6)

local chipPad = Instance.new("UIPadding")
chipPad.PaddingLeft = UDim.new(0, 46)
chipPad.PaddingRight = UDim.new(0, 14)
chipPad.Parent = chip

local balanceLabel = Instance.new("TextLabel")
balanceLabel.BackgroundTransparency = 1
balanceLabel.FontFace = FONT_DISPLAY
balanceLabel.TextSize = 20
balanceLabel.TextColor3 = C.gold
balanceLabel.TextXAlignment = Enum.TextXAlignment.Left
balanceLabel.AutomaticSize = Enum.AutomaticSize.X
balanceLabel.Size = UDim2.fromOffset(0, 46)
balanceLabel.ZIndex = 6
balanceLabel.Text = fmtNum(balance())
balanceLabel.Parent = chip
stroke(balanceLabel, 2, C.black)

-- заголовок + его тень: позицию считаем от фактической ширины чипа
local titleShadow = Instance.new("TextLabel")
titleShadow.BackgroundTransparency = 1
titleShadow.FontFace = FONT_DISPLAY
titleShadow.Text = "МАГАЗИН ОРУЖИЯ"
titleShadow.TextSize = 28
titleShadow.TextColor3 = C.black
titleShadow.TextScaled = false
titleShadow.ZIndex = 3
titleShadow.Parent = header

local titleLbl = titleShadow:Clone()
titleLbl.TextColor3 = C.white
titleLbl.ZIndex = 4
titleLbl.Parent = header
stroke(titleLbl, 2, C.black)

local function layoutHeader()
	local scale = uiScale.Scale > 0 and uiScale.Scale or 1
	local chipW = chip.AbsoluteSize.X / scale
	local left = 24 + chipW + 20
	local w = math.max(120, PANEL_W - left - 96) -- 96 — место под крестик
	titleLbl.Position = UDim2.fromOffset(left, 0)
	titleLbl.Size = UDim2.fromOffset(w, HEADER_H)
	titleShadow.Position = UDim2.fromOffset(left, 3)
	titleShadow.Size = UDim2.fromOffset(w, HEADER_H)
end
chip:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutHeader)
layoutHeader()

--[[ ⚠️ ЕДИНЫЙ КРЕСТИК ЗАКРЫТИЯ НА ВСЕ МЕНЮ ЛОББИ.
     Арт один на всё лобби — Config.CLOSE_ICON (копия литерала живёт в
     Shared/WeaponUpgradeConfig). Эталон посадки — модал «Создать пати»
     в Lobby/LobbyMainUI (там он же зовётся CROSS_IMAGE).
     ⚠️ ПОДЛОЖКА, ОБВОДКА И САМ КРЕСТ УЖЕ НАРИСОВАНЫ НА КАРТИНКЕ.
     Свои UICorner / UIStroke / UIGradient / UIPadding, тень и текстовую
     букву «X» под неё класть НЕЛЬЗЯ: получится квадрат под квадратом со
     сдвоенной кромкой (ровно это тут и было — оранжевый TextButton с
     обводкой 4px и буквой LuckiestGuy).
     Посадка везде одна: AnchorPoint (0.5, 0.5) и Position (1, 0, 0, 0) —
     кнопка целиком ВНУТРИ панели, в правом верхнем углу с отступом 10 px, половина кнопки снаружи.
     Родитель — сама панель, а не шапка: у шапки ClipsDescendants = true
     (его ставит addDots), она обрезала бы выступающую половину кнопки.
     Ховер сделан через Size, а НЕ через UIScale: UIScale тянет ДЕТЕЙ от
     ЛЕВОГО ВЕРХНЕГО угла, и кнопка при наведении уезжала бы вбок вместо
     того, чтобы расти из своего центра. ]]
local CROSS_IMAGE = Config.CLOSE_ICON
local CROSS_SIZE  = 62
local CROSS_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local closeBtn = Instance.new("ImageButton")
closeBtn.Name = "Close"
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10)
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

---------------------------------------------------------------- нижняя панель

local bottom = Instance.new("Frame")
bottom.Name = "Bottom"
bottom.Size = UDim2.fromOffset(PANEL_W, BOTTOM_H)
bottom.Position = UDim2.fromOffset(0, BOTTOM_Y)
bottom.BackgroundColor3 = C.sectionBg
bottom.BorderSizePixel = 0
bottom.Parent = panel

local bottomLine = Instance.new("Frame")
bottomLine.Size = UDim2.fromOffset(PANEL_W, LINE_H)
bottomLine.Position = UDim2.fromOffset(0, BOTTOM_Y - LINE_H)
bottomLine.BackgroundColor3 = C.pageDark
bottomLine.BorderSizePixel = 0
bottomLine.Parent = panel

local nameLabel = Instance.new("TextLabel")
nameLabel.BackgroundTransparency = 1
nameLabel.FontFace = FONT_DISPLAY
nameLabel.TextSize = 24
nameLabel.TextColor3 = C.white
nameLabel.TextXAlignment = Enum.TextXAlignment.Left
nameLabel.Size = UDim2.fromOffset(STATS_X - 40, 30)
nameLabel.Position = UDim2.fromOffset(24, 12)
nameLabel.ZIndex = 3
nameLabel.Parent = bottom
stroke(nameLabel, 2, C.black)

local rarityLabel = Instance.new("TextLabel")
rarityLabel.BackgroundTransparency = 1
rarityLabel.FontFace = FONT_DISPLAY
rarityLabel.TextSize = 15
rarityLabel.TextColor3 = C.gray888
rarityLabel.TextXAlignment = Enum.TextXAlignment.Left
rarityLabel.Size = UDim2.fromOffset(STATS_X - 40, 20)
rarityLabel.Position = UDim2.fromOffset(24, 44)
rarityLabel.ZIndex = 3
rarityLabel.Parent = bottom

local descLabel = Instance.new("TextLabel")
descLabel.BackgroundTransparency = 1
descLabel.FontFace = FONT_BOLD
descLabel.TextSize = 13
descLabel.TextColor3 = C.gray555
descLabel.TextXAlignment = Enum.TextXAlignment.Left
descLabel.TextYAlignment = Enum.TextYAlignment.Top
descLabel.TextWrapped = true
descLabel.Size = UDim2.fromOffset(STATS_X - 40, 40)
descLabel.Position = UDim2.fromOffset(24, 68)
descLabel.ZIndex = 3
descLabel.Parent = bottom

-- полосы характеристик — как в меню прокачки
local function statRow(labelText, y, fillColor)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.FontFace = FONT_BOLD
	lbl.Text = labelText
	lbl.TextSize = 12
	lbl.TextColor3 = C.gray888
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Size = UDim2.fromOffset(60, 14)
	lbl.Position = UDim2.fromOffset(STATS_X, y - 2)
	lbl.ZIndex = 4
	lbl.Parent = bottom

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromOffset(BAR_W, 10)
	bar.Position = UDim2.fromOffset(BAR_X, y)
	bar.BackgroundColor3 = C.barBg
	bar.BorderSizePixel = 0
	bar.ZIndex = 4
	bar.Parent = bottom
	stroke(bar, 2, C.black)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = bar

	local value = Instance.new("TextLabel")
	value.BackgroundTransparency = 1
	value.FontFace = FONT_DISPLAY
	value.Text = ""
	value.TextSize = 14
	value.TextColor3 = C.white
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.Size = UDim2.fromOffset(90, 14)
	value.Position = UDim2.fromOffset(BAR_X + BAR_W + 10, y - 2)
	value.ZIndex = 4
	value.Parent = bottom
	return fill, value
end

local dmgFill, dmgValue = statRow("УРОН", 40, C.dmgFill)
local rofFill, rofValue = statRow("ТЕМП", 66, C.rofFill)

local buyShadow = Instance.new("Frame")
buyShadow.Size = UDim2.fromOffset(BUY_W, BUY_H)
buyShadow.Position = UDim2.fromOffset(PANEL_W - 24 - BUY_W, (BOTTOM_H - BUY_H) / 2 + 4)
buyShadow.BackgroundColor3 = C.black
buyShadow.BorderSizePixel = 0
buyShadow.ZIndex = 3
buyShadow.Parent = bottom

local buyBtn = Instance.new("TextButton")
buyBtn.Name = "BuyButton"
buyBtn.Size = UDim2.fromOffset(BUY_W, BUY_H)
buyBtn.Position = UDim2.fromOffset(PANEL_W - 24 - BUY_W, (BOTTOM_H - BUY_H) / 2)
buyBtn.BackgroundColor3 = C.buyGold
buyBtn.BorderSizePixel = 0
buyBtn.Text = ""
buyBtn.AutoButtonColor = false
buyBtn.ZIndex = 4
buyBtn.Parent = bottom
stroke(buyBtn, 3, C.black)

local buyCoin = makeCoinIcon(buyBtn, 26, 16, 5)

local priceLabel = Instance.new("TextLabel")
priceLabel.BackgroundTransparency = 1
priceLabel.FontFace = FONT_DISPLAY
priceLabel.TextSize = 20
priceLabel.TextColor3 = C.white
priceLabel.TextXAlignment = Enum.TextXAlignment.Center
priceLabel.Size = UDim2.fromOffset(BUY_W - 52, BUY_H)
priceLabel.Position = UDim2.fromOffset(44, 0)
priceLabel.ZIndex = 5
priceLabel.Parent = buyBtn
stroke(priceLabel, 2, C.black)

---------------------------------------------------------------- сетка плиток

local selected = 1
local tiles = {}
local buyEnabled = true

local function setBuyState(entry)
	if isOwned(entry) then
		buyEnabled = false
		buyBtn.BackgroundColor3 = C.ownedGray
		buyCoin.Visible = false
		priceLabel.Text = "КУПЛЕНО"
		priceLabel.Position = UDim2.fromOffset(0, 0)
		priceLabel.Size = UDim2.fromOffset(BUY_W, BUY_H)
	else
		buyEnabled = true
		buyBtn.BackgroundColor3 = C.buyGold
		buyCoin.Visible = true
		priceLabel.Text = fmtNum(entry.price)
		priceLabel.Position = UDim2.fromOffset(44, 0)
		priceLabel.Size = UDim2.fromOffset(BUY_W - 52, BUY_H)
	end
end

local function applySelection(i)
	selected = i
	local entry = SHOP[i]
	if not entry then return end
	for idx, t in ipairs(tiles) do
		t.ring.Visible = idx == i
	end
	nameLabel.Text = entry.name
	nameLabel.TextColor3 = Color3.fromHex(entry.color)
	rarityLabel.Text = entry.rarityName or ""
	rarityLabel.TextColor3 = Color3.fromHex(entry.color)
	descLabel.Text = entry.description or ""

	-- характеристики из общего конфига (базовые: пушка ещё не куплена/не качана)
	local cfg = statsOf(entry)
	local dmgPct = cfg and cfg.baseDmgPct or 0
	local rofPct = cfg and cfg.baseRofPct or 0
	dmgFill.Size = UDim2.new(0, math.floor(BAR_W * dmgPct / 100 + 0.5), 1, 0)
	rofFill.Size = UDim2.new(0, math.floor(BAR_W * rofPct / 100 + 0.5), 1, 0)
	dmgValue.Text = (cfg and cfg.statDmg) and tostring(cfg.statDmg) or ""
	rofValue.Text = (cfg and cfg.statRof) and (tostring(cfg.statRof) .. "/мин") or ""

	setBuyState(entry)
end

for i, entry in ipairs(SHOP) do
	-- раскладка СЛЕВА НАПРАВО от края сетки (не по центру панели)
	local col = (i - 1) % COLS
	local row = math.floor((i - 1) / COLS)
	local baseX = GRID_PAD + col * (TILE + GAP)
	local baseY = GRID_Y + GRID_PAD + row * (TILE + STAR_ROW_H + GAP)

	local tileHolder = Instance.new("Frame")
	tileHolder.Name = "Tile" .. i
	tileHolder.Size = UDim2.fromOffset(TILE, TILE + STAR_ROW_H)
	tileHolder.Position = UDim2.fromOffset(baseX, baseY)
	tileHolder.BackgroundTransparency = 1
	tileHolder.Parent = panel

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.Size = UDim2.fromOffset(TILE + 12, TILE + 12)
	ring.Position = UDim2.fromOffset(-6, -6)
	ring.BackgroundColor3 = Color3.fromHex(entry.color)
	ring.BackgroundTransparency = 0.75
	ring.BorderSizePixel = 0
	ring.ZIndex = 1
	ring.Visible = false
	ring.Parent = tileHolder
	stroke(ring, 3, Color3.fromHex(entry.color))

	local tile = Instance.new("TextButton")
	tile.Name = "Button"
	tile.Size = UDim2.fromOffset(TILE, TILE)
	tile.BackgroundColor3 = C.tileBg
	tile.BorderSizePixel = 0
	tile.Text = ""
	tile.AutoButtonColor = false
	tile.ZIndex = 3
	tile.Parent = tileHolder
	stroke(tile, 4, Color3.fromHex(entry.color))

	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromOffset(TILE - 20, TILE - 20)
	inner.Position = UDim2.fromOffset(10, 10)
	inner.BackgroundColor3 = C.tileBg
	inner.BorderSizePixel = 0
	inner.ZIndex = 3
	inner.ClipsDescendants = true
	inner.Parent = tile
	addStripes(inner, TILE - 20)

	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.BackgroundTransparency = 1
	img.Image = entry.icon
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromOffset(TILE - 36, TILE - 36)
	img.Position = UDim2.fromOffset(8, 8)
	img.ZIndex = 4
	img.Parent = inner

	-- «КУПЛЕНО»: словом, а не эмодзи-галочкой — у неё нет глифа в этом
	-- шрифте, вместо значка нарисовался бы пустой прямоугольник-тофу
	local ownedVeil = Instance.new("Frame")
	ownedVeil.Name = "OwnedVeil"
	ownedVeil.Size = UDim2.fromScale(1, 1)
	ownedVeil.BackgroundColor3 = C.black
	ownedVeil.BackgroundTransparency = 0.5
	ownedVeil.BorderSizePixel = 0
	ownedVeil.ZIndex = 6
	ownedVeil.Parent = inner

	local ownedLbl = Instance.new("TextLabel")
	ownedLbl.Name = "OwnedLabel"
	ownedLbl.BackgroundTransparency = 1
	ownedLbl.FontFace = FONT_DISPLAY
	ownedLbl.Text = "КУПЛЕНО"
	ownedLbl.TextSize = 17
	ownedLbl.TextColor3 = C.ownedGreen
	ownedLbl.Size = UDim2.fromScale(1, 1)
	ownedLbl.ZIndex = 7
	ownedLbl.Parent = inner
	stroke(ownedLbl, 2, C.black)

	-- ЗВЁЗДЫ под плиткой (вместо цены) — как в меню прокачки: рисуются только
	-- заработанные, половина звезды = отдельная иконка
	local STAR_SIZE, STAR_STEP = 30, 27
	local cfg = statsOf(entry)
	local total = (cfg and cfg.baseStars) or 0
	local count = math.ceil(total)
	local startX = (TILE - ((count - 1) * STAR_STEP + STAR_SIZE)) / 2
	for s = 1, count do
		local star = Instance.new("ImageLabel")
		star.BackgroundTransparency = 1
		star.Image = (total >= s) and STAR_FULL or STAR_HALF
		star.ScaleType = Enum.ScaleType.Fit
		star.Size = UDim2.fromOffset(STAR_SIZE, STAR_SIZE)
		star.Position = UDim2.fromOffset(startX + (s - 1) * STAR_STEP, TILE - 2)
		star.ZIndex = 5
		star.Parent = tileHolder
	end

	local function updateOwned()
		local owned = isOwned(entry)
		ownedVeil.Visible = owned
		ownedLbl.Visible = owned
	end
	updateOwned()

	tile.MouseEnter:Connect(function()
		tileHolder.Position = UDim2.fromOffset(baseX, baseY - 3)
	end)
	tile.MouseLeave:Connect(function()
		tileHolder.Position = UDim2.fromOffset(baseX, baseY)
	end)
	tile.Activated:Connect(function()
		applySelection(i)
	end)

	tiles[i] = { ring = ring, updateOwned = updateOwned }
end

---------------------------------------------------------------- покупка

local invoking = false

buyBtn.MouseEnter:Connect(function()
	if buyEnabled then buyBtn.BackgroundColor3 = C.buyGoldHov end
end)
buyBtn.MouseLeave:Connect(function()
	buyBtn.BackgroundColor3 = buyEnabled and C.buyGold or C.ownedGray
	buyBtn.Position = UDim2.fromOffset(PANEL_W - 24 - BUY_W, (BOTTOM_H - BUY_H) / 2)
	buyShadow.Visible = true
end)
buyBtn.MouseButton1Down:Connect(function()
	if not buyEnabled then return end
	buyBtn.Position = UDim2.fromOffset(PANEL_W - 24 - BUY_W, (BOTTOM_H - BUY_H) / 2 + 4)
	buyShadow.Visible = false
end)
buyBtn.MouseButton1Up:Connect(function()
	buyBtn.Position = UDim2.fromOffset(PANEL_W - 24 - BUY_W, (BOTTOM_H - BUY_H) / 2)
	buyShadow.Visible = true
end)

buyBtn.Activated:Connect(function()
	if invoking or not buyEnabled then return end
	local i = selected
	local entry = SHOP[i]
	if not entry then return end
	invoking = true
	task.spawn(function()
		local ok, res = pcall(function()
			return upgradeRemote:InvokeServer("unlock", entry.id)
		end)
		invoking = false
		if ok and type(res) == "table" and res.ok then
			return -- слушатель атрибута ниже перерисует плитку и кнопку
		end
		local err = (ok and type(res) == "table" and res.err) or "Ошибка"
		warn("[WeaponShopUI] покупка не прошла: " .. tostring(err))
		buyBtn.BackgroundColor3 = C.flashRed -- не хватает пиратов и т.п.
		task.wait(0.4)
		if selected == i then setBuyState(entry) end
	end)
end)

---------------------------------------------------------------- живое обновление от сервера

player:GetAttributeChangedSignal(Config.BALANCE_ATTR):Connect(function()
	balanceLabel.Text = fmtNum(balance())
end)

for i, entry in ipairs(SHOP) do
	player:GetAttributeChangedSignal(Config.UNLOCK_ATTR_PREFIX .. entry.id):Connect(function()
		tiles[i].updateOwned()
		if selected == i then applySelection(i) end
	end)
end

applySelection(1)
print("[WeaponShopUI] загружен, позиций в магазине: " .. N)
