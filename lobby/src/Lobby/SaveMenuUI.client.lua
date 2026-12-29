--------------------------------------------------------------------
-- SaveMenuUI.client.lua (лобби)
-- Меню «Мой плот»: слоты сохранения, доступ и вход в игру.
--
-- Бэкенд НЕ менялся — тот же SaveMenuService + RaftSaveShared:
--   • get       → слоты, режим доступа, активный слот
--   • setAccess → сменить режим доступа
--   • play      → войти в лобби ожидания с выбранным слотом
--
-- ⚠️ ПЕРЕКЛЮЧАТЕЛЬ — ДРУЗЬЯ / НИКТО, И «НИКТО» НАСТОЯЩИЙ.
-- Раньше здесь стояло «ВСЕ», потому что режимов на сервере было два.
-- Теперь в RaftSaveShared есть третий, ACCESS_NOBODY, и его проверяют
-- LobbyServer и очередь падов — кнопка не врёт.
-- Старый режим everyone остался у тех, кто его когда-то записал: в этом
-- случае не горит ни одна кнопка, а подсказка красным говорит, что плот
-- открыт всем. Подсветить «ДРУЗЬЯ» в этой ситуации было бы враньём.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local RaftShared = require(ReplicatedStorage:WaitForChild("RaftSaveShared"))
local action     = ReplicatedStorage:WaitForChild("SaveMenuAction")
local openEvent  = ReplicatedStorage:WaitForChild("SaveMenuOpen")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera    = workspace.CurrentCamera

---------------------------------------------------------------- токены макета

local C = {
	title = Theme.title, titleInk = Theme.titleInk, accent = Theme.rim, accentInk = Theme.titleInk,
	cardTop = Color3.fromHex("183a53"), cardBot = Theme.card, cardRim = Theme.cardEdge,
	pick = Theme.rim, sub = Theme.secondary, hint = Theme.secondary,
	blueA = Color3.fromHex("2486ab"), blueB = Color3.fromHex("11527b"), blueInk = Color3.fromHex("10334a"),
	greenInk = Theme.actionInk, checkA = Theme.success, checkB = Color3.fromHex("28b512"),
	white = Theme.white, black = Color3.fromHex("081728"), night = Theme.night, bad = Theme.error,
}
local FONT_TITLE = Theme.headingFont
local FONT_BODY = Theme.bodyFont
local FONT_HEAVY = Theme.numberFont

local ICON_SAVE = "rbxassetid://92209765121780"
local ICON_AUTO = "rbxassetid://110475475748810"

---------------------------------------------------------------- геометрия (px макета)

local W         = 800
local PAD_X     = 22
local PAD_TOP   = 18
local PAD_BOT   = 22
local CONTENT_W = W - PAD_X * 2

local SLOTS     = RaftShared.MAX_SLOTS
local CARD_H    = 204
local CARD_GAP  = 12
local CARD_W    = (CONTENT_W - (SLOTS - 1) * CARD_GAP) / SLOTS
local CHECK_D   = 42

local TITLE_H   = 62
local Y_SLOTS   = PAD_TOP
local SLOTS_H   = CARD_H
local Y_NOTE    = Y_SLOTS + SLOTS_H + 12
local NOTE_H    = 28
local Y_TOGGLE  = Y_NOTE + NOTE_H + 16
local TOGGLE_H  = 62
local Y_HINT    = Y_TOGGLE + TOGGLE_H + 12
local HINT_H    = 28
local Y_LOAD    = Y_HINT + HINT_H + 18
local LOAD_H    = 74
local LOAD_W    = 360
local PANEL_H   = Y_LOAD + LOAD_H + PAD_BOT
local HOLDER_H  = TITLE_H + PANEL_H

---------------------------------------------------------------- helpers

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function corner(inst, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) }, inst)
end

local function stroke(inst, thickness, color, transparency)
	return new("UIStroke", {
		Thickness = thickness, Color = color or C.black,
		Transparency = transparency or 0,
	}, inst)
end

--[[ ⚠️ UIGradient УМНОЖАЕТ ЦВЕТ, А НЕ ЗАМЕНЯЕТ ЕГО.
     Под градиентом фон обязан быть БЕЛЫМ, иначе на экран попадёт произведение
     двух цветов и панель уходит в темноту. Заодно градиент красит СОБСТВЕННЫЙ
     текст объекта — поэтому кнопки собираются из заливки-фрейма и прозрачной
     TextButton поверх: дети чужим градиентом не красятся. ]]
