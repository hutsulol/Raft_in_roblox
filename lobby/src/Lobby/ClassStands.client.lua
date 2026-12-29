--------------------------------------------------------------------
-- ClassStands.client.lua (лобби)
-- Персонажи классов стоят у дорожки в своих позах. Нажал на персонажа
-- (или E рядом) — открывается меню классов сразу на нём.
-- Кто стоит, решает WeaponUpgradeConfig.Classes: сначала классы с полем
-- robux (платные), потом остальные. Новый класс встанет сам, ему нужна
-- только модель (ClassStandBuild.LOOK).
-- Всё локальное: сервер не нагружается, подпись у каждого своя.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Build = require(ReplicatedStorage:WaitForChild("ClassStandBuild"))
local player = Players.LocalPlayer

local COIN = "rbxassetid://91804834134790"
local WAVE = { [Enum.HumanoidRigType.R6] = "rbxassetid://128777973", [Enum.HumanoidRigType.R15] = "rbxassetid://507770239" }
local INK = Color3.fromRGB(20, 24, 36)
local NEAR = 16

local folder = Instance.new("Folder")
folder.Name = "ClassStands"
folder.Parent = workspace

local function order()
	local list = table.clone(Config.Classes)
	local place = {}
	for i, c in ipairs(list) do place[c] = i end
	table.sort(list, function(a, b)
		local pa, pb = a.robux and 0 or 1, b.robux and 0 or 1
		if pa ~= pb then return pa < pb end
		return place[a] < place[b]
	end)
	return list
end

local function source(id)
	for _, name in ipairs((Build.LOOK[id] or { models = { id } }).models) do
		local m = ReplicatedStorage:FindFirstChild(name) or workspace:FindFirstChild(name)
		if m and m:IsA("Model") then return m end
	end
	return nil
end

-- стоит на месте, анимируется; скрипты и столкновения не нужны
local function figure(id, at, parent)
	local src = source(id)
	if not src then warn("[Классы в лобби] нет модели для " .. id) return nil end
	src.Archivable = true
	local m = src:Clone()
	m.Name = "Figure"
	local idle
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Animation") and not idle and d.AnimationId ~= "" and not d:FindFirstAncestorWhichIsA("BaseScript") then idle = d.AnimationId end
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then d:Destroy()
		elseif d:IsA("BasePart") then d.CanCollide, d.CanTouch, d.Massless, d.Anchored = false, false, true, false end
	end
	local hum, root = m:FindFirstChildOfClass("Humanoid"), m:FindFirstChild("HumanoidRootPart")
	if not (hum and root) then m:Destroy() return nil end
	m.PrimaryPart = root
	root.Anchored = true
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	m:ScaleTo(Build.SCALE)
	local lift = hum.RigType == Enum.HumanoidRigType.R6 and 3 * Build.SCALE or hum.HipHeight + root.Size.Y / 2
	m:PivotTo(at * CFrame.new(0, lift, 0))
	m.Parent = parent
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	local function track(animId, priority, looped)
		local a = Instance.new("Animation")
		a.AnimationId = animId
		local ok, t = pcall(animator.LoadAnimation, animator, a)
		if not ok then return nil end
		t.Priority, t.Looped = priority, looped
		return t
	end
	local pose = idle and track(idle, Enum.AnimationPriority.Idle, true)
	if pose then pose:Play(0.2) end
	return m, track(WAVE[hum.RigType], Enum.AnimationPriority.Action, false)
end

