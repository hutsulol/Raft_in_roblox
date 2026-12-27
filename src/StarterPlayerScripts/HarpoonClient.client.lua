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
local Motion = require(RS:WaitForChild("WeaponMotion"))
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
	local out = tool.Parent and tool.Parent:GetAttribute("HarpoonOut")
	for _, p in tool:GetDescendants() do
		if p:IsA("BasePart") then p.Transparency = (out or (look and p ~= look)) and 1 or 0 end
	end
end
local function dress(tool)
	if not (tool:IsA("Tool") and tool.Name == Model.NAME) then return end
	if tool:GetAttribute("Dressed") then show(tool) return end
	local handle = tool:WaitForChild("Handle", 5)
	if not handle then return end
	tool:SetAttribute("Dressed", true)
	local look, offset = Model.look()
	if look then
		look.CFrame = handle.CFrame * offset
		look.Anchored = false
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0, w.Parent = handle, look, offset, look
		look.Parent = handle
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
local function make(p)
	clear(p)
	local model = Instance.new("Model")
	model.Name = "HarpoonShot"
	local body, offset = Model.look()
	if not body then body, offset = Model.simple(model), CFrame.identity end
	body.Anchored, body.Parent = true, model
	local anchor = Instance.new("Part")
	anchor.Name, anchor.Size, anchor.Transparency, anchor.Anchored = "Hand", Vector3.one * .1, 1, true
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.Parent = false, false, false, folder
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent = anchor
	b.Position, b.Parent = offset:PointToObjectSpace(Model.BUTT), body
	local rope = Instance.new("Beam")
	rope.Attachment0, rope.Attachment1, rope.Width0, rope.Width1 = a, b, .09, .09
	rope.Color, rope.FaceCamera, rope.Segments, rope.LightInfluence = ColorSequence.new(Color3.fromHex("CDB27A")), true, 16, 1
	rope.Transparency, rope.Parent = NumberSequence.new(0), model
	-- провис: точки верёвки тянет вниз
	a.CFrame = CFrame.Angles(0, 0, math.rad(-90))
	model.Parent = folder
	local s = { model = model, body = body, offset = offset, anchor = anchor, rope = rope, b = b }
	shots[p] = s
	return s
end
local function handOf(p)
	local c = p.Character
	local h = c and (c:FindFirstChild("RightHand") or c:FindFirstChild("Right Arm"))
	return h and (h.CFrame * CFrame.new(0, -h.Size.Y / 2, 0)).Position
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
		local s = make(p)
		s.mode, s.from, s.vel, s.t0 = "fly", from, vel, t0
		place(s, CFrame.lookAt(from, from + vel))
		sound(from, SWISH, 1.25, .6)
	elseif shots[p] and what == "stick" then
		local s = shots[p]
		local pose, part, rel, enemy = ...
		s.mode, s.pose, s.part, s.rel, s.t0 = "stick", pose, part, rel, os.clock()
		if part or enemy then sound(pose.Position, THUD, enemy and .8 or 1.1, .7) end
	elseif shots[p] and what == "back" then
		local s = shots[p]
		s.mode, s.start, s.t0 = "back", s.cf, os.clock()
	end
end)
Run.RenderStepped:Connect(function()
	for p, s in shots do
		local hand = p.Parent and handOf(p)
		if not hand then clear(p) continue end
		s.anchor.Position = hand
		if s.mode == "fly" then
			local t = math.clamp(workspace:GetServerTimeNow() - s.t0, 0, 3)
			local at = Flight.at(s.from, s.vel, t)
			-- жало идёт первым: модель сдвинута на длину древка назад
			local aim = CFrame.lookAt(at, at + s.vel - Vector3.new(0, Flight.GRAVITY * t, 0))
			local lag = math.min(t / .08, 1) * (-Model.TIP.Z - .55)
			place(s, aim * CFrame.new(0, 0, lag) * CFrame.Angles(0, 0, t * 5))
		elseif s.mode == "stick" then
			local pose = s.part and s.part.Parent and s.part.CFrame * s.rel or s.pose
			s.pose = pose
			local shake = math.exp(-9 * (os.clock() - s.t0)) * math.sin((os.clock() - s.t0) * 48) * .06
			place(s, pose * CFrame.new(0, 0, -Model.TIP.Z - .55) * CFrame.Angles(shake, 0, 0))
		elseif s.mode == "back" then
			local u = (os.clock() - s.t0) / Flight.RETURN
			if u >= 1 then clear(p) continue end
			local e = u * u * (3 - 2 * u)
			local at = s.start.Position:Lerp(hand, e) + Vector3.new(0, math.sin(math.pi * e) * 2.2, 0)
			-- тянут за верёвку: комель к руке, перед самой ладонью разворот жалом вперёд
			local away = at - hand
			local dir = away.Magnitude > .3 and away.Unit or s.start.LookVector
			place(s, CFrame.lookAt(at, at + s.start.LookVector:Lerp(dir, math.min(u * 5, 1)) + Vector3.new(0, .001, 0)))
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
	local from = root.CFrame * Vector3.new(.78, 1.42, -1.18)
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
