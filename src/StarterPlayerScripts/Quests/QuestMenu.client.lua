local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
--[[
	ЗАДАНИЯ СЕТЬЮ (утверждённый макет — gamedesign/ocean_ui/quests.html):
	  • слева Незнакомец в рации: что он говорит про выбранное дело;
	  • справа карта главы: узлы по порядку выдачи, пройденное зелёное, текущее
	    золотое, срочное красное, будущее тёмное, но с названием;
	  • снизу выбранное дело: что сделать, прогресс, награда, «Выполнять»/«Показать путь».
	На низком экране (телефон) раскладка другая: дело стоит слева, сеть занимает
	всё остальное, поэтому текст не приходится ужимать.

	Узлы и связи — ReplicatedStorage.QuestGraph. Данные — RemoteEvent QuestState:
	state (quests, done, goal) и book (подписи узлов). Наружу — getState и track.
	Награды сервер выдаёт сам, кнопки «забрать» нет.
	Открыть: кнопка «Квесты», J, крестовина влево. Закрыть: крестик, касание мимо, Esc, B.
	Наружу: _G.OpenQuestMenu(), _G.CloseQuestMenu(), _G.QuestMenuScreenGui.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local P = require(ReplicatedStorage:WaitForChild("QuestPresentation"))
local Graph = require(ReplicatedStorage:WaitForChild("QuestGraph"))
local C, make, corner, stroke, gradient, label, tween = P.C, P.make, P.corner, P.stroke, P.gradient, P.label, P.tween
local function rgb(hex) return Color3.fromHex(hex) end
local pos, box = UDim2.fromOffset, UDim2.fromOffset
local function picture(parent, id, x, y, w, h, z, props)
	local i = make("ImageLabel", { BackgroundTransparency = 1, Image = id or "", Position = pos(x, y), Size = box(w, h), ScaleType = Enum.ScaleType.Fit, ZIndex = z }, parent)
	for k, v in pairs(props or {}) do i[k] = v end
	return i
end
-- мягкое свечение под узлом или картинкой
local function glow(parent, x, y, size, color, z, strength)
	local id = P.art("glow")
	if id then picture(parent, id, x - size / 2, y - size / 2, size, size, z, { ImageColor3 = color, ImageTransparency = 1 - strength }) end
end

local INK, SKY, MINT = rgb("0D2440"), rgb("54C8FF"), rgb("8BF0B0")
local SOURCE = {   -- цвет значка и кто дал дело
	radio = { SKY, "Незнакомец" }, idea = { MINT, "Твоя идея" }, urgent = { C.red, "Срочно" },
}
-- верх, низ, рамка узла
local LOOK = {
	done   = { C.green, rgb("2A9B46"), C.greenEdge },
	now    = { rgb("FFF3B8"), C.gold2, C.gold },
	open   = { rgb("7CC0F5"), C.bottom, C.idleText },
	urgent = { rgb("FFC1A0"), C.red2, C.red },
	locked = { rgb("35608F"), rgb("1B3C66"), C.track },
	boss   = { rgb("FF9A7A"), rgb("8F241C"), C.redEdge },
}
-- { x, y, ширина, высота } каждого блока; node — сторона узла, name — кегль подписи.
local WIDE = { w = 1040, h = 572, who = { 14, 14, 226, 544 }, map = { 252, 14, 774, 352 }, det = { 252, 378, 774, 180 }, node = 58, name = 13, label = 138 }
local LOW  = { w = 812, h = 352, map = { 262, 8, 542, 336 }, det = { 8, 8, 246, 336 }, node = 46, name = 11, label = 116, low = true }
-- карточки находок: светлый верх, тёмный низ, рамка
local TIER = {
	common = { rgb("9FD8FF"), rgb("1C55B5"), rgb("8FD3FF") }, good = { rgb("8BF0B0"), rgb("1C8A55"), rgb("8BF0B0") },
	rare = { rgb("D79BFF"), rgb("5A24A8"), rgb("C792FF") }, gold = { rgb("FFE27A"), rgb("C9680F"), C.gold },
}

local TOP = 58   -- кнопки Roblox слева сверху: окно стоит под ними

local gui = make("ScreenGui", { Name = "QuestMenuGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 110,
	Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
_G.QuestMenuScreenGui = gui
local dim = make("TextButton", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), Text = "",
	BackgroundTransparency = 0.45, AutoButtonColor = false, Selectable = false }, gui)
-- Active: касание по самому окну не должно проваливаться в затемнение и закрывать его.
local window = make("Frame", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, TOP / 2 - 3),
	Size = box(WIDE.w, WIDE.h), BackgroundColor3 = C.white, BorderSizePixel = 0, Active = true, ZIndex = 2 }, gui)
