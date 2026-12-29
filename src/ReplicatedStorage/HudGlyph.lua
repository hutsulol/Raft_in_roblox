--[[ БЕЛЫЕ ЗНАЧКИ В КРУГЕ (владелец, 2026-12-28): кнопки меню — не картинки, а
     простой белый знак в белом круге, компактно. Рисуем из рамок: ничего не
     надо загружать, и знак чёткий на любом экране. Сетка 24×24:
     { центр x, центр y, ширина, высота, скругление, поворот, line = обводка,
       cut = прорезь цветом круга, arc = обводка с разрывом } ]]
local Glyph = {}

Glyph.DISC = Color3.fromRGB(18, 18, 21)
Glyph.DISC_ALPHA = 0.2
-- общая панель телефона
Glyph.BAR_ALPHA = 0.18
Glyph.LINE = Color3.fromRGB(225, 228, 232)

Glyph.shapes = {
	quest = { { 12, 12, 15, 19, 2.5, line = 2 }, { 12, 7.5, 7, 1.8, .9 }, { 12, 12, 7, 1.8, .9 }, { 10.5, 16.5, 4, 1.8, .9 } },
	shop = { { 12, 8, 8, 9, 4, line = 2 }, { 12, 14.5, 17, 13, 3 }, { 9, 11.6, 1.8, 1.8, .9, cut = true }, { 15, 11.6, 1.8, 1.8, .9, cut = true } },
	map = {},
	gear = { { 12, 12, 20, 4.6, 1.2 }, { 12, 12, 20, 4.6, 1.2, 45 }, { 12, 12, 20, 4.6, 1.2, 90 }, { 12, 12, 20, 4.6, 1.2, 135 },
		{ 12, 12, 14.5, 14.5, 7.25 }, { 12, 12, 6, 6, 3, cut = true } },
	team = { { 5, 9.5, 5, 5, 2.5 }, { 19, 9.5, 5, 5, 2.5 }, { 5, 16, 7, 6, 2.5 }, { 19, 16, 7, 6, 2.5 },
		{ 12, 16.8, 13.4, 9.4, 4.2, cut = true }, { 12, 7.5, 7, 7, 3.5 }, { 12, 16.8, 11, 7.4, 3.2 } },
	bag = { { 12, 5.5, 7, 7, 3, line = 2 }, { 12, 13.5, 15, 16, 4.5 }, { 12, 11.4, 9, 1.8, .9, cut = true }, { 12, 16.8, 9, 5, 1.6, cut = true }, { 12, 17.4, 5.4, 2.2, .8 } },
	fire = { { 7, 7.2, 4, 7, 2 }, { 7, 13.5, 4, 9, .8 }, { 12, 7.2, 4, 7, 2 }, { 12, 13.5, 4, 9, .8 }, { 17, 7.2, 4, 7, 2 }, { 17, 13.5, 4, 9, .8 },
		{ 12, 19.6, 14, 1.8, .6 } },
	aim = { { 12, 12, 15, 15, 7.5, line = 2 }, { 12, 4, 2, 6, .8 }, { 12, 20, 2, 6, .8 }, { 4, 12, 6, 2, .8 }, { 20, 12, 6, 2, .8 }, { 12, 12, 2.8, 2.8, 1.4 } },
	reload = { { 12, 12, 17, 17, 8.5, line = 2.4, arc = true }, { 13.9, 2.9, 6.6, 2.4, .8, 45 }, { 13.9, 6.5, 6.6, 2.4, .8, -45 } },
	sun = { { 12, 12, 20, 2.2, 1 }, { 12, 12, 20, 2.2, 1, 45 }, { 12, 12, 20, 2.2, 1, 90 }, { 12, 12, 20, 2.2, 1, 135 },
		{ 12, 12, 14, 14, 7, cut = true }, { 12, 12, 11, 11, 5.5 } },
	moon = { { 11, 12, 17, 17, 8.5 }, { 16, 9, 14, 14, 7, cut = true } },
	menu = { { 12, 6.5, 16, 2.6, 1.3 }, { 12, 12, 16, 2.6, 1.3 }, { 12, 17.5, 16, 2.6, 1.3 } },
	raft = { { 12, 16.6, 21, 3.4, 1.7 }, { 12, 20.8, 17, 3.2, 1.6 }, { 9, 8.4, 2, 14, .6 }, { 14.6, 7.6, 8, 9, 1.4 } },
	exit = { { 12, 12, 19, 3.2, 1.6, 45 }, { 12, 12, 19, 3.2, 1.6, -45 } },
	coin = { { 12, 12, 20, 20, 10 }, { 12, 12, 15, 15, 7.5, cut = true }, { 12, 12, 12, 12, 6 }, { 12, 12, 2.4, 6.5, 1, cut = true } },
}

