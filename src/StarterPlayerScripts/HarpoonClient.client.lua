--[[
	Острога у игрока: клик — укол, зажать — прицел, отпустить — бросок.
	Прицел показывает настоящую дугу полёта (HarpoonFlight): белые точки — путь,
	красная обводка и красное кольцо — попадёшь в пирата. Телефон: тап — укол,
	кнопку «Бросок» держать и отпустить, целится центр экрана. Геймпад: R2.
	Полёт, верёвку и возврат рисует этот же скрипт для всех игроков.
]]
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Flight = require(RS:WaitForChild("HarpoonFlight"))
local Model = require(RS:WaitForChild("HarpoonModel"))
local Targets = require(RS:WaitForChild("CombatTargets"))
local Pad = require(RS:WaitForChild("GamepadInput"))
local Hud = require(RS:WaitForChild("HudScale"))
local action, fx = RS:WaitForChild("HarpoonAction"), RS:WaitForChild("HarpoonFX")
local me = Players.LocalPlayer
local WHITE, RED = Color3.new(1, 1, 1), Color3.fromHex("FF4A3D")
_G.HarpoonAiming, _G.HarpoonPitch = false, 0

-- ── облик в руках ───────────────────────────────────────
local function show(tool)
	local handle = tool:FindFirstChild("Handle")
	local look = handle and handle:FindFirstChild("HarpoonLook")
	local out = tool:GetAttribute("DropHidden") or tool.Parent and tool.Parent:GetAttribute("HarpoonOut")
	for _, p in tool:GetDescendants() do
		if p:IsA("BasePart") then
			local visible = look and (p == look or p:IsDescendantOf(look))
			p.LocalTransparencyModifier = (out or not visible) and 1 or 0
		end
	end
end
local function dress(tool)
	if not (tool:IsA("Tool") and tool.Name == Model.NAME) then return end
	local handle = tool:WaitForChild("Handle", 5)
	if not handle then return end
	if not tool:GetAttribute("Dressed") then
		tool:SetAttribute("Dressed", true)
		tool:GetAttributeChangedSignal("DropHidden"):Connect(function() show(tool) end)
		Model.dress(handle)
	end
	show(tool)
end
local function watchPlayer(p)
	local function char(c)
		c.ChildAdded:Connect(dress)
		c:GetAttributeChangedSignal("HarpoonOut"):Connect(function()
			local t = c:FindFirstChild(Model.NAME)
			if t then show(t) end
		end)
		for _, t in c:GetChildren() do task.spawn(dress, t) end
	end
	p.CharacterAdded:Connect(char)
	if p.Character then char(p.Character) end
end
Players.PlayerAdded:Connect(watchPlayer)
for _, p in Players:GetPlayers() do watchPlayer(p) end

local tags = game:GetService("CollectionService")
local function dropped(item)
	if item:GetAttribute("ResourceType") ~= Model.NAME or not item:GetAttribute("IsToolDrop") then return end
	local handle = item:WaitForChild("Handle", 5)
	if handle then Model.dress(handle) end
end
tags:GetInstanceAddedSignal("DroppedItem"):Connect(dropped)
for _, item in tags:GetTagged("DroppedItem") do task.spawn(dropped, item) end

-- ── полёт и верёвка ─────────────────────────────────────
local folder = Instance.new("Folder")
folder.Name = "HarpoonFX"
folder.Parent = workspace
local shots = {}
local function clear(p)
	local s = shots[p]
	if s then s.model:Destroy() s.anchor:Destroy() shots[p] = nil end
end
local function place(s, cf)
	s.cf = cf
	s.body.CFrame = cf * s.offset
