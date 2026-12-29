--[[
	ТРЕКЕР ЗАДАНИЯ: одно дело, одна маленькая карточка слева сверху.

	  • свёрнут — пилюля: иконка, полоска, «2/5». Так он живёт почти всё время;
	  • раскрыт — что сделать, прогресс, «?» и НАГРАДА с объяснением, на что она.
	    Раскрывается сам на новом задании и новом шаге, по касанию — всегда;
	    через HOLD секунд сворачивается обратно;
	  • готово — полоска долетает до конца, зелёная вспышка с наградой, и иконки
	    улетают туда, где награда лежит: материалы в рюкзак, монеты в магазин.

	Что показывать, решает TrackerCard по снимку сервера; здесь только вид.
	Стиль и мелкие детали (иконка задания, плашки награды) берёт отсюда и журнал
	QuestMenu, поэтому цвета и сборка деталей вынесены в Presentation.
	Макет с теми же числами — docs/quests/quests.html.
]]
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Presentation = {}

local function rgb(hex) return Color3.fromHex(hex) end
local C = {
	white = Color3.new(1, 1, 1), top = rgb("54A7EC"), bottom = rgb("3A7FD0"), border = rgb("1C4F8F"),
	block = rgb("6FB5EE"), blockEdge = rgb("2E6BB4"), dark = rgb("1C4F8F"), track = rgb("143A6B"),
	idleText = rgb("CFE6FA"), gold = rgb("FFD95A"), gold2 = rgb("F5B73C"), goldEdge = rgb("B07A14"),
	goldText = rgb("6B4A08"), green = rgb("5EE07A"), green2 = rgb("34B84E"), greenEdge = rgb("1F7A33"),
	red = rgb("FF7A6A"), red2 = rgb("E84A3A"), redEdge = rgb("A82E2E"),
}
Presentation.C = C
local FALLBACK_ICON = "rbxassetid://119074861532109"   -- свиток с кнопки «Квесты»

-- ── размеры ──
-- ⚠️ 50, А НЕ 44: на телефоне QuestHudPlacement ужимает трекер до 0.9, и палец
-- должен попадать уже в ужатое (50 × 0.9 = 45).
local WIDTH = 248
-- Высота раскрытой — тоже от телефона: под трекером стоит сетка кнопок, и каждый
-- лишний пиксель здесь отнимается у неё (HudScale.dockBand).
local OPEN = { w = WIDTH, h = 80, icon = 38, iconPos = 7, bar = { 53, 38, 100, 8 }, count = { 157, 32, 40, 20, 13 } }
local PILL = { w = 128, h = 50, icon = 36, iconPos = 7, bar = { 52, 31, 64, 8 }, count = { 52, 9, 64, 20, 15 } }
-- Телефон: одна строка «что сделать · 2/5», полоска идёт по нижнему краю.
local STRIP = { w = 228, h = 34, icon = 24, iconPos = 4, bar = { 0, 30, 228, 4 }, count = { 172, 5, 48, 23, 15 } }
local HOLD = 6
-- Первое задание не прячем: новичок ещё не знает, что пилюля раскрывается.
local ALWAYS_OPEN = { onboarding_logs = true }

-- ── детали ──
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function corner(o, radius)
	return make("UICorner", { CornerRadius = radius and UDim.new(0, radius) or UDim.new(1, 0) }, o)
end
-- ⚠️ Contextual на кнопке с пустым текстом не рисует ничего, поэтому всегда Border.
local function stroke(o, color, width)
	return make("UIStroke", { Color = color, Thickness = width, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function gradient(o, a, b)
	return make("UIGradient", { Rotation = 90, Color = ColorSequence.new(a, b) }, o)
end
local function label(parent, props)
	local o = make("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextColor3 = C.white,
		TextSize = 13, Text = "", TextXAlignment = Enum.TextXAlignment.Left }, parent)
	for k, v in pairs(props) do o[k] = v end
	return o
end
local function tween(o, seconds, props, style, direction)
	local t = TweenService:Create(o, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end
Presentation.make, Presentation.corner, Presentation.stroke = make, corner, stroke
Presentation.gradient, Presentation.label, Presentation.tween = gradient, label, tween

-- Галочка из двух полосок: знака «✓» в Gotham нет, Roblox подставил бы чужой.
local function tick(parent, size, color)
	local box = make("Frame", { Name = "Tick", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), ZIndex = 4 }, parent)
	for _, p in ipairs({ { 0.3, 0.6, 0.42, 45 }, { 0.6, 0.48, 0.74, -48 } }) do
		corner(make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(p[1], p[2]), Rotation = p[4],
			Size = UDim2.new(p[3], 0, 0, math.max(3, size * 0.18)), BackgroundColor3 = color or C.white, BorderSizePixel = 0, ZIndex = 4 }, box))
	end
	return box
