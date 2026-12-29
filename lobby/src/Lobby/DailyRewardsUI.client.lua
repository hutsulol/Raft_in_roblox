--------------------------------------------------------------------
-- DailyRewardsUI.client.lua
-- Меню «Ежедневные награды» по хендоффу handoff_daily_rewards
-- (prototype/daily-rewards.dc.html + README).
--
-- 7 анимированных карточек-баннеров. Забрать можно ЛЮБОЙ открытый и ещё
-- не забранный день (пропуски не сгорают). Сервер — WeaponUpgradeService:
-- RemoteFunction "DailyRewardsAction" ("claim", day), состояние приходит
-- атрибутами игрока (Config.DAILY_UNLOCKED_ATTR / DAILY_MASK_ATTR /
-- DAILY_UNLOCK_AT_ATTR). Клиент запускает вспышку только после ответа ok.
--
-- ⚠️ ВСЕ БЕСКОНЕЧНЫЕ АНИМАЦИИ — В ОДНОМ ЦИКЛЕ КАДРА (anims), И ТОЛЬКО ПОКА
-- МЕНЮ ОТКРЫТО. Вместо десятков бесконечных Tween'ов: их фазы со сдвигами
-- (как animation-delay в макете) так задаются одной строкой, а при закрытии
-- меню цикл просто отключается — ничего не крутится в фоне.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Config      = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local dailyRemote = ReplicatedStorage:WaitForChild("DailyRewardsAction")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera    = workspace.CurrentCamera

---------------------------------------------------------------- ассеты (загружены в Studio, см. хендофф)

local A = {
	burst     = "rbxassetid://123380551318257",
	emblem    = "rbxassetid://127400798606860",
	roseAura  = "rbxassetid://118342449757361",
	roseBg    = "rbxassetid://121152902183240",
	roseHero  = "rbxassetid://135904160483986",
	roseSpark = "rbxassetid://111937068962162",
	backpack  = "rbxassetid://72070091324725",
	items = {
		"rbxassetid://70593493888953", "rbxassetid://90628058377886", "rbxassetid://80419762983470",
		"rbxassetid://106506100559901", "rbxassetid://95061672236700", "rbxassetid://73084680204783",
		"rbxassetid://76577648249287", "rbxassetid://104185108478363", "rbxassetid://78542142576783",
		"rbxassetid://114123928622495", "rbxassetid://96341645091773",
	},
	ccAura    = "rbxassetid://118105168726014",
	ccBg      = "rbxassetid://96745396267980",
	ccHero    = "rbxassetid://119462334356907",
	ccPart    = "rbxassetid://80682846541269",
	glow      = "rbxassetid://93380967136677",
	rays      = "rbxassetid://140041847826482",
	ring      = "rbxassetid://94715803934345",
	sparkle   = "rbxassetid://85716263151207",
	sweep     = "rbxassetid://81282134044772",
	harbor    = "rbxassetid://102085043084864",
	star      = "rbxassetid://121132711312877",
}
local COIN_IMG = "rbxassetid://91804834134790" -- монета «Пират» (разлёт при клейме)

--[[ ═══ НАДПИСИ — КАРТИНКОЙ ИЗ АТЛАСА, А НЕ ШРИФТОМ ═══
     Шрифтов макета (MV Boli «Day N», Cartoon Fun «ROSE / x300», Balsamiq Sans
     для кириллицы, Russo One для таймера) в Roblox нет, а свои TTF загрузить
     нельзя — встроенные заметно отличались. Поэтому все надписи запечены в один
     PNG 1024×1024 (handoff_daily_rewards/upload_ready/daily_text_atlas.png)
     с обводками и градиентами из макета, а здесь вырезаются
     ImageRectOffset/ImageRectSize.
     ⚠️ АТЛАС РОВНО 1024×1024: больше — Roblox ужмёт при загрузке, и все
     прямоугольники ниже поедут. Пока id пустой, работают обычные TextLabel. ]]
local TEXT_ATLAS = "rbxassetid://103976764879012"   -- daily_text_atlas.png
local TEXT_RECTS = {   -- [ключ] = { x, y, w, h, базовая линия, масштаб отрисовки }
	bpBackpack = { 2, 467, 235, 45, 35, 1 },
	bpLoot = { 2, 590, 178, 33, 25, 1 },
	bpUpgrade = { 194, 405, 255, 60, 47, 1 },
	ccName = { 163, 324, 301, 79, 64, 1 },
	ccNew = { 466, 324, 250, 64, 50, 1 },
	claim = { 239, 467, 157, 42, 32, 2 },
	claimed = { 398, 467, 200, 42, 32, 2 },
	comeBack = { 2, 552, 755, 36, 28, 1.5 },
	d0 = { 600, 467, 32, 42, 34, 2 },
	d1 = { 634, 467, 22, 42, 34, 2 },
	d2 = { 658, 467, 29, 42, 34, 2 },
	d3 = { 689, 467, 30, 42, 34, 2 },
	d4 = { 721, 467, 31, 42, 34, 2 },
	d5 = { 754, 467, 29, 42, 34, 2 },
	d6 = { 785, 467, 30, 42, 34, 2 },
	d7 = { 817, 467, 28, 42, 34, 2 },
	d8 = { 847, 467, 32, 42, 34, 2 },
	d9 = { 881, 467, 30, 42, 34, 2 },
	day1 = { 283, 2, 223, 101, 75, 1 },
	day2 = { 508, 2, 223, 101, 75, 1 },
	day3 = { 733, 2, 223, 101, 75, 1 },
	day4 = { 2, 129, 223, 101, 75, 1 },
	day5 = { 227, 129, 223, 101, 75, 1 },
	day6 = { 452, 129, 223, 101, 75, 1 },
	day7 = { 2, 2, 279, 125, 93, 1 },
	dc = { 913, 467, 16, 42, 34, 2 },
	nextIn = { 2, 514, 464, 36, 28, 1.5 },
	rose = { 2, 324, 159, 79, 64, 1 },
	roseNew = { 612, 405, 200, 51, 39, 1 },
	title = { 2, 232, 958, 90, 68, 1.5 },
	today = { 759, 552, 165, 35, 27, 2 },
	x1000 = { 2, 405, 190, 60, 48, 1 },
	x1500 = { 718, 324, 190, 61, 49, 1 },
	x300 = { 451, 405, 159, 58, 46, 1 },
}
local USE_ATLAS = TEXT_ATLAS ~= ""

local hex = Color3.fromHex
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

-- шрифты макета → встроенные Roblox (свои TTF загрузить нельзя):
--   «Day N» (MV Boli, рукописный)            → Kalam Bold
--   NEW HERO / ROSE / x300 / BACKPACK (Cartoon Fun) → FredokaOne (строчная «x», как в макете)
--   кириллица (Balsamiq Sans italic)          → Nunito Black Italic
-- ⚠️ НЕ GOTHAM: у него на Roblox неполная кириллица — «З» и «И» подменяются
-- запасным шрифтом и строка «едет» (см. LobbyMainUI, подписи панели).
local NUNITO = "rbxasset://fonts/families/Nunito.json"
local F_DAY    = Font.new("rbxasset://fonts/families/Kalam.json", Enum.FontWeight.Bold)
local F_TITLE  = Font.fromEnum(Enum.Font.FredokaOne)
local F_PACK   = F_TITLE
local F_CYR    = Font.new(NUNITO, Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local F_CYR_UP = Font.new(NUNITO, Enum.FontWeight.Heavy)
local F_NUM    = Font.new(NUNITO, Enum.FontWeight.Heavy)

-- редкость → цвета вспышки получения (README, «Цвета вспышки по редкости»)
local FX = {
	common    = { glow = hex("c1c8d1"), ring = hex("f0f3f7"), spark = hex("ffffff") },
	rare      = { glow = hex("4cff2e"), ring = hex("b8ff9a"), spark = hex("c8ffb0") },
	epic      = { glow = hex("b45cff"), ring = hex("dcb2ff"), spark = hex("ecd2ff") },
	legendary = { glow = hex("ffe14a"), ring = hex("fff29a"), spark = hex("fff6a8") },
	ultra     = { glow = hex("38cfff"), ring = hex("a8f0ff"), spark = hex("c9f6ff") },
}

local DAYS = #Config.DAILY_V2 -- 7

---------------------------------------------------------------- геометрия (px макета, дальше UIScale)

local CONT_W   = 1060
local PAD_X, PAD_T = 18, 22
local GAP      = 6
local FR       = (CONT_W - PAD_X * 2 - GAP * 6) / 7.265
local CW, CH   = FR, FR * 340 / 270             -- дни 1–6
local CW7      = FR * 1.265
local CH7      = CW7 * 430 / 340               -- день 7
local TITLE_H  = 56
local PANEL_Y  = TITLE_H + 10
local PILL_Y   = PAD_T + CH + 10
local PANEL_H  = PILL_Y + 26 + 26 + 14
local FOOT_Y   = PANEL_Y + PANEL_H + 34
local CONT_H   = FOOT_Y + 30

---------------------------------------------------------------- хелперы

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) end

local function stroke(o, t, color, mode)
	return new("UIStroke", {
		Thickness = t, Color = color, LineJoinMode = Enum.LineJoinMode.Round,
		ApplyStrokeMode = mode or (o:IsA("TextLabel") and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border),
	}, o)
end

local function gradient(o, c0, c1, c2)
	local seq
	if c2 then
		seq = ColorSequence.new({ ColorSequenceKeypoint.new(0, c0), ColorSequenceKeypoint.new(0.45, c1), ColorSequenceKeypoint.new(1, c2) })
	else
		seq = ColorSequence.new(c0, c1)
	end
	return new("UIGradient", { Color = seq, Rotation = 90 }, o)
end

