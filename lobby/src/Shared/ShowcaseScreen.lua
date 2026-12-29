--------------------------------------------------------------------
-- ShowcaseScreen (лобби): общий экран-витрина для классов и арсенала.
-- Слева живая сцена лобби, справа имя, строки, одна большая кнопка и ряд
-- карточек. Меню сами решают, что писать; вид, раскладка и анимации — здесь.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))

local M = {}
M.WIDTH = 560
M.ROBUX = "\u{E002}"          -- значок Robux в шрифте Roblox
M.COIN = "rbxassetid://91804834134790"
M.GREEN, M.BLUE, M.ORANGE = Color3.fromHex("35b93f"), Color3.fromHex("2a8fe0"), Color3.fromHex("f2a01d")
M.STEEL = Color3.fromHex("4a6076")
local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromHex("0a1a2c")
local CARD_W, CARD_H, PER_ROW = 84, 69, 6
-- фон карточки говорит о редкости и от выбора не меняется; выбранную видно по белой рамке.
-- stars — сколько звёздочек мерцает вокруг, flow — фон переливается
local RARITY = {
	common = { top = "a9b7c6", bottom = "5d6d80", rim = "3d4a5a" },
	uncommon = { top = "7fe07a", bottom = "2f8f45", rim = "1f5f30" },
	rare = { top = "62b8ff", bottom = "2463c4", rim = "173f80" },
	epic = { top = "d58bff", bottom = "7a35c9", rim = "4e1f86" },
	legendary = { top = "ffe066", bottom = "f08a1c", rim = "a85208", stars = 4, glow = "ffc83d", spread = 7 },
	mythic = { top = "ff6ad5", bottom = "5a6bff", rim = "ffffff", stars = 9, glow = "ff8af0", spread = 12, flow = true },
}
local FLOW = {}
for i, hex in ipairs({ "ff5fc4", "ffb347", "5ff0c8", "5a8bff", "c06bff", "ff5fc4" }) do
	FLOW[i] = ColorSequenceKeypoint.new((i - 1) / 5, Color3.fromHex(hex))
end
FLOW = ColorSequence.new(FLOW)
M.LEFT, M.RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

function M.new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local new = M.new
local function edge(parent, thickness, color, isText)
	return new("UIStroke", {
		Thickness = thickness, Color = color, LineJoinMode = Enum.LineJoinMode.Round,
		ApplyStrokeMode = isText and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border,
	}, parent)
end
function M.round(parent, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, parent) end
function M.text(parent, size, pos, box, align, color)
	local l = new("TextLabel", {
		BackgroundTransparency = 1, FontFace = Theme.numberFont, TextColor3 = color or WHITE,
		TextScaled = true, Position = pos, Size = box, ZIndex = 4, Text = "",
		TextXAlignment = align or Enum.TextXAlignment.Center,
	}, parent)
	new("UITextSizeConstraint", { MaxTextSize = size }, l)
	edge(l, math.max(2, size / 14), INK, true)
	return l
end
function M.price(n)
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (s:gsub("^ ", ""))
end

--[[ cfg: name       имя ScreenGui (LobbyMainUI опознаёт меню по нему и по кадру Root)
          key        ключ меню для геймпада
          closeIcon
          rows       { {y, высота}, … } — строки под именем
          actionY    где стоит кнопка
          cards      { { id, color, rarity } , … }
          onPick(i), onAction(), onClose(), onLayout()  ]]
