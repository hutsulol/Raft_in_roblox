--------------------------------------------------------------------
-- ClassStands.client.lua (лобби)
-- Классы за Robux стоят в стороне от дорожки, живые. Нажал на персонажа
-- (или E рядом) — открывается меню классов сразу на нём.
-- Кто стоит, решает WeaponUpgradeConfig.Classes: все классы с полем robux.
-- Всё локальное: сервер не нагружается, подпись у каждого своя.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Build = require(ReplicatedStorage:WaitForChild("ClassStandBuild"))
local Figure = require(ReplicatedStorage:WaitForChild("ClassFigure"))
local Windows = require(ReplicatedStorage:WaitForChild("LobbyWindows"))
local player = Players.LocalPlayer

local INK = Color3.fromRGB(20, 24, 36)
local NEAR = 16
local FAR = 130      -- дальше не анимируем

local folder = Instance.new("Folder")
folder.Name = "ClassStands"
folder.Parent = workspace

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

local stands = {}
local function refresh()
	local chosen = Config.selectedClassOf(player)
	for id, s in pairs(stands) do
		local level = Config.classLevelOf(player, id)
		if chosen == id then s.info.Text = "ТВОЙ КЛАСС"
		elseif level > 0 then s.info.Text = "КУПЛЕН"
		else s.info.Text = "\u{E002} " .. s.class.robux end   -- значок Robux в шрифте Roblox
		s.info.TextColor3 = level > 0 and Theme.success or Theme.gold
	end
end

local function open(id) Windows.open("Classes", id) end

ReplicatedStorage:WaitForChild("ClassFigures", 60)
local slot = 0
for _, class in ipairs(Config.Classes) do
	local model, at = nil, nil
	local fig = class.robux and Figure.new(class.id, Build.SCALE)
	if fig then
		slot += 1
		model, at = Build.build(class.id, slot, Color3.fromHex(class.color))
	end
	if model then
		model.Parent = folder
		fig.place(at)
		fig.model.Parent = model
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
		light.Adornee, light.Enabled = fig.model, false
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
		stands[class.id] = { class = class, info = info, fig = fig, zone = zone, gui = gui, prompt = prompt }
	end
end
refresh()
player.AttributeChanged:Connect(function(n)
	if n == Config.CLASS_SELECTED_ATTR or string.sub(n, 1, #Config.CLASS_LEVEL_PREFIX) == Config.CLASS_LEVEL_PREFIX then refresh() end
end)

-- анимация фигур, только когда камера рядом
game:GetService("RunService").PreSimulation:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local now = os.clock()
	for _, s in pairs(stands) do
		if (cam.CFrame.Position - s.zone.Position).Magnitude < FAR then s.fig.step(now) end
	end
end)

-- подошёл — персонаж показывает свой приём; пока открыто меню, подсказки не мешают
while true do
	task.wait(0.4)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local busy = _G.LobbyCameraOwner ~= nil
	for _, s in pairs(stands) do
		s.prompt.Enabled = not busy
		s.gui.Enabled = not busy
		local near = root ~= nil and (root.Position - s.zone.Position).Magnitude < NEAR
		if near and not s.near then s.fig.play("Show_Ability") end
		s.near = near
	end
end