end
local function make(p, from, vel, t0)
	clear(p)
	local model = Instance.new("Model")
	model.Name = "HarpoonShot"
	local anchor = Instance.new("Part")
	anchor.Name, anchor.Size, anchor.Transparency, anchor.Anchored = "Hand", Vector3.one * .1, 1, true
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.Parent = false, false, false, folder
	-- Пока создаётся первый меш, сервер уже может прислать попадание или отмену.
	local s = { model = model, anchor = anchor, mode = "fly", from = from, vel = vel, t0 = t0 }
	shots[p] = s
	local body, offset = Model.look()
	if shots[p] ~= s then body:Destroy() return end
	body.Anchored, body.Parent = true, model
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent = anchor
	b.Position, b.Parent = offset:PointToObjectSpace(Model.BUTT), body
	local rope = Instance.new("Beam")
	rope.Attachment0, rope.Attachment1, rope.Width0, rope.Width1 = a, b, .09, .09
	rope.Color, rope.FaceCamera, rope.Segments, rope.LightInfluence = ColorSequence.new(Color3.fromHex("CDB27A")), true, 16, 1
	rope.Transparency, rope.Parent = NumberSequence.new(0), model
	-- провис: точки верёвки тянет вниз
	a.CFrame = CFrame.Angles(0, 0, math.rad(-90))
	s.body, s.offset, s.rope, s.b = body, offset, rope, b
	place(s, s.cf or CFrame.lookAt(from, from + vel))
	model.Parent = folder
end
local function gripOf(p)
	local c = p.Character
	local t = c and c:FindFirstChild(Model.NAME)
	local handle = t and t:FindFirstChild("Handle")
	return handle and handle.CFrame
end
local function sound(at, id, pitch, volume)
	local a = Instance.new("Attachment")
	a.WorldPosition, a.Parent = at, workspace.Terrain
	local snd = Instance.new("Sound")
	snd.SoundId, snd.PlaybackSpeed, snd.Volume, snd.RollOffMaxDistance, snd.Parent = id, pitch, volume, 120, a
	snd:Play()
	task.delay(2, a.Destroy, a)
end
local SWISH, THUD = "rbxasset://sounds/swordslash.wav", "rbxasset://sounds/swordlunge.wav"
fx.OnClientEvent:Connect(function(what, p, ...)
	if not p then return end
	if what == "clear" then clear(p)
	elseif what == "fly" then
		local from, vel, t0 = ...
		sound(from, SWISH, 1.25, .6)
		make(p, from, vel, t0)
	elseif shots[p] and what == "stick" then
		local s = shots[p]
		local pose, part, rel, enemy = ...
		s.roll = math.max(workspace:GetServerTimeNow() - s.t0, 0) * 5
		s.cf = Flight.stuck(pose, 0, s.roll)
		s.mode, s.pose, s.part, s.rel, s.t0 = "stick", pose, part, rel, os.clock()
		if part or enemy then sound(pose.Position, THUD, enemy and .8 or 1.1, .7) end
	elseif shots[p] and what == "back" then
		local s = shots[p]
		s.mode, s.start, s.t0 = "back", s.cf, os.clock()
	end
end)
Run.RenderStepped:Connect(function()
	for p, s in shots do
		if not s.body then continue end
		local grip = p.Parent and gripOf(p)
		if not grip then clear(p) continue end
		local hand = grip.Position
		s.anchor.Position = hand
		if s.mode == "fly" then
			local t = math.clamp(workspace:GetServerTimeNow() - s.t0, 0, 3)
			place(s, Flight.flying(s.from, s.vel, t))
		elseif s.mode == "stick" then
			local pose = s.part and s.part.Parent and s.part.CFrame * s.rel or s.pose
			s.pose = pose
			place(s, Flight.stuck(pose, os.clock() - s.t0, s.roll))
		elseif s.mode == "back" then
			local u = (os.clock() - s.t0) / Flight.RETURN
			if u >= 1 then clear(p) continue end
			place(s, Flight.returning(s.start, grip, u))
		end
		local d = (s.b.WorldPosition - hand).Magnitude
		s.rope.CurveSize0 = s.mode == "back" and .2 or math.min(d * .12, 4)
	end
end)