-- картинка в долях карточки; sq = квадрат от ширины карточки (как aspect-ratio:1)
local function img(parent, id, cx, cy, w, h, z, props)
	local o = new("ImageLabel", {
		BackgroundTransparency = 1, Image = id, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(cx, cy), Size = UDim2.fromScale(w, h), ZIndex = z,
		-- ⚠️ НЕНУЛЕВОЙ ПОВОРОТ = ПЛАВНОЕ ДВИЖЕНИЕ. Без поворота Roblox рисует GUI по
		-- целым пикселям: на маленьких карточках зум фона, «дыхание» и парение
		-- (сдвиг на 1–3 px за секунды) шли рывками — «лагало». У дня 7 всё
		-- вращается, поэтому там было плавно. Поворот 0.01° глазу не виден.
		Rotation = 0.01,
	}, parent)
	if props then for k, v in pairs(props) do o[k] = v end end
	return o
end

-- текст карточки по координатам SVG макета: x — центр, y — базовая линия,
-- len — textLength (ширина строки), s — пикс/ед. макета
-- спрайт надписи; disp — пикселей показа на пиксель атласа
local function atlasSprite(parent, key, disp, z)
	local r = TEXT_RECTS[key]
	return new("ImageLabel", { BackgroundTransparency = 1, Image = TEXT_ATLAS, Name = "T_" .. key,
		ImageRectOffset = Vector2.new(r[1], r[2]), ImageRectSize = Vector2.new(r[3], r[4]),
		Size = UDim2.fromOffset(r[3] * disp, r[4] * disp), ZIndex = z or 30 }, parent)
end

-- число из спрайтов Russo One (8 знаков «HH:MM:SS»); fontPx — кегль показа.
-- Возвращает set(str) → ширина строки
local function digitRow(parent, fontPx, z)
	local k = fontPx / 19 / 2   -- цифры нарисованы ×2 к 19px
	local cells = {}
	for n = 1, 8 do cells[n] = atlasSprite(parent, "d0", k, z) end
	return function(str)
		local x = 0
		for n = 1, 8 do
			local ch = str:sub(n, n)
			local r = TEXT_RECTS[(ch == ":") and "dc" or ("d" .. ch)] or TEXT_RECTS.d0
			local c = cells[n]
			c.ImageRectOffset = Vector2.new(r[1], r[2])
			c.ImageRectSize = Vector2.new(r[3], r[4])
			c.Size = UDim2.fromOffset(r[3] * k, r[4] * k)
			c.Position = UDim2.fromOffset(x, 0)
			x += r[3] * k
		end
		return x
	end
end

local function svgText(parent, s, text, x, y, len, fs, color, strokeW, font, z, key)
	if USE_ATLAS and key and TEXT_RECTS[key] then
		local r = TEXT_RECTS[key]
		local sp = atlasSprite(parent, key, s / r[6], z)
		sp.AnchorPoint = Vector2.new(0.5, r[5] / r[4])   -- базовая линия спрайта — в точку y макета
		sp.Position = UDim2.fromOffset(x * s, y * s)
		return sp
	end
	local h = fs * ((font == nil or font == F_DAY) and 1.6 or 1.15)
	local lbl = new("TextLabel", {
		BackgroundTransparency = 1, Text = text, FontFace = font or F_DAY,
		TextColor3 = color or WHITE, TextScaled = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x * s, (y - fs * 0.33) * s),
		Size = UDim2.fromOffset(len * s, h * s), ZIndex = z or 30,
	}, parent)
	new("UITextSizeConstraint", { MaxTextSize = math.max(1, math.floor(fs * s * 1.05)) }, lbl)
	stroke(lbl, math.max(1, strokeW * s * 0.55), hex("05080e"))
	return lbl
end

-- рамка карточки: внешняя линия + внутренняя (внутри клипа карточки)
local function edge(card, outer, inner, z)
	local e = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), ZIndex = z }, card)
	stroke(e, 2, outer)
	-- внутреннее свечение рамки (inset box-shadow в макете): четыре полосы по
	-- краям с градиентом прозрачности от края внутрь — спад ровный, без ступенек
	-- (слои UIStroke давали видимые полосы)
	if inner then
		local W = 7
		local fade = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
		for _, g in ipairs({
			{ UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, W), 90 },     -- верх: сверху вниз
			{ UDim2.new(0, 0, 1, -W), UDim2.new(1, 0, 0, W), -90 },   -- низ: снизу вверх
			{ UDim2.fromScale(0, 0), UDim2.new(0, W, 1, 0), 0 },      -- лево: слева направо
			{ UDim2.new(1, -W, 0, 0), UDim2.new(0, W, 1, 0), 180 },   -- право: справа налево
		}) do
			local gl = new("Frame", { BackgroundColor3 = inner, BorderSizePixel = 0, Position = g[1], Size = g[2], ZIndex = z - 1 }, card)
			new("UIGradient", { Transparency = fade, Rotation = g[3] }, gl)
		end
	end
	if inner then
		local e2 = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), ZIndex = z }, card)
		stroke(e2, 1.5, inner).Transparency = 0.25
	end
end

-- 0..1..0 по синусу (туда-обратно, ease-in-out)
local function wave(t, period, phase)
	return 0.5 - 0.5 * math.cos((t + (phase or 0)) / period * math.pi * 2)
end
local function lerp(a, b, p) return a + (b - a) * p end

-- бесконечные анимации: f(t), крутятся только пока меню открыто
local anims = {}
local function anim(f) table.insert(anims, f) end

--[[ ⚠️ АНИМАЦИИ — ТОЛЬКО ПОВОРОТОМ И ПРОЗРАЧНОСТЬЮ.
     Roblox ставит интерфейс по ЦЕЛЫМ пикселям (UDim offset — целое, это
     признают и на DevForum). Медленный зум фона и «парение» на 1–3 px за
     несколько секунд поэтому шли ступеньками — «лагало». Поворот же
     рисуется плавно, поэтому качание монеты, рюкзака, героев — только Rotation;
     медленные сдвиги и зум фона из макета убраны. Быстрые движения (искры,
     частицы) оставлены: на скорости ступеньки не видны. ]]

-- вращение (linear infinite); dir = 1 / -1
local function spin(o, period, dir, start)
	anim(function(t) o.Rotation = ((start or 0) + dir * (t % period) / period * 360) % 360 end)
end

-- мерцание искры (bpTwinkle / roseTwinkle): прозрачность и размер
local function twinkle(o, period, delay, maxOp, baseSize, minScale)
	anim(function(t)
		local p = ((t + delay) % period) / period
		local v = math.max(0, math.sin(p * math.pi))   -- 0 → 1 → 0
		o.ImageTransparency = 1 - v * maxOp
		local sc = lerp(minScale, 1, v)
		o.Size = UDim2.new(baseSize.X.Scale * sc, baseSize.X.Offset * sc, baseSize.Y.Scale * sc, baseSize.Y.Offset * sc)
	end)
end

-- галочка из двух палок (глиф ✓ в шрифтах Roblox превращается в эмодзи)
local function checkMark(parent, size, color, outline, z)
	local h = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), ZIndex = z }, parent)
	local function bar(cx, cy, len, thick, rot, col, zz)
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(cx, cy),
			Size = UDim2.fromScale(len, thick), Rotation = rot, BackgroundColor3 = col, BorderSizePixel = 0, ZIndex = zz }, h)
	end
	if outline then
		bar(0.31, 0.66, 0.5, 0.3, 45, outline, z)
		bar(0.6, 0.52, 0.8, 0.3, -50, outline, z)
	end
	bar(0.31, 0.64, 0.4, 0.17, 45, color, z + 1)
	bar(0.6, 0.5, 0.7, 0.17, -50, color, z + 1)
	return h
end

---------------------------------------------------------------- корневой GUI

local gui = new("ScreenGui", { Name = "DailyRewardsGui", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, SafeAreaCompatibility = Enum.SafeAreaCompatibility.FullscreenExtension,
	DisplayOrder = 100, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)

-- ⚠️ ИМЯ «Overlay» ЧИТАЕТ LobbyMainUI (прячет кнопку ИГРАТЬ, пока меню открыто)
local overlay = new("Frame", { Name = "Overlay", Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("0f0a28"),
	BackgroundTransparency = 0.35, BorderSizePixel = 0, Active = true, Visible = false }, gui)

local holder = new("Frame", { Name = "Container", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(CONT_W, CONT_H), BackgroundTransparency = 1 }, overlay)
local uiScale = new("UIScale", {}, holder)

local opening
local function fitScale()
	local scale, position = Layout.modal(gui.AbsoluteSize, CONT_W, CONT_H, 52)
	holder.Position = position
	return scale
end
local function resize()
	if gui.AbsoluteSize.X < 2 or gui.AbsoluteSize.Y < 2 then return end
	if opening then opening:Cancel() end
	uiScale.Scale = fitScale()
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
resize()

--[[ ⚠️ ЗАКРЫТИЕ — АНИМАЦИЕЙ, И ТАК ЖЕ ПО КЛИКУ МИМО ОКНА (подписки — у крестика ниже).
     Окно всплывало при открытии, а на крестике пропадало в тот же кадр.
     Сжимаем его в точку и гасим затемнение, и только потом прячем Overlay
     (по его Visible панель лобби прячет кнопку ИГРАТЬ, а здесь глушится
     цикл анимаций). Открытие посреди закрытия отменяет закрытие. ]]
local menuClose = { dim = overlay.BackgroundTransparency, closing = false }
function menuClose.run(fast)
	if not overlay.Visible then return end
	if fast == true then   -- переходим в другое окно: два окна сразу на экране не нужны
		if menuClose.tween then menuClose.tween:Cancel() menuClose.fade:Cancel() menuClose.tween = nil end
		menuClose.closing = false
		overlay.Visible = false
		overlay.BackgroundTransparency = menuClose.dim
		uiScale.Scale = fitScale()
		return
	end
	if menuClose.closing then return end
	menuClose.closing = true
	local info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local tw = TweenService:Create(uiScale, info, { Scale = 0 })
	menuClose.tween = tw
	menuClose.fade = TweenService:Create(overlay, info, { BackgroundTransparency = 1 })
	menuClose.fade:Play()
	tw:Play()
	tw.Completed:Wait()
	if menuClose.tween ~= tw then return end -- пока сжимались, меню открыли снова
	menuClose.tween = nil
	menuClose.closing = false
	overlay.Visible = false
	overlay.BackgroundTransparency = menuClose.dim
end

_G.CloseLobbyMenu_Rewards = menuClose.run
_G.OpenLobbyMenu_Rewards = function()
	if menuClose.tween then -- открыли посреди закрытия: отменяем его
		menuClose.tween:Cancel()
		menuClose.fade:Cancel()
		menuClose.tween = nil
		menuClose.closing = false
		overlay.BackgroundTransparency = menuClose.dim
		if overlay.Visible then -- окно не успело скрыться: заново играем всплытие
			local s = fitScale()
			uiScale.Scale = s * 0.92
			opening = TweenService:Create(uiScale, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = s })
			opening:Play()
		end
	end
	overlay.Visible = true