-- Развёрнутая карта: три сложенных створки. Косой край собран из узких полос,
-- поверх — пунктир пути и крест.
for panel = 0, 2 do
	for i = 0, 5 do
		local slope = (i - 2.5) * .55 * (panel == 1 and -1 or 1)
		table.insert(Glyph.shapes.map, { 3.2 + panel * 6.7 + i * 1.02, 12 + slope, 1.3, 15, 0 })
	end
end
for _, s in ipairs({ { 5, 15.6, 2.6, 1.5, .5, -20 }, { 9.3, 13.6, 2.6, 1.5, .5, -20 }, { 13.4, 13.8, 2.6, 1.5, .5, 25 },
	{ 18.7, 9.6, 5, 1.5, .4, 45 }, { 18.7, 9.6, 5, 1.5, .4, -45 } }) do
	s.cut = true
	table.insert(Glyph.shapes.map, s)
end

-- Знак в родителе: size — сторона сетки 24×24 в единицах родителя.
function Glyph.draw(parent, name, size, color, cut)
	local k = size / 24
	local box = Instance.new("Frame")
	box.Name = "Mark"
	box.BackgroundTransparency = 1
	box.AnchorPoint = Vector2.new(.5, .5)
	box.Position = UDim2.fromScale(.5, .5)
	box.Size = UDim2.fromOffset(size, size)
	for i, s in ipairs(Glyph.shapes[name]) do
		local t = s.line or 0
		local part = Instance.new("Frame")
		part.BorderSizePixel = 0
		part.AnchorPoint = Vector2.new(.5, .5)
		-- доли, а не пиксели: целые пиксели съедали бы форму мелкого знака
		part.Position = UDim2.fromScale(s[1] / 24, s[2] / 24)
		-- обводка ложится наружу, поэтому рамку уменьшаем на её толщину
		local w, h = s[3] - t * 2, s[4] - t * 2
		part.Size = UDim2.fromScale(w / 24, h / 24)
		part.Name = "P" .. i
		part.Rotation = s[6] or 0
		part.ZIndex = i
		part.BackgroundColor3 = s.cut and (cut or Glyph.DISC) or color or Color3.new(1, 1, 1)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(math.max(0, (s[5] or 0) - t) / math.min(w, h), 0)
		corner.Parent = part
		if t > 0 then
			part.BackgroundTransparency = 1
			local stroke = Instance.new("UIStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Thickness = t * k
			stroke.Color = color or Color3.new(1, 1, 1)
			stroke.Parent = part
			if s.arc then
				-- гаснет верхний правый угол: там стоит стрелка
				local gap = Instance.new("UIGradient")
				gap.Rotation = -45
				gap.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(.7, 0),
					NumberSequenceKeypoint.new(.71, 1), NumberSequenceKeypoint.new(1, 1) })
				gap.Parent = stroke
			end
		end
		part.Parent = box
	end
	box.Parent = parent
	return box
end