function M.create(cfg)
	local S = { selected = 1, portrait = false, previewPoint = Vector2.zero, previewSize = Vector2.one, dragX = 0 }
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = new("ScreenGui", {
		Name = cfg.name, ResetOnSpawn = false, DisplayOrder = 110,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	-- затемнение под текстом отдельным экраном: оно на весь дисплей, вместе с вырезами
	local shadeGui = new("ScreenGui", {
		Name = cfg.name .. "Shade", ResetOnSpawn = false, DisplayOrder = 54, Enabled = false,
		ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	local shade = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("08182c"), BorderSizePixel = 0 }, shadeGui)
	local shadeGrad = new("UIGradient", {}, shade)
	local root = new("Frame", { Name = "Root", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, gui)
	-- витрину можно крутить пальцем или мышью
	local spinArea = new("TextButton", { Name = "Spin", Text = "", BackgroundTransparency = 1, AutoButtonColor = false, Selectable = false, ZIndex = 1 }, root)

	-- правая колонка в эталонных пикселях, под экран её тянет один UIScale
	local rowsOfCards = math.ceil(#cfg.cards / PER_ROW)
	local cardsY = cfg.actionY + 84
	local W, H = M.WIDTH, cardsY + rowsOfCards * CARD_H + (rowsOfCards - 1) * 16
	local column = new("Frame", { Name = "Column", BackgroundTransparency = 1, Size = UDim2.fromOffset(W, H) }, root)
	local columnScale = new("UIScale", {}, column)
	local info = {}   -- строки, которые влетают по очереди
	local function slot(y, h)
		local f = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(W, h) }, column)
		table.insert(info, { frame = f, y = y })
		return f
	end
	S.title = M.text(slot(0, 62), 54, UDim2.new(), UDim2.new(1, -56, 1, 0), M.LEFT)
	S.rows = {}
	for i, r in ipairs(cfg.rows) do S.rows[i] = slot(r[1], r[2]) end

	-- кнопка
	local holder = slot(cfg.actionY, 62)
	local action = new("TextButton", {
		Name = "Action", Text = "", AutoButtonColor = false, Size = UDim2.new(1, 0, 1, -6), BackgroundColor3 = M.GREEN, ZIndex = 3,
	}, holder)
	M.round(action, 15)
	local press = new("UIScale", {}, action)
	local under = new("Frame", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 1, -6), BorderSizePixel = 0, ZIndex = 2 }, holder)
	M.round(under, 15)
	local line = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, action)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder,
	}, line)
	local function part(order)
		local l = new("TextLabel", {
			BackgroundTransparency = 1, FontFace = Theme.numberFont, TextSize = 30, TextColor3 = WHITE, LayoutOrder = order,
			AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), ZIndex = 4, Text = "",
		}, line)
		edge(l, 2.4, INK, true)
		return l
	end
	local word = part(1)
	local coin = new("ImageLabel", { BackgroundTransparency = 1, Image = M.COIN, Size = UDim2.fromOffset(36, 36), ZIndex = 4, LayoutOrder = 2 }, line)
	local cost = part(3)
	-- label — слово, coins — цена в монетах или nil
	function S.setAction(color, label, coins)
		action.BackgroundColor3 = color
		under.BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.45)
		word.Text, word.Visible = label, label ~= ""
		coin.Visible, cost.Visible = coins ~= nil, coins ~= nil
		cost.Text = coins and M.price(coins) or ""
	end
	function S.shake()
		for i, x in ipairs({ -9, 8, -5, 0 }) do
			task.delay((i - 1) * 0.06, function() action.Position = UDim2.fromOffset(x, 0) end)
		end
	end
	function S.fail(message)   -- короткий отказ прямо на кнопке
		S.shake()
		word.Text, word.Visible, coin.Visible, cost.Visible = message, true, false, false
		task.delay(1.6, cfg.refresh)
	end
	-- удачная покупка: вспышка и кольцо от кнопки
	local flash = new("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, action)
	M.round(flash, 15)
	function S.celebrate()
		flash.BackgroundTransparency = 0.2
		TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		press.Scale = 1.06
		TweenService:Create(press, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	action.Activated:Connect(cfg.onAction)
	action.MouseButton1Down:Connect(function() press.Scale = 0.97 end)
	action.MouseButton1Up:Connect(function() press.Scale = 1 end)
	action.MouseLeave:Connect(function() press.Scale = 1 end)
	S.actionHolder, S.action = holder, action

	-- карточки
	S.cards = {}
	for i, c in ipairs(cfg.cards) do
		local col, row = (i - 1) % PER_ROW, (i - 1) // PER_ROW
		local card = new("TextButton", {
			Name = c.id, Text = "", AutoButtonColor = false, BackgroundColor3 = WHITE, ZIndex = 3,
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(CARD_W, CARD_H),
			Position = UDim2.fromOffset(CARD_W / 2 + col * (W - CARD_W) / (PER_ROW - 1), cardsY + CARD_H / 2 + row * (CARD_H + 16)),
		}, column)
		M.round(card, 12)
		local look = RARITY[c.rarity] or RARITY.rare
		local paint = new("UIGradient", {
			Rotation = look.flow and 35 or 90,
			Color = look.flow and FLOW or ColorSequence.new(Color3.fromHex(look.top), Color3.fromHex(look.bottom)),
		}, card)
		local rim = Color3.fromHex(look.rim)
		local k = {
			button = card, border = edge(card, 2.5, rim), rim = rim, look = look, paint = paint, scale = new("UIScale", {}, card), color = Color3.fromHex(c.color),
			-- CanvasGroup режет содержимое по скруглению, обычный Frame — только прямоугольником
			clip = new("CanvasGroup", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, card),
		}
		M.round(k.clip, 12)
		k.badge = new("TextLabel", {
			AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 7, 1, 7), Size = UDim2.fromOffset(26, 26), Visible = false,
			BackgroundColor3 = M.ORANGE, FontFace = Theme.numberFont, TextSize = 18, TextColor3 = WHITE, Text = "", ZIndex = 6,
		}, card)
		M.round(k.badge, 13)
		if look.glow then
			-- свечение: несколько рамок, каждая шире и прозрачнее; звёздочки сидят по краю карточки
			k.halo, k.stars = {}, {}
			for n = 1, 3 do
				local g = new("Frame", {
					BackgroundColor3 = Color3.fromHex(look.glow), BorderSizePixel = 0, ZIndex = 1, AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, look.spread * n * 2 / 3 + 4, 1, look.spread * n * 2 / 3 + 4),
				}, card)
				M.round(g, 13 + look.spread * n / 3)
				if look.flow then new("UIGradient", { Color = FLOW }, g) end
				k.halo[n] = g
			end
			for n = 1, look.stars do
				local a = (n - 0.5) / look.stars * 2 * math.pi
				k.stars[n] = new("ImageLabel", {
					BackgroundTransparency = 1, Image = "rbxasset://textures/particles/sparkles_main.dds", ZIndex = 7,
					AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(),
					Position = UDim2.fromScale(0.5 + math.clamp(math.cos(a) * 0.72, -0.53, 0.53), 0.5 + math.clamp(math.sin(a) * 0.72, -0.54, 0.54)),
					ImageColor3 = n % 2 == 0 and WHITE or Color3.fromHex(look.flow and "ffe9a8" or "fff3b0"),
				}, card)
			end
		end
		S.cards[i] = k
		local function grow(to) if i ~= S.selected then TweenService:Create(k.scale, TweenInfo.new(0.12), { Scale = to }):Play() end end
		card.MouseEnter:Connect(function() grow(1.05) end)
		card.MouseLeave:Connect(function() grow(1) end)
		card.Activated:Connect(function() if i ~= S.selected then cfg.onPick(i) end end)
	end
	function S.badge(i, label, color)
		local b = S.cards[i].badge
		b.Visible = label ~= nil
		b.Text, b.BackgroundColor3 = label or "", color or M.ORANGE
	end
	function S.select(i)
		S.selected = i
		for n, k in ipairs(S.cards) do
			local on = n == i
			k.border.Color, k.border.Thickness = on and WHITE or k.rim, on and 4 or 2.5
			k.button.ZIndex = on and 5 or 3
			TweenService:Create(k.scale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = on and 1.12 or 1 }):Play()
		end
	end
	function S.slideIn()
		for i, s in ipairs(info) do
			if s.tween then s.tween:Cancel() end
			s.frame.Position = UDim2.fromOffset(70, s.y)
			s.tween = TweenService:Create(s.frame, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, (i - 1) * 0.04),
				{ Position = UDim2.fromOffset(0, s.y) })
			s.tween:Play()
		end
	end

	local closeBtn = new("ImageButton", {
		Name = "Close", AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Image = cfg.closeIcon,
		ScaleType = Enum.ScaleType.Fit, AutoButtonColor = false, ZIndex = 8,
	}, root)
	closeBtn.Activated:Connect(function() cfg.onClose() end)

	-- вращение: S.dragX копит, на сколько пикселей провели
	local drag
	local function pressed(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
	spinArea.InputBegan:Connect(function(i) if pressed(i) then drag = i.Position.X end end)
	UserInputService.InputChanged:Connect(function(i)
		if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			S.dragX += i.Position.X - drag
			drag = i.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(i) if pressed(i) then drag = nil end end)
	function S.dragging() return drag ~= nil end

	-- мерцание карточек, только пока экран открыт
	local shine
	local function animate()
		local t = os.clock()
		for i, k in ipairs(S.cards) do
			if k.halo then
				local pulse = 0.5 + 0.5 * math.sin(t * 2.4 + i)
				for n, g in ipairs(k.halo) do g.BackgroundTransparency = 0.62 + n * 0.09 - pulse * 0.16 end
				for n, star in ipairs(k.stars) do
					local u = (t * 0.55 + n * 0.37 + i * 0.21) % 1
					local blink = math.max(0, math.sin(u * math.pi * 2))
					local d = blink * (k.look.flow and 40 or 28)
					star.Size, star.Rotation = UDim2.fromOffset(d, d), u * 90
				end
				if k.look.flow then
					k.paint.Rotation = (t * 40 + i * 60) % 360
					k.paint.Offset = Vector2.new(math.sin(t * 0.9 + i) * 0.25, 0)
				end
			end
		end
	end

	function S.setVisible(on)
		if shine then shine:Disconnect() shine = nil end
		if on then shine = RunService.RenderStepped:Connect(animate) end
		root.Visible, shadeGui.Enabled = on, on
		if not on then drag = nil end
	end

	local function relayout()
		local size = gui.AbsoluteSize
		if size.X < 2 or size.Y < 2 then return end
		local m = Layout.metrics(size)
		local gap = 12 * math.max(m.scale, 0.6)
		S.portrait = m.portrait
		-- нижняя панель на время витрины спрятана (LobbyMainUI), высота вся наша
		local top, bottom = m.pad + gap, size.Y - m.pad - gap
		local scale
		if m.portrait then
			scale = math.min((m.width - 2 * gap) / W, (bottom - top) * 0.56 / H)
			local y = bottom - H * scale
			column.Position = UDim2.fromOffset(m.axis - W * scale / 2, y)
			S.previewPoint = Vector2.new(m.axis, (top + y) / 2)
			S.previewSize = Vector2.new(m.width * 0.86, (y - top) * 0.86)
			spinArea.Size = UDim2.fromOffset(size.X, y)
			shadeGrad.Rotation = 90
		else
			scale = math.min((m.width * 0.47 - gap) / W, (bottom - top) / H * 0.92, 1.5)
			column.Position = UDim2.fromOffset(size.X - m.pad - gap * 1.5 - W * scale, top + (bottom - top - H * scale) / 2)
			S.previewPoint = Vector2.new(m.pad + m.width * 0.26, size.Y / 2)
			S.previewSize = Vector2.new(m.width * 0.4, (bottom - top) * 0.62)
			spinArea.Size = UDim2.fromOffset(size.X * 0.5, size.Y)
			shadeGrad.Rotation = 0
		end
		shadeGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1),
			NumberSequenceKeypoint.new(0.62, 0.3), NumberSequenceKeypoint.new(1, 0.2),
		})
		columnScale.Scale = scale
		local d = math.max(36, 62 * m.scale)
		closeBtn.Size = UDim2.fromOffset(d, d)
		closeBtn.Position = UDim2.new(1, -m.pad - 10 * m.scale, 0, m.pad + 10 * m.scale)
		if cfg.onLayout then cfg.onLayout() end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(relayout)
	Layout.gamepad(root, function() return S.cards[S.selected].button end, function() cfg.onClose() end, cfg.key)
	S.relayout = relayout
	return S
end

return M