end

-- заголовок: голубой, обводка и «тень» вниз 4px тем же тёмно-бирюзовым
if USE_ATLAS then
	local t = atlasSprite(holder, "title", 1 / 1.5, 2)
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromOffset(CONT_W / 2, TITLE_H / 2 + 2)
end
for i = 1, (USE_ATLAS and 0 or 2) do
	local t = new("TextLabel", { BackgroundTransparency = 1, Text = "ЕЖЕДНЕВНЫЕ НАГРАДЫ", FontFace = F_CYR,
		TextSize = 46, TextColor3 = i == 1 and hex("0e6d85") or hex("2ed3ee"),
		Position = UDim2.fromOffset(0, i == 1 and 4 or 0), Size = UDim2.fromOffset(CONT_W, TITLE_H), ZIndex = i }, holder)
	stroke(t, 3, hex("0e6d85"))
end


local panel = new("Frame", { Name = "Panel", Position = UDim2.fromOffset(0, PANEL_Y), Size = UDim2.fromOffset(CONT_W, PANEL_H),
	BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2 }, holder)
gradient(panel, hex("0c2038"), hex("0a1a30"))
stroke(panel, 5, hex("55e8ff"))
--[[ ВНЕШНЕЕ СВЕЧЕНИЕ РАМКИ (box-shadow 0 0 24px #55e8ff в макете).
     ⚠️ НЕ СЛОЯМИ UIStroke: они дали полосы-ступеньки, а не мягкий спад.
     Берём fx/glow.png (512², альфа плавно падает от центра к краю) и режем
     9-slice по центральному пикселю: середина растягивается под панель, а края
     дают ровный спад шириной GLOW_W наружу от рамки. ]]
do
	local GLOW_W = 22
	new("ImageLabel", { Name = "PanelGlow", BackgroundTransparency = 1, Image = A.glow, ImageColor3 = hex("55e8ff"),
		ImageTransparency = 0.6, ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(255, 255, 257, 257),
		SliceScale = GLOW_W / 255,
		Position = UDim2.fromOffset(-GLOW_W, PANEL_Y - GLOW_W), Size = UDim2.fromOffset(CONT_W + GLOW_W * 2, PANEL_H + GLOW_W * 2),
		ZIndex = 1 }, holder)
end

-- крестик: единый арт всех меню лобби (Config.CLOSE_ICON) — без своих рамок
local CROSS = 70
-- над карточкой дня 7 (она выступает над панелью), а не поверх неё — как в макете
local closeBtn = new("ImageButton", { Name = "Close", AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromOffset(CONT_W, PANEL_Y + PAD_T + CH - CH7 - 8),
	Size = UDim2.fromOffset(CROSS, CROSS), BackgroundTransparency = 1, Image = Config.CLOSE_ICON, ScaleType = Enum.ScaleType.Fit,
	AutoButtonColor = false, ZIndex = 80 }, holder)
local HOV = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
closeBtn.MouseEnter:Connect(function() TweenService:Create(closeBtn, HOV, { Size = UDim2.fromOffset(CROSS * 1.08, CROSS * 1.08) }):Play() end)
closeBtn.MouseLeave:Connect(function() TweenService:Create(closeBtn, HOV, { Size = UDim2.fromOffset(CROSS, CROSS) }):Play() end)
closeBtn.Activated:Connect(menuClose.run)
-- клик/тап по затемнению мимо окна — то же, что крестик
overlay.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
	local p, a, s = input.Position, holder.AbsolutePosition, holder.AbsoluteSize
	if p.X < a.X or p.X > a.X + s.X or p.Y < a.Y or p.Y > a.Y + s.Y then
		task.spawn(menuClose.run)
	end
end)

-- подпись под панелью: таймер до следующего дня или призыв заходить
local footer = new("TextLabel", { BackgroundTransparency = 1, RichText = true, Text = "", FontFace = F_CYR, TextSize = 19,
	TextColor3 = hex("2ed3ee"), Position = UDim2.fromOffset(0, FOOT_Y), Size = UDim2.fromOffset(CONT_W, 30), ZIndex = 3 }, holder)
stroke(footer, 1.5, hex("0e6d85"))
local footAtlas
if USE_ATLAS then
	footer.Visible = false
	local box = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, FOOT_Y), Size = UDim2.fromOffset(CONT_W, 30), ZIndex = 3 }, holder)
	local lbl = atlasSprite(box, "nextIn", 1 / 1.5, 3)
	local come = atlasSprite(box, "comeBack", 1 / 1.5, 3)
	local digits = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(10, 10), ZIndex = 3 }, box)
	local setDigits = digitRow(digits, 19, 4)
	local rl = TEXT_RECTS.nextIn
	come.AnchorPoint = Vector2.new(0.5, 0.5)
	come.Position = UDim2.fromOffset(CONT_W / 2, 15)
	-- подпись + цифры по центру, базовые линии вровень
	footAtlas = function(timerStr)
		lbl.Visible, digits.Visible, come.Visible = timerStr ~= nil, timerStr ~= nil, timerStr == nil
		if not timerStr then return end
		local wl = rl[3] / 1.5
		local wd = setDigits(timerStr)
		local x0 = (CONT_W - (wl + 6 + wd)) / 2
		local top = (30 - rl[4] / 1.5) / 2
		lbl.Position = UDim2.fromOffset(x0, top)
		digits.Position = UDim2.fromOffset(x0 + wl + 6, top + rl[5] / 1.5 - 34 * 0.5)
	end
end

---------------------------------------------------------------- карточки

local cards = {}   -- [day] = { frame, k, claimBtn, claimedLayer, ... }

local function colX(i) return PAD_X + (i - 1) * (FR + GAP) end

local function cardFrame(i)
	local w, h = (i == 7) and CW7 or CW, (i == 7) and CH7 or CH
	local f = new("Frame", { Name = "Day" .. i, Position = UDim2.fromOffset(colX(i), PAD_T + CH - h), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = hex("0e2a44"), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 5 }, panel)
	return f, w / ((i == 7) and 340 or 270)
end

-- Дни 1, 4, 6: пиратская валюта
local PIRATE = {
	[1] = { amt = "x300",  len = 145, accent = hex("c1c8d1"), light = hex("f0f3f7"), bg = hex("56616e"), wash = hex("9ea9b8"), dim = 0.62 },
	[4] = { amt = "x1000", len = 176, accent = hex("85ed58"), light = hex("e0ffad"), bg = hex("255d28"), wash = hex("7be750"), dim = 0.75 },
	[6] = { amt = "x1500", len = 176, accent = hex("85ed58"), light = hex("e0ffad"), bg = hex("255d28"), wash = hex("7be750"), dim = 0.75 },
}
local function buildPirate(i)
	local cfg = PIRATE[i]
	local f, s = cardFrame(i)
	f.BackgroundColor3 = cfg.bg
	local hb = img(f, A.harbor, 0.5, 0.5, 1.06, 1.06, 6, { ImageColor3 = Color3.new(cfg.dim, cfg.dim, cfg.dim) })
	new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = cfg.wash, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 7 }, f)
	local glow = img(f, A.glow, 0.5, 0.55, 1.6, 1.0, 8, { ImageColor3 = cfg.accent })
	anim(function(t) local p = wave(t, 8.4); glow.ImageTransparency = lerp(0.25, 0.5, p); glow.Size = UDim2.fromScale(1.6 * (1 + 0.06 * p), 1.06 * p + 1.0 * (1 - p)) end)
	local halo = img(f, A.glow, 0.5, 0.555, 1.44, 0.83, 9, { ImageColor3 = cfg.light })
	anim(function(t) local p = wave(t, 11.2); halo.ImageTransparency = lerp(0.62, 0.38, p); local sc = lerp(0.96, 1.07, p); halo.Size = UDim2.fromScale(1.44 * sc, 0.83 * sc) end)
	local rays = img(f, A.rays, 0.5, 0.5, 2.2, 2.2, 10, { ImageColor3 = cfg.accent, ImageTransparency = 0.35, SizeConstraint = Enum.SizeConstraint.RelativeXX })
	spin(rays, 50, 1)
	local burst = img(f, A.burst, 0.5, 0.52, 1.46, 1.46, 11, { ImageTransparency = 0.57, SizeConstraint = Enum.SizeConstraint.RelativeXX })
	spin(burst, 73, -1, 17)
	-- монета: покачивание ±4° и сдвиг ±1.5% (pirateSway 4.8s)
	local em = img(f, A.emblem, 0.5, 0.55, 0.58, 0.58, 12, { SizeConstraint = Enum.SizeConstraint.RelativeXX })
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, em)   -- в макете монета обрезана в круг
	anim(function(t)
		local p = wave(t, 4.8)
		em.Rotation = lerp(-4, 4, p)
	end)
	for k, sp in ipairs({ { 0.12, 0.40, 0.8 }, { 0.83, 0.51, 2.0 }, { 0.16, 0.75, 1.4 }, { 0.77, 0.84, 0.2 } }) do
		local o = img(f, A.sparkle, sp[1] + 0.016, sp[2] + 0.013, 0.032 * 2.2, 0.032 * 2.2, 13 + k * 0, { ImageColor3 = cfg.light, SizeConstraint = Enum.SizeConstraint.RelativeXX })
		twinkle(o, 3.5, sp[3], 0.9, o.Size, 0.4)
	end
	svgText(f, s, "Day " .. i, 135, 86, 207, 84, WHITE, 8, nil, nil, "day" .. i)
	svgText(f, s, cfg.amt, 135, 269, cfg.len, 50, WHITE, 6, F_TITLE, nil, cfg.amt)
	edge(f, cfg.light, cfg.accent, 40)
	return f, s