corner(window, 18)
stroke(window, C.border, 4)
gradient(window, C.top, C.bottom)
local scale = make("UIScale", {}, window)
local body = make("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, window)

-- Крестик 38, под пальцем 50 — как «?» на трекере.
local close = make("TextButton", { Name = "Close", Text = "", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 12), Size = box(50, 50), ZIndex = 9 }, window)
do
	local face = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = box(38, 38), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 9 }, close)
	corner(face, 11)
	stroke(face, C.redEdge, 3)
	gradient(face, C.red, C.red2)
	for _, turn in ipairs({ 45, -45 }) do
		corner(make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = turn,
			Size = box(18, 5), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 10 }, face))
	end
end

local questState
local last, book = {}, {}
local open, done, extra = {}, {}, {}   -- открытые по id, сделанные, открытые вне сети
local isOpen = false
local chapter, picked, L, seenTracked

local function panel(r, name, top, bottom)
	local f = make("Frame", { Name = name, Position = pos(r[1], r[2]), Size = box(r[3], r[4]), BackgroundColor3 = C.white,
		BorderSizePixel = 0, ClipsDescendants = true }, body)
	corner(f, 16)
	gradient(f, top, bottom)
	stroke(f, C.track, 3)
	return f
end
local function text(parent, x, y, w, h, value, size, color, bold)
	return label(parent, { Text = value, Position = pos(x, y), Size = box(w, h), TextSize = size, TextColor3 = color or C.white,
		Font = bold and Enum.Font.GothamBold or Enum.Font.GothamBlack, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 4 })
end
local function bar(parent, x, y, width, height, value, a, b)
	local track = make("Frame", { Position = pos(x, y), Size = box(width, height), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 4 }, parent)
	corner(track)
	local fill = make("Frame", { Size = UDim2.fromScale(math.clamp(value, 0, 1), 1), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 5 }, track)
	corner(fill)
	gradient(fill, a or C.green, b or C.green2)
end
local function button(parent, name, x, y, w, h, value, on)
	local b = make("TextButton", { Name = name, Text = "", Position = pos(x, y), Size = box(w, h), BackgroundColor3 = C.white,
		BorderSizePixel = 0, ZIndex = 5 }, parent)
	corner(b, 11)
	stroke(b, on and C.goldEdge or C.blockEdge, 3)
	gradient(b, on and C.gold or C.block, on and C.gold2 or C.bottom)
	label(b, { Text = value, Size = UDim2.fromScale(1, 1), TextSize = 15, TextColor3 = on and C.goldText or C.white,
		TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 })
	return b
end

-- Картинка дела: своя из QuestGraph.ART, иначе модель или иконка каталога.
local function icon(parent, id, q)
	local node = Graph.byId[id]
	local art = node and node.art and Graph.ART[node.art]
	if art and art ~= "" then return P.icon(parent, { art = art, tilt = node.tilt }) end
	return P.icon(parent, q or book[id] or {})
end
local function info(id)
	local q, b = open[id], book[id] or {}
	return { title = q and q.title or b.title or "Скоро", body = q and q.body or b.body or "" }
end
local function sourceOf(id)
	local node = Graph.byId[id]
	return node and node.src or "idea"
end