local function gradient(inst, seq, rotation)
	inst.BackgroundColor3 = C.white
	return new("UIGradient", { Rotation = rotation or 90, Color = seq }, inst)
end

local function twoStop(a, b) return ColorSequence.new(a, b) end

--[[ ⚠️ ГАЛОЧКА И КРЕСТИК — ИЗ ПАЛОК, А НЕ ИЗ СИМВОЛОВ ШРИФТА.
     Знаков ✓ и ✕ нет в половине гарнитур; в кириллическом Nunito движок
     подставил бы под них чужой шрифт, и толщина с размером скакали бы от
     платформы к платформе. Два повёрнутых прямоугольника выглядят одинаково
     везде и красятся вместе с остальным. ]]
local function bar(parent, cx, cy, len, thick, rot, color, z)
	local b = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(len, thick),
		BackgroundColor3 = color, BorderSizePixel = 0,
		Rotation = rot, ZIndex = z or 6,
	}, parent)
	corner(b, thick / 2)
	return b
end

-- текст с жёсткой тенью (text-shadow 0/Npx из макета) и обводкой
local function shadowText(parent, p)
	local main = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = p.font or FONT_TITLE,
		Text = p.text,
		TextSize = p.size,
		TextColor3 = p.color,
		Size = p.box,
		Position = p.pos,
		AnchorPoint = p.anchor or Vector2.new(0, 0),
		TextXAlignment = p.xAlign or Enum.TextXAlignment.Center,
		TextYAlignment = p.yAlign or Enum.TextYAlignment.Center,
		TextWrapped = p.wrapped or false,
		ZIndex = p.zIndex or 6,
	})
	if p.scaled then
		main.TextScaled = true
		new("UITextSizeConstraint", { MaxTextSize = p.size }, main)
	end
	if p.shadowY and p.shadowY > 0 then
		local sh = main:Clone()
		sh.Name = "Shadow"
		sh.TextColor3 = p.shadowColor or p.ink or C.black
		sh.Position = p.pos + UDim2.fromOffset(0, p.shadowY)
		sh.ZIndex = main.ZIndex - 1
		if p.ink and p.inkT then stroke(sh, p.inkT, p.shadowColor or p.ink) end
		sh.Parent = parent
	end
	if p.ink and p.inkT then stroke(main, p.inkT, p.ink) end
	main.Parent = parent
	return main
end

-- заливка с градиентом + прозрачная кнопка поверх (см. примечание к gradient)
--[[ ⚠️ ПОДСКОК ПРИ НАВЕДЕНИИ НУЖЕН НЕ ВСЕМ КНОПКАМ (noHover).
     UIScale растит кадр от его AnchorPoint, а у кнопок доступа он в левом
     верхнем углу — рост уходит ВПРАВО, прямо на соседнюю кнопку. На тач-экране
     это ещё и залипает: MouseEnter приходит по тапу, а MouseLeave может не
     прийти вовсе, и кнопка остаётся раздутой насовсем. Двум кнопкам
     переключателя подскок не нужен — состояние у них и так видно по заливке. ]]
local function gradientButton(parent, fillProps, seq, rotation, noHover)
	local fill = new("Frame", fillProps, parent)
	gradient(fill, seq, rotation)
	local btn = new("TextButton", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Text = "", AutoButtonColor = false, ZIndex = (fillProps.ZIndex or 4) + 1,
	}, fill)
	local sc = new("UIScale", {}, fill)
	if not noHover then
		local T = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		btn.MouseEnter:Connect(function()
			if btn.Active ~= false then TweenService:Create(sc, T, { Scale = 1.05 }):Play() end
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(sc, T, { Scale = 1 }):Play()
		end)
	end
	return fill, btn, sc
end

local function fmtAgo(savedAt)
	if not savedAt or savedAt <= 0 then return nil end
	local now = math.floor(workspace:GetServerTimeNow())
	local d = math.max(0, now - savedAt)
	if d < 60 then return "только что"
	elseif d < 3600 then return math.floor(d / 60) .. " мин назад"
	elseif d < 86400 then return math.floor(d / 3600) .. " ч назад"
	else return math.floor(d / 86400) .. " дн назад" end
end

---------------------------------------------------------------- каркас