-- Круг со знаком на всю кнопку; side — сторона кнопки в её единицах.
function Glyph.disc(parent, name, side, share)
	local d = side * (share or .82)
	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.AnchorPoint = Vector2.new(.5, .5)
	disc.Position = UDim2.fromScale(.5, .5)
	disc.Size = UDim2.fromOffset(d, d)
	disc.BackgroundColor3 = Glyph.DISC
	disc.BackgroundTransparency = Glyph.DISC_ALPHA
	disc.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = disc
	local rim = Instance.new("UIStroke")
	rim.Name = "Rim"
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Thickness = side * .045
	rim.Color = Color3.new(1, 1, 1)
	rim.Parent = disc
	Glyph.draw(disc, name, d * .6)
	disc.Parent = parent
	return disc, rim
end

-- Кнопки верхнего меню: слой → знак и объект, на котором лежала картинка.
Glyph.menu = {
	QuestEntryGui = { "quest" }, ShopButtonGui = { "shop" }, MapButtonGui = { "map" },
	SettingsButton = { "gear", "OpenSettings" }, SurvivorsButtonGui = { "team", "Icon" }, BackpackButton = { "bag", "OpenInventory" },
}

-- Тонкая линия: разделитель или нижний край панели.
function Glyph.line(parent, pos, size, alpha)
	local line = Instance.new("Frame")
	line.Name = "Line"
	line.BorderSizePixel = 0
	line.BackgroundColor3, line.BackgroundTransparency = Glyph.LINE, alpha
	line.Position, line.Size = pos, size
	line.Parent = parent
	return line
end

--[[ «ЗАГЛЯНИ СЮДА» (владелец, 2026-12-28): значок желтеет, рядом выскакивает
     жёлтый «!», и раз в пару секунд оба подпрыгивают. Гаснет, когда кнопку
     открыли. Скрипт кнопки только говорит setAlert(слой, да/нет) — можно и до
     того, как значок нарисован. ]]
Glyph.ALERT = Color3.fromRGB(255, 209, 64)
Glyph.PERIOD = 2.4
local buttons, alerts, since = {}, {}, {}

-- Прыжок: поворот в градусах и масштаб в момент t от начала круга.
function Glyph.wave(t)
	t %= Glyph.PERIOD
	if t >= .7 then return 0, 1 end
	local p = t / .7
	return math.sin(p * math.pi * 4) * 14 * (1 - p), 1 + .2 * math.sin(p * math.pi)
end

local function paint(b)
	local color = if alerts[b.name] then Glyph.ALERT elseif b.closed then Color3.fromRGB(110, 113, 118) else b.color
	for i, part in ipairs(b.parts) do
		if not Glyph.shapes[b.shape][i].cut then
			part.BackgroundColor3 = color
			local stroke = part:FindFirstChildOfClass("UIStroke")
			if stroke then stroke.Color = color end
		end
	end
	b.badge.Visible = alerts[b.name] == true
end

local beat
local function run()
	if beat or not next(alerts) then return end
	beat = game:GetService("RunService").Heartbeat:Connect(function()
		local now, any = os.clock(), false
		for name in alerts do
			local b = buttons[name]
			if not b or not b.mark.Parent then continue end
			any = true
			-- «выскочил» первые 0.25 с, потом общий круг; кнопки прыгают не хором
			local age = now - since[name]
			local turn, size = Glyph.wave(age + b.order * .3)
			b.mark.Rotation, b.scale.Scale = turn, size
			b.badgeScale.Scale = if age < .25 then 1.35 * math.sin(age / .25 * 2.3) else size
		end
		if not any and not next(alerts) then beat:Disconnect() beat = nil end
	end)
end

function Glyph.alerting(guiName) return alerts[guiName] == true end

function Glyph.setAlert(guiName, on)
	on = on == true
	if (alerts[guiName] == true) == on then return end
	alerts[guiName] = on or nil
	local b = buttons[guiName]
	if on then
		since[guiName] = os.clock()
		run()
	elseif b then
		b.mark.Rotation, b.scale.Scale = 0, 1
	end
	if b then paint(b) end