-- Значок «от кого»: антенна рации, карандаш, восклицательный знак. Из рамок,
-- чтобы не зависеть от шрифта и загрузок.
local function badge(parent, src, size)
	local color = SOURCE[src][1]
	local f = make("Frame", { Name = "Source", Position = pos(-8, -8), Size = box(size, size), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 5 }, parent)
	corner(f, math.floor(size * 0.34))
	stroke(f, color, 2)
	local function part(x, y, w, h, turn)
		corner(make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h),
			Rotation = turn or 0, BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, f), 2)
	end
	if src == "radio" and P.art("radio") then
		picture(f, P.art("radio"), 2, 2, size - 4, size - 4, 6)
	elseif src == "radio" then
		part(0.28, 0.66, 0.14, 0.24) part(0.5, 0.56, 0.14, 0.44) part(0.72, 0.46, 0.14, 0.64)
	elseif src == "idea" then
		part(0.55, 0.45, 0.18, 0.56, 45) part(0.29, 0.71, 0.14, 0.14, 45)
	else
		part(0.5, 0.4, 0.18, 0.46) part(0.5, 0.78, 0.18, 0.16)
	end
end

local function pick(id)
	picked = id
end

-- ── связи: отрезки вдоль плавной дуги; пройденное сплошное, будущее пунктиром ──
local function edge(parent, a, b, state)
	local color = (state == "done" or state == "now") and C.green or (state == "open" and C.gold) or rgb("4A76A8")
	local solid = state == "done" or state == "now"
	local mid = (a.X + b.X) / 2
	local function at(t)
		local u = 1 - t
		return Vector2.new(u * u * u * a.X + 3 * u * u * t * mid + 3 * u * t * t * mid + t * t * t * b.X,
			u * u * u * a.Y + 3 * u * u * t * a.Y + 3 * u * t * t * b.Y + t * t * t * b.Y)
	end
	local straight = math.abs(a.Y - b.Y) < 1
	local steps = straight and solid and 1 or math.max(2, math.floor((b - a).Magnitude / 17))
	for i = 1, steps do
		local from, to = at((i - 1) / steps), at(solid and i / steps or (i - 0.42) / steps)
		local d, m = to - from, (from + to) / 2
		for layer, thick in ipairs(L.low and { 10, 5 } or { 13, 6 }) do
			corner(make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = pos(m.X, m.Y), Size = box(d.Magnitude + thick * 0.6, thick),
				Rotation = math.deg(math.atan2(d.Y, d.X)), BackgroundColor3 = layer == 1 and rgb("0D2C55") or color, BorderSizePixel = 0,
				ZIndex = layer }, parent))
		end
	end
end

local render
local function nodeButton(parent, id, center, side, state)
	local node = Graph.byId[id]
	local look = state == "open" and node and node.src == "urgent" and "urgent" or state == "locked" and node and node.boss and "boss" or state
	if state == "now" then side = math.floor(side * (L.low and 1.22 or 1.32)) elseif node and node.boss then side = math.floor(side * 1.26) end
	local halo = state == "now" and C.gold or look == "urgent" and C.red or look == "boss" and C.red or state == "open" and rgb("CFE6FA")
	if halo then glow(parent, center.X, center.Y, side * (state == "now" and 2.1 or 1.8), halo, 2, state == "now" and 0.9 or 0.55) end
	local colors = LOOK[look]
	local b = make("TextButton", { Name = id, Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = pos(center.X, center.Y),
		Size = box(side, side), BackgroundColor3 = C.white, BorderSizePixel = 0, AutoButtonColor = false, ZIndex = 3 }, parent)
	corner(b, node and node.boss and side or math.floor(side * 0.3))
	gradient(b, colors[1], colors[2])
	stroke(b, id == picked and C.white or colors[3], id == picked and 5 or 4)
	local pic = icon(b, id, open[id])
	if look == "locked" and pic:IsA("ImageLabel") then pic.ImageColor3 = rgb("8C93A6") end
	badge(b, sourceOf(id), math.floor(side * 0.36))
	if state == "done" then
		local t = make("Frame", { Position = UDim2.new(1, -math.floor(side * 0.26), 1, -math.floor(side * 0.26)), Size = box(24, 24),
			BackgroundColor3 = C.green2, BorderSizePixel = 0, ZIndex = 6 }, b)
		corner(t)
		stroke(t, C.greenEdge, 2)
		P.tick(t, 16).ZIndex = 7
	end
	b.Activated:Connect(function()
		pick(id)
		render()
	end)
	return b, side