local gui = new("ScreenGui", {
	Name = "SaveMenuGui", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, SafeAreaCompatibility = Enum.SafeAreaCompatibility.FullscreenExtension,
	DisplayOrder = 121, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

print("[SaveMenuUI] script started")

-- имя «Overlay» не декоративное: по нему нижняя панель лобби понимает, что
-- меню открыто (LobbyMainUI.anyMenuOpen)
local overlay = new("Frame", {
	Name = "Overlay", Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C.night, BackgroundTransparency = 0.35,
	BorderSizePixel = 0, Active = true, Visible = false,
}, gui)

local holder = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(W, HOLDER_H), BackgroundTransparency = 1,
}, overlay)

--[[ ⚠️ UIScale НА ОДНОМ КАДРЕ РАБОТАЕТ ТОЛЬКО ОДИН.
     Хотелось развести две задачи по разным UIScale — подгонку под окно и
     всплытие при открытии, — но второй такой объект движок просто игнорирует,
     и анимация молча не сыграла бы. Поэтому масштаб один, а «всплытие» —
     это тот же масштаб, пущенный от 0.92 базового к базовому. ]]
local uiScale = new("UIScale", {}, holder)
local baseScale = 1
local opening
local function updateScale()
	if gui.AbsoluteSize.X < 2 or gui.AbsoluteSize.Y < 2 then return end
	if opening then opening:Cancel() end
	local position
	baseScale, position = Layout.modal(gui.AbsoluteSize, W, HOLDER_H, 0)
	holder.Position = position
	uiScale.Scale = baseScale
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

Theme.heading(holder, "МОЙ ПЛОТ", 48, UDim2.fromOffset(66, 0), UDim2.fromOffset(W - 132, TITLE_H - 4))
local panel = new("Frame", {
	Name = "Panel", Position = UDim2.fromOffset(0, TITLE_H), Size = UDim2.fromOffset(W, PANEL_H),
	BorderSizePixel = 0, ZIndex = 2,
}, holder)
Theme.panel(panel)

local CROSS_IMAGE = "rbxassetid://138740812666533"
local CROSS_SIZE  = 50
local CROSS_HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local closeBtn = new("ImageButton", {
	Name = "Close",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, 0, 0, TITLE_H - 8),
	Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE),
	BackgroundTransparency = 1,
	Image = CROSS_IMAGE,
	ScaleType = Enum.ScaleType.Fit,
	AutoButtonColor = false,
	ZIndex = 11,
}, holder)
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER, { Size = UDim2.fromOffset(CROSS_SIZE * 1.08, CROSS_SIZE * 1.08) }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, CROSS_HOVER, { Size = UDim2.fromOffset(CROSS_SIZE, CROSS_SIZE) }):Play()
end)

---------------------------------------------------------------- карточки слотов

local selectedSlot = 1
local rows = {}

local SLOT_NAMES = { "ПЛОТ 1", "ПЛОТ 2", "ПОСЛЕДНИЙ ПЛОТ" }
local function isAutoSlot(i) return i == SLOTS end

