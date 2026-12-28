local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Gui = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Actions = game:GetService("ContextActionService")
local Market = game:GetService("MarketplaceService")
local player = game:GetService("Players").LocalPlayer
local Config = require(RS:WaitForChild("StarterPackConfig"))
local Rules = require(RS:WaitForChild("StarterPackRules"))
local UI = {}

local hex, offset, scale = Color3.fromHex, UDim2.fromOffset, UDim2.fromScale
local ink, cream = hex("22182a"), hex("fff1b7")
local RAYS, GLOW = "rbxassetid://140041847826482", "rbxassetid://93380967136677"   -- те же, что в LobbyMenuTheme
local items = {
	{"Backpack", "Рюкзак", "Открывает инвентарь", "3fa7e8"},
	{Config.Weapon, "ППШ", "71 патрон в диске", "f2b524"},
	{Config.Building, "Большая магма-пушка", "Эпическая пушка на плот", "e86bc7"},
}

local function make(class, parent, name, z)
	local o = Instance.new(class)
	o.Name = name
	o.BackgroundTransparency, o.BorderSizePixel = 1, 0
	o.Size, o.ZIndex = scale(1, 1), z or 1
	o.Parent = parent
	return o
end

local function rect(o, x, y, w, h)
	o.Position, o.Size = offset(x, y), offset(w, h)
end

local function skin(o, color, edge, thickness, radius)
	o.BackgroundColor3, o.BackgroundTransparency = color, 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = o
	if edge then
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness, stroke.Color, stroke.Parent = thickness or 2, edge, o
		return stroke
	end
end

local function gradient(o, a, b)
	o.BackgroundColor3 = Color3.new(1, 1, 1)
	local g = Instance.new("UIGradient")
	g.Color, g.Rotation, g.Parent = ColorSequence.new(a, b), 90, o
	return g
end

local function button(parent, name, z)
	local b = make("TextButton", parent, name, z)
	b.Text, b.AutoButtonColor, b.Selectable = "", false, true
	return b
end

local function label(parent, text, font, color, size, z)
	local l = make("TextLabel", parent, "Label", z or 5)
	l.FontFace, l.Text, l.TextColor3, l.TextScaled = font, text, color, true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize, cap.Parent = size, l
	return l
end

-- \u{E002} в шрифтах Roblox рисуется значком робукса
local function displayPrice(l, value)
	local amount = value:match("^(%d+) Robux")
	l.Text = amount and ("\u{E002} " .. amount) or value
end

-- Детали окон лобби: тёмная панель с яркой рамкой, плитка с лучами, зелёная
-- кнопка с белой обводкой, наклонный заголовок. Цвета берём из темы плейса.
local function surface(o, t)
	skin(o, t.panelTop, t.rim or t.cardEdge, 3, 3)
	gradient(o, t.panelTop, t.panelBottom)
end

local function heading(parent, text, t, size, color, z)
	local l = label(parent, text, t.headingFont, color or t.title or t.white, size, z)
	local line = Instance.new("UIStroke")
	line.Thickness, line.Color, line.Parent = 2, t.titleInk or t.night, l
	return l
end

local function tile(parent, name, accent, t, z)
	local o = make("Frame", parent, name, z)
	o.ClipsDescendants = true
	skin(o, accent:Lerp(t.panelBottom, .45), accent, 2, 3)
	local rays = make("ImageLabel", o, "Rays")
	rays.Image, rays.ImageColor3, rays.ImageTransparency = RAYS, accent, .45
	rays.ScaleType = Enum.ScaleType.Crop
	-- крупнее плитки: при вращении не видно углов картинки
	rays.AnchorPoint, rays.Position, rays.Size = Vector2.new(.5,.5), scale(.5,.5), scale(1.7,1.7)
	return o, rays
end

local function green(o, t)
	local line = skin(o, t.white, t.white, 3, 3)
	local fill = gradient(o, t.white, t.white)
	fill.Color = t.action
	return fill, line
end