end

-- День 2: Роза
local function buildRose(i)
	local f, s = cardFrame(i)
	f.BackgroundColor3 = hex("20192a")
	img(f, A.roseBg, 0.5, 0.5, 1.07, 1.07, 6)
	local a1 = img(f, A.roseAura, 0.5, 0.5, 0, 0, 7, { Size = UDim2.fromOffset(561 * s, 561 * s), ImageTransparency = 0.12 })
	spin(a1, 72, 1)
	local a2 = img(f, A.roseAura, 0.5, 0.5, 0, 0, 8, { Size = UDim2.fromOffset(533 * s, 533 * s), ImageTransparency = 0.72 })
	spin(a2, 120, -1, 24)
	local hero = img(f, A.roseHero, 0.5, 0.52, 0.98, 0.98, 9, { ScaleType = Enum.ScaleType.Fit })
	for k = 0, 9 do
		local wpx = (18 + k % 3 * 5) * s
		local lx = (k % 2 == 1) and (78 + k % 4) or (7 + k % 4 * 3)
		local o = img(f, A.roseSpark, lx / 100, (10 + k * 8) / 100, 0, 0, 10, { Size = UDim2.fromOffset(wpx, wpx) })
		twinkle(o, 2.8 + k * 0.19, k * 0.61, 0.75, o.Size, 0.75)
	end
	svgText(f, s, "Day 2", 135, 86, 207, 84, WHITE, 8, nil, nil, "day2")
	svgText(f, s, "NEW HERO:", 135, 191, 184, 36, WHITE, 7, F_TITLE, nil, "roseNew")
	svgText(f, s, "ROSE", 135, 242, 143, 64, hex("fff229"), 8, F_TITLE, nil, "rose")
	for _, x in ipairs({ 34.5, 74.5, 114.5, 154.5, 194.5 }) do
		new("ImageLabel", { BackgroundTransparency = 1, Image = A.star, Position = UDim2.fromOffset(x * s, 288 * s),
			Size = UDim2.fromOffset(41 * s, 41 * s), ZIndex = 31 }, f)
	end
	edge(f, hex("ffec4e"), nil, 40)
	return f, s
end

-- День 3: рюкзак
local function buildBackpack(i)
	local f, s = cardFrame(i)
	f.BackgroundColor3 = hex("126856")
	local hb = img(f, A.harbor, 0.5, 0.5, 1, 1, 6, { ImageColor3 = Color3.new(0.7, 0.7, 0.7) })
	local glow = img(f, A.glow, 0.5, 0.53, 2.0, 1.5, 7, { ImageColor3 = hex("b6ff86") })
	anim(function(t) glow.ImageTransparency = lerp(0.05, 0.35, wave(t, 8)) end)
	local rays = img(f, A.rays, 0.5, 0.424, 2.2, 2.2, 8, { ImageColor3 = hex("dfff95"), ImageTransparency = 0.35, SizeConstraint = Enum.SizeConstraint.RelativeXX })
	spin(rays, 42, 1, 15)
	local bp = img(f, A.backpack, 0.5, 0.485, 0.74, 0.47, 9, { ScaleType = Enum.ScaleType.Fit })
	anim(function(t)
		local p = wave(t, 5)
		bp.Rotation = lerp(-2.5, 2.5, p)
	end)
	for _, sp in ipairs({ { 0.12, 0.39, 0.5 }, { 0.84, 0.48, 1.7 }, { 0.19, 0.64, 2.5 }, { 0.76, 0.30, 0.9 } }) do
		local o = img(f, A.sparkle, sp[1] + 0.015, sp[2] + 0.012, 0.03 * 2.2, 0.03 * 2.2, 10, { ImageColor3 = hex("f7ffe9"), SizeConstraint = Enum.SizeConstraint.RelativeXX })
		twinkle(o, 3.4, sp[3], 0.85, o.Size, 0.4)
	end
	svgText(f, s, "Day 3", 135, 86, 207, 84, WHITE, 8, nil, nil, "day3")
	svgText(f, s, "BACKPACK", 135, 258, 221, 32, WHITE, 6, F_PACK, nil, "bpBackpack")
	local up = svgText(f, s, "UPGRADE", 135, 294, 238, 45, WHITE, 7, F_PACK, nil, "bpUpgrade")
	if up:IsA("TextLabel") then gradient(up, hex("ffffae"), hex("baff36")) end   -- в атласе градиент уже запечён
	svgText(f, s, "BETTER LOOT", 135, 324, 170, 21, hex("fff9b2"), 4, F_PACK, nil, "bpLoot")
	edge(f, hex("b6ff86"), hex("72ff69"), 40)
	return f, s
end

-- День 5: набор декора — карусель из 11 предметов
local DECOR = {
	{ "Спасательный круг", "54bdff" }, { "Лежак", "c087ff" }, { "Фонарь", "54bdff" }, { "Гирлянда флажков", "70efac" },
	{ "Плетёный коврик", "b6cbdc" }, { "Цветок в банке", "70efac" }, { "Стол из катушки", "54bdff" }, { "Табурет", "b6cbdc" },
	{ "Полка с декором", "54bdff" }, { "Штурвал", "c087ff" }, { "Табличка", "70efac" },
}
local carousel = { idx = 1, nextAt = 0, slides = {}, dots = {} }
local function buildPack(i)
	local f, s = cardFrame(i)
	f.BackgroundColor3 = hex("146eaa")
	local hb = img(f, A.harbor, 0.5, 0.5, 1, 1, 6, { ImageColor3 = Color3.new(0.85, 0.85, 0.85) })
	-- ⚠️ КАЖДЫЙ ПРЕДМЕТ — СВОЙ CanvasGroup: кроссфейд одним GroupTransparency,
	-- а не перебором прозрачностей у свечения, лучей, картинки и подписи.
	-- Видимы только текущий и уходящий (README, «Производительность»).
	for n, it in ipairs(DECOR) do
		local accent = hex(it[2])
		local g = new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, Visible = false, ZIndex = 7 }, f)
		local glow = img(g, A.glow, 0.5, 0.5, 1.6, 0.98, 1, { ImageColor3 = accent, ImageTransparency = 0.15 })
		local rays = img(g, A.rays, 0.5, 0.45, 1.8, 1.8, 2, { ImageColor3 = accent, ImageTransparency = 0.25, SizeConstraint = Enum.SizeConstraint.RelativeXX })
		local pic = img(g, A.items[n], 0.5, 0.445, 1.1, 0.45, 3, { ScaleType = Enum.ScaleType.Fit })
		local name = new("TextLabel", { BackgroundTransparency = 1, Text = it[1], FontFace = F_CYR_UP, TextColor3 = WHITE,
			TextScaled = true, TextWrapped = true, Position = UDim2.new(0.03, 0, 0.61, 0), Size = UDim2.fromScale(0.94, 0.19), ZIndex = 4 }, g)
		new("UITextSizeConstraint", { MaxTextSize = math.floor(29 * s) }, name)
		stroke(name, 1.5, BLACK)
		carousel.slides[n] = { group = g, glow = glow, rays = rays, pic = pic }
	end
	local cur = carousel.slides[1]
	cur.group.Visible = true
	cur.group.GroupTransparency = 0
	anim(function(t)
		local sl = carousel.slides[carousel.idx]
		local p = wave(t, 8)
		sl.glow.ImageTransparency = lerp(0.15, 0.4, p)
		sl.glow.Size = UDim2.fromScale(1.6 * (1 + 0.06 * p), 0.98 * (1 + 0.06 * p))
		sl.rays.Rotation = (t % 65) / 65 * 360
		local q = wave(t, 4.6)
		sl.pic.Rotation = lerp(-2, 2, q)
	end)
	-- полоски-переключатели внизу (bottom 2%)
	local bar = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.985),
		Size = UDim2.new(0.84, 0, 0, 12), ZIndex = 35 }, f)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 2), VerticalAlignment = Enum.VerticalAlignment.Bottom }, bar)
	local segW = 1 / #DECOR
	for n = 1, #DECOR do
		local b = new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.new(segW, -2, 1, 0), ZIndex = 35, AutoButtonColor = false }, bar)
		local line = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 36 }, b)
		corner(line, 2)
		carousel.dots[n] = line
		b.Activated:Connect(function() carousel.show(n) end)
	end
	-- искорки, плывущие вверх (rdDrift 5s)
	for k = 0, 14 do
		local o = img(f, A.sparkle, (6 + (k * 37) % 88) / 100, (40 + (k * 17) % 33) / 100, 0, 0, 20, { Size = UDim2.fromOffset(7 * s * 1.6, 11 * s * 1.6) })
		local bx, by = o.Position.X.Scale, o.Position.Y.Scale
		anim(function(t)
			local p = ((t + k * 0.43) % 5) / 5
			o.ImageTransparency = 1 - (p < 0.1 and p / 0.1 * 0.6 or 0.6 * (1 - (p - 0.1) / 0.9))
			o.Position = UDim2.new(bx, 8 * s * 2 * p, by, -85 * s * 2 * p)
		end)
	end
	svgText(f, s, "Day 5", 135, 86, 207, 84, WHITE, 8, nil, nil, "day5")
	svgText(f, s, "ВСЕ 11 ПРЕДМЕТОВ", 135, 316, 220, 22, WHITE, 4, F_CYR_UP)
	edge(f, hex("e9c6ff"), hex("a84fff"), 40)
	return f, s
