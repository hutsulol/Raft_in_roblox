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
	map = { { 12, 9.5, 14, 14, 7 }, { 12, 14.45, 7, 7, .8, 45 }, { 12, 9.5, 5.4, 5.4, 2.7, cut = true } },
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
	coin = { { 12, 12, 20, 20, 10 }, { 12, 12, 15, 15, 7.5, cut = true }, { 12, 12, 12, 12, 6 }, { 12, 12, 2.4, 6.5, 1, cut = true } },
}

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
		part.Position = UDim2.fromOffset(s[1] * k, s[2] * k)
		-- обводка ложится наружу, поэтому рамку уменьшаем на её толщину
		part.Size = UDim2.fromOffset((s[3] - t * 2) * k, (s[4] - t * 2) * k)
		part.Rotation = s[6] or 0
		part.ZIndex = i
		part.BackgroundColor3 = s.cut and (cut or Glyph.DISC) or color or Color3.new(1, 1, 1)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, math.max(0, (s[5] or 0) - t) * k)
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
		_, rim = Glyph.disc(target, spec[1], side)
	end
	-- Карта сама меняет картинку, когда открывается; закрытая — с тусклым кругом.
	local function clear()
		if target.Image ~= "" then target.Image = "" end
		local closed = target.ImageTransparency > 0
		if rim then rim.Transparency = if closed then .6 else 0 end
		if mark then
			for _, part in ipairs(mark:GetChildren()) do
				if part.BackgroundTransparency < 1 and part.BackgroundColor3 ~= Glyph.DISC then
					part.BackgroundColor3 = if closed then Color3.fromRGB(110, 113, 118) else Glyph.LINE
				end
			end
		end
	end
	target:GetPropertyChangedSignal("Image"):Connect(clear)
	target:GetPropertyChangedSignal("ImageTransparency"):Connect(clear)
	clear()
end

return Glyph