local function buildCard(i)
	local x = PAD_X + (i - 1) * (CARD_W + CARD_GAP)
	local y = Y_SLOTS

	-- жёлтое свечение выбранной карточки — тем же приёмом, что и у панели
	local glow = new("Frame", {
		Position = UDim2.fromOffset(x - 3, y - 3),
		Size = UDim2.fromOffset(CARD_W + 6, CARD_H + 6),
		BackgroundColor3 = C.pick, BackgroundTransparency = 0.6,
		BorderSizePixel = 0, Visible = false, ZIndex = 2,
	}, panel)
	corner(glow, 6)

	local card = new("Frame", {
		Name = "Slot" .. i, Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		BorderSizePixel = 0, ZIndex = 3,
	}, panel)
	corner(card, 4)
	gradient(card, twoStop(C.cardTop, C.cardBot))
	local rim = stroke(card, 3, C.cardRim)
	local cardScale = new("UIScale", {}, card)

	local btn = new("TextButton", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Text = "", AutoButtonColor = false, ZIndex = 7,
	}, card)

	local tile = new("Frame", {
		Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 0, 120),
		BorderSizePixel = 0, ZIndex = 4,
	}, card)
	Theme.artTile(tile, isAutoSlot(i) and Theme.gold or Theme.rim)
	new("ImageLabel", {
		Position = UDim2.new(0.15, 0, 0, 6),
		Size = UDim2.new(0.7, 0, 1, -12),
		BackgroundTransparency = 1,
		Image = isAutoSlot(i) and ICON_AUTO or ICON_SAVE,
		ScaleType = Enum.ScaleType.Fit, ZIndex = 4,
	}, tile)

	local nameLbl = new("TextLabel", {
		Position = UDim2.fromOffset(10, 136), Size = UDim2.new(1, -20, 0, 29),
		BackgroundTransparency = 1, FontFace = FONT_TITLE,
		Text = SLOT_NAMES[i] or ("ПЛОТ " .. i), TextScaled = true,
		TextColor3 = Theme.white, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
	}, card)
	new("UITextSizeConstraint", { MaxTextSize = 23 }, nameLbl)
	stroke(nameLbl, 1.5, C.black)
	local subLbl = new("TextLabel", {
		Position = UDim2.fromOffset(10, 169), Size = UDim2.new(1, -20, 0, 27),
		BackgroundTransparency = 1, FontFace = FONT_BODY, Text = "Пусто", TextScaled = true,
		TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
	}, card)
	new("UITextSizeConstraint", { MaxTextSize = 16 }, subLbl)

	local check = new("Frame", {
		Position = UDim2.fromOffset(CARD_W - 14 - CHECK_D, 14),
		Size = UDim2.fromOffset(CHECK_D, CHECK_D),
		BorderSizePixel = 0, Visible = false, ZIndex = 5,
	}, card)
	corner(check, 999)
	gradient(check, twoStop(C.checkA, C.checkB))
	stroke(check, 3, C.white)
	bar(check, 17, 25, 14, 5, 45, C.white, 6)
	bar(check, 26, 20, 24, 5, -45, C.white, 6)

	local T = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	btn.MouseEnter:Connect(function()
		TweenService:Create(cardScale, T, { Scale = 1.015 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(cardScale, T, { Scale = 1 }):Play()
	end)

	rows[i] = { card = card, btn = btn, rim = rim, glow = glow,
		name = nameLbl, sub = subLbl, check = check }
end

for i = 1, SLOTS do buildCard(i) end

local function refreshSelection()
	for i, row in ipairs(rows) do
		local sel = i == selectedSlot
		row.rim.Color = sel and C.pick or C.cardRim
		row.rim.Thickness = sel and 4 or 3
		row.glow.Visible = sel
		row.check.Visible = sel
	end
end

---------------------------------------------------------------- подпись под слотами

shadowText(panel, {
	text = "ПРИ ВЫХОДЕ ПЛОТ СОХРАНЯЕТСЯ В СЛОТ «АВТО»!",
	font = FONT_TITLE, size = 21, color = C.accent,
	box = UDim2.fromOffset(CONTENT_W, NOTE_H), pos = UDim2.fromOffset(PAD_X, Y_NOTE),
	ink = C.accentInk, inkT = 2, zIndex = 4,
})

---------------------------------------------------------------- доступ к плоту

local currentAccess = RaftShared.ACCESS_EVERYONE
local TOG_GAP = 18
local TOG_W = 158
Theme.heading(panel, "ДОСТУП К ПЛОТУ", 22, UDim2.fromOffset(PAD_X, Y_TOGGLE),
	UDim2.fromOffset(CONTENT_W - 2 * TOG_W - 2 * TOG_GAP, TOGGLE_H))

local function accessButton(text, x)
	local fill, btn = gradientButton(panel, {
		Position = UDim2.fromOffset(x, Y_TOGGLE),
		Size = UDim2.fromOffset(TOG_W, TOGGLE_H),
		BorderSizePixel = 0, ZIndex = 4,
	}, twoStop(C.cardTop, C.cardBot), nil, true)
	corner(fill, 4)
	stroke(fill, 3, C.white)
	local lbl = new("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		FontFace = FONT_TITLE, Text = text, TextSize = 28,
		TextColor3 = C.accent, ZIndex = 6,
	}, fill)
	local ink = stroke(lbl, 2, C.accentInk)
	local glow = new("Frame", {
		Position = UDim2.fromOffset(x - 4, Y_TOGGLE - 4),
		Size = UDim2.fromOffset(TOG_W + 8, TOGGLE_H + 8),
		BackgroundColor3 = C.blueA, BackgroundTransparency = 0.65,
		BorderSizePixel = 0, Visible = false, ZIndex = 3,
	}, panel)
	corner(glow, 6)
	return { fill = fill, btn = btn, lbl = lbl, ink = ink, glow = glow,
		grad = fill:FindFirstChildOfClass("UIGradient") }
end

local friendsOpt  = accessButton("ДРУЗЬЯ", W - PAD_X - 2 * TOG_W - TOG_GAP)
local nobodyOpt   = accessButton("НИКТО", W - PAD_X - TOG_W)

local hintLbl = new("TextLabel", {
	Position = UDim2.fromOffset(PAD_X, Y_HINT),
	Size = UDim2.fromOffset(CONTENT_W, HINT_H),
	BackgroundTransparency = 1, FontFace = FONT_HEAVY,
	Text = "", TextSize = 21, TextColor3 = C.hint, ZIndex = 4,
}, panel)

local function paintAccess(opt, on)
	opt.grad.Color = on and twoStop(C.blueA, C.blueB) or twoStop(C.cardTop, C.cardBot)
	opt.lbl.TextColor3 = on and C.white or C.accent
	opt.ink.Color = on and C.blueInk or C.accentInk
	opt.glow.Visible = on
end

local function refreshAccess()
	local friends = currentAccess == RaftShared.ACCESS_FRIENDS
	local nobody  = currentAccess == RaftShared.ACCESS_NOBODY
	paintAccess(friendsOpt, friends)
	paintAccess(nobodyOpt, nobody)
	if nobody then
		hintLbl.Text = "Плот закрыт — зайти можете только вы."
		hintLbl.TextColor3 = C.hint
	elseif friends then
		hintLbl.Text = "Только ваши друзья могут зайти на ваш плот."
		hintLbl.TextColor3 = C.hint
	else
		-- старый режим everyone: ни одна кнопка не горит (см. шапку файла)
		hintLbl.Text = "Плот открыт всем. Выбери «ДРУЗЬЯ» или «НИКТО»."
		hintLbl.TextColor3 = C.bad
	end
end

local function setAccess(mode)
	if mode == currentAccess then return end
	currentAccess = mode
	refreshAccess()
	task.spawn(function()
		pcall(function() action:InvokeServer("setAccess", mode) end)
	end)
end
friendsOpt.btn.Activated:Connect(function() setAccess(RaftShared.ACCESS_FRIENDS) end)
nobodyOpt.btn.Activated:Connect(function() setAccess(RaftShared.ACCESS_NOBODY) end)

---------------------------------------------------------------- ЗАГРУЗИТЬ

local loadFill, loadBtn = gradientButton(panel, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(W / 2, Y_LOAD),
	Size = UDim2.fromOffset(LOAD_W, LOAD_H),
	BorderSizePixel = 0, ZIndex = 4,
}, Theme.action)
corner(loadFill, 4)
stroke(loadFill, 3, C.white)
local loadTxt = shadowText(loadFill, {
	text = "ЗАГРУЗИТЬ", font = FONT_TITLE, size = 34, color = C.white,
	box = UDim2.fromOffset(LOAD_W - 40, LOAD_H - 16), pos = UDim2.fromOffset(20, 8),
	ink = C.greenInk, inkT = 2, shadowY = 3, zIndex = 7, scaled = true,
})
local loadGrad = loadFill:FindFirstChildOfClass("UIGradient")