end

local FADE = TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
function carousel.show(n)
	if n == carousel.idx then carousel.nextAt = os.clock() + 3.6 return end
	local old, nw = carousel.slides[carousel.idx], carousel.slides[n]
	for _, sl in ipairs(carousel.slides) do
		if sl ~= old and sl ~= nw then sl.group.Visible = false sl.group.GroupTransparency = 1 end
	end
	carousel.idx = n
	carousel.nextAt = os.clock() + 3.6
	nw.group.Visible = true
	TweenService:Create(nw.group, FADE, { GroupTransparency = 0 }):Play()
	local tw = TweenService:Create(old.group, FADE, { GroupTransparency = 1 })
	tw.Completed:Connect(function() if carousel.slides[carousel.idx] ~= old then old.group.Visible = false end end)
	tw:Play()
	for k, line in ipairs(carousel.dots) do
		line.BackgroundColor3 = (k == n) and WHITE or hex("6885a4")
		line.BackgroundTransparency = (k == n) and 0 or 0.7
	end
end

-- День 7: Cold Cap
local function buildCold(i)
	local f, s = cardFrame(i)
	f.BackgroundColor3 = hex("071c38")
	local bg = img(f, A.ccBg, 0.5, 0.5, 1.08, 1.08, 6)
	local rays = img(f, A.rays, 0.5, 0.5, 1.8, 1.8, 7, { ImageColor3 = hex("81eaff"), ImageTransparency = 0.4, SizeConstraint = Enum.SizeConstraint.RelativeXX })
	spin(rays, 90, 1)
	local glow = img(f, A.glow, 0.5, 0.545, 1.2, 0.91, 8, { ImageColor3 = hex("46cfff") })
	anim(function(t) local p = wave(t, 5); glow.ImageTransparency = lerp(0.2, 0.55, p); glow.Size = UDim2.fromScale(1.2 * (1 + 0.06 * p), 0.91 * (1 + 0.06 * p)) end)
	local aura = img(f, A.ccAura, 0.5, 0.505, 1.18, 0.95, 9)
	anim(function(t)
		local p = wave(t + 2.1, 7.4)
		aura.Rotation = lerp(2.4, -2, p)
	end)
	local hero = img(f, A.ccHero, 0.5, 0.58, 0.96, 0.96, 10)
	anim(function(t)
		local p = wave(t, 5.2)
		hero.Rotation = lerp(-1.6, 1.6, p)
	end)
	-- частицы и светящиеся точки всплывают по бокам (ccDrift)
	local function drift(o, bx, by, dur, delay, dx, maxOp, rot)
		anim(function(t)
			local p = ((t + delay) % dur) / dur
			local op = p < 0.2 and p / 0.2 * maxOp or (p < 0.75 and lerp(maxOp, maxOp * 0.55, (p - 0.2) / 0.55) or lerp(maxOp * 0.55, 0, (p - 0.75) / 0.25))
			if o:IsA("ImageLabel") then o.ImageTransparency = 1 - op else o.BackgroundTransparency = 1 - op end
			o.Position = UDim2.new(bx, dx * s * 2 * p, by, -95 * s * 2 * p)
			if rot then o.Rotation = 90 * p end
		end)
	end
	for k = 0, 15 do
		local lx = (k % 2 == 0) and (3 + (k * 7) % 22) or (76 + (k * 3) % 20)
		local by = (45 + (k * 13) % 52) / 100
		local wpx = (5 + k % 4 * 2) * s * 2
		local o = new("ImageLabel", { BackgroundTransparency = 1, Image = A.ccPart, Position = UDim2.fromScale(lx / 100, by),
			Size = UDim2.fromOffset(wpx, wpx), ZIndex = 20, ImageTransparency = 1 }, f)
		drift(o, lx / 100, by, 3.4 + k % 5 * 0.6, k * 0.61, (k % 2 == 1) and 12 or -12, 0.65, true)
	end
	for k = 0, 23 do
		local lx = (k % 2 == 1) and (75 + (k * 3) % 22) or (3 + (k * 7) % 23)
		local by = (24 + (k * 11) % 73) / 100
		local d = new("Frame", { BackgroundColor3 = hex("d6ffff"), BorderSizePixel = 0, Position = UDim2.fromScale(lx / 100, by),
			Size = UDim2.fromOffset(2, 2), ZIndex = 20, BackgroundTransparency = 1 }, f)
		corner(d, 2)
		drift(d, lx / 100, by, 3 + k % 7 * 0.4, k * 0.43, (k % 2 == 1) and 9 or -9, 0.9, false)
	end
	svgText(f, s, "Day 7", 170, 109, 261, 106, WHITE, 10, nil, nil, "day7")
	svgText(f, s, "NEW HERO:", 170, 264, 232, 45.3, WHITE, 8.8, F_TITLE, nil, "ccNew")
	local cc = svgText(f, s, "COLD CAP", 170, 323, 285, 64, WHITE, 8, F_TITLE, nil, "ccName")
	if cc:IsA("TextLabel") then gradient(cc, WHITE, hex("bffaff"), hex("38cfff")) end
	for _, x in ipairs({ 44, 94, 144, 194, 244 }) do
		new("ImageLabel", { BackgroundTransparency = 1, Image = A.star, Position = UDim2.fromOffset(x * s, 364 * s),
			Size = UDim2.fromOffset(52 * s, 52 * s), ZIndex = 31 }, f)
	end
	edge(f, hex("b9faff"), hex("1dc5ff"), 40)
	return f, s
end

local BUILDERS = { buildPirate, buildRose, buildBackpack, buildPirate, buildPack, buildPirate, buildCold }

---------------------------------------------------------------- состояния карточки: кнопка, «получено»

local BTN_HOVER = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local onClaim -- объявлена ниже

for i = 1, DAYS do
	local f, s = BUILDERS[i](i)
	local c = { frame = f, s = s, rarity = Config.DAILY_V2[i].rarity }

	-- «получено»: затемнение, галочка, подпись
	local done = new("Frame", { Name = "Claimed", Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("0a1928"),
		BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 60, Visible = false }, f)
	local chk = checkMark(done, 46, hex("3fe01e"), hex("0a3a05"), 61)
	chk.Position = UDim2.new(0.5, 0, 0.5, -12)
	local chkScale = new("UIScale", {}, chk)
	local doneLbl = new("TextLabel", { BackgroundTransparency = 1, Text = "ПОЛУЧЕНО!", FontFace = F_CYR, TextSize = 16,
		TextColor3 = hex("5aff2e"), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 16),
		Size = UDim2.new(1, 0, 0, 20), ZIndex = 62 }, done)
	local doneStroke = stroke(doneLbl, 1.5, hex("0a5c00"))
	if USE_ATLAS then
		doneLbl:Destroy()
		doneLbl = atlasSprite(done, "claimed", 0.5, 62)
		doneLbl.AnchorPoint = Vector2.new(0.5, 0)
		doneLbl.Position = UDim2.new(0.5, 0, 0.5, 16)
		doneStroke = nil
	end
	c.done, c.chk, c.chkScale, c.doneLbl, c.doneStroke = done, chk, chkScale, doneLbl, doneStroke

	-- кнопка «ЗАБРАТЬ»
	local btn = new("TextButton", { Name = "Claim", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(math.min(96, f.Size.X.Offset - 14), 32),
		BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 70, Visible = false }, f)
	gradient(btn, hex("a5f05f"), hex("4ec31e"), hex("3aa815"))
	stroke(btn, 3, WHITE)
	local bl = new("TextLabel", { BackgroundTransparency = 1, Text = "ЗАБРАТЬ", FontFace = F_CYR, TextSize = 16, TextColor3 = WHITE,
		Size = UDim2.fromScale(1, 1), ZIndex = 71 }, btn)
	stroke(bl, 1.2, hex("0a4a05"))
	if USE_ATLAS then
		bl.Visible = false
		local sp = atlasSprite(btn, "claim", 0.5, 71)
		sp.AnchorPoint = Vector2.new(0.5, 0.5)
		sp.Position = UDim2.fromScale(0.5, 0.5)
	end
	local bs = new("UIScale", {}, btn)
	btn.MouseEnter:Connect(function() TweenService:Create(bs, BTN_HOVER, { Scale = 1.08 }):Play() end)
	btn.MouseLeave:Connect(function() TweenService:Create(bs, BTN_HOVER, { Scale = 1 }):Play() end)
	btn.MouseButton1Down:Connect(function() TweenService:Create(bs, BTN_HOVER, { Scale = 0.95 }):Play() end)
	btn.MouseButton1Up:Connect(function() TweenService:Create(bs, BTN_HOVER, { Scale = 1.08 }):Play() end)
	btn.Activated:Connect(function() onClaim(i) end)
	c.btn = btn
	cards[i] = c
end

---------------------------------------------------------------- полоса прогресса