end

local function renderMap()
	local f = panel(L.map, "Map", rgb("2F7FD0"), rgb("174A8C"))
	local w, h = L.map[3], L.map[4]
	for i = 1, math.floor(w / 34) do
		make("Frame", { Position = pos(i * 34, 0), Size = box(1, h), BackgroundColor3 = C.white, BackgroundTransparency = 0.94, BorderSizePixel = 0 }, f)
	end
	for i = 1, math.floor(h / 34) do
		make("Frame", { Position = pos(0, i * 34), Size = box(w, 1), BackgroundColor3 = C.white, BackgroundTransparency = 0.94, BorderSizePixel = 0 }, f)
	end
	local data = Graph.CHAPTERS[chapter]
	glow(f, w * 0.42, h * 0.45, w * 0.95, rgb("5AB0FF"), 0, 0.4)
	text(f, 18, 13, w - 210, 24, data.title, L.low and 14 or 17)
	-- вкладки глав
	for number in ipairs(Graph.CHAPTERS) do
		local b = button(f, "Chapter" .. number, w - 70 - (#Graph.CHAPTERS - number + 1) * 44, 8, 38, 34, tostring(number), number == chapter)
		b.Activated:Connect(function()
			chapter = number
			picked = nil
			render()
		end)
	end
	local function at(node) return Vector2.new(node.x / 774 * w, node.y / 352 * h) end
	for _, node in ipairs(data.nodes) do
		for _, from in ipairs(node.from or {}) do
			edge(f, at(Graph.byId[from]), at(node), Graph.state(node.id, done, open))
		end
	end
	-- подпись и под ней строка «что получишь»: картинка и слово
	local function caption(c, side, title, color, art, word)
		local col = make("Frame", { Name = "Caption", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = pos(c.X, c.Y + side / 2 + 5),
			Size = box(L.label, 40), ZIndex = 4 }, f)
		make("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }, col)
		local name = label(col, { Text = title, Size = box(L.label, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = L.name, TextWrapped = true, LineHeight = 0.9,
			TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, TextColor3 = color, LayoutOrder = 1 })
		make("UIStroke", { Color = rgb("0A2344"), Thickness = 1.5 }, name)
		if not word then return end
		local row = make("Frame", { Name = "Gives", BackgroundTransparency = 1, Size = box(L.label, L.low and 16 or 19), LayoutOrder = 2, ZIndex = 4 }, col)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		if art then
			make("ImageLabel", { BackgroundTransparency = 1, Image = art, Size = box(L.low and 16 or 19, L.low and 16 or 19), ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1, ZIndex = 4 }, row)
		end
		local t = label(row, { Text = word, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), TextSize = L.name - 1, TextColor3 = rgb("FFE27A"), LayoutOrder = 2, ZIndex = 4 })
		make("UIStroke", { Color = rgb("0A2344"), Thickness = 1.5 }, t)
	end
	for _, node in ipairs(data.nodes) do
		local state = Graph.state(node.id, done, open)
		local c = at(node)
		local _, side = nodeButton(f, node.id, c, L.node, state)
		local art, word
		if state ~= "done" and node.gives then
			art, word = P.art(node.givesArt), node.gives
		elseif open[node.id] and open[node.id].reward then
			local part = open[node.id].reward.parts[1]
			if part then art, word = part.icon, tostring(part.count) end
		end
		caption(c, side, info(node.id).title, state == "locked" and rgb("A9C8E6") or C.white, art, word)
	end
	local gate = data.gate
	if gate then
		local c, all = at(gate), true
		for _, from in ipairs(gate.from) do
			if not done[from] then all = false end
			edge(f, at(Graph.byId[from]), c, done[from] and "done" or "locked")
		end
		local side = math.floor(L.node * 1.26)
		glow(f, c.X, c.Y, side * 1.9, C.red, 2, 0.6)
		local b = make("TextButton", { Name = "Gate", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = pos(c.X, c.Y), Size = box(side, side),
			BackgroundColor3 = C.white, BorderSizePixel = 0, AutoButtonColor = false, ZIndex = 3 }, f)
		corner(b)
		gradient(b, LOOK.boss[1], LOOK.boss[2])
		stroke(b, all and C.gold or C.redEdge, 5)
		if P.art(gate.art) then P.icon(b, { art = P.art(gate.art) }) end
		caption(c, side, gate.title, C.white, nil, "глава " .. gate.to)
		b.Activated:Connect(function()
			chapter, picked = gate.to, nil
			render()
		end)
	end
	-- дела вне сети: «дело плота» и всё, что выдал мир. Стоят в шапке, чтобы дереву хватало места.
	if #extra > 0 then
		local from = L.low and 182 or 262
		text(f, from, 18, 70, 18, "Ещё дела", L.low and 11 or 12, C.idleText, true)
		for i, q in ipairs(extra) do
			local x = from + (L.low and 80 or 92) + (i - 1) * 46
			if x + 20 < w - 74 - #Graph.CHAPTERS * 44 then
				local b = nodeButton(f, q.id, Vector2.new(x, 27), L.low and 30 or 34, "open")
				if q.tracked then stroke(b, C.gold, 5) end
			end
		end
	elseif not L.low then
		local x = 250   -- в шапке: внизу строка награды
		for _, src in ipairs({ { "radio", "из рации" }, { "idea", "твоя идея" }, { "urgent", "срочное" } }) do
			corner(make("Frame", { Position = pos(x, 22), Size = box(8, 8), BackgroundColor3 = SOURCE[src[1]][1], BorderSizePixel = 0, ZIndex = 4 }, f))
			text(f, x + 13, 18, 80, 16, src[2], 11, C.idleText, true)
			x += 88
		end
	end
end

local function speech(parent, x, y, w, h, id, size)
	local f = make("Frame", { Name = "Speech", Position = pos(x, y), Size = box(w, h), BackgroundColor3 = C.dark, BorderSizePixel = 0, ZIndex = 4 }, parent)
	corner(f, 12)
	local node = Graph.byId[id]
	label(f, { Name = "Say", Text = "«" .. (node and node.say or Graph.DEFAULT_SAY) .. "»", Position = pos(10, 6), Size = UDim2.new(1, -20, 1, -12), TextSize = size, TextWrapped = true,
		Font = Enum.Font.GothamBold, TextColor3 = rgb("E6F4FF"), ZIndex = 5 })
end

-- Силуэт из рамок, пока своя картинка не загружена.
local function stranger(parent, x, y, size)
	local f = make("Frame", { Name = "Stranger", Position = pos(x, y), Size = box(size, size), BackgroundColor3 = rgb("1F5F92"), BorderSizePixel = 0,
		ClipsDescendants = true, ZIndex = 2 }, parent)
	corner(f, 14)
	gradient(f, rgb("2F8FD0"), INK)
	for _, p in ipairs({ { 0.5, 0.42, 0.42, 0.46, 0.5 }, { 0.5, 0.95, 0.86, 0.52, 0.22 } }) do
		local s = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(p[1], p[2]), Size = UDim2.fromScale(p[3], p[4]),
			BackgroundColor3 = rgb("07131F"), BorderSizePixel = 0, ZIndex = 3 }, f)
		make("UICorner", { CornerRadius = UDim.new(p[5], 0) }, s)
		stroke(s, SKY, 2)
	end
end

local WAVE = { 10, 22, 14, 28, 18, 30, 12, 24, 16, 26, 10, 20, 14, 8, 18, 24 }
local function renderWho()
	local f = panel(L.who, "Who", INK, rgb("07131F"))
	-- картина на весь верх панели; пока её нет — силуэт из рамок
	if P.art("who") then
		picture(f, P.art("who"), 0, 0, 226, 400, 2, { ScaleType = Enum.ScaleType.Stretch })
	else
		stranger(f, 13, 38, 200)
	end
	text(f, 15, 13, 196, 18, "В ЭФИРЕ  104.7", 12, rgb("7FD8FF"))
	for i, height in ipairs(WAVE) do
		corner(make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = pos(9 + i * 7, 326), Size = box(4, height), BackgroundColor3 = SKY, BorderSizePixel = 0, ZIndex = 4 }, f))
	end
	text(f, 16, 347, 196, 26, "Незнакомец", 21)
	local goal = last.goal
	speech(f, 14, 382, 198, goal and 78 or 96, picked, 13)
	local count, all = 0, #Graph.CHAPTERS[chapter].nodes
	for _, node in ipairs(Graph.CHAPTERS[chapter].nodes) do if done[node.id] then count += 1 end end
	local y = goal and 466 or 492
	text(f, 16, y, 110, 16, "Пройдено", 12, C.idleText, true)
	text(f, 126, y, 84, 16, ("%d из %d"):format(count, all), 12, rgb("7FD8FF")).TextXAlignment = Enum.TextXAlignment.Right
	bar(f, 16, y + 17, 194, 11, count / all, rgb("7FD8FF"), rgb("2F9BE8"))
	if goal then
		text(f, 16, 499, 196, 32, (goal.why:gsub("^на улучшение ", "На ")), 11, C.idleText, true)
		text(f, 16, 499, 194, 16, ("%d/%d"):format(math.min(goal.have, goal.need), goal.need), 12, C.gold).TextXAlignment = Enum.TextXAlignment.Right
		bar(f, 16, 517, 194, 11, goal.have / math.max(goal.need, 1), C.gold, C.gold2)
	end