local toast = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14),
	Size = UDim2.fromOffset(440, 46), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Theme.panelBottom,
	BorderSizePixel = 0, FontFace = FONT_BODY, Text = "", TextSize = 20,
	TextWrapped = true, TextColor3 = C.bad, Visible = false, ZIndex = 20,
}, panel)
corner(toast, 14)
local toastRim = stroke(toast, 3, C.bad)
new("UISizeConstraint", { MinSize = Vector2.new(440, 46) }, toast)
new("UIPadding", {
	PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16),
	PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
}, toast)
local toastScale = new("UIScale", {}, toast)

local function showToast(text, color)
	color = color or C.bad
	toast.Text = text or "ОШИБКА"
	toast.TextColor3 = color
	toastRim.Color = color
	toast.Visible = true
	toast.TextTransparency = 0
	toast.BackgroundTransparency = 0
	toastScale.Scale = 0.8
	TweenService:Create(toastScale,
		TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }):Play()
	task.delay(1.5, function()
		local t = TweenService:Create(toast, TweenInfo.new(0.3),
			{ TextTransparency = 1, BackgroundTransparency = 1 })
		t:Play()
		t.Completed:Once(function()
			toast.Visible = false
			toast.TextTransparency = 0
			toast.BackgroundTransparency = 0
		end)
	end)