local HERO_CELL = 256   -- кадр бойца на листе 4×4
-- До загрузки иллюстраций силуэты собираются из цветных деталей.
local function art(parent, key, z)
	local root = make("Frame", parent, key, z)
	local shapes = make("Frame", root, "Silhouette")
	local function part(x, y, w, h, color, angle, round)
		local f = make("Frame", shapes, "Part")
		f.Position, f.Size, f.Rotation = scale(x, y), scale(w, h), angle or 0
		skin(f, hex(color), ink, 1.5, round or 3)
		return f
	end
	if key == "Backpack" then
		part(.32,.04,.36,.25,"efad4a",0,9)
		part(.09,.31,.82,.55,"8a4236",0,8)
		part(.17,.14,.66,.79,"219690",0,10)
		part(.15,.16,.70,.32,"55dfbf",0,8)
		part(.24,.56,.52,.29,"a85632",0,5)
		part(.43,.36,.14,.24,"ffcd4a")
	elseif key == Config.Weapon or key == "Hero" then
		shapes.Rotation = -25
		part(.03,.44,.49,.18,"af552b",-10)
		part(.33,.31,.61,.16,"526982")
		part(.48,.39,.33,.33,"2c3a52",0,60)
		part(.56,.47,.17,.17,"9eb7c3",0,60)
		part(.88,.28,.09,.22,"f5ba56")
		for i = 0, 3 do part(.57 + i*.073,.34,.03,.075,"19233a") end
	else
		part(.12,.72,.76,.19,"9347af",0,6)
		part(.24,.51,.5,.28,"e58232")
		part(.12,.29,.76,.34,"513956",-24,9)
		part(.56,.21,.11,.34,"ff7a21",-24)
		part(.72,.1,.2,.43,"ffb832",-24,6)
		part(.78,.16,.13,.28,"b03323",-24,6)
		part(.18,.52,.32,.32,"ffbe42",0,60)
		part(.26,.60,.16,.16,"7d3a33",0,60)
	end
	local id = Config.Images[key]
	if id and id > 0 then
		local img = make("ImageLabel", root, "Art", 2)
		img.ScaleType = Enum.ScaleType.Fit
		img:GetPropertyChangedSignal("IsLoaded"):Connect(function() shapes.Visible = not img.IsLoaded end)
		if key == "Hero" then img.ImageRectSize = Vector2.new(HERO_CELL, HERO_CELL) end
		img.Image = "rbxassetid://" .. id
		shapes.Visible = not img.IsLoaded
	end
	return root
end

-- Треугольник без картинки: две половины-прямоугольника, у каждой градиент
-- обрезает угол по диагонали. Наклон градиента считаем под форму половины.
local function triangle(parent, name, z)
	local root = make("Frame", parent, name, z)
	root.AnchorPoint = Vector2.new(.5,.5)
	local fills = {}
	for side = 0, 1 do
		local half = make("Frame", root, side == 0 and "Left" or "Right", z)
		half.BackgroundColor3, half.BackgroundTransparency = Color3.new(1,1,1), 0
		half.Size, half.Position = scale(.5,1), scale(side*.5,0)
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0,1), NumberSequenceKeypoint.new(.488,1),
			NumberSequenceKeypoint.new(.5,0), NumberSequenceKeypoint.new(1,0),
		})
		g.Parent = half
		fills[side+1] = g
	end
	local function turn()
		local size = root.AbsoluteSize
		local angle = math.deg(math.atan2(size.X/2, size.Y))
		fills[1].Rotation, fills[2].Rotation = angle, 180-angle
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(turn)
	turn()
	return root, function(edge, core)
		local c = ColorSequence.new({ColorSequenceKeypoint.new(0,edge), ColorSequenceKeypoint.new(.5,edge), ColorSequenceKeypoint.new(1,core)})
		fills[1].Color, fills[2].Color = c, c
	end
end

local SHORT = {"РЮКЗАК", "ПП", "ПУШКА"}
-- ПП на баннере держит боец: кадры листа переключает paint
local PICTURE = {"Backpack", "Hero", Config.Building}
local BIT = {shell = {"f0b64a", .42, false}, tracer = {"fff2a8", .14, true}}   -- цвет, вытянутость, круглая ли