end
Presentation.tick = tick

local function cutscene()
	local camera = workspace.CurrentCamera
	return not camera or camera.CameraType == Enum.CameraType.Scriptable
		or workspace:GetAttribute("PoisonCoveCutscenePlaying") or _G.CutsceneScreenGui ~= nil
end

-- Своя картинка дела, находки или человека (QuestGraph.ART). Пустая — ещё не загружена.
function Presentation.art(name)
	local id = name and require(script.Parent.QuestGraph).ART[name]
	return id ~= "" and id or nil
end

-- Иконка задания: своя картинка, иначе модель здания, иначе рисунок каталога.
function Presentation.icon(parent, q, level)
	for _, old in ipairs(parent:GetChildren()) do
		if old.Name == "ModelIcon" or old.Name == "Picture" then old:Destroy() end
	end
	local node = q.id and require(script.Parent.QuestGraph).byId[q.id]
	local own = q.art or Presentation.art(node and node.art)
	if own then
		local tilt = q.tilt or node and node.tilt
		return make("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = tilt or 0,
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(tilt and 1.3 or 0.94, tilt and 1.3 or 0.94), ZIndex = 2,
			ScaleType = Enum.ScaleType.Fit, Image = own }, parent)
	end
	if q.model then
		local ok, shown = pcall(function()
			local template = require(script.Parent.AssetFind).find(q.model)
			local Levels = require(script.Parent.BuildingLevels)
			if template and Levels.KINDS[q.model] then
				-- В шаблоне здания лежат детали ВСЕХ уровней: без apply они слились бы в кашу.
				template = template:Clone()
				Levels.apply(template, level or 0)
			end
			return template and require(script.Parent.ModelIcon).render(parent, template)
		end)
		if ok and shown then
			shown.ZIndex = 2
			return shown
		end
	end
	return make("ImageLabel", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.84, 0.84), ZIndex = 2, ScaleType = Enum.ScaleType.Fit,
		Image = (q.icon and q.icon ~= "") and q.icon or FALLBACK_ICON }, parent)
end

-- Плашки награды «иконка + число» в ряд. Возвращает сами иконки: им потом лететь.
function Presentation.chips(parent, reward, size, color)
	for _, old in ipairs(parent:GetChildren()) do
		if old:IsA("GuiObject") then old:Destroy() end
	end
	if not parent:FindFirstChildOfClass("UIListLayout") then
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 7),
			VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, parent)
	end
	local icons = {}
	for i, part in ipairs(reward and reward.parts or {}) do
		local chip = make("Frame", { Name = part.name, BackgroundTransparency = 1, LayoutOrder = i, ZIndex = 3,
			AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size) }, parent)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 3),
			VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, chip)
		icons[i] = make("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), LayoutOrder = 1,
			Image = part.icon or "", ScaleType = Enum.ScaleType.Fit, ZIndex = 3 }, chip)
		label(chip, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size), LayoutOrder = 2, ZIndex = 3,
			TextSize = math.floor(size * 0.64), TextColor3 = color or C.white, RichText = part.originalCount ~= nil,
			-- Половина награды (вас заметили): было и стало рядом.
			Text = part.originalCount and ("<s>%d</s> %d"):format(part.originalCount, part.count) or tostring(part.count) })
	end
	return icons
end

