-- Короткая сводка под часами. Из интерактивных элементов только крестик.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if require(ReplicatedStorage:WaitForChild("BuildInfo")).isLobby() then return end
local Hud = require(ReplicatedStorage:WaitForChild("HudScale"))
local Dock = require(ReplicatedStorage:WaitForChild("HudDock"))
local Style = require(ReplicatedStorage:WaitForChild("HudStyle"))
local Layout = require(ReplicatedStorage:WaitForChild("NightSummaryLayout"))
local player = Players.LocalPlayer
local hud = player:WaitForChild("PlayerGui")
local event = ReplicatedStorage:WaitForChild("NightSummary")
local morningScreens = { "MerchantBanner", "RewardRoll", "RewardReveal", "IslandClearedGui",
	"StartIsleToastGui", "OutpostIsleToastGui", "PoisonCoveCutsceneGui" }

local gui = Instance.new("ScreenGui")
gui.Name = "NightSummaryGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 15
gui.Parent = hud

local area = Instance.new("Frame")
area.Size = UDim2.fromScale(1, 1)
area.BackgroundTransparency = 1
area.Parent = gui

local panel = Style.panel({ parent = area, size = UDim2.fromOffset(Layout.width, Layout.height) })
panel.Visible = false
for _, child in panel:GetChildren() do
	if child:IsA("UIStroke") then child.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end
end
local scale = Instance.new("UIScale", panel)
Style.label({
	parent = panel, text = "ИТОГИ НОЧИ", textSize = 21, color = Style.GOLD,
	position = UDim2.fromOffset(16, 5), size = UDim2.fromOffset(240, 36),
	xAlign = Enum.TextXAlignment.Left,
})

local close = Instance.new("TextButton")
close.Name = "Close"
close.BackgroundTransparency = 1
close.Position = UDim2.new(1, -56, 0, -4)
close.Size = UDim2.fromOffset(56, 56)
close.Font = Enum.Font.GothamBlack
close.Text = "×"
close.TextSize = 30
close.TextColor3 = Style.CREAM
close.ZIndex = 5
close.Parent = panel

local function row(index, title)
	local top = 41 + (index - 1) * Layout.row
	local label = Style.label({
		parent = panel, text = title, position = UDim2.fromOffset(16, top),
		size = UDim2.fromOffset(206, Layout.row), xAlign = Enum.TextXAlignment.Left,
	})
	local value = Style.label({
		parent = panel, position = UDim2.fromOffset(213, top), size = UDim2.fromOffset(91, Layout.row),
		xAlign = Enum.TextXAlignment.Right, color = index == 3 and Style.GOLD or Style.CREAM,
	})
	value.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint", value)
	limit.MaxTextSize = 19
	return value, label
end
local boats = row(1, "Потоплено судов")
local pirates = row(2, "Убито пиратов")
local earned = row(3, "Заработано")
local record, recordTitle = row(4, "Рекорд выживания")
local coin = Instance.new("ImageLabel")
coin.BackgroundTransparency = 1
coin.Image = "rbxassetid://93617165412571"
coin.Size = UDim2.fromOffset(22, 22)
coin.Position = UDim2.fromOffset(144, 42 + 2 * Layout.row)
coin.ZIndex = 3
coin.Parent = panel

local function enabled(name)
	local screen = hud:FindFirstChild(name)
	return screen and screen.Enabled and screen
end

local function place(height)
	local death = enabled("DeathScreenGui")
	if not gui.Enabled or (death and (death:GetAttribute("Blocking") or death:FindFirstChild("Teammate")))
		or Dock.dialogueTop() or player:GetAttribute("InCutscene") or hud:GetAttribute("RewardRevealBusy")
		or enabled("RescueGui") or enabled("QuestIntroduction") or enabled("MerchantShopGui") then
		return false
	end
	-- Эти окна живут и в паузах между показами, проверяем видимую часть.
	for _, name in morningScreens do
		local screen = enabled(name)
		if screen then
			for _, child in screen:GetChildren() do
				if child:IsA("GuiObject") and child.Visible then return false end
			end
		end
	end

	local origin, size = area.AbsolutePosition, area.AbsoluteSize
	local obstacles = {}
	local function avoid(obj)
		if not obj or not obj.Visible then return end
		local p, s = obj.AbsolutePosition - origin, obj.AbsoluteSize
		if s.X > 0 and s.Y > 0 then
			table.insert(obstacles, { x = p.X, y = p.Y, w = s.X, h = s.Y })
		end
	end
	local clock = enabled("DayCounterUI")
	local time = clock and clock:FindFirstChild("TimeRow")
	if time and time:FindFirstChild("Gain") then return false end
	avoid(clock and clock:FindFirstChild("DayNight"))
	avoid(time)
	local hp = enabled("RaftHealthHUD")
	avoid(hp and hp:FindFirstChildOfClass("Frame"))
	local tracker = enabled("QuestTrackerGui")
	avoid(tracker and tracker:FindFirstChild("Tracker"))
	local island = enabled("IslandQuestGui")
	avoid(island and island:FindFirstChild("Card"))
	local notices = enabled("NotificationCenter")
	local stack = notices and notices:FindFirstChild("Stack")
	if stack then
		for _, child in stack:GetChildren() do
			if child:IsA("GuiObject") then avoid(child) end
		end
	end

	local hotbar = Dock.hotbarTop()
	local bottom = hotbar and math.min(size.Y, hotbar - origin.Y) or size.Y
	local x, y, factor = Layout.place(size.X, bottom, height, Hud.toastFactor(), obstacles)
	if not x then return false end
	scale.Scale = factor
	panel.Position = UDim2.fromOffset(x, y)
	return true
end

local connection
local function hide()
	if connection then connection:Disconnect() end
	connection = nil
	panel.Visible = false
end
close.Activated:Connect(hide)

event.OnClientEvent:Connect(function(data)
	hide()
	boats.Text = tostring(data.boats)
	pirates.Text = tostring(data.pirates)
	earned.Text = "+" .. tostring(data.earned)
	local hasRecord = data.record ~= nil and data.record > 0
	recordTitle.Visible, record.Visible = hasRecord, hasRecord
	record.Text = hasRecord and (data.record .. " дн.") or ""
	local height = hasRecord and Layout.height or Layout.height - Layout.row
	panel.Size = UDim2.fromOffset(Layout.width, height)

	-- Отсчитываем только видимые секунды. После длинной сцены итог уже неактуален.
	local remaining, deadline = 5, os.clock() + 18
	connection = RunService.RenderStepped:Connect(function(dt)
		if remaining <= 0 or os.clock() >= deadline then hide() return end
		panel.Visible = place(height)
		if panel.Visible then remaining -= dt end
	end)
end)