local function banner(root, t)
	local dock = make("Frame", root, "Offer")
	local b = button(dock, "Pack", 2)
	local stage = make("Frame", b, "Stage", 2)
	stage.Size, stage.SizeConstraint = scale(1,1), Enum.SizeConstraint.RelativeXX
	local glow = make("ImageLabel", stage, "Glow")
	glow.Image, glow.ScaleType = GLOW, Enum.ScaleType.Slice
	glow.SliceCenter, glow.SliceScale = Rect.new(255,255,257,257), 60/255
	glow.AnchorPoint, glow.Position, glow.Size = Vector2.new(.5,.5), scale(.5,.45), scale(.95,.85)
	local rim, paintRim = triangle(stage, "Rim", 3)
	local body, paintBody = triangle(stage, "Body", 4)
	-- центр масс треугольника ниже середины, поэтому внутренний чуть опущен
	rim.Position, body.Position = scale(.5,.38), scale(.5,.391)
	rim.Size, body.Size = scale(.94,.76), scale(.86,.695)

	local nodes, flashes = {}, {}
	for i, item in items do
		local node = make("Frame", stage, item[1], 5)
		node.AnchorPoint = Vector2.new(.5,.5)
		art(node, PICTURE[i], 5)
		if PICTURE[i] == "Hero" then
			local f = make("Frame", node, "Flash", 7)
			f.AnchorPoint = Vector2.new(.5,.5)
			for ray = 0, 3 do
				local r = make("Frame", f, "Ray", 7)
				r.AnchorPoint, r.Position, r.Size, r.Rotation = Vector2.new(.5,.5), scale(.5,.5), scale(ray%2 == 0 and 1.25 or .8,.1), ray*45
				skin(r, hex("ffb52e"), nil, nil, 60)
			end
			local c = make("Frame", f, "Core", 8)
			c.AnchorPoint, c.Position, c.Size = Vector2.new(.5,.5), scale(.5,.5), scale(.34,.34)
			skin(c, hex("fff6c2"), nil, nil, 100)
			flashes[i] = f
		end
		nodes[i] = node
	end
	-- гильзы и трассеры берём из готового набора, новых не создаём
	local pool = {}
	for i = 1, 10 do
		local p = make("Frame", stage, "Bit", 6)
		p.AnchorPoint, p.Visible = Vector2.new(.5,.5), false
		p.BackgroundTransparency = 0
		local corner = Instance.new("UICorner")
		corner.Parent = p
		pool[i] = {p, corner}
	end

	local name = heading(b, "", t, 34, t.white, 9)
	name.AnchorPoint, name.Position, name.Size = Vector2.new(.5,.5), scale(.5,.735), scale(.96,.14)
	name:FindFirstChildOfClass("UIStroke").Thickness = 3
	local note = heading(b, "в стартовом паке", t, 17, cream, 9)
	note.Size, note.Position = scale(.9,.07), scale(.05,.8)
	local grow = Instance.new("UIScale")
	grow.Parent = name
	local plate = make("Frame", b, "Price", 9)
	plate.Size, plate.Position = scale(.66,.125), scale(.17,.875)
	green(plate, t)
	local price = heading(plate, "", t, 26, t.white, 10)
	price.Size, price.Position = scale(.94,.9), scale(.03,.05)
	price:FindFirstChildOfClass("UIStroke").Color = t.actionInk or t.night

	local shown
	local function paint(time, still)
		local s = Rules.scene(still and .45 or time)
		if shown ~= s.item then
			shown = s.item
			for i, node in nodes do node.Visible = i == shown end
			name.Text = SHORT[shown]
			local accent = hex(items[shown][4])
			paintRim(t.white, accent:Lerp(t.white, .55))
			paintBody(accent:Lerp(t.white, .25), accent:Lerp(t.night, .5))
			glow.ImageColor3 = accent
		end
		local pulse = still and 0 or math.sin(time * 2.4)
		glow.ImageTransparency = .35 + .2 * pulse
		glow.Size = scale(1.15 + .06 * pulse, 1 + .06 * pulse)
		for _, tri in {rim, body} do tri.Rotation = still and 0 or 2.5 * math.sin(time * 1.2) end
		local node = nodes[shown]
		local size = ({.6, Rules.HERO_SIZE, .74})[shown] * s.scale
		node.Size = scale(size, size)
		node.Position = scale(PICTURE[shown] == "Hero" and Rules.HERO_X or .5, .42)
		grow.Scale = math.max(.01, s.scale)
		local f = flashes[shown]
		if f then
			f.Visible = s.flash > 0
			local w = .24 * (.6 + .4 * s.flash)
			f.Position, f.Size, f.Rotation = scale(s.mx, s.my), scale(w, w), s.turn
			local pic = node[PICTURE[shown]]:FindFirstChild("Art")
			if pic then
				local n = s.frame - 1
				pic.ImageRectOffset = Vector2.new(n % 4, math.floor(n / 4)) * HERO_CELL
			end
		end
		for i, p in pool do
			local bit, frame = s.bits[i], p[1]
			frame.Visible = bit ~= nil
			if bit then
				local look = BIT[bit.kind]
				frame.Position, frame.Size = scale(bit.x, bit.y), scale(bit.size, bit.size * look[2])
				frame.Rotation, frame.BackgroundTransparency = bit.rot, 1 - bit.alpha
				frame.BackgroundColor3 = hex(look[1])
				p[2].CornerRadius = UDim.new(look[3] and .5 or .2, 0)
			end
		end
	end
	return dock, b, price, paint