local pills = {}
for i = 1, DAYS do
	local w = (i == 7) and CW7 or CW
	local col = new("Frame", { Name = "Pill" .. i, BackgroundTransparency = 1, Position = UDim2.fromOffset(colX(i), PILL_Y),
		Size = UDim2.fromOffset(w, 26), ZIndex = 5 }, panel)
	local cap = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 16),
		BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 5 }, col)
	corner(cap, 8)
	local capGrad = gradient(cap, hex("1d5c12"), hex("123a0b"))
	-- забрано: зелёный кружок с галочкой
	local dot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 6 }, col)
	corner(dot, 15)
	gradient(dot, hex("5aff2e"), hex("28b512"))
	stroke(dot, 2, hex("0a3a05"))
	checkMark(dot, 18, hex("083a00"), nil, 7)
	-- таймер: тёмная капсула, красный кружок-часы, HH:MM:SS
	local tm = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(math.min(w, 118), 28),
		BackgroundColor3 = hex("0b1626"), BorderSizePixel = 0, ZIndex = 6, Visible = false }, col)
	corner(tm, 14)
	local clock = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 5, 0.5, 0), Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 7 }, tm)
	corner(clock, 10)
	gradient(clock, hex("ff5f5f"), hex("d41f1f"))
	stroke(clock, 2, WHITE)
	new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(2, 7), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 8 }, clock)
	new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(5, 2), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 8 }, clock)
	local tmText = new("TextLabel", { BackgroundTransparency = 1, Text = "00:00:00", FontFace = F_NUM, TextSize = 14, TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(31, 0), Size = UDim2.new(1, -33, 1, 0), ZIndex = 7 }, tm)
	-- «СЕГОДНЯ»: зелёная вкладка под днём (скруглён только низ)
	local today = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 26), Size = UDim2.fromOffset(104, 26),
		BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 6, Visible = false }, col)
	corner(today, 12)
	gradient(today, hex("5aff2e"), hex("28b512"))
	local topFill = new("Frame", { Size = UDim2.new(1, 0, 0, 12), BackgroundColor3 = hex("5aff2e"), BorderSizePixel = 0, ZIndex = 6 }, today)
	gradient(topFill, hex("5aff2e"), hex("4ee829"))
	if USE_ATLAS then
		local sp = atlasSprite(today, "today", 0.5, 7)
		sp.AnchorPoint = Vector2.new(0.5, 0.5)
		sp.Position = UDim2.fromScale(0.5, 0.5)
	else
		new("TextLabel", { BackgroundTransparency = 1, Text = "СЕГОДНЯ", FontFace = F_CYR, TextSize = 15, TextColor3 = hex("063a00"),
			Size = UDim2.fromScale(1, 1), ZIndex = 7 }, today)
	end
	local tmDigits
	if USE_ATLAS then
		tmText.Visible = false
		local box = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(31, 6), Size = UDim2.fromOffset(10, 10), ZIndex = 7 }, tm)
		tmDigits = digitRow(box, 14, 7)
	end
	pills[i] = { cap = cap, capGrad = capGrad, dot = dot, tm = tm, tmText = tmText, today = today, tmDigits = tmDigits }
end

---------------------------------------------------------------- состояние

local animatingDay = nil   -- день, у которого сейчас идёт вспышка получения

local function readState()
	local unlocked = player:GetAttribute(Config.DAILY_UNLOCKED_ATTR)
	local mask = player:GetAttribute(Config.DAILY_MASK_ATTR) or 0
	local last = player:GetAttribute(Config.DAILY_UNLOCK_AT_ATTR) or 0
	return unlocked, mask, last
end

local function isClaimed(mask, i) return bit32.btest(mask, 2 ^ (i - 1)) end

local function fmt(sec)
	sec = math.max(0, math.floor(sec))
	return string.format("%02d:%02d:%02d", sec // 3600, sec % 3600 // 60, sec % 60)
end

local function applyState()
	local unlocked, mask, last = readState()
	local loaded = unlocked ~= nil
	unlocked = unlocked or 0
	local allOpen = true
	for i = 1, unlocked do
		if not isClaimed(mask, i) then allOpen = false end
	end
	local timerDay = (loaded and allOpen and unlocked < DAYS) and unlocked + 1 or nil
	local left = last + Config.DAILY_COOLDOWN - workspace:GetServerTimeNow()
	local tstr = fmt(left)

	for i, c in ipairs(cards) do
		local claimed = isClaimed(mask, i) and animatingDay ~= i
		if not (animatingDay == i) then c.done.Visible = claimed end
		c.btn.Visible = loaded and i <= unlocked and not isClaimed(mask, i) and animatingDay ~= i
		local p = pills[i]
		local done = isClaimed(mask, i) and animatingDay ~= i
		p.dot.Visible = done
		p.tm.Visible = (timerDay == i)
		p.cap.Visible = not p.tm.Visible
		p.capGrad.Enabled = done
		p.cap.BackgroundTransparency = done and 0 or 0.9
		p.tmText.Text = tstr
		if p.tmDigits and p.tm.Visible then p.tmDigits(tstr) end
		p.today.Visible = loaded and i == unlocked
	end

	local allSeven = true
	for i = 1, DAYS do if not isClaimed(mask, i) then allSeven = false end end
	if footAtlas then footAtlas((loaded and (unlocked < DAYS or allSeven)) and tstr or nil) end
	if loaded and (unlocked < DAYS or allSeven) then
		footer.Text = 'ДО СЛЕДУЮЩЕЙ НАГРАДЫ: <font color="#FFFFFF">' .. tstr .. "</font>"
	else
		footer.Text = "ЗАХОДИ КАЖДЫЙ ДЕНЬ — НАГРАДЫ РАСТУТ!"
	end
end

---------------------------------------------------------------- звук и монеты (как раньше)

-- «ЗАБРАТЬ»: Seed Audio, вариант D3 = daily_rewards/value/dyn/D3_Arp (пуп + «ди-ди-ДИНЬ» сокровища, 1.35 с, плавный хвост).
-- Пока id = 0: в Studio играет локальный файл (sounds/sync_to_studio.ps1), в живой игре — старый звук.
local CLAIM_SOUND_ID = 0
local claimSoundId = (CLAIM_SOUND_ID ~= 0 and ("rbxassetid://" .. CLAIM_SOUND_ID))
	or (RunService:IsStudio() and "rbxasset://sounds/lobby/Daily_Claim.ogg")
	or "rbxassetid://6079105785"
local claimSound = new("Sound", { Name = "DailyClaim", SoundId = claimSoundId, Volume = 0.4 }, gui)
local function playClaimSound() claimSound:Play() end

local burstParts, burstConn = {}, nil
local function coinBurst(origin, amount)
	local count = math.clamp(math.floor(amount / 100), 8, 20)
	for _ = 1, count do
		local size = math.random(26, 40)
		local coin = new("ImageLabel", { BackgroundTransparency = 1, Image = COIN_IMG, ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), Position = UDim2.fromOffset(origin.X, origin.Y),
			Rotation = math.random(0, 360), ZIndex = 200 }, gui)
		table.insert(burstParts, { gui = coin, x = origin.X, y = origin.Y, vx = math.random(-280, 280), vy = -math.random(500, 950), spin = math.random(-420, 420) })
	end
	if burstConn then return end
	burstConn = RunService.Heartbeat:Connect(function(dt)
		local bottom = camera.ViewportSize.Y + 80
		for idx = #burstParts, 1, -1 do
			local p = burstParts[idx]
			p.vy += 1900 * dt
			p.x += p.vx * dt
			p.y += p.vy * dt
			p.gui.Position = UDim2.fromOffset(p.x, p.y)
			p.gui.Rotation += p.spin * dt
			if p.y > bottom then p.gui:Destroy() table.remove(burstParts, idx) end
		end
		if #burstParts == 0 then burstConn:Disconnect() burstConn = nil end
	end)
end

---------------------------------------------------------------- анимация получения (1.1 с внутри баннера)

local function tween(o, t, props, style, dir, delay)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, 0, false, delay or 0), props)
	tw:Play()
	return tw
end