-- Цель, которую показываем: первая незакрытая. Засчитываются все сразу, поэтому к
-- своей очереди следующая может быть уже полной — тогда перескакиваем дальше.
function Presentation.objective(q)
	local list = q.objectives or {}
	for i, o in ipairs(list) do
		if (tonumber(o.progress) or 0) < (tonumber(o.goal) or 0) then return o, i, #list end
	end
	return list[#list], #list, #list
end

function Presentation.new(player)
	local self = setmetatable({ player = player, serial = 0, queue = {} }, { __index = Presentation })
	self.playerGui = player:WaitForChild("PlayerGui")
	self.screen = make("ScreenGui", { Name = "QuestTrackerGui", ResetOnSpawn = false, IgnoreGuiInset = false,
		DisplayOrder = 80, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, self.playerGui)
	self.root = make("Frame", { Name = "Tracker", BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 0),
		Size = UDim2.fromOffset(WIDTH, OPEN.h) }, self.screen)

	-- Вся карточка — кнопка: касание раскрывает и сворачивает.
	local card = make("TextButton", { Name = "Card", Text = "", AutoButtonColor = false, BackgroundColor3 = C.white,
		BorderSizePixel = 0, ClipsDescendants = true, Size = UDim2.fromOffset(OPEN.w, OPEN.h) }, self.root)
	corner(card, 15)
	stroke(card, C.border, 3)
	gradient(card, C.top, C.bottom)
	self.card = card
	self.scale = make("UIScale", {}, card)
	self.strip = require(script.Parent:WaitForChild("HudScale")).phoneLayout ~= nil
	if self.strip then
		-- Строка тонкая, а палец — нет: ловим касание с запасом сверху и снизу.
		self.tap = make("TextButton", { Name = "Tap", Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
			Position = UDim2.fromOffset(0, -11), Size = UDim2.fromOffset(STRIP.w, 56), ZIndex = 0 }, self.root)
	end

	self.icon = make("Frame", { Name = "Icon", BackgroundColor3 = C.dark, BorderSizePixel = 0, ZIndex = 2 }, card)
	corner(self.icon, 11)
	self.objective = label(card, { Name = "Goal", Position = UDim2.fromOffset(53, 5), Size = UDim2.fromOffset(146, 30),
		TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 2 })
	self.track = make("Frame", { Name = "Track", BackgroundColor3 = C.track, BorderSizePixel = 0, ZIndex = 2 }, card)
	corner(self.track)
	self.fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 3 }, self.track)
	corner(self.fill)
	gradient(self.fill, C.green, C.green2)
	self.counter = label(card, { Name = "Count", ZIndex = 2 })

	-- Нижняя строка: что дадут и на что это пойдёт.
	self.foot = make("Frame", { Name = "Reward", Position = UDim2.fromOffset(6, 50), Size = UDim2.fromOffset(WIDTH - 12, 25),
		BackgroundColor3 = C.dark, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 2 }, card)
	corner(self.foot, 9)
	make("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }, self.foot)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, self.foot)
	self.chipBox = make("Frame", { Name = "Chips", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20), LayoutOrder = 1, ZIndex = 3 }, self.foot)
	self.why = label(self.foot, { Name = "Why", Size = UDim2.new(0, 0, 1, 0), LayoutOrder = 2, ZIndex = 3, TextWrapped = true,
		Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = C.idleText, LineHeight = 0.95 })
	make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, self.why)
	self.timer = label(self.foot, { Name = "Timer", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0),
		LayoutOrder = 3, ZIndex = 3, TextSize = 14, TextColor3 = C.gold, Visible = false })

	-- «?» — подсказки в мире. Видимая кнопка 34, под пальцем 50.
	self.helpWrap = make("TextButton", { Name = "Help", Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
		Position = UDim2.fromOffset(198, 0), Size = UDim2.fromOffset(50, 50), ZIndex = 5 }, card)
	self.help = self.helpWrap
	self.helpFace = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(34, 34), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 5 }, self.helpWrap)
	corner(self.helpFace, 10)
	self.helpEdge = stroke(self.helpFace, C.blockEdge, 2)
	self.helpGradient = gradient(self.helpFace, C.block, C.block)
	self.helpText = label(self.helpFace, { Size = UDim2.fromScale(1, 1), Text = "?", TextSize = 19, ZIndex = 6,
		TextXAlignment = Enum.TextXAlignment.Center })

	-- Цветная вспышка поверх карточки: «Новое задание», «Готово!», «Вас заметили».
	self.flash = make("Frame", { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, BorderSizePixel = 0,
		Visible = false, ZIndex = 10 }, card)
	corner(self.flash, 15)
	self.flashGradient = gradient(self.flash, C.gold, C.gold2)
	self.flashMark = make("Frame", { Position = UDim2.fromOffset(12, 18), Size = UDim2.fromOffset(44, 44), BorderSizePixel = 0, ZIndex = 11 }, self.flash)
	corner(self.flashMark)
	self.flashTitle = label(self.flash, { Position = UDim2.fromOffset(68, 9), Size = UDim2.fromOffset(170, 26), TextScaled = true, ZIndex = 11 })
	make("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 12 }, self.flashTitle)
	self.flashText = label(self.flash, { Position = UDim2.fromOffset(68, 36), Size = UDim2.fromOffset(170, 34), TextSize = 13, ZIndex = 11,
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Font = Enum.Font.GothamBold })
	self.flashChips = make("Frame", { Position = UDim2.fromOffset(68, 37), Size = UDim2.fromOffset(170, 32), BackgroundTransparency = 1,
		ZIndex = 11 }, self.flash)

	self.flyGui = make("ScreenGui", { Name = "QuestRewardFly", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 95 }, self.playerGui)
	self.flyArea = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, self.flyGui)

	card.Activated:Connect(function()
		if not self.busy and self.q and not ALWAYS_OPEN[self.q.id] then self:SetOpen(not self.open) end
	end)
	self.updateLayout = require(script.Parent:WaitForChild("QuestHudPlacement")).bind(self.root, self.playerGui, WIDTH)
	self:SetOpen(true, true)
	return self
