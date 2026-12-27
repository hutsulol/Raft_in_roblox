-- Экран спасения: упавший видит кровотечение и секунды, товарищи — табличку над
-- телом, несущий — подсказку про кровать. Правила считает RescueSystem.server.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local Hud = require(RS:WaitForChild("HudScale"))
local Pad = require(RS:WaitForChild("GamepadInput"))
local remote = RS:WaitForChild("RescueAction")
local me = Players.LocalPlayer
local FONT = Font.new(Font.fromEnum(Enum.Font.Nunito).Family, Enum.FontWeight.Heavy)
local RED, WHITE, GREEN = Color3.fromHex("E0302A"), Color3.new(1, 1, 1), Color3.fromHex("5CF03C")

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end
local function label(parent, y, h, size)
	local t = make("TextLabel", { BackgroundTransparency = 1, FontFace = FONT, TextSize = size, TextColor3 = WHITE,
		Text = "", TextWrapped = true, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h) }, parent)
	make("UIStroke", { Thickness = 2.5, Color = Color3.fromHex("1B0B10") }, t)
	return t
end
local function button(parent, y, w, color)
	local b = make("TextButton", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.fromOffset(w, 48), BackgroundColor3 = color, FontFace = FONT, TextSize = 20, TextColor3 = WHITE }, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
	return b
end

local gui = make("ScreenGui", { Name = "RescueGui", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 900, Enabled = false }, me:WaitForChild("PlayerGui"))
local shade = make("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.fromHex("5A0A0A") }, gui)
make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.45, 1), NumberSequenceKeypoint.new(1, 0.1) }) }, shade)
local panel = make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.fromOffset(460, 210) }, gui)
make("UIScale", { Scale = Hud.isPhone() and 0.75 or 1 }, panel)
local title = label(panel, 0, 36, 30)
local count = label(panel, 36, 62, 58)
local note = label(panel, 98, 52, 19)
local act = button(panel, 156, 246, Color3.fromHex("3B3F4D"))
local mode, holding
act.Activated:Connect(function() remote:FireServer(mode) end)
UIS.InputBegan:Connect(function(input, busy)
	if busy then return end
	local padB = input.KeyCode == Enum.KeyCode.ButtonB
	if mode == "drop" and (input.KeyCode == Enum.KeyCode.X or padB) then
		remote:FireServer("drop")
	elseif mode == "giveup" and padB then
		local press = {}
		holding = press
		local char = me.Character
		task.delay(1, function()
			if holding == press and mode == "giveup" and me.Character == char then
				holding = nil
				remote:FireServer("giveup")
			end
		end)
	end
end)
UIS.InputEnded:Connect(function(input) if input.KeyCode == Enum.KeyCode.ButtonB then holding = nil end end)
UIS.WindowFocusReleased:Connect(function() holding = nil end)
UIS.GamepadDisconnected:Connect(function() holding = nil end)

-- Dead запрещает каждый клиент и у всех персонажей: иначе экран товарища, увидев
-- здоровье 0, отключает упавшему суставы, и тело остаётся в море, а плот уезжает
local function bind(player, char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then return end
	local function apply()
		hum:SetStateEnabled(Enum.HumanoidStateType.Dead, char:GetAttribute("RescueOn") ~= true)
		if player == me and char:GetAttribute("RescueOn") == false and hum.Health <= 0 then
			hum:ChangeState(Enum.HumanoidStateType.Dead)
		end
	end
	apply()
	char:GetAttributeChangedSignal("RescueOn"):Connect(apply)
end
local function follow(player)
	player.CharacterAdded:Connect(function(char) bind(player, char) end)
	if player.Character then task.spawn(bind, player, player.Character) end
end
Players.PlayerAdded:Connect(follow)
for _, p in Players:GetPlayers() do follow(p) end

local tags = {}
local function drawTag(p, char, state)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local t = tags[p]
	if not (state and root) then
		if t then t.gui:Destroy() tags[p] = nil end
		return
	end
	if not t or t.gui.Adornee ~= root then
		if t then t.gui:Destroy() end
		local g = make("BillboardGui", { Name = "RescueTag", Adornee = root, AlwaysOnTop = true, ResetOnSpawn = false,
			Size = UDim2.fromOffset(220, 60), StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0), MaxDistance = 400 }, gui.Parent)
		t = { gui = g, name = label(g, 0, 26, 20), left = label(g, 26, 32, 26) }
		tags[p] = t
	end
	t.name.Text = p.DisplayName
	if state == "carried" or state == "bed" then
		t.left.Text, t.left.TextColor3 = state == "bed" and "Приходит в себя" or "Кровь остановлена", GREEN
	else
		t.left.Text, t.left.TextColor3 = (char:GetAttribute("RescueLeft") or 0) .. " с", RED
	end
end

local function hasBed()
	local raft = workspace:FindFirstChild("Raft")
	for _, bed in raft and raft:GetChildren() or {} do
		if bed.Name == "Bed" and not bed:GetAttribute("Broken") then return true end
	end
	return false
end

local since = 0
Run.Heartbeat:Connect(function(dt)
	since += dt
	if since < 0.1 then return end
	since = 0
	for _, p in Players:GetPlayers() do
		if p ~= me then drawTag(p, p.Character, p.Character and p.Character:GetAttribute("RescueState")) end
	end
	for p in tags do if not p.Parent then drawTag(p) end end

	local char = me.Character
	local state = char and char:GetAttribute("RescueState")
	local friend = char and char:GetAttribute("RescueCarrying")
	gui.Enabled = state ~= nil or friend ~= nil
	mode = nil
	if state then
		-- своё тело поднять нельзя: подсказку у себя прячем
		local prompt = char:FindFirstChild("RescuePrompt", true)
		if prompt then prompt.Enabled = false end
		shade.Visible, act.Visible = true, state ~= "bed"
		mode = state ~= "bed" and "giveup" or nil
		act.Text = Pad.active() and "Сдаться (держи B 1 с)" or "Сдаться"
		local left = char:GetAttribute("RescueLeft") or 0
		if state == "carried" or state == "bed" then
			title.Text, count.TextColor3 = "Кровь остановлена", GREEN
			count.Text = state == "bed" and "Лечение" or left .. " с"
			note.Text = state == "bed" and "Приходишь в себя" or "Друг зажал рану и несёт тебя к кровати. Время стоит"
		else
			title.Text = state == "water" and "Ты без сознания в воде" or "Кровотечение"
			count.TextColor3, count.Text = RED, left .. " с"
			note.Text = "Друг может взять тебя на руки и донести до кровати"
		end
	elseif friend then
		shade.Visible, act.Visible, mode = false, true, "drop"
		title.Text, count.Text = "Ты несёшь: " .. friend, ""
		note.Text = hasBed() and "Донеси до кровати на плоту. Пока несёшь, кровь не идёт"
			or "На плоту нет кровати! Нужна кровать, чтобы спасти друга"
		act.Text = Pad.active() and "Положить (B)" or UIS.KeyboardEnabled and "Положить (X)" or "Положить"
	end
	if mode ~= "giveup" then holding = nil end
end)