end

-- уведомление поверх экрана: видно и при закрытом меню (например, кик по
-- таймауту, когда игрок уже ждёт в лобби)
local function screenToast(text, color)
	local n = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(math.min(480, gui.AbsoluteSize.X * 0.9), 54), BackgroundColor3 = Theme.panelBottom,
		BorderSizePixel = 0, FontFace = FONT_BODY, Text = text, TextSize = 22,
		TextScaled = true, TextColor3 = color or C.bad, ZIndex = 50,
	}, gui)
	corner(n, 14)
	stroke(n, 3, color or C.bad)
	new("UITextSizeConstraint", { MaxTextSize = 22 }, n)
	new("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }, n)
	task.delay(2.5, function()
		local t = TweenService:Create(n, TweenInfo.new(0.4),
			{ TextTransparency = 1, BackgroundTransparency = 1 })
		t:Play()
		t.Completed:Once(function() n:Destroy() end)
	end)
end

---------------------------------------------------------------- данные и операции

local function applyState(state)
	if not state then return end
	currentAccess = state.access or RaftShared.ACCESS_EVERYONE
	refreshAccess()
	selectedSlot = math.clamp(state.activeSlot or 1, 1, SLOTS)
	for i = 1, SLOTS do
		local s = state.slots and state.slots[i]
		local row = rows[i]
		local ago = s and s.used and fmtAgo(s.savedAt)
		if s and s.used then
			if isAutoSlot(i) then
				row.sub.Text = "Авто" .. (ago and (" — " .. ago) or "")
			else
				row.sub.Text = "Сохранено" .. (ago and (" — " .. ago) or "")
			end
		else
			row.sub.Text = "Пусто"
		end
	end
	refreshSelection()
end

local function refresh()
	task.spawn(function()
		local ok, res = pcall(function() return action:InvokeServer("get") end)
		if ok and type(res) == "table" and res.ok then
			applyState(res)
		else
			warn("[SaveMenuUI] get не прошёл: "
				.. tostring(ok and type(res) == "table" and res.err or res))
		end
	end)
end

for i = 1, SLOTS do
	rows[i].btn.Activated:Connect(function()
		if selectedSlot == i then return end
		selectedSlot = i
		refreshSelection()
	end)
end

local function setLoadEnabled(on)
	loadBtn.Active = on
	loadGrad.Color = on and Theme.action or Theme.inactive
	loadTxt.TextTransparency = on and 0 or 0.25
end

-- ЗАГРУЗИТЬ — войти в лобби ожидания с выбранным слотом
local launching = false
loadBtn.Activated:Connect(function()
	if launching then return end
	launching = true
	setLoadEnabled(false)
	local slot = selectedSlot
	task.spawn(function()
		local ok, res = pcall(function() return action:InvokeServer("play", slot) end)
		launching = false
		setLoadEnabled(true)
		if ok and type(res) == "table" and res.ok then
			print("[SaveMenuUI] server accepted saved raft slot", slot)
			overlay.Visible = false
		elseif ok and type(res) == "table" and res.closed then
			showToast("ЗАКРЫТАЯ ГРУППА", C.bad)
		else
			showToast(tostring((ok and type(res) == "table" and res.err) or "ОШИБКА"), C.bad)
		end
	end)
end)

---------------------------------------------------------------- открытие и закрытие

--[[ ⚠️ ЗАКРЫТИЕ — АНИМАЦИЕЙ, И ТАК ЖЕ ПО КЛИКУ МИМО ОКНА.
     Окно всплывало при открытии, а на крестике пропадало в тот же кадр —
     владелец попросил зеркальное закрытие и закрытие кликом по пустому
     месту. Сжимаем окно в точку и гасим затемнение, и только потом
     прячем Overlay: по его Visible нижняя панель лобби понимает, что меню
     открыто. Флаг closing не даёт двум закрытиям (крестик + клик мимо в
     один кадр) наложиться, а открытие посреди закрытия его отменяет. ]]
local OVERLAY_DIM = overlay.BackgroundTransparency
local closing = false
local closeTween, closeFade
local function closeMenu(fast)
	if not overlay.Visible then return end
	if fast == true then   -- переходим в другое окно: без анимации
		if closeTween then closeTween:Cancel() closeFade:Cancel() closeTween = nil end
		closing = false
		overlay.Visible = false
		overlay.BackgroundTransparency = OVERLAY_DIM
		return
	end
	if closing then return end
	closing = true
	local info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	closeTween = TweenService:Create(uiScale, info, { Scale = 0 })
	closeFade = TweenService:Create(overlay, info, { BackgroundTransparency = 1 })
	closeFade:Play()
	closeTween:Play()
	local tw = closeTween
	tw.Completed:Wait()
	if closeTween ~= tw then return end -- пока сжимались, меню открыли снова
	closeTween = nil
	closing = false
	overlay.Visible = false
	overlay.BackgroundTransparency = OVERLAY_DIM
end

local function openMenu()
	if closeTween then closeTween:Cancel() closeFade:Cancel() closeTween = nil end
	closing = false
	overlay.BackgroundTransparency = OVERLAY_DIM
	launching = false
	setLoadEnabled(true)
	overlay.Visible = true
	updateScale()
	refresh()
	-- всплытие из макета (popIn 250 мс): от 0.92 базового масштаба к базовому
	uiScale.Scale = baseScale * 0.92
	opening = TweenService:Create(uiScale, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = baseScale })
	opening:Play()