end

local function modal(root, t)
	local shade = make("Frame", root, "Window", 10)
	shade.Active, shade.BackgroundColor3, shade.BackgroundTransparency = true, t.night, .45
	shade.SelectionGroup = true
	for _, side in {"Up", "Down", "Left", "Right"} do
		shade["SelectionBehavior" .. side] = Enum.SelectionBehavior.Stop
	end
	local panel = make("Frame", shade, "Panel")
	surface(panel, t)
	local title = heading(panel, "СТАРТОВЫЙ НАБОР", t, 32)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = button(panel, "Close", 8)
	skin(close, hex("ee3b3b"), nil, nil, 3)
	label(close, "×", t.numberFont, t.white, 40)
	local cards = {}
	for i, item in items do
		local card = make("Frame", panel, item[1])
		skin(card, t.card, t.cardEdge, 2, 3)
		local accent = hex(item[4])
		local box = tile(card, "Tile", accent, t, 2)
		local image = art(box, item[1], 2)
		-- автомат длинный и узкий: в плитке его показываем крупнее, приклад чуть обрезан
		local big = i == 2 and 1.2 or .92
		image.Size, image.Position = scale(big,big), scale((1-big)/2,(1-big)/2)
		local name = heading(card, item[2], t, 21, t.white)
		local desc = label(card, item[3], t.bodyFont, accent:Lerp(t.white, .35), 16)
		cards[i] = function(w, h, compact)
			local gap = 9
			if compact then
				local cw, ch = (w-48)/3, h-130
				rect(card, 15+(i-1)*(cw+gap), 54, cw, ch)
				rect(box, 6, 6, cw-12, ch-52)
				image.SizeConstraint = Enum.SizeConstraint.RelativeYY
				image.AnchorPoint, image.Position = Vector2.new(.5,.5), scale(.5,.5)
				rect(name, 5, ch-43, cw-10, 22)
				rect(desc, 5, ch-21, cw-10, 16)
			else
				local cw, ch = w-32, (h-146)/3
				rect(card, 16, 56+(i-1)*(ch+gap), cw, ch)
				local side = ch-16
				rect(box, 8, 8, side, side)
				rect(name, ch+6, ch*.16, cw-ch-16, ch*.36)
				rect(desc, ch+6, ch*.54, cw-ch-16, ch*.27)
			end
			local align = compact and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
			name.TextXAlignment, desc.TextXAlignment = align, align
		end
	end
	local buy = button(panel, "Buy", 5)
	local fill, border = green(buy, t)
	local price = heading(buy, "", t, 32, t.white)
	price:FindFirstChildOfClass("UIStroke").Color = t.actionInk or t.night
	price.Size, price.Position = scale(.94,.86), scale(.03,.07)
	local function layout(box, compact)
		local w, h = box.w, box.h
		rect(panel, box.x, box.y, w, h)
		rect(title, 16, 6, w-86, 42)
		rect(close, w-50, 6, 44, 44)
		for _, place in cards do place(w, h, compact) end
		rect(buy, 16, h-64, w-32, 50)
	end
	-- в Studio показываем черновую цену живой кнопкой, но купить по ней нельзя
	local function setBuy(enabled, busy, value)
		buy.Active, buy.Selectable = enabled, enabled
		local lit = enabled or not busy and value:find("%d") ~= nil
		fill.Color = lit and t.action or t.inactive
		border.Color = lit and t.white or t.cardEdge
		if busy then price.Text = "ОЖИДАНИЕ" else displayPrice(price, value) end
	end
	return shade, layout, close, buy, setBuy
end