local function playClaimFx(c)
	local col = FX[c.rarity] or FX.rare
	local f = c.frame
	local layer = new("Frame", { Name = "ClaimFx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 90 }, f)
	-- вспышка на весь баннер: 1 → 0.05 (12%) → 1
	local flash = img(layer, A.glow, 0.5, 0.5, 1.6, 1.6, 91, { ImageColor3 = col.glow, ImageTransparency = 1 })
	tween(flash, 0.13, { ImageTransparency = 0.05 })
	tween(flash, 0.97, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.13)
	-- лучи: scale 0.2 → 1.6, поворот 0 → 70°, затухание
	local rays = img(layer, A.rays, 0.5, 0.5, 2.6 * 0.2, 2.6 * 0.2, 92, { ImageColor3 = col.glow, ImageTransparency = 1, SizeConstraint = Enum.SizeConstraint.RelativeXX })
	tween(rays, 1.1, { Size = UDim2.fromScale(2.6 * 1.6, 2.6 * 1.6), Rotation = 70 }, Enum.EasingStyle.Quad)
	tween(rays, 0.22, { ImageTransparency = 0 })
	tween(rays, 0.88, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0.22)
	-- кольцо: scale 0.1 → 2.4, прозрачность 0 → 1
	local ring = img(layer, A.ring, 0.5, 0.5, 0.07, 0.07, 93, { ImageColor3 = col.ring, ImageTransparency = 1, SizeConstraint = Enum.SizeConstraint.RelativeXX })
	task.delay(0.05, function()
		ring.ImageTransparency = 0
		tween(ring, 0.8, { Size = UDim2.fromScale(0.7 * 2.4, 0.7 * 2.4), ImageTransparency = 1 })
	end)
	-- блик проходит слева направо с наклоном
	local sweep = new("ImageLabel", { BackgroundTransparency = 1, Image = A.sweep, Position = UDim2.fromScale(-0.6, -0.1),
		Size = UDim2.fromScale(0.45, 1.2), Rotation = -20, ImageTransparency = 0.1, ZIndex = 94 }, layer)
	tween(sweep, 0.7, { Position = UDim2.fromScale(1.05, -0.1) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0.1)
	-- 14 искр разлетаются по кругу
	for k = 0, 13 do
		local a = k / 14 * math.pi * 2
		local r = 55 + (k % 3) * 18
		local sz = (k % 2 == 1) and 8 or 12
		local sp = new("ImageLabel", { BackgroundTransparency = 1, Image = A.sparkle, ImageColor3 = (k % 3 ~= 0) and col.spark or WHITE,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(sz * 1.6, sz * 1.6),
			ImageTransparency = 1, ZIndex = 95 }, layer)
		task.delay(0.08, function()
			sp.ImageTransparency = 0
			tween(sp, 0.92, { Position = UDim2.new(0.5, math.cos(a) * r, 0.5, math.sin(a) * r), Rotation = 180 }, Enum.EasingStyle.Quad)
			tween(sp, 0.92, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end)
	end
	task.delay(1.15, function() layer:Destroy() end)
end

-- переход в «получено»: затемнение, галочка с отскоком, подпись снизу вверх
local function playClaimedIn(c)
	c.done.Visible = true
	c.done.BackgroundTransparency = 1
	tween(c.done, 0.5, { BackgroundTransparency = 0.45 })
	c.chkScale.Scale = 0
	c.chk.Rotation = -30
	task.delay(0.1, function()
		tween(c.chkScale, 0.33, { Scale = 1.3 }, Enum.EasingStyle.Quad)
		tween(c.chk, 0.33, { Rotation = 8 }, Enum.EasingStyle.Quad)
		task.delay(0.33, function()
			tween(c.chkScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
			tween(c.chk, 0.22, { Rotation = 0 })
		end)
	end)
	local tp = c.doneLbl:IsA("ImageLabel") and "ImageTransparency" or "TextTransparency"
	c.doneLbl[tp] = 1
	if c.doneStroke then c.doneStroke.Transparency = 1 end
	c.doneLbl.Position = UDim2.new(0.5, 0, 0.5, 26)
	tween(c.doneLbl, 0.4, { [tp] = 0, Position = UDim2.new(0.5, 0, 0.5, 16) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.35)
	if c.doneStroke then tween(c.doneStroke, 0.4, { Transparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.35) end
end

---------------------------------------------------------------- попап «НОВЫЙ ПЕРСОНАЖ!» (капитан из ежедневки)
--[[ ⚠️ ПОПАП ИГРАЕТ ЗДЕСЬ, В ЛОББИ, А НЕ ПРИ ВХОДЕ В ОКЕАН.
     Капитан, забранный в ежедневке, пишется в общую базу аккаунта
     (PirateProgress_v1.captains), а океан ставит его в команду МОЛЧА. Раньше
     попап выскакивал посреди только что начатого забега — непонятно откуда.
     Вид и тайминги — копия океанского NewCharacterPopup.client.lua (хендофф
     design_handoff_new_character); данные героев — ниже (имя/звёзды/голова те же,
     что в SurvivorDefs океана). Своя функция — свой предел локальных. ]]
local showNewCharacter = (function()
	local CAPTAINS = {
		rose    = { name = "Капитан Роза", stars = 5, head = "rbxassetid://79371295559556" },
		coldcap = { name = "Cold Cap", stars = 5, tier = 6, head = "rbxassetid://99053455086582" },
	}
	local TIERS = {
		[5] = { name = "Легендарный", glow = hex("FFC83A"), text = hex("FFD95A"), spin = 4, counter = true, sparkles = 6 },
		[6] = { name = "Ультра-редкий", glow = hex("38CFFF"), text = hex("A8F0FF"), spin = 3.5, counter = true, sparkles = 7 },
	}
	local PA = {   -- NewCharacterAssets океана
		GlowRays = "rbxassetid://122433397205884", GlowRaysThin = "rbxassetid://115278410391966",
		GlowSoft = "rbxassetid://71994320968675", Star = "rbxassetid://97075390953547",
		Sparkle = "rbxassetid://85127723652427", HeadRing = "rbxassetid://71915590220596",
	}
	local OUTLINE = hex("0D2A4F")
	local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
	local BACK = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local pg = new("ScreenGui", { Name = "NewCharacterPopup", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, SafeAreaCompatibility = Enum.SafeAreaCompatibility.FullscreenExtension, DisplayOrder = 250, Enabled = false }, playerGui)
	local function st(p, t) return new("UIStroke", { Color = OUTLINE, Thickness = t, LineJoinMode = Enum.LineJoinMode.Round }, p) end
	local function centered(name, size, parent, z)
		return new("ImageLabel", { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), ZIndex = z }, parent)
	end
	local dim = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = OUTLINE, BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), ZIndex = 1 }, pg)
	local root = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(380, 520), ZIndex = 2 }, pg)
	local rootScale = new("UIScale", {}, root)
	local title = new("TextLabel", { BackgroundTransparency = 1, FontFace = FONT, Text = "НОВЫЙ ПЕРСОНАЖ!", TextSize = 34,
		TextColor3 = WHITE, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(380, 40), ZIndex = 10 }, root)
	st(title, 3.5)
	local titleScale = new("UIScale", {}, title)
	local stage = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(380, 300), ZIndex = 2 }, root)
	local stageScale = new("UIScale", {}, stage)
	local rays = centered("Rays", 380, stage, 2); rays.Image = PA.GlowRays
	local rays2 = centered("RaysCounter", 304, stage, 3); rays2.Image = PA.GlowRaysThin; rays2.ImageTransparency = 0.35
	local soft = centered("Soft", 266, stage, 4); soft.Image = PA.GlowSoft
	local sparkles = {}
	for i, sp in ipairs({ { -150, -110, 16, 0 }, { 155, -80, 12, 0.5 }, { -130, 90, 10, 0.9 }, { 140, 110, 14, 0.3 }, { 0, -170, 10, 1.2 }, { -60, 140, 12, 0.7 }, { 70, -150, 11, 0.4 } }) do
		sparkles[i] = { ui = new("ImageLabel", { BackgroundTransparency = 1, Image = PA.Sparkle, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, sp[1], 0.5, sp[2]), Size = UDim2.fromOffset(sp[3], sp[3]), ZIndex = 5 }, stage), size = sp[3], delay = sp[4] }
	end
	local headHolder = centered("HeadHolder", 170, stage, 6)
	local headScale = new("UIScale", {}, headHolder)
	local head = new("ImageLabel", { BackgroundColor3 = hex("A9D6F7"), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 6, ScaleType = Enum.ScaleType.Stretch }, headHolder)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, head)
	new("UIStroke", { Color = OUTLINE, Thickness = 5 }, head)
	local ring = new("ImageLabel", { BackgroundTransparency = 1, Image = PA.HeadRing, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 18, 1, 18), ZIndex = 7 }, head)
	local starRow = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 286), Size = UDim2.fromOffset(300, 56), ZIndex = 10 }, root)
	local stars = {}
	for i = 1, 5 do
		local sti = new("ImageLabel", { BackgroundTransparency = 1, Image = PA.Star, AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(38, 38), ZIndex = 10, Visible = false }, starRow)
		stars[i] = { ui = sti, scale = new("UIScale", {}, sti) }
	end
	local nameBlock = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 348), Size = UDim2.fromOffset(380, 80), ZIndex = 10 }, root)
	local nameScale = new("UIScale", {}, nameBlock)
	new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, nameBlock)
	local nameLabel = new("TextLabel", { BackgroundTransparency = 1, FontFace = FONT, TextSize = 36, AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0), LayoutOrder = 1, ZIndex = 10 }, nameBlock)
	st(nameLabel, 3.5)
	local pill = new("Frame", { BackgroundColor3 = WHITE, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), LayoutOrder = 2, ZIndex = 10 }, nameBlock)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, pill)
	new("UIStroke", { Color = OUTLINE, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pill)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }, pill)
	local rarityLabel = new("TextLabel", { BackgroundTransparency = 1, FontFace = FONT, TextSize = 16, TextColor3 = OUTLINE,
		AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), ZIndex = 10 }, pill)

	local t0, spinT, showing = 0, 8, false
	RunService.RenderStepped:Connect(function()
		if not showing then return end
		local t = os.clock() - t0
		rays.Rotation = (t / spinT * 360) % 360
		rays2.Rotation = -(t / (spinT * 1.6) * 360) % 360
		local k = 0.5 - 0.5 * math.cos(t / 1.6 * math.pi * 2)
		local sc = 0.82 + 0.30 * k
		soft.Size = UDim2.fromOffset(266 * sc, 266 * sc)
		soft.ImageTransparency = 0.45 * (1 - k)
		for _, sp in ipairs(sparkles) do
			local q = 0.5 - 0.5 * math.cos((t + sp.delay) / 1.4 * math.pi * 2)
			local z = sp.size * (0.6 + 0.4 * q)
			sp.ui.Size = UDim2.fromOffset(z, z)
			sp.ui.ImageTransparency = 0.7 * (1 - q)
		end
		if t > 0.7 then   -- голова крутится вокруг Y
			local a = (t - 0.7) / 3.2 * math.pi * 2
			head.Size = UDim2.fromScale(math.max(math.abs(math.cos(a)), 0.04), 1)
			head.Position = UDim2.new(0.5, 0, 0.5, -8 * math.abs(math.sin(a)))
		end
	end)
	local function pop(scaleObj, delay, info)
		scaleObj.Scale = 0
		task.delay(delay, function() TweenService:Create(scaleObj, info or BACK, { Scale = 1 }):Play() end)
	end
	local queue, busyP, closeSignal = {}, false, nil
	local function play(defId)
		local c = CAPTAINS[defId]
		if not c then return end
		local n = c.stars
		local T = TIERS[c.tier or n] or TIERS[5]
		rays.ImageColor3, rays2.ImageColor3, soft.ImageColor3, ring.ImageColor3 = T.glow, T.glow, T.glow, T.glow
		rays2.Visible = T.counter
		for i, sp in ipairs(sparkles) do sp.ui.Visible = i <= T.sparkles; sp.ui.ImageColor3 = T.glow end
		head.Image = c.head
		head.Size = UDim2.fromScale(1, 1); head.Position = UDim2.fromScale(0.5, 0.5)
		nameLabel.Text = c.name; nameLabel.TextColor3 = T.text
		rarityLabel.Text = string.upper(T.name)
		spinT = T.spin
		local gap, sizes, total = 6, {}, 0
		for i = 1, n do
			sizes[i] = math.abs(i - (n + 1) / 2) < 0.6 and 46 or 38
			total += sizes[i]
		end
		total += gap * (n - 1)
		local x = 150 - total / 2
		for i = 1, 5 do
			local s2 = stars[i]
			s2.ui.Visible = i <= n
			if i <= n then
				local off = math.abs(i - (n + 1) / 2)
				s2.ui.Size = UDim2.fromOffset(sizes[i], sizes[i])
				s2.ui.Position = UDim2.fromOffset(x + sizes[i] / 2, 56 - (14 - off * off * 4))
				x += sizes[i] + gap
				s2.ui.Rotation = -60
				pop(s2.scale, 0.6 + 0.15 * (i - 1), TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
				task.delay(0.6 + 0.15 * (i - 1), function()
					TweenService:Create(s2.ui, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Rotation = 0 }):Play()
				end)
			end
		end
		pg.Enabled = true
		showing = true
		t0 = os.clock()
		rootScale.Scale = math.min(pg.AbsoluteSize.X / 410, pg.AbsoluteSize.Y / 640)
		dim.BackgroundTransparency = 1
		TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()
		pop(titleScale, 0)
		pop(stageScale, 0, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
		pop(headScale, 0.3)
		pop(nameScale, 0.6 + 0.15 * n + 0.2, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
		local done = false
		closeSignal = function() done = true end
		local start = os.clock()
		while not done and os.clock() - start < 3.5 + 0.6 + 0.15 * n do task.wait() end
		closeSignal = nil
		TweenService:Create(dim, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
		local tw = TweenService:Create(rootScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		tw:Play(); tw.Completed:Wait()
		showing = false
		pg.Enabled = false
	end
	dim.Activated:Connect(function() if closeSignal then closeSignal() end end)
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if closeSignal and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA) then closeSignal() end
	end)
	-- картинки попапа скачиваем заранее: он играет один раз, пустой кадр = испорчен
	task.spawn(function()
		local list = {}
		for _, id in pairs(PA) do table.insert(list, new("ImageLabel", { Image = id })) end
		for _, c in pairs(CAPTAINS) do table.insert(list, new("ImageLabel", { Image = c.head })) end
		pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
	end)
	return function(defId)
		table.insert(queue, defId)
		if busyP then return end
		busyP = true
		task.spawn(function()
			while #queue > 0 do play(table.remove(queue, 1)) end
			busyP = false
		end)
	end
end)()

local inFlight = false
onClaim = function(day)
	if inFlight or animatingDay then return end
	inFlight = true
	local c = cards[day]
	local mouse = UserInputService:GetMouseLocation()
	c.btn.Visible = false
	task.spawn(function()
		local ok, res = pcall(function() return dailyRemote:InvokeServer("claim", day) end)
		inFlight = false
		if ok and type(res) == "table" and res.ok then
			animatingDay = day
			applyState()
			playClaimSound()
			playClaimFx(c)
			if res.kind == "pirate" then coinBurst(mouse, res.amount or 0) end
			task.delay(1.1, function()
				animatingDay = nil
				playClaimedIn(c)
				applyState()
				-- капитан (дни 2 и 7): после «ПОЛУЧЕНО!» — попап «НОВЫЙ ПЕРСОНАЖ!»
				if res.captain then task.delay(0.9, showNewCharacter, res.captain) end
			end)
		else
			warn("[DailyRewardsUI] клейм не прошёл: " .. tostring(ok and type(res) == "table" and res.err or res))
			applyState()
		end
	end)
end

---------------------------------------------------------------- админ: какой день «сегодня» и сколько забрано
--[[ Для просмотра анимаций получения: как ползунки todayIndex / claimedDays в
     макете. Видно только админам (тот же список, что у AdminPanelUI), права
     ещё раз проверяет сервер (AdminAction "dailySet"). Пишет в базу по-настоящему:
     поставил «день 5, забрано 4» → у дня 5 кнопка ЗАБРАТЬ, жмёшь — смотришь вспышку. ]]
do
	local isAdmin = table.find(Config.ADMIN_USER_IDS or {}, player.UserId) ~= nil
		or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
	if isAdmin then
		local F_ADM = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.Heavy)
		local bar = new("Frame", { Name = "AdminDaily", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, PANEL_Y - 40),
			Size = UDim2.fromOffset(600, 30), ZIndex = 90 }, holder)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
			VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, bar)
		local order = 0
		local function btn(text, w, color)
			order += 1
			local b = new("TextButton", { Text = text, FontFace = F_ADM, TextSize = 14, TextColor3 = WHITE, AutoButtonColor = true,
				BackgroundColor3 = color or hex("2b3d55"), BorderSizePixel = 0, Size = UDim2.fromOffset(w, 28), LayoutOrder = order, ZIndex = 90 }, bar)
			corner(b, 6)
			stroke(b, 2, BLACK)
			return b
		end
		local function lbl(text, w)
			order += 1
			return new("TextLabel", { Text = text, FontFace = F_ADM, TextSize = 14, TextColor3 = WHITE, BackgroundTransparency = 1,
				Size = UDim2.fromOffset(w, 28), LayoutOrder = order, ZIndex = 90 }, bar)
		end
		local toggle = btn("АДМИН", 70, hex("d43535"))
		local parts = {}
		local day, cnt = 1, 0
		table.insert(parts, lbl("ДЕНЬ", 40))
		local dMinus = btn("−", 28); table.insert(parts, dMinus)
		local dVal = lbl("1", 22); table.insert(parts, dVal)
		local dPlus = btn("+", 28); table.insert(parts, dPlus)
		table.insert(parts, lbl("ЗАБРАНО", 70))
		local cMinus = btn("−", 28); table.insert(parts, cMinus)
		local cVal = lbl("0", 22); table.insert(parts, cVal)
		local cPlus = btn("+", 28); table.insert(parts, cPlus)
		local apply = btn("ПРИМЕНИТЬ", 100, hex("35b435")); table.insert(parts, apply)
		local function show(on) for _, p in ipairs(parts) do p.Visible = on end end
		local function redraw() dVal.Text = tostring(day) cVal.Text = tostring(cnt) end
		show(false)
		toggle.Activated:Connect(function()
			local on = not parts[1].Visible
			if on then
				-- стартуем с текущего состояния игрока
				local u, mask = readState()
				day = math.clamp(u or 1, 1, DAYS)
				cnt = 0
				while cnt < DAYS and isClaimed(mask or 0, cnt + 1) do cnt += 1 end
				redraw()
			end
			show(on)
		end)
		dMinus.Activated:Connect(function() day = math.max(1, day - 1) redraw() end)
		dPlus.Activated:Connect(function() day = math.min(DAYS, day + 1) redraw() end)
		cMinus.Activated:Connect(function() cnt = math.max(0, cnt - 1) redraw() end)
		cPlus.Activated:Connect(function() cnt = math.min(DAYS, cnt + 1) redraw() end)
		local busy = false
		apply.Activated:Connect(function()
			if busy then return end
			busy = true
			apply.Text = "…"
			task.spawn(function()
				local remote = ReplicatedStorage:FindFirstChild("AdminAction")
				local ok, res = pcall(function() return remote:InvokeServer("dailySet", day, cnt) end)
				local good = ok and type(res) == "table" and res.ok
				apply.Text = good and "ГОТОВО" or "ОШИБКА"
				if not good then warn("[DailyRewardsUI] dailySet: " .. tostring(ok and type(res) == "table" and res.err or res)) end
				task.wait(0.8)
				apply.Text = "ПРИМЕНИТЬ"
				busy = false
			end)
		end)
	end