end

-- ── свёрнут / раскрыт ──
function Presentation:SetOpen(open, instant)
	self.serial += 1
	local changed = self.open ~= open
	self.open = open
	local strip = self.strip and not open
	local v = open and OPEN or strip and STRIP or PILL
	-- Место под трекером (колонка кнопок, карточка острова) считают по root.
	self.root.Size = UDim2.fromOffset(self.root.Size.X.Offset, v.h)
	local s = instant and 0 or 0.22
	tween(self.card, s, { Size = UDim2.fromOffset(v.w, v.h) }, open and Enum.EasingStyle.Back or nil)
	tween(self.icon, s, { Position = UDim2.fromOffset(v.iconPos, v.iconPos), Size = UDim2.fromOffset(v.icon, v.icon) })
	tween(self.track, s, { Position = UDim2.fromOffset(v.bar[1], v.bar[2]), Size = UDim2.fromOffset(v.bar[3], v.bar[4]) })
	tween(self.counter, s, { Position = UDim2.fromOffset(v.count[1], v.count[2]), Size = UDim2.fromOffset(v.count[3], v.count[4]) })
	self.counter.TextSize = v.count[5]
	self.counter.TextXAlignment = open and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
	self.objective.Visible, self.foot.Visible = open, open
	-- «?» есть только там, где есть подсказка: кнопка, которая молчит, хуже пустоты.
	local help = self.q ~= nil and self.hasHelp ~= nil and self.hasHelp(self.q.id)
	self.helpWrap.Visible = open and help
	self.objective.Size = UDim2.fromOffset(help and 146 or 186, 30)
	if changed then self.updateLayout() end
	if open then
		local serial = self.serial
		task.delay(HOLD, function()
			if self.serial == serial and not self.busy and self.q and not ALWAYS_OPEN[self.q.id] then self:SetOpen(false) end
		end)
	end
end

function Presentation:SetHints(on)
	if self.hints == on then return end
	self.hints = on
	self.helpGradient.Color = ColorSequence.new(on and C.gold or C.block, on and C.gold2 or C.block)
	self.helpEdge.Color = on and C.goldEdge or C.blockEdge
	self.helpText.TextColor3 = on and C.goldText or C.white
end