end

-- «Награда точно» и «И одна находка» с шансами. Что выпадет, не знает и клиент.
local function findCards(parent, x, y, w, h, finds)
	for i, row in ipairs(finds) do
		local look = TIER[row.tier]
		local card = make("Frame", { Name = "Find" .. i, Position = pos(x + (i - 1) * (w + 7), y), Size = box(w, h), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 4 }, parent)
		corner(card, 12)
		gradient(card, look[1], look[2])
		stroke(card, look[3], 2)
		local side = L.low and 34 or 52
		picture(card, P.art(row.art) or row.icon, (w - side) / 2, L.low and 2 or 5, side, side, 5)
		local function line(value, top, size, bold)
			local t = label(card, { Text = value, Position = pos(2, top), Size = box(w - 4, size + 2), TextSize = size, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6,
				TextTruncate = Enum.TextTruncate.AtEnd, Font = bold and Enum.Font.GothamBlack or Enum.Font.GothamBold })
			make("UIStroke", { Color = look[2], Thickness = 1.5 }, t)
		end
		line(row.chance .. "%", h - (L.low and 26 or 36), L.low and 12 or 15, true)
		line(row.label, h - (L.low and 13 or 17), L.low and 8 or 10)
	end
end
local function reward(parent, q)
	local r = q.reward
	if not r then return end
	local yellow = rgb("FFE27A")
	if L.low then
		text(parent, 14, 128, 110, 16, "Награда точно", 12, yellow)
		local chips = make("Frame", { Name = "Chips", BackgroundTransparency = 1, Position = pos(118, 124), Size = box(120, 24), ZIndex = 4 }, parent)
		P.chips(chips, r, 22)
		text(parent, 14, 150, 222, 14, "Пойдёт " .. (r.why or "в дело"), 10, C.idleText, true)
		if r.finds then
			text(parent, 14, 166, 200, 16, "И одна находка", 12, yellow)
			findCards(parent, 13, 185, 49, 62, r.finds)
		end
		return
	end
	text(parent, 412, 16, 160, 18, "Награда точно", 13, yellow)
	for i, part in ipairs(r.parts) do
		local y = 36 + (i - 1) * 28
		picture(parent, part.name == "Coins" and P.art("coin") or part.icon, 412, y, 28, 28, 5)
		local t = text(parent, 444, y + 3, 60, 24, part.originalCount and ("<s>%d</s> %d"):format(part.originalCount, part.count) or tostring(part.count), 19)
		t.RichText = part.originalCount ~= nil
	end
	text(parent, 491, 140, 269, 16, "Пойдёт " .. (r.why or "в дело"), 12, C.idleText, true)
	if r.finds then
		text(parent, 412, 96, 78, 32, "И одна находка", 13, yellow)
		picture(parent, P.art("chest"), 414, 126, 48, 46, 5)
		findCards(parent, 491, 42, 62, 92, r.finds)
	end