-- ── ввод и прицел ───────────────────────────────────────
local gui = Instance.new("ScreenGui")
gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "HarpoonAim", true, false, 9, false
gui.Parent = me:WaitForChild("PlayerGui")
local ring = Instance.new("Frame")
ring.AnchorPoint, ring.Size, ring.BackgroundTransparency, ring.Parent = Vector2.one / 2, UDim2.fromOffset(34, 34), 1, gui
Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
local rim = Instance.new("UIStroke")
rim.ApplyStrokeMode, rim.Thickness, rim.Color, rim.Parent = Enum.ApplyStrokeMode.Border, 3, WHITE, ring
local dot = Instance.new("Frame")
dot.AnchorPoint, dot.Position, dot.Size, dot.BorderSizePixel, dot.Parent = Vector2.one / 2, UDim2.fromScale(.5, .5), UDim2.fromOffset(4, 4), 0, ring
Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
local button = Instance.new("TextButton")
button.Name, button.Text, button.AnchorPoint = "Throw", "Бросок", Vector2.new(1, 1)
button.FontFace = Font.new(Font.fromEnum(Enum.Font.Nunito).Family, Enum.FontWeight.Heavy)
button.TextSize, button.TextColor3, button.BackgroundColor3 = 18, WHITE, Color3.fromHex("1C4E6B")
button.Size = UDim2.fromOffset(84, 84)
button.Position = UDim2.new(1, Hud.isPhone() and -112 or -130, 1, Hud.isPhone() and -100 or -130)
button.Visible, button.Parent = false, gui
Instance.new("UICorner", button).CornerRadius = UDim.new(1, 0)

local pips = {}
for i = 1, 18 do
	local p = Instance.new("Part")
	p.Name, p.Shape, p.Material, p.Anchored = "Pip", Enum.PartType.Ball, Enum.Material.Neon, true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow, p.Color = false, false, false, false, WHITE
	p.Size, p.Transparency, p.Parent = Vector3.one * .2, 1, folder
	pips[i] = p
end
local mark = Instance.new("Highlight")
mark.FillTransparency, mark.OutlineColor, mark.FillColor, mark.Enabled, mark.Parent = .75, RED, RED, false, gui

local held, touch, thrownAt, stabAt, sentAt, sentPitch = nil, false, 0, 0, 0, nil
local goal, victim, finger
local function tool()
	local c = me.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local t = c and c:FindFirstChild(Model.NAME)
	local root = c and c:FindFirstChild("HumanoidRootPart")
	if t and t:IsA("Tool") and root and h and h.Health > 0 and not h.Sit then return t, c, h, root end
	return nil
end
local function stopAim()
	if held then action:FireServer("aim", false) end
	_G.HarpoonAiming = false
	held, finger, goal, victim = nil, nil, nil, nil
	for _, p in pips do p.Transparency = 1 end
	mark.Enabled = false
	local h = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
	if h then h.AutoRotate = true end
	UIS.MouseIconEnabled = true
end
local function stab()
	local t = tool()
	if not t or t.Parent:GetAttribute("HarpoonOut") or os.clock() - stabAt < .62 then return end
	stabAt = os.clock()
	_G.PlayWeaponMotion("SpearStab")
	action:FireServer("stab")
end
local function press(touchInput)
	local t = tool()
	if not t or t.Parent:GetAttribute("HarpoonOut") or held or os.clock() - thrownAt < .4 then return end
	held, touch, finger = os.clock(), touchInput ~= nil, touchInput
	action:FireServer("draw")
end
local function letGo()
	if not held then return end
	local t0 = held
	if os.clock() - t0 < Flight.TAP and not touch then stopAim() stab() return end
	-- недотянутый замах дотягиваем: бросок из пол-позы выглядит как рывок
	local wait = Flight.DRAW + (touch and 0 or Flight.TAP) - (os.clock() - t0)
	if wait > 0 then task.wait(wait) end
	local t = tool()
	if held ~= t0 then return end
	if t and goal then
		thrownAt = os.clock()
		_G.PlayWeaponMotion("SpearThrow")
		action:FireServer("throw", goal, victim)
	end
	stopAim()
end
UIS.InputBegan:Connect(function(input, busy)
	if busy or input.UserInputType == Enum.UserInputType.Touch then return end
	if Pad.isPrimary(input) then press() end
end)
UIS.InputEnded:Connect(function(input)
	if input == finger or (not touch and input.UserInputType ~= Enum.UserInputType.Touch and Pad.isPrimary(input)) then letGo() end
end)
UIS.TouchTapInWorld:Connect(function(_, busy) if not busy and not held then stab() end end)
button.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch then press(i) end end)
UIS.WindowFocusReleased:Connect(function() if held then stopAim() end end)