local function label(parent, size, y, h, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = Theme.numberFont
	l.TextSize, l.TextColor3 = size, color or Color3.new(1, 1, 1)
	l.Position, l.Size = UDim2.new(0, 0, 0, y), UDim2.new(1, 0, 0, h)
	l.Parent = parent
	local s = Instance.new("UIStroke")
	s.Thickness, s.Color = 4, INK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual   -- текст
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = l
	return l
end

local function price(n)
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (s:gsub("^ ", ""))
end

local stands = {}
local function refresh()
	local chosen = Config.selectedClassOf(player)
	for id, s in pairs(stands) do
		local level = Config.classLevelOf(player, id)
		local cost = Config.classPriceFor(s.class, 0)
		s.coin.Visible = level == 0 and not s.class.robux
		if chosen == id then s.info.Text = "ТВОЙ КЛАСС"
		elseif level > 0 then s.info.Text = "КУПЛЕН"
		elseif s.class.robux then s.info.Text = "\u{E002} " .. price(s.class.robux)   -- значок Robux в шрифте Roblox
		else s.info.Text = "   " .. price(cost or 0) end
		s.info.TextColor3 = level > 0 and Theme.success or Theme.gold
	end
end

local function open(id)
	-- одно меню за раз, как у нижней панели
	for _, key in ipairs({ "Weapons" }) do
		local close = _G["CloseLobbyMenu_" .. key]
		if type(close) == "function" then close() end
	end
	local fn = _G.OpenLobbyMenu_Classes
	if type(fn) == "function" then fn(id) else warn("[Классы в лобби] меню классов ещё не готово") end
end

local slot = 0
for _, class in ipairs(order()) do
	local model, at = nil, nil
	if source(class.id) then
		slot += 1
		model, at = Build.build(class.id, slot)
	end
	if model then
		model.Parent = folder
		local fig, wave = figure(class.id, at, model)
		local gui = Instance.new("BillboardGui")
		gui.Name = "ClassLabel"
		gui.Size = UDim2.fromScale(8, 3)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 6.1, 0)
		gui.MaxDistance = 90
		gui.LightInfluence = 0
		gui.Parent = model
		local canvas = Instance.new("Frame")
		canvas.BackgroundTransparency = 1
		canvas.Size = UDim2.fromScale(1, 1)
		canvas.Parent = gui
		local name = label(canvas, 40, 0, 0)
		name.Size, name.TextScaled = UDim2.fromScale(1, 0.52), true
		name.Text = class.name
		local info = label(canvas, 34, 0, 0, Theme.gold)
		info.Position, info.Size, info.TextScaled = UDim2.fromScale(0, 0.54), UDim2.fromScale(1, 0.44), true
		local coin = Instance.new("ImageLabel")
		coin.BackgroundTransparency, coin.Image = 1, COIN
		coin.AnchorPoint, coin.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.22, 0.76)
		coin.Size, coin.SizeConstraint = UDim2.fromScale(0.42, 0.42), Enum.SizeConstraint.RelativeYY
		coin.Parent = canvas

		-- невидимая зона нажатия больше самого персонажа: с телефона так проще попасть
		local zone = Instance.new("Part")
		zone.Name, zone.Size, zone.Transparency = "Press", Vector3.new(6.4, 9, 4), 1
		zone.CFrame = at * CFrame.new(0, 4.5, 0)
		zone.Anchored, zone.CanCollide, zone.CanTouch, zone.CastShadow = true, false, false, false
		zone.Parent = model
		gui.Adornee = zone   -- не подставка: она лежачий цилиндр, и смещение вверх уходит вбок
		local click = Instance.new("ClickDetector")
		click.MaxActivationDistance = 60
		click.Parent = zone
		local light = Instance.new("Highlight")
		light.Adornee, light.Enabled = fig, false
		light.FillTransparency, light.OutlineColor = 1, Color3.new(1, 1, 1)
		light.DepthMode = Enum.HighlightDepthMode.Occluded
		light.Parent = model
		click.MouseHoverEnter:Connect(function() light.Enabled = true end)
		click.MouseHoverLeave:Connect(function() light.Enabled = false end)
		click.MouseClick:Connect(function() open(class.id) end)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ClassStandPrompt"
		prompt.ActionText, prompt.ObjectText = "Посмотреть", class.name
		prompt.KeyboardKeyCode, prompt.MaxActivationDistance = Enum.KeyCode.E, 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = model.PrimaryPart
		prompt.Triggered:Connect(function() open(class.id) end)
		stands[class.id] = { class = class, info = info, coin = coin, wave = wave, zone = zone, gui = gui, prompt = prompt }
	end
end
refresh()
player.AttributeChanged:Connect(function(n)
	if n == Config.CLASS_SELECTED_ATTR or string.sub(n, 1, #Config.CLASS_LEVEL_PREFIX) == Config.CLASS_LEVEL_PREFIX then refresh() end
end)

-- подошёл — персонаж машет рукой; пока открыто меню, подсказки не мешают
while true do
	task.wait(0.4)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local busy = _G.LobbyCameraOwner ~= nil
	for _, s in pairs(stands) do
		s.prompt.Enabled = not busy
		s.gui.Enabled = not busy
		local near = root ~= nil and (root.Position - s.zone.Position).Magnitude < NEAR
		if near and not s.near and s.wave then s.wave:Play(0.15) end
		s.near = near
	end
end