end

local function action(parent, x, y, w, id)
	local q = open[id]
	if not q or q.rewardPending then return end
	if not q.tracked then
		button(parent, "Track", x, y, w, 38, "Выполнять", true).Activated:Connect(function()
			if questState then questState:FireServer("track", id) end
		end)
	elseif _G.QuestHintAvailable and _G.QuestHintAvailable(id) then
		button(parent, "Way", x, y, w, 38, "Показать путь", true).Activated:Connect(function()
			_G.QuestHintShow(id)
			_G.CloseQuestMenu()
		end)
	else
		text(parent, x, y + 10, w, 20, "Выполняется", 14, C.gold)
	end
end

local function renderDetail()
	local f = panel(L.det, "Detail", rgb("1B4A82"), rgb("123563"))
	local id = picked
	local q, state, node = open[id], Graph.state(id, done, open), Graph.byId[id]
	local about = info(id)
	local src = SOURCE[sourceOf(id)]
	local o, step, steps
	if q then o, step, steps = P.objective(q) end
	local goalText = o and (o.label or "") or about.body
	if o and steps > 1 then goalText = ("%s  (%d из %d)"):format(goalText, step, steps) end
	local have, need = tonumber(o and o.progress) or 0, math.max(tonumber(o and o.goal) or 1, 1)
	local status = state == "done" and "Сделано" or state == "locked" and ("Откроется " .. (node and node.when or "позже")) or nil

	local side = L.low and 56 or 112
	local tile = make("Frame", { Position = pos(L.low and 12 or 16, L.low and 12 or 18), Size = box(side, side), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 3 }, f)
	if state ~= "locked" then glow(f, L.low and 40 or 72, L.low and 40 or 74, side * 1.7, C.gold, 2, 0.6) end
	corner(tile, math.floor(side * 0.2))
	gradient(tile, state == "locked" and LOOK.locked[1] or rgb("FFF3B8"), state == "locked" and LOOK.locked[2] or C.gold2)
	stroke(tile, state == "locked" and C.track or C.goldEdge, 4)
	if P.art("rays") and state ~= "locked" then
		corner(picture(tile, P.art("rays"), 0, 0, side, side, 2, { ScaleType = Enum.ScaleType.Crop, ImageTransparency = 0.45 }), math.floor(side * 0.2))
	end
	icon(tile, id, q).ZIndex = 3
	-- выбранное дело обведено золотом, как в макете
	if state ~= "locked" then f:FindFirstChildOfClass("UIStroke").Color = C.gold end

	if L.low then
		text(f, 80, 8, 150, 14, src[2], 11, src[1], true)
		text(f, 80, 23, 158, 36, about.title, 15)
		text(f, 14, 76, 222, 28, goalText, 12, C.idleText, true)
		if status then
			text(f, 14, 112, 220, 34, status, 13, state == "done" and C.green or C.gold)
			stranger(f, 12, 160, 46)
			speech(f, 64, 154, 174, 62, id, 11)
			if node and node.gives and state ~= "done" then text(f, 14, 232, 220, 18, "Появится: " .. node.gives, 13, C.gold) end
			return
		end
		bar(f, 14, 109, 166, 10, have / need)
		text(f, 188, 105, 50, 18, ("%d/%d"):format(have, need), 13)
		reward(f, q)
		speech(f, 12, 252, 222, 36, id, 9)
		action(f, 12, 292, 222, id)
		return
	end
	text(f, 148, 14, 260, 26, about.title, 21)
	text(f, 148, 42, 250, 16, src[2], 12, src[1], true)
	text(f, 148, 60, 250, 36, goalText, 13, C.idleText, true)
	if status then
		text(f, 148, 104, 330, 40, status, 16, state == "done" and C.green or C.gold)
		if node and node.gives and state ~= "done" then
			text(f, 491, 60, 250, 20, "Появится: " .. node.gives, 15, C.gold)
			picture(f, P.art(node.givesArt), 491, 84, 72, 72, 5)
		end
		return
	end
	bar(f, 148, 106, 196, 14, have / need)
	text(f, 352, 103, 56, 20, ("%d/%d"):format(have, need), 15)
	action(f, 148, 130, 176, id)
	reward(f, q)
	if node and node.gives then text(f, 491, 156, 269, 18, "Появится: " .. node.gives, 12, C.gold) end