end

closeBtn.Activated:Connect(closeMenu)
Layout.gamepad(overlay, function() return rows[1].btn end, closeMenu, "Load")

-- При быстром переносе курсора с нижней панели на «Загрузить» начало
-- нажатия бывает ещё на фоне. Закрываем только полный клик мимо окна.
local inputService = game:GetService("UserInputService")
local function outsidePanel(p)
	local a, size = holder.AbsolutePosition, holder.AbsoluteSize
	return p.X < a.X or p.X > a.X + size.X or p.Y < a.Y or p.Y > a.Y + size.Y
end
local backgroundPress
overlay:GetPropertyChangedSignal("Visible"):Connect(function()
	backgroundPress = nil
end)
overlay.InputBegan:Connect(function(input)
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then return end
	if not launching and not closing and outsidePanel(input.Position) then
		backgroundPress = input
	end
end)
inputService.InputEnded:Connect(function(input)
	local start = backgroundPress
	if not start then return end
	local mouse = input.UserInputType == Enum.UserInputType.MouseButton1
	if input ~= start and not (mouse and start.UserInputType == input.UserInputType) then return end
	backgroundPress = nil
	local p = mouse and inputService:GetMouseLocation() or input.Position
	if input.UserInputState == Enum.UserInputState.End and not launching and outsidePanel(p) then
		closeMenu()
	end
end)

openEvent.OnClientEvent:Connect(openMenu)

-- Вход один — кнопка «ЗАГРУЗИТЬ ИГРУ» на нижней панели лобби (LobbyMainUI).
_G.OpenLobbyMenu_Load = openMenu
_G.CloseLobbyMenu_Load = closeMenu

-- ⚠️ БЕЗ ТАЙМАУТА ЗДЕСЬ ВИСНЕТ ВЕСЬ СКРИПТ.
-- Ремоут создавала система старых комнат (StartRoomQueue), её больше нет.
-- Голый WaitForChild ждал бы вечно, и всё, что ниже по файлу, не выполнилось
-- бы никогда — в логе это видно как Infinite yield. Ремоут опциональный.
local saveNotify = ReplicatedStorage:FindFirstChild("SaveRoomNotify")
	or ReplicatedStorage:WaitForChild("SaveRoomNotify", 5)
if saveNotify then
	saveNotify.OnClientEvent:Connect(function(kind)
		if kind == "timeout" then
			screenToast("ВРЕМЯ ОЖИДАНИЯ ИСТЕКЛО", C.bad)
		elseif kind == "closed" then
			screenToast("ВЛАДЕЛЕЦ ЗАКРЫЛ ГРУППУ", C.bad)
		elseif kind == "teleport_failed" then
			screenToast("НЕ УДАЛОСЬ ЗАГРУЗИТЬ ПЛОТ", C.bad)
		end
	end)
end

refreshAccess()
refreshSelection()

print("[SaveMenuUI] menu built OK")
