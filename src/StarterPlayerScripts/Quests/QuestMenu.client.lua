local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
--[[
	ЖУРНАЛ ЗАДАНИЙ — маленькое окно вместо прежнего списка на пол-экрана:
	  • текущее дело крупно: что сделать, прогресс, награда и на что она;
	  • «Дальше» — одна строка о следующем;
	  • копилка капитана: сколько монет до ближайшего улучшения плота;
	  • «Ещё» — остальные открытые дела плитками, касание переключает трекер.
	Длинных описаний нет намеренно (владелец: квесты должны выглядеть легко).

	Данные — RemoteEvent QuestState (quests, nextUp, goal), наружу уходят только
	getState и track. Награды сервер выдаёт сам, кнопки «забрать» нет.
	Открыть: кнопка «Квесты», J, крестовина влево. Закрыть: крестик, касание мимо, Esc, B.
	Наружу: _G.OpenQuestMenu(), _G.CloseQuestMenu(), _G.QuestMenuScreenGui.
	Макет с теми же числами — docs/quests/quests.html.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local P = require(ReplicatedStorage:WaitForChild("QuestPresentation"))
local C, make, corner, stroke, gradient, label, tween = P.C, P.make, P.corner, P.stroke, P.gradient, P.label, P.tween

local WIDTH, PAD, GAP = 400, 14, 8
local INNER = WIDTH - PAD * 2
local TILE = 50   -- на экране 667×375 окно ужимается до 0.9: палец всё ещё попадает

local gui = make("ScreenGui", { Name = "QuestMenuGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 110,
	Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
_G.QuestMenuScreenGui = gui
local dim = make("TextButton", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(), Text = "",
	BackgroundTransparency = 0.6, AutoButtonColor = false, Selectable = false }, gui)
-- Active: касание по самому окну не должно проваливаться в затемнение и закрывать его.
local window = make("Frame", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(WIDTH, 300), BackgroundColor3 = C.white, BorderSizePixel = 0, Active = true, ZIndex = 2 }, gui)
corner(window, 18)
stroke(window, C.border, 4)
gradient(window, C.top, C.bottom)
local scale = make("UIScale", {}, window)
label(window, { Text = "Задания", Position = UDim2.fromOffset(PAD + 2, 10), Size = UDim2.fromOffset(240, 34), TextSize = 21 })

-- Крестик 34, под пальцем 50 — как «?» на трекере.
local close = make("TextButton", { Name = "Close", Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(WIDTH - 54, 2),
	Size = UDim2.fromOffset(50, 50), ZIndex = 3 }, window)
do
	local face = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 3 }, close)
	corner(face, 10)
	stroke(face, C.redEdge, 3)
	gradient(face, C.red, C.red2)
	for _, turn in ipairs({ 45, -45 }) do
		corner(make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = turn,
			Size = UDim2.fromOffset(16, 4), BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 4 }, face))
	end
end

local body = make("Frame", { Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(PAD, 52),
	Size = UDim2.fromOffset(INNER, 0) }, window)

local questState
local last = {}      -- последний снимок сервера
local isOpen = false

local function block(y, height, color, transparency)
	local f = make("Frame", { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(INNER, height), BackgroundColor3 = color,
		BackgroundTransparency = transparency or 0, BorderSizePixel = 0 }, body)
	corner(f, 13)
	return f
end
local function tile(parent, x, y, size, q, level)
	local f = make("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size), BackgroundColor3 = C.dark, BorderSizePixel = 0 }, parent)
	corner(f, math.floor(size * 0.26))
	P.icon(f, q, level)
	return f
end
local function bar(parent, x, y, width, value)
	local track = make("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, 9), BackgroundColor3 = C.track, BorderSizePixel = 0 }, parent)
	corner(track)
	local fill = make("Frame", { Size = UDim2.fromScale(math.clamp(value, 0, 1), 1), BackgroundColor3 = C.white, BorderSizePixel = 0 }, track)
	corner(fill)
	return fill
end

local function current(q)
	local f = block(0, 118, C.block)
	stroke(f, C.blockEdge, 2)
	tile(f, 10, 10, 60, q)
	local o, step, steps = P.objective(q)
	local done, goal = tonumber(o and o.progress) or 0, tonumber(o and o.goal) or 1
	label(f, { Text = q.title or q.id, Position = UDim2.fromOffset(82, 8), Size = UDim2.fromOffset(steps > 1 and 206 or 280, 22), TextSize = 17,
		TextTruncate = Enum.TextTruncate.AtEnd })
	if steps > 1 then
		label(f, { Text = ("шаг %d из %d"):format(step, steps), Position = UDim2.fromOffset(282, 9), Size = UDim2.fromOffset(80, 20), TextSize = 11,
			Font = Enum.Font.GothamBold, TextColor3 = C.dark, TextXAlignment = Enum.TextXAlignment.Right })
	end
	label(f, { Text = o and (o.label or o.eventType) or "", Position = UDim2.fromOffset(82, 31), Size = UDim2.fromOffset(280, 18), TextSize = 13,
		Font = Enum.Font.GothamBold, TextColor3 = C.dark, TextTruncate = Enum.TextTruncate.AtEnd })
	gradient(bar(f, 82, 57, 226, done / math.max(goal, 1)), C.green, C.green2)
	label(f, { Text = ("%d/%d"):format(done, goal), Position = UDim2.fromOffset(312, 51), Size = UDim2.fromOffset(50, 20), TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right })
	local foot = make("Frame", { Position = UDim2.fromOffset(8, 78), Size = UDim2.fromOffset(INNER - 16, 32), BackgroundColor3 = C.dark,
		BackgroundTransparency = 0.15, BorderSizePixel = 0 }, f)
	corner(foot, 10)
	make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, foot)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10),
		VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, foot)
	local chips = make("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), LayoutOrder = 1 }, foot)
	P.chips(chips, q.reward, 24)
	local why = label(foot, { Text = q.reward and q.reward.why or "", Size = UDim2.new(0, 0, 1, 0), LayoutOrder = 2, TextSize = 12,
		Font = Enum.Font.GothamBold, TextColor3 = C.idleText, TextWrapped = true })
	make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, why)
	return 118