end

local function fit()
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	L = view.Y < 520 and LOW or WIDE
	window.Size = box(L.w, L.h)
	return math.clamp(math.min((view.Y - TOP - 14) / L.h, (view.X - 24) / L.w), 0.5, 1.15)
end

function render()
	-- Узел под выделением геймпада перерисовка уничтожает: вернём выбор туда же.
	local selected = GuiService.SelectedObject
	local keep = selected and selected:IsDescendantOf(body) and selected.Name
	scale.Scale = fit()
	chapter = chapter or Graph.chapterFor(done, open)
	if not picked then
		for _, node in ipairs(Graph.CHAPTERS[chapter].nodes) do
			local state = Graph.state(node.id, done, open)
			if state == "now" then picked = node.id break end
			if state == "open" then picked = picked or node.id end
		end
		for _, q in ipairs(extra) do if q.tracked then picked = q.id end end
		picked = picked or Graph.CHAPTERS[chapter].nodes[1].id
	end
	body:ClearAllChildren()
	if not L.low then renderWho() end
	renderMap()
	renderDetail()
	if keep then GuiService.SelectedObject = body:FindFirstChild(keep, true) or close end
end

local function accept(payload)
	last, open, done, extra = payload, {}, {}, {}
	local tracked
	for _, id in ipairs(payload.done or {}) do done[id] = true end
	for _, q in ipairs(payload.quests or {}) do
		if not q.completed or q.rewardPending then
			open[q.id] = q
			if q.tracked then tracked = q.id end
			if not Graph.byId[q.id] then table.insert(extra, q) end
		end
	end
	-- Новое текущее дело — показываем его; просто прогресс выбор не сбивает.
	if tracked ~= seenTracked then
		seenTracked, picked, chapter = tracked, nil, nil
	elseif picked and not Graph.byId[picked] and not open[picked] then
		picked = nil
	end