end

local order = 0
local function register(guiName, target, mark, shape, side, color)
	order += 1
	local parts = {}
	for i = 1, #Glyph.shapes[shape] do parts[i] = mark:FindFirstChild("P" .. i) end
	local scale = Instance.new("UIScale")
	scale.Parent = mark
	-- жёлтый кружок с тёмным «!» у верхнего правого края знака
	local badge = Instance.new("Frame")
	badge.Name, badge.BorderSizePixel, badge.ZIndex = "Alert", 0, 6
	badge.AnchorPoint, badge.Position = Vector2.new(.5, .5), UDim2.fromScale(.8, .22)
	badge.Size = UDim2.fromOffset(side * .34, side * .34)
	badge.BackgroundColor3 = Glyph.ALERT
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(.5, 0)
	corner.Parent = badge
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode, rim.Color, rim.Thickness = Enum.ApplyStrokeMode.Border, Glyph.DISC, side * .035
	rim.Parent = badge
	for _, r in ipairs({ { .4, .16, .4 }, { .76, .16, .16 } }) do
		local bit = Instance.new("Frame")
		bit.BorderSizePixel, bit.BackgroundColor3, bit.ZIndex = 0, Glyph.DISC, 7
		bit.AnchorPoint, bit.Position = Vector2.new(.5, .5), UDim2.fromScale(.5, r[1])
		bit.Size = UDim2.fromScale(r[2], r[3])
		bit.Parent = badge
	end
	local badgeScale = Instance.new("UIScale")
	badgeScale.Parent = badge
	badge.Parent = target
	local b = { name = guiName, order = order, shape = shape, mark = mark, scale = scale, parts = parts,
		badge = badge, badgeScale = badgeScale, color = color, closed = false }
	buttons[guiName] = b
	paint(b)
	-- Нажатие: знак проседает и возвращается.
	local function press(size, seconds)
		if alerts[guiName] then return end
		game:GetService("TweenService"):Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = size }):Play()
	end
	target.InputBegan:Connect(function(k)
		if k.UserInputType == Enum.UserInputType.Touch or k.UserInputType == Enum.UserInputType.MouseButton1 then press(.78, .08) end
	end)
	target.InputEnded:Connect(function(k)
		if k.UserInputType == Enum.UserInputType.Touch or k.UserInputType == Enum.UserInputType.MouseButton1 then press(1, .28) end
	end)
	run()
	return b
end

-- plain — телефон: значок без круга, круги заменяет общая панель.
function Glyph.dress(guiName, root, plain)
	local spec = Glyph.menu[guiName]
	local target = spec and (if spec[2] then root:FindFirstChild(spec[2]) else root)
	if not target or target:GetAttribute("Glyph") then return end
	target:SetAttribute("Glyph", spec[1])
	local side = if target.Size.X.Offset > 0 then target.Size.X.Offset else root.Size.X.Offset
	local rim, mark
	if plain then
		mark = Glyph.draw(target, spec[1], side * .56, Glyph.LINE)
	else
		local disc
		disc, rim = Glyph.disc(target, spec[1], side)
		mark = disc:FindFirstChild("Mark")
	end
	local b = register(guiName, target, mark, spec[1], side, if plain then Glyph.LINE else Color3.new(1, 1, 1))
	-- Карта сама меняет картинку, когда открывается; закрытая — с тусклым кругом.
	local function clear()
		if target.Image ~= "" then target.Image = "" end
		local closed = target.ImageTransparency > 0
		if rim then rim.Transparency = if closed then .6 else 0 end
		if plain and b.closed ~= closed then
			b.closed = closed
			paint(b)
		end
	end
	target:GetPropertyChangedSignal("Image"):Connect(clear)
	target:GetPropertyChangedSignal("ImageTransparency"):Connect(clear)
	clear()
end

return Glyph