end

---------------------------------------------------------------- цикл анимаций и таймер (только пока открыто)

local animConn
local function startAnims()
	if animConn then return end
	local t0 = os.clock()
	carousel.nextAt = os.clock() + 3.6
	animConn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		for _, f in ipairs(anims) do f(t) end
		if os.clock() >= carousel.nextAt then carousel.show(carousel.idx % #DECOR + 1) end
	end)
end
local function stopAnims()
	if animConn then animConn:Disconnect() animConn = nil end
end

local warmImages -- объявлена ниже (прогрев при первом открытии)
local OPEN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
Layout.gamepad(overlay, function()
	for _, card in ipairs(cards) do
		if card.btn.Visible then return card.btn end
	end
	return closeBtn
end, menuClose.run, "Rewards")
overlay:GetPropertyChangedSignal("Visible"):Connect(function()
	if overlay.Visible then
		task.spawn(warmImages)
		applyState()
		startAnims()
		local s = fitScale()
		uiScale.Scale = s * 0.92
		opening = TweenService:Create(uiScale, OPEN, { Scale = s })
		opening:Play()
	else
		stopAnims()
	end
end)

for _, attr in ipairs({ Config.DAILY_UNLOCKED_ATTR, Config.DAILY_MASK_ATTR, Config.DAILY_UNLOCK_AT_ATTR }) do
	player:GetAttributeChangedSignal(attr):Connect(applyState)
end

task.spawn(function()
	while true do
		task.wait(1)
		if overlay.Visible then applyState() end
	end
end)

-- полоски карусели: первая активна
for k, line in ipairs(carousel.dots) do
	line.BackgroundColor3 = (k == 1) and WHITE or hex("6885a4")
	line.BackgroundTransparency = (k == 1) and 0 or 0.7
end

-- прогрев картинок — при ПЕРВОМ открытии меню, а не на старте: 40 крупных
-- картинок на входе вставали в очередь загрузки раньше иконок нижней панели лобби
local warmed = false
warmImages = function()
	if warmed then return end
	warmed = true
	local list = {}
	for _, v in pairs(A) do
		if type(v) == "string" then
			table.insert(list, new("ImageLabel", { Image = v }))
		else
			for _, id in ipairs(v) do table.insert(list, new("ImageLabel", { Image = id })) end
		end
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
end

applyState()
print("[DailyRewardsUI] menu built OK")