end

local function openMenu()
	if isOpen then return end
	isOpen = true
	picked, chapter = nil, nil
	if questState then questState:FireServer("getState") end
	render()
	gui.Enabled = true
	local full = scale.Scale
	scale.Scale = full * 0.9
	tween(scale, 0.22, { Scale = full }, Enum.EasingStyle.Back)
end
local function closeMenu()
	isOpen = false
	gui.Enabled = false
	body:ClearAllChildren()
end
_G.OpenQuestMenu, _G.CloseQuestMenu = openMenu, closeMenu
close.Activated:Connect(closeMenu)
dim.Activated:Connect(closeMenu)

local function blocked()
	for _, key in ipairs({ "PhoneScreenGui", "BuildingScreenGui", "DeathScreenGui", "CutsceneScreenGui", "MerchantShopScreenGui" }) do
		local other = _G[key]
		if other and other:IsA("ScreenGui") and other.Enabled then return true end
	end
	return false
end
UserInputService.InputBegan:Connect(function(input, processed)
	local key = input.KeyCode
	if isOpen and (key == Enum.KeyCode.Escape or key == Enum.KeyCode.ButtonB) then return closeMenu() end
	if processed then return end
	if key == Enum.KeyCode.J then
		if isOpen then closeMenu() elseif not blocked() then openMenu() end
	elseif key == Enum.KeyCode.DPadLeft and not isOpen and not GuiService.SelectedObject and not blocked() then
		openMenu()   -- внутри открытого окна крестовина ходит по кнопкам
	end
end)
local camera = workspace.CurrentCamera
if camera then
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if isOpen then render() end
	end)
end

questState = ReplicatedStorage:WaitForChild("QuestState", 30)
if questState then
	questState.OnClientEvent:Connect(function(action, payload)
		if type(payload) ~= "table" then return end
		if action == "book" then book = payload return end
		if action ~= "state" then return end
		accept(payload)
		if isOpen then render() end
	end)
	questState:FireServer("getState")
else
	warn("[QuestMenu] нет QuestState: журнал пуст")
end