-- ── вспышка ──
local KINDS = {
	new = { C.gold, C.gold2, C.goldText, C.white, "!" },
	done = { C.green, C.green2, C.white, C.greenEdge },
	bad = { C.red, C.red2, C.white, C.redEdge, "!" },
}
function Presentation:Flash(kind, title, text, reward)
	local k = KINDS[kind]
	self.flashGradient.Color = ColorSequence.new(k[1], k[2])
	self.flashTitle.Text, self.flashTitle.TextColor3 = title, k[3]
	self.flashText.Text, self.flashText.TextColor3 = reward and "" or text or "", k[3]
	self.flashMark.BackgroundColor3 = k[4]
	self.flashMark:ClearAllChildren()
	corner(self.flashMark)
	if k[5] then
		label(self.flashMark, { Size = UDim2.fromScale(1, 1), Text = k[5], TextSize = 28, ZIndex = 12,
			TextColor3 = kind == "new" and C.gold2 or C.white, TextXAlignment = Enum.TextXAlignment.Center })
	else
		tick(self.flashMark, 28).ZIndex = 12
	end
	local icons = Presentation.chips(self.flashChips, reward, 30, k[3])
	for _, o in ipairs(self.flashChips:GetDescendants()) do
		if o:IsA("GuiObject") then o.ZIndex = 12 end
	end
	self.flash.Position = UDim2.fromScale(-1, 0)
	self.flash.Visible = true
	tween(self.flash, 0.22, { Position = UDim2.fromScale(0, 0) })
	local pop = make("UIScale", { Scale = 0.4 }, self.flashMark)
	tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	return icons
end
function Presentation:EndFlash()
	local t = tween(self.flash, 0.2, { Position = UDim2.fromScale(1, 0) }, nil, Enum.EasingDirection.In)
	t.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then self.flash.Visible = false end
	end)
end

-- ── полёт награды ──
local TARGETS = { Coins = { "ShopButtonGui", "ShopButton" }, default = { "BackpackButton", "OpenInventory" } }
function Presentation:Fly(icon, name, delaySeconds)
	local origin = self.flyArea.AbsolutePosition
	local size = icon.AbsoluteSize.X
	local from = icon.AbsolutePosition + icon.AbsoluteSize / 2 - origin
	local where = TARGETS[name] or TARGETS.default
	local gui = self.playerGui:FindFirstChild(where[1])
	local button = gui and gui.Enabled and gui:FindFirstChild(where[2], true)
	local visible = button and button.Visible and button.AbsoluteSize.X > 0
	-- Кнопки нет на экране (меню, сцена) — награда просто всплывает и тает.
	local to = visible and button.AbsolutePosition + button.AbsoluteSize / 2 - origin or from + Vector2.new(0, -40)
	-- Дуга вправо от прямой. От расстояния: на телефоне кнопка рядом, и дуга в
	-- постоянные 70 px рисовала бы петлю.
	local bend = (from + to) / 2 + Vector2.new(0.55, -0.25) * (to - from).Magnitude
	local ghost = make("ImageLabel", { BackgroundTransparency = 1, Image = icon.Image, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(from.X, from.Y), Size = UDim2.fromOffset(size, size), ScaleType = Enum.ScaleType.Fit }, self.flyArea)
	icon.ImageTransparency = 1
	local started = os.clock() + delaySeconds
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / 0.6, 0, 1)
		local e = t * t * (3 - 2 * t)
		local p = from:Lerp(bend, e):Lerp(bend:Lerp(to, e), e)
		local k = size * (1 + 0.5 * math.sin(math.pi * t)) * (visible and 1 - 0.3 * t or 1)
		ghost.Position, ghost.Size = UDim2.fromOffset(p.X, p.Y), UDim2.fromOffset(k, k)
		if not visible then ghost.ImageTransparency = t end
		if t < 1 then return end
		connection:Disconnect()
		ghost:Destroy()
		require(script.Parent.QuestSounds).play("Quest_RewardPop", 0.08)
	end)
end

-- ── содержимое ──
function Presentation:Paint(q)
	local o, step = Presentation.objective(q)
	local progress, goal = tonumber(o and o.progress) or 0, tonumber(o and o.goal) or 0
	self.objective.Text = o and (o.label or o.eventType) or q.title or q.id
	self.counter.Text = ("%d/%d"):format(progress, goal)
	tween(self.fill, 0.35, { Size = UDim2.fromScale(goal > 0 and math.clamp(progress / goal, 0, 1) or 0, 1) })
	Presentation.chips(self.chipBox, q.reward, 20)
	self.why.Text = q.reward and q.reward.why or ""
	if self.iconFor ~= q.id then
		self.iconFor = q.id
		Presentation.icon(self.icon, q)
	end
	return step
end

--[[ Показать задание q (nil — заданий нет). Пока идёт праздник прошлого, новое
     ждёт: иначе «Готово!» обрывалось бы следующим снимком через долю секунды. ]]