function UI.mount(metrics, theme, onOpen)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "StarterOffer", false, 125
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local dock, opener, tag, paint = banner(gui, theme)
	local fold = button(gui, "Fold", 2)
	local tab = make("Frame", fold, "Tab")
	rect(tab, 9, 6, 34, 32)
	skin(tab, theme.panelTop, theme.rim or theme.cardEdge, 2, 3)
	local arrow = label(tab, "›", theme.numberFont, cream, 30)
	local icon = button(gui, "Expand", 2)
	skin(icon, theme.panelTop, theme.rim or theme.cardEdge, 3, 3)
	art(icon, "Backpack", 2)
	local shade, layout, close, buy, setBuy = modal(gui, theme)
	local state = {}
	local mode, animation, product, pending
	local blocked, fits, canBuy = true, false, false
	local function updatePrice()
		local value, available = Rules.price(Config, Run:IsStudio(), product, RS:GetAttribute("StarterPackReady"))
		canBuy = available and not pending
		displayPrice(tag, value)
		setBuy(canBuy, pending, value)
	end
	local function move()
		if animation then animation:Disconnect() animation = nil end
		paint(0, true)
		if mode == "banner" and not Gui.ReducedMotionEnabled then
			local start = os.clock()
			animation = Run.RenderStepped:Connect(function() paint(os.clock()-start, false) end)
		end
	end
	local function focus(target)
		if Input.PreferredInput == Enum.PreferredInput.Gamepad then Gui.SelectedObject = target end
	end
	local function render(event)
		state.blocked = blocked or not fits or not gui.Enabled or Gui.MenuIsOpen
			or Input:GetFocusedTextBox() ~= nil or player:GetAttribute("StarterPackOwned") == nil
		local previous = mode
		if player:GetAttribute("StarterPackOwned") then event = "buy" end
		mode = Rules.state(state, event)
		if mode == previous then return end
		dock.Visible, fold.Visible = mode == "banner", mode == "banner"
		icon.Visible, shade.Visible = mode == "icon", mode == "window"
		move()
		if previous == "window" then
			Actions:UnbindAction("StarterClose")
			onOpen(false)
		end
		if mode == "window" then
			onOpen(true)
			focus(close)
			Actions:BindActionAtPriority("StarterClose", function(_, phase)
				if phase == Enum.UserInputState.Begin then task.defer(render, "close") end
				return Enum.ContextActionResult.Sink
			end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
		elseif mode == "hidden" then
			if Gui.SelectedObject and Gui.SelectedObject:IsDescendantOf(gui) then Gui.SelectedObject = nil end
		elseif event then focus(mode == "icon" and icon or opener) end
	end
	local function refresh() render() end
	local function resize()
		local size = gui.AbsoluteSize
		local m = metrics(size)
		arrow.Text = m.left and "‹" or "›"
		local boxes = Rules.layout(size.X, size.Y, m.navTop, m.pad, m.left)
		fits = boxes.fits
		if fits then
			local function place(o, box) rect(o, box.x, box.y, box.w, box.h) end
			place(dock, boxes.banner)
			place(fold, boxes.fold)
			place(icon, boxes.icon)
			layout(boxes.window, boxes.compact)
		end
		refresh()
	end
	opener.NextSelectionLeft, fold.NextSelectionRight = fold, opener
	opener.Activated:Connect(function() render("open") end)
	fold.Activated:Connect(function() render("fold") end)
	icon.Activated:Connect(function() render("expand") end)
	close.Activated:Connect(function() render("close") end)
	Input:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if mode == "window" then focus(close) end
	end)
	buy.Activated:Connect(function()
		if not canBuy or mode ~= "window" or player:GetAttribute("StarterPackOwned") ~= false then return end
		pending = true
		updatePrice()
		focus(close)
		local ok, err = pcall(Market.PromptProductPurchase, Market, player, Config.ProductId)
		if not ok then
			warn("[Набор] Не удалось открыть оплату", err)
			pending = false
			updatePrice()
		end
	end)
	Market.PromptProductPurchaseFinished:Connect(function(uid, id, paid)
		if uid == player.UserId and id == Config.ProductId and not paid then
			pending = false
			updatePrice()
		end
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	gui:GetPropertyChangedSignal("Enabled"):Connect(refresh)
	Gui:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(move)
	Gui.MenuOpened:Connect(refresh)
	Gui.MenuClosed:Connect(refresh)
	Input.TextBoxFocused:Connect(refresh)
	Input.TextBoxFocusReleased:Connect(function() task.defer(refresh) end)
	player:GetAttributeChangedSignal("StarterPackOwned"):Connect(refresh)
	RS:GetAttributeChangedSignal("StarterPackReady"):Connect(updatePrice)
	updatePrice()
	refresh()
	gui.Parent = player:WaitForChild("PlayerGui")
	resize()
	if Config.ProductId > 0 then
		task.spawn(function()
			for attempt = 1, 3 do
				local ok, info = pcall(Market.GetProductInfo, Market, Config.ProductId, Enum.InfoType.Product)
				if ok then product = info updatePrice() return end
				task.wait(3*attempt)
			end
		end)
	end
	return {setBlocked = function(value) blocked = value refresh() end}
end

return UI
