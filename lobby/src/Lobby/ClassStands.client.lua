--------------------------------------------------------------------
-- ClassStands.client.lua (лобби)
-- На поляне стоит один донатный персонаж с аурой: над ним имя и кнопка с ценой.
-- Кнопка и E покупают прямо на месте, нажатие на самого персонажа открывает
-- его в меню классов. Кто стоит и где — ClassStandBuild. Всё локальное.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local Theme = require(ReplicatedStorage:WaitForChild("LobbyMenuTheme"))
local Build = require(ReplicatedStorage:WaitForChild("ClassStandBuild"))
local Figure = require(ReplicatedStorage:WaitForChild("ClassFigure"))
local Aura = require(ReplicatedStorage:WaitForChild("ClassAura"))
local Purchase = require(ReplicatedStorage:WaitForChild("ClassPurchase"))
local Windows = require(ReplicatedStorage:WaitForChild("LobbyWindows"))
local player = Players.LocalPlayer

local INK = Color3.fromRGB(20, 24, 36)
local ROBUX = "\u{E002} "   -- значок Robux в шрифте Roblox
local NEAR = 16
local FAR = 130      -- дальше не анимируем

ReplicatedStorage:WaitForChild("ClassFigures", 60)
local class = Config.ClassById[Build.CLASS]
local fig = class and Figure.new(class.id, Build.SCALE)
if not fig then return end

local folder = Instance.new("Folder")
folder.Name = "ClassStands"
folder.Parent = workspace

-- землю меряем лучом: берег может прийти позже нас
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
local hit
for _ = 1, 20 do
	local skip = { folder }
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(skip, p.Character) end end
	params.FilterDescendantsInstances = skip
	hit = workspace:Raycast(Vector3.new(Build.X, Build.GROUND + 9, Build.Z), Vector3.new(0, -14, 0), params)
	if hit then break end
	task.wait(0.5)
end
local floor = Build.floor(hit and hit.Position.Y)
fig.place(floor)
fig.model.Parent = folder
local aura = Aura.new(class.id, folder, floor, Build.SCALE)

-- невидимая зона нажатия больше самого персонажа: с телефона так проще попасть
local zone = Instance.new("Part")
zone.Name, zone.Size, zone.Transparency = "Press", Vector3.new(6, 8, 4), 1
zone.CFrame = floor * CFrame.new(0, 4, 0)
zone.Anchored, zone.CanCollide, zone.CanTouch, zone.CastShadow = true, false, false, false
zone.Parent = folder

---------------------------------------------------------------- имя и цена

local gui = Instance.new("BillboardGui")
gui.Name, gui.Adornee, gui.ResetOnSpawn = "ClassOffer", zone, false
gui.Size = UDim2.fromScale(9, 3.9)
gui.StudsOffsetWorldSpace = Vector3.new(0, 6.6, 0)
gui.MaxDistance, gui.LightInfluence, gui.Active = 110, 0, true
gui.Parent = player:WaitForChild("PlayerGui")   -- в мире кнопка на табличке не нажимается

local function stroke(parent, thickness, color, mode)
	local s = Instance.new("UIStroke")
	s.Thickness, s.Color, s.ApplyStrokeMode, s.LineJoinMode = thickness, color, mode, Enum.LineJoinMode.Round
	s.Parent = parent
end
local function text(parent, at, size, value)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.FontFace, l.TextScaled = 1, Theme.numberFont, true
	l.TextColor3, l.Text = Color3.new(1, 1, 1), value
	l.Position, l.Size = at, size
	l.Parent = parent
	stroke(l, 1.5, INK, Enum.ApplyStrokeMode.Contextual)
	return l
end
text(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.4), class.name)

local button = Instance.new("TextButton")
button.Text, button.AutoButtonColor, button.BorderSizePixel = "", false, 0
button.AnchorPoint = Vector2.new(0.5, 0.5)
button.Position, button.Size = UDim2.fromScale(0.5, 0.72), UDim2.fromScale(0.72, 0.46)
button.Parent = gui
local round = Instance.new("UICorner")
round.CornerRadius = UDim.new(0.26, 0)
round.Parent = button
stroke(button, 2, Color3.new(1, 1, 1), Enum.ApplyStrokeMode.Border)
local caption = text(button, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), "")

local prompt = Instance.new("ProximityPrompt")
prompt.Name = "ClassStandPrompt"
prompt.ObjectText = class.name
prompt.KeyboardKeyCode, prompt.MaxActivationDistance = Enum.KeyCode.E, 11
prompt.RequiresLineOfSight = false
prompt.Parent = zone

local LOOK = {
	mine = { Color3.fromRGB(74, 94, 112), "ТВОЙ КЛАСС", "Посмотреть" },
	select = { Color3.fromRGB(46, 132, 232), "ВЫБРАТЬ", "Выбрать" },
	robux = { Color3.fromRGB(58, 176, 36), ROBUX .. class.robux, "Купить" },
	soon = { Color3.fromRGB(58, 176, 36), ROBUX .. class.robux, "Купить" },
}
local function refresh()
	local look = LOOK[Purchase.state(player, class)]
	button.BackgroundColor3, caption.Text, prompt.ActionText = look[1], look[2], look[3]
end
refresh()
player.AttributeChanged:Connect(function(n)
	if n == Config.CLASS_SELECTED_ATTR or n == Config.CLASS_LEVEL_PREFIX .. class.id then
		refresh()
		if Purchase.state(player, class) == "mine" then fig.play("Show_Ability") end
	end
end)

local function look() Windows.open("Classes", class.id) end
local busy, base = false, button.Size
local function buy()
	if busy then return end
	if Purchase.state(player, class) == "mine" then return look() end
	busy = true
	button.Size = UDim2.fromScale(base.X.Scale * 0.92, base.Y.Scale * 0.92)
	TweenService:Create(button, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = base }):Play()
	local ok, err = Purchase.act(player, class)
	if not ok then
		caption.Text = string.upper(tostring(err or "ОШИБКА"))
		button.BackgroundColor3 = LOOK.mine[1]
		task.wait(1.4)
		refresh()
	end
	busy = false
end
button.Activated:Connect(buy)
prompt.Triggered:Connect(buy)

local click = Instance.new("ClickDetector")
click.MaxActivationDistance = 60
click.Parent = zone
click.MouseClick:Connect(look)

---------------------------------------------------------------- жизнь

game:GetService("RunService").PreSimulation:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - zone.Position).Magnitude > FAR then return end
	local now = os.clock()
	fig.step(now)
	if aura then aura.step(now) end
end)

-- подошёл — персонаж показывает свой приём; пока открыто меню, подсказки не мешают
local wasNear = false
while true do
	task.wait(0.4)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local free = _G.LobbyCameraOwner == nil
	prompt.Enabled, gui.Enabled = free, free
	local near = root ~= nil and (root.Position - zone.Position).Magnitude < NEAR
	if near and not wasNear then fig.play("Show_Ability") end
	wasNear = near
end