function Presentation:Render(q)
	if self.busy then
		self.waiting = { q }
		return
	end
	local before, beforeStep, beforeCount = self.q, self.step, self.counter.Text
	self.q = q
	self.screen.Enabled = q ~= nil and not self.muted
	if not q then return end
	self.step = self:Paint(q)
	if not before or before.id ~= q.id then
		self:SetOpen(true, not before)
		-- Первая отрисовка после входа — не новость, вспышку не показываем.
		local entered = not self.greeted
		self.greeted = self.greeted or {}
		if not entered and not self.greeted[q.id] then
			self:Announce("new", "Новое задание", q.title, 1.3)
		end
		self.greeted[q.id] = true
	elseif self.step ~= beforeStep then
		self:SetOpen(true)
	elseif not self.open and self.counter.Text ~= beforeCount then
		-- Обычный прогресс карточку не раскрывает: пилюля лишь подпрыгивает.
		self.scale.Scale = 1.08
		tween(self.scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end

-- Короткая вспышка без награды. Праздник главнее: во время него молчим.
function Presentation:Announce(kind, title, text, seconds)
	if self.busy or self.muted then return end
	self:SetOpen(true)
	self:Flash(kind, title, text)
	self.flashSerial = (self.flashSerial or 0) + 1
	local serial = self.flashSerial
	if kind == "new" then require(script.Parent.QuestSounds).play("Quest_New", 1) end
	task.delay(seconds, function()
		if self.flashSerial == serial and not self.busy then self:EndFlash() end
	end)
end

function Presentation:Failure(reason)
	require(script.Parent:WaitForChild("QuestSounds")).play("Quest_Detected", 1)
	self:Announce("bad", reason or "Вас заметили", "Награда уменьшена вдвое", 2.6)
end

--[[ Награда выдана. reward = { quest, title, parts, why } — то, что сервер УЖЕ
     положил игроку, поэтому обрыв анимации ничего не отнимает. ]]
function Presentation:Complete(reward)
	table.insert(self.queue, reward)
	if self.busy then return end
	self.busy = true
	task.spawn(function()
		local deadline = os.clock() + 30
		while (cutscene() or self.muted) and os.clock() < deadline do task.wait(0.1) end
		self.playerGui:SetAttribute("RewardRevealBusy", true)   -- ночной итог подождёт
		while #self.queue > 0 do
			-- Ошибка в одной анимации не должна навсегда запереть трекер в busy.
			local ok, err = pcall(self.Celebrate, self, table.remove(self.queue, 1))
			if not ok then warn("[QuestPresentation]", err) end
		end
		self.playerGui:SetAttribute("RewardRevealBusy", false)
		self.busy = false
		self.flash.Visible = false
		local waiting = self.waiting or { self.q }
		self.waiting = nil
		self:Render(waiting[1])
	end)
end

function Presentation:Celebrate(reward)
	local Sounds = require(script.Parent.QuestSounds)
	self.flashSerial = (self.flashSerial or 0) + 1
	self.flash.Visible = false
	self:SetOpen(true, not self.screen.Enabled)
	self.screen.Enabled = true
	if self.q and self.q.id == reward.quest then
		local last = self.q.objectives and self.q.objectives[#self.q.objectives]
		if last then self.counter.Text = ("%d/%d"):format(last.goal, last.goal) end
		tween(self.fill, 0.3, { Size = UDim2.fromScale(1, 1) })
		task.wait(0.4)
	end
	Sounds.play("Quest_Complete")
	local icons = self:Flash("done", reward.title or "Готово!", nil, reward)
	self.scale.Scale = 1.06
	tween(self.scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	task.wait(1.1)
	for i, icon in ipairs(icons) do self:Fly(icon, reward.parts[i].name, (i - 1) * 0.12) end
	task.wait(0.75 + 0.12 * #icons)
	local found = reward.found
	if found then
		-- Находка — отдельная золотая вспышка: её ждали, пока делали задание.
		local part = { name = found.name, label = found.label, count = found.count, icon = Presentation.art(found.art) or found.icon }
		Sounds.play("Quest_New", 1)
		icons = self:Flash("new", "Находка!", nil, { parts = { part } })
		task.wait(1.4)
		if icons[1] then self:Fly(icons[1], found.name, 0) end
		task.wait(0.8)
	end
	self:EndFlash()
	task.wait(0.22)
end

return Presentation