local params = RaycastParams.new()
params.FilterType, params.IgnoreWater = Enum.RaycastFilterType.Exclude, false
local function pointer()
	local cam = workspace.CurrentCamera
	if touch or Pad.active() then return cam.ViewportSize / 2 end
	return UIS:GetMouseLocation()
end

Run:BindToRenderStep("HarpoonAim", Enum.RenderPriority.Camera.Value + 1, function()
	local t, char, hum, root = tool()
	gui.Enabled = t ~= nil
	button.Visible = UIS.TouchEnabled and t ~= nil
	if not t then if held then stopAim() end return end
	local xy = pointer()
	ring.Position = UDim2.fromOffset(xy.X, xy.Y)
	local aiming = held ~= nil and (touch or os.clock() - held >= Flight.TAP)
	ring.Visible = aiming
	if not aiming then return end
	if not _G.HarpoonAiming then _G.HarpoonAiming = true sentPitch = nil end
	UIS.MouseIconEnabled = false

	-- куда смотрит курсор
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(xy.X, xy.Y)
	local ignore = { char, folder }
	params.FilterDescendantsInstances = ignore
	local far = Flight.RANGE + (cam.CFrame.Position - root.Position).Magnitude
	local seen = workspace:Raycast(ray.Origin, ray.Direction * far, params)
	goal, victim = seen and seen.Position or ray.Origin + ray.Direction * far, nil
	local raft = workspace:FindFirstChild("Raft")
	params.FilterDescendantsInstances = { char, folder, raft }
	local near = workspace:Spherecast(ray.Origin, 2, ray.Direction * far, params)
	-- помощь прицелу: пират рядом с курсором притягивает бросок
	local enemy, model = nil, nil
	if seen then enemy, model = Targets.hostile(seen.Instance) end
	local part = enemy and seen.Instance
	if not enemy and near then
		enemy, model = Targets.hostile(near.Instance)
		part = enemy and near.Instance
	end
	local from = Flight.origin(root.CFrame)
	if part then
		victim = model:FindFirstChild("HumanoidRootPart", true) or part
		if (victim.Position - part.Position).Magnitude > 6 then victim = part end
		goal = victim.Position
	end
	local aimAt = victim and Flight.lead(from, victim.Position, victim.AssemblyLinearVelocity) or goal
	if (aimAt - from).Magnitude > Flight.RANGE then aimAt = from + (aimAt - from).Unit * Flight.RANGE end
	local vel, time = Flight.launch(from, aimAt)

	-- тело поворачивается к цели
	hum.AutoRotate = false
	local flat = (aimAt - root.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > 1 then
		local want = CFrame.lookAt(root.Position, root.Position + flat)
		root.CFrame = root.CFrame:Lerp(want, .35)
	end
	_G.HarpoonPitch = math.deg(math.asin(math.clamp(vel.Unit.Y, -1, 1)))

	-- дуга: точки до первого препятствия
	params.FilterDescendantsInstances = ignore
	local prev, stop = from, false
	local hitsEnemy = victim ~= nil
	local total = victim and time or math.min(time * 1.15, 1.6)
	for i, p in pips do
		local at = Flight.at(from, vel, total * i / #pips)
		if not stop then
			local h = workspace:Raycast(prev, at - prev, params)
			if h and h.Material ~= Enum.Material.Water then
				stop, at = true, h.Position
				hitsEnemy = Targets.hostile(h.Instance) ~= nil
			end
			p.Position, p.Transparency = at, .15 + .4 * (i / #pips)
		else
			p.Transparency = 1
		end
		prev = at
	end
	local color = hitsEnemy and RED or WHITE
	for _, p in pips do p.Color = color end
	rim.Color, dot.BackgroundColor3 = color, color
	mark.Adornee, mark.Enabled = hitsEnemy and model or nil, hitsEnemy and model ~= nil
	if os.clock() - sentAt > .12 and (not sentPitch or math.abs(sentPitch - _G.HarpoonPitch) > 3) then
		sentAt, sentPitch = os.clock(), _G.HarpoonPitch
		action:FireServer("aim", true, sentPitch)
	end
end)
print("[Острога] прицел готов")