end

local function nextRow(y, nextUp, alone)
	local f = block(y, 46, C.dark, 0.55)
	local x = 14
	if nextUp.icon ~= "" or nextUp.model then
		tile(f, 7, 6, 34, nextUp)
		x = 51
	end
	label(f, { Text = alone and "Все дела сделаны" or "Дальше", Position = UDim2.fromOffset(x, 6), Size = UDim2.fromOffset(300, 14), TextSize = 11,
		Font = Enum.Font.GothamBold, TextColor3 = C.idleText })
	label(f, { Text = nextUp.title, Position = UDim2.fromOffset(x, 20), Size = UDim2.fromOffset(INNER - x - 12, 20), TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd })
	return 46
end

local function goalRow(y, goal)
	local f = block(y, 52, C.dark, 0.55)
	tile(f, 7, 7, 38, goal, goal.level)
	local text = goal.why:gsub("^на улучшение", "Улучшение")
	label(f, { Text = text, Position = UDim2.fromOffset(55, 7), Size = UDim2.fromOffset(210, 18), TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd })
	label(f, { Text = ("%d/%d"):format(math.min(goal.have, goal.need), goal.need), Position = UDim2.fromOffset(INNER - 92, 7), Size = UDim2.fromOffset(80, 18),
		TextSize = 13, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Right })
	gradient(bar(f, 55, 31, INNER - 67, goal.have / math.max(goal.need, 1)), C.gold, C.gold2)
	return 52
end

local function others(y, list)
	local row = make("ScrollingFrame", { Name = "More", Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(INNER, TILE + 6), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = C.dark, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X }, body)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center }, row)
	make("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }, row)
	label(row, { Text = "Ещё", Size = UDim2.fromOffset(34, TILE), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = C.idleText })
	for i, q in ipairs(list) do
		local b = make("TextButton", { Name = q.id, Text = "", LayoutOrder = i, Size = UDim2.fromOffset(TILE, TILE), BackgroundColor3 = C.block,
			BorderSizePixel = 0 }, row)
		corner(b, 12)
		stroke(b, C.blockEdge, 2)
		P.icon(b, q)
		b.Activated:Connect(function()
			if questState then questState:FireServer("track", q.id) end
		end)
	end
	return TILE + 6
end

local function fit()
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	return math.clamp(math.min((view.Y - 30) / window.Size.Y.Offset, (view.X - 30) / WIDTH), 0.5, 1)
end

local function render()
	-- Плитку под выделением геймпада перерисовка уничтожает: вернём выбор туда же.
	local selected = GuiService.SelectedObject
	local keep = selected and selected:IsDescendantOf(body) and selected.Name
	body:ClearAllChildren()
	local tracked, rest = nil, {}
	for _, q in ipairs(last.quests or {}) do
		if q.tracked then tracked = q
		elseif not q.completed and not q.rewardPending then table.insert(rest, q) end
	end
	local y = tracked and current(tracked) + GAP or 0
	-- Следующее дело и есть улучшение из копилки: одной строки хватит.
	local same = last.goal and last.nextUp and last.nextUp.model == last.goal.model
	if last.nextUp and not same then y += nextRow(y, last.nextUp, not tracked) + GAP end
	if last.goal then y += goalRow(y, last.goal) + GAP end
	if #rest > 0 then y += others(y, rest) + GAP end
	window.Size = UDim2.fromOffset(WIDTH, 52 + y - GAP + PAD)
	scale.Scale = fit()
	if keep then GuiService.SelectedObject = body:FindFirstChild(keep, true) or close end
end

local function openMenu()
	if isOpen then return end
	isOpen = true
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
		if isOpen then scale.Scale = fit() end
	end)
end

questState = ReplicatedStorage:WaitForChild("QuestState", 30)
if questState then
	questState.OnClientEvent:Connect(function(action, payload)
		if action ~= "state" or type(payload) ~= "table" then return end
		last = payload
		if isOpen then render() end
	end)
	questState:FireServer("getState")
else
	warn("[QuestMenu] нет QuestState: журнал пуст")
end
