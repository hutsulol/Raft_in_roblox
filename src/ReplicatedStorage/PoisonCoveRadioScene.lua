--[[
	КАТСЦЕНА С РАЦИЕЙ И МУЗЫКА МИССИИ (только клиент).

	⚠️ РАЦИЯ — НЕ ПРЕДМЕТ. Это локальная копия модели, приваренная к руке на время
	сцены. Инвентарь, рюкзак и Tool на сервере не меняются: предмет из рук только
	скрывается у этого игрока, поэтому он никуда не выпадет даже при полном инвентаре.
	Шаблон — ReplicatedStorage.MissionRadio, его Grip настроен в Studio.
]]
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ProximityPromptService = game:GetService("ProximityPromptService")

local M = {}
local player = Players.LocalPlayer

local CAMERA_BIND = "PoisonCoveRadioCamera"
local POSE_BLOCK = "PoisonCoveRadioBlock"
-- Сначала рука тянется к поясу, затем рация идёт по дуге к уху.
local REACH_AT, GRAB_AT, RAISED_AT = 0.41, 0.84, 1.57
local ON_AT, MESSAGE_AT = 1.52, 1.70
local TARGET_SHOT_AT = MESSAGE_AT + 3.28
local OFF_AT = MESSAGE_AT + 6.26
local LOWER_AT, STOWED_AT = OFF_AT + 0.09, OFF_AT + 0.80
local RELAX_END = STOWED_AT + 0.31
local RETURN_TIME = 0.82
local TOTAL = RELAX_END + RETURN_TIME
local SUBTITLES = {
	{ MESSAGE_AT, MESSAGE_AT + 1.5, "На связи. Слушай внимательно." },
	{ MESSAGE_AT + 1.56, TARGET_SHOT_AT, "Спаси пленного. Без шума." },
	{ TARGET_SHOT_AT, OFF_AT, "Убери пирата и останься незамеченным." },
}
-- Положение рации относительно головы, когда она у уха.
local AT_EAR = CFrame.new(0.92, -0.08, -0.12) * CFrame.Angles(0, math.rad(90), math.rad(-7))

-- Рация лежит на внешней стороне бедра, поверх штанов, а не внутри ноги.
local POCKET_GAP = 0.12
local POCKET_HEIGHT, POCKET_FORWARD = -0.45, -0.12
local function outerSurface(char, leg)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { char }
	params.RespectCanCollide = false
	local surface = leg.Size.X / 2
	for _, y in ipairs({ -0.2, 0, 0.2 }) do
		local from = leg.CFrame * Vector3.new(4, y, POCKET_FORWARD)
		local hit = workspace:Raycast(from, leg.CFrame:VectorToWorldSpace(Vector3.new(-4, 0, 0)), params)
		if hit and hit.Instance.Name ~= "Right Arm" and not hit.Instance.Name:find("RightLowerArm")
			and not hit.Instance.Name:find("RightHand") and not hit.Instance.Name:find("RightUpperArm") then
			surface = math.max(surface, leg.CFrame:PointToObjectSpace(hit.Position).X)
		end
	end
	return surface
end
local function pocketOf(rig)
	local position = Vector3.new(rig.legSurface + POCKET_GAP, POCKET_HEIGHT, POCKET_FORWARD)
	local debugPos = RunService:IsStudio() and workspace:GetAttribute("PoisonCoveRadioPocketPos")
	if typeof(debugPos) == "Vector3" then position = debugPos end
	return CFrame.new(position) * CFrame.Angles(0, math.rad(90), 0)
end

-- Вибрация как у настоящего телефона: импульс, пауза, импульс.
local function buzzOn(t)
	return t < GRAB_AT and (t % 0.62) < 0.3
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function aim(from, to)
	if from.Magnitude < 1e-4 or to.Magnitude < 1e-4 then return CFrame.identity end
	local a, b = from.Unit, to.Unit
	local c = a:Cross(b)
	if c.Magnitude < 1e-5 then return CFrame.identity end
	return CFrame.fromAxisAngle(c.Unit, math.atan2(c.Magnitude, a:Dot(b)))
end
-- Сустав бывает Motor6D или AnimationConstraint (новые R15): приводим к одному виду.
local function joint(parent, name)
	local m = parent and parent:FindFirstChild(name)
	if not m then return nil end
	if m:IsA("Motor6D") then
		return { inst = m, Part0 = m.Part0, C0 = m.C0, C1 = m.C1 }
	elseif m:IsA("AnimationConstraint") and m.Attachment0 and m.Attachment1 then
		return { inst = m, Part0 = m.Attachment0.Parent, C0 = m.Attachment0.CFrame, C1 = m.Attachment1.CFrame }
	end
	return nil
end

local function findRig(char, hum)
	local head = char:FindFirstChild("Head")
	if hum.RigType == Enum.HumanoidRigType.R6 then
		local torso, hand, leg = char:FindFirstChild("Torso"), char:FindFirstChild("Right Arm"), char:FindFirstChild("Right Leg")
		local shoulder, neck = joint(torso, "Right Shoulder"), joint(torso, "Neck")
		if not (torso and hand and leg and head and shoulder and neck) then return nil end
		return { torso = torso, head = head, hand = hand, leg = leg, shoulder = shoulder, neck = neck,
			grip = CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0), handPoint = Vector3.new(0, -0.8, 0) }
	end
	local torso, upper, lower, hand = char:FindFirstChild("UpperTorso"), char:FindFirstChild("RightUpperArm"),
		char:FindFirstChild("RightLowerArm"), char:FindFirstChild("RightHand")
	local shoulder, elbow, wrist, neck = joint(upper, "RightShoulder"), joint(lower, "RightElbow"),
		joint(hand, "RightWrist"), joint(head, "Neck")
	local attachment = hand and hand:FindFirstChild("RightGripAttachment")
	local leg = char:FindFirstChild("RightUpperLeg")
	if not (torso and leg and head and shoulder and elbow and wrist and neck) then return nil end
	return { torso = torso, head = head, hand = hand, leg = leg, shoulder = shoulder, elbow = elbow, wrist = wrist, neck = neck,
		grip = attachment and attachment.CFrame or CFrame.Angles(-math.pi / 2, 0, 0), handPoint = Vector3.zero }
end

-- Предметы в руках прячем только у себя и каждый кадр: игрок мог сменить слот.
local function hideHeld(char, hidden)
	for _, tool in ipairs(char:GetChildren()) do
		if tool:IsA("Tool") then
			for _, part in ipairs(tool:GetDescendants()) do
				if part:IsA("BasePart") and part.LocalTransparencyModifier ~= 1 then
					part.LocalTransparencyModifier = 1
					hidden[part] = true
				end
			end
		end
	end
end

local function buildRadio(rig)
	local template = ReplicatedStorage:FindFirstChild("MissionRadio")
	local copy = template and template:Clone()
	local handle = copy and copy:FindFirstChild("Handle")
	if not handle then
		if copy then copy:Destroy() end
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "PoisonCoveLocalRadio"
	for _, child in ipairs(copy:GetChildren()) do child.Parent = model end
	copy:Destroy()
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, false, true
		end
	end
	local rest = pocketOf(rig)
	local weld = Instance.new("Weld")
	weld.Name = "HandWeld"
	weld.Part0, weld.Part1, weld.C0 = rig.leg, handle, rest
	weld.Parent = handle
	local glowPart = model:FindFirstChild("DisplayScreen") or handle
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness = Color3.fromRGB(130, 255, 150), 5, 0
	glow.Parent = glowPart
	model.Parent = workspace
	return { model = model, weld = weld, rest = rest, glow = glow }
end

-- Поза ставится поверх анимации персонажа и видна только этому игроку.
local function applyPose(rig, radio, t)
	local reach = smooth((t - REACH_AT) / (GRAB_AT - REACH_AT)) * (1 - smooth((t - STOWED_AT) / (RELAX_END - STOWED_AT)))
	local raised = smooth((t - GRAB_AT) / (RAISED_AT - GRAB_AT)) * (1 - smooth((t - LOWER_AT) / (STOWED_AT - LOWER_AT)))
	local lookDown = smooth(t / 0.5) * (1 - smooth((t - GRAB_AT) / 0.5))
	local held = t >= GRAB_AT and t < STOWED_AT
	local turn = smooth((t - TARGET_SHOT_AT + 0.48) / 0.73) * (1 - smooth((t - (TOTAL - 0.9)) / 0.7))

	local neckBase, armBase = rig.neck.inst.Transform, rig.shoulder.inst.Transform
	local nC0 = rig.neck.C0.Rotation
	local down = CFrame.Angles(math.rad(-24), math.rad(-20), 0)
	local listen = smooth((t - RAISED_AT) / 0.62)
	local nod = math.sin(math.pi * smooth((t - ON_AT - 1.2) / 0.54))
	local tilt = CFrame.identity:Lerp(down, lookDown):Lerp(CFrame.Angles(
		math.rad(-9 + 12 * listen - 7 * nod), math.rad(-8 + 14 * listen), math.rad(-12 + 6 * listen)), raised)
	if rig.islandDir then
		-- Игрок поворачивает голову к острову, где его цель.
		local v = rig.torso.CFrame:VectorToObjectSpace(rig.islandDir)
		tilt = CFrame.Angles(0, math.clamp(math.atan2(-v.X, -v.Z), -1, 1) * turn, 0) * tilt
	end
	local neckT = neckBase:Lerp(nC0:Inverse() * tilt * nC0, math.max(lookDown, raised, turn))
	rig.neck.inst.Transform = neckT
	local headCF = rig.neck.Part0.CFrame * rig.neck.C0 * neckT * rig.neck.C1:Inverse()

	local ear = AT_EAR
	local dbgP, dbgR = workspace:GetAttribute("PoisonCoveRadioEarPos"), workspace:GetAttribute("PoisonCoveRadioEarRot")
	if RunService:IsStudio() and typeof(dbgP) == "Vector3" and typeof(dbgR) == "Vector3" then
		ear = CFrame.new(dbgP) * CFrame.Angles(math.rad(dbgR.X), math.rad(dbgR.Y), math.rad(dbgR.Z))
	end
	local pocket = pocketOf(rig)
	local arc = math.sin(math.pi * raised)
	local radioCF = (rig.leg.CFrame * pocket):Lerp(headCF * ear, raised)
		* CFrame.Angles(0, 0, math.rad(-15) * arc)
		+ rig.torso.CFrame:VectorToWorldSpace(Vector3.new(0.39, 0.08, -0.75) * arc)
	local target = radioCF * Vector3.new(0, 0.25, 0):Lerp(Vector3.new(0, -0.42, 0.05), raised)
	local pivot = rig.shoulder.Part0.CFrame * rig.shoulder.C0
	local toTarget = pivot:PointToObjectSpace(target)
	local handCF
	if rig.elbow then
		local e, w = rig.elbow, rig.wrist
		local upperLen = (e.C0.Position - rig.shoulder.C1.Position).Magnitude
		local lowerLen = (w.C0.Position - e.C1.Position).Magnitude
		local d = math.clamp(toTarget.Magnitude, math.abs(upperLen - lowerLen) + 0.01, upperLen + lowerLen - 0.01)
		local inner = math.acos(math.clamp((upperLen ^ 2 + lowerLen ^ 2 - d ^ 2) / (2 * upperLen * lowerLen), -1, 1))
		local bend = CFrame.Angles(math.pi - inner, 0, 0)
		local elbowT = e.inst.Transform:Lerp(bend, reach)
		local forearm = e.C0 * bend * e.C1:Inverse() * w.C0 * w.C1:Inverse()
		local fullShoulder = aim(rig.shoulder.C1:Inverse() * forearm.Position, toTarget)
		local shoulderT = armBase:Lerp(fullShoulder, reach)
		rig.shoulder.inst.Transform, e.inst.Transform = shoulderT, elbowT
		handCF = pivot * shoulderT * rig.shoulder.C1:Inverse() * e.C0 * elbowT * e.C1:Inverse()
			* w.C0 * w.inst.Transform * w.C1:Inverse()
	else
		local rest = rig.shoulder.C1:Inverse() * rig.handPoint
		local shoulderT = armBase:Lerp(aim(rest, toTarget), reach)
		rig.shoulder.inst.Transform = shoulderT
		handCF = pivot * shoulderT * rig.shoulder.C1:Inverse()
	end
	if held then
		radio.weld.Part0 = rig.hand
		radio.weld.C0 = handCF:ToObjectSpace(radioCF)
	else
		radio.weld.Part0 = rig.leg
		local buzzing = buzzOn(t)
		local c = os.clock() * 70
		-- Лёгкая вибрация, а не тряска.
		radio.weld.C0 = pocket * (buzzing and (CFrame.new(math.sin(c) * 0.006, 0, math.cos(c * 1.3) * 0.006)
			* CFrame.Angles(0, 0, math.sin(c * 0.8) * 0.008)) or CFrame.identity)
	end
end

local function shot(t)
	if t < GRAB_AT then
		return Vector3.zero, Vector3.zero, 32, 1
	elseif t < RAISED_AT + 0.16 then
		local a = smooth((t - GRAB_AT) / (RAISED_AT - GRAB_AT))
		return Vector3.new(4.6 - 0.8 * a, 0.1 + 1.1 * a, -5.3), Vector3.new(0.49, 0.24 + 0.91 * a, 0), 40, 2
	elseif t < TARGET_SHOT_AT then
		local a = smooth((t - MESSAGE_AT) / (TARGET_SHOT_AT - MESSAGE_AT))
		return Vector3.new(3.9 - 2.8 * a, -0.52 + 0.57 * a, -4.7 - 0.65 * a), Vector3.new(0.32 - 0.45 * a, -0.05, 0), 38, 3
	end
	return Vector3.zero, Vector3.zero, 28, 6
end

function M.play(opts)
	local cam = workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local rig = hum and hum.Health > 0 and hrp and findRig(char, hum)
	if rig then rig.legSurface = outerSurface(char, rig.leg) end
	local radio = rig and buildRadio(rig)
	local ui, hud = opts.ui, opts.hud
	local fov = opts.fov or (cam and cam.FieldOfView) or 70
	local sounds, hiddenParts, connections = {}, {}, {}
	local finished = false
	local hiddenLabels, dof, grade = {}, nil, nil
	local promptsWere = ProximityPromptService.Enabled
	-- Вид от первого лица ломал сцену: модуль камеры делал тело прозрачным и
	-- поворачивал персонажа за камерой, а сцена строит кадр от персонажа — кадр
	-- крутился без конца. На время сцены персонаж не поворачивается за камерой, а тело
	-- каждый кадр делаем видимым. Зум камеры не трогаем: его смена давала
	-- «отъезд-наезд-отъезд» после сцены.
	local cameraWas = {
		autoRotate = hum and hum.AutoRotate, mouse = UserInputService.MouseBehavior }

	local function sound(name, volume, looped)
		local s = Instance.new("Sound")
		s.Name = "PoisonRadio_" .. name
		s.SoundId = opts.soundId(name)
		s.Volume, s.Looped = volume, looped == true
		s.Parent = SoundService
		table.insert(sounds, s)
		return s
	end

	local function finish()
		if finished then return end
		finished = true
		RunService:UnbindFromRenderStep(CAMERA_BIND)
		ContextActionService:UnbindAction(POSE_BLOCK)
		for _, c in ipairs(connections) do c:Disconnect() end
		for part in pairs(hiddenParts) do
			if part.Parent then part.LocalTransparencyModifier = 0 end
		end
		if radio then radio.model:Destroy() end
		for _, s in ipairs(sounds) do s:Destroy() end
		for label in pairs(hiddenLabels) do
			if label.Parent then label.Enabled = true end
		end
		ProximityPromptService.Enabled = promptsWere
		if hum and hum.Parent and cameraWas.autoRotate ~= nil then hum.AutoRotate = cameraWas.autoRotate end
		if dof then dof:Destroy() end
		if grade then grade:Destroy() end
		_G.CutsceneScreenGui = nil
		opts.setHud(false, hud)
		if cam then
			cam.CameraType = Enum.CameraType.Custom
			cam.FieldOfView = fov
			local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if h then cam.CameraSubject = h end
		end
		for _, b in ipairs(ui.bars) do
			TweenService:Create(b, TweenInfo.new(0.3), { Size = UDim2.fromScale(1, 0) }):Play()
		end
		local gui = ui.gui
		task.delay(0.4, function() gui:Destroy() end)
		workspace:SetAttribute("PoisonCoveCutscenePlaying", false)
		opts.onDone()
	end

	if not (cam and radio) then
		finish()
		return
	end

	-- Кино без игровых меток: убираем подписи над предметами и подсказки, мягко размываем фон.
	ProximityPromptService.Enabled = false
	for _, root in ipairs({ workspace, player:FindFirstChildOfClass("PlayerGui") }) do
		for _, label in ipairs(root:GetDescendants()) do
			local sign = label:IsA("SurfaceGui") and label.Parent and label.Parent.Name == "BillboardGui"
			if (label:IsA("BillboardGui") or sign) and label.Enabled then
				label.Enabled = false
				hiddenLabels[label] = true
			end
		end
	end
	dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "PoisonRadioFocus"
	dof.NearIntensity, dof.FarIntensity, dof.InFocusRadius, dof.FocusDistance = 0, 0.5, 4, 5
	dof.Parent = Lighting
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "PoisonRadioGrade"
	grade.Parent = Lighting
	TweenService:Create(grade, TweenInfo.new(0.6), { Contrast = 0.1, Saturation = 0.1, TintColor = Color3.fromRGB(255, 244, 228) }):Play()
	workspace:SetAttribute("PoisonCoveCutscenePlaying", true)
	_G.CutsceneScreenGui = ui.gui
	opts.setHud(true, hud)
	hum.AutoRotate = false
	cam.CameraType = Enum.CameraType.Scriptable
	ui.skip.Visible = false
	table.insert(connections, ui.skip.Activated:Connect(finish))
	ContextActionService:BindActionAtPriority(POSE_BLOCK, function() return Enum.ContextActionResult.Sink end, false,
		Enum.ContextActionPriority.High.Value, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump,
		Enum.UserInputType.MouseButton1)

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "RadioSubtitle"
	subtitle.AnchorPoint = Vector2.new(0.5, 1)
	subtitle.Position = UDim2.new(0.5, 0, 0.875, 0)
	subtitle.Size = UDim2.new(0.8, 0, 0, 44)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamBold
	subtitle.TextSize = 26
	subtitle.TextWrapped = true
	subtitle.TextColor3 = Color3.fromRGB(240, 245, 235)
	subtitle.TextStrokeTransparency = 0.35
	subtitle.Text = ""
	subtitle.ZIndex = 3
	subtitle.Parent = ui.gui

	local ring, raise, on, off, lower = sound("Radio_Ring", 0.55), sound("Radio_Raise", 0.8), sound("Radio_On", 0.7),
		sound("Radio_Off", 0.7), sound("Radio_Lower", 0.75)
	-- Пока рация в кармане, её сигнал глухой.
	local muffle = Instance.new("EqualizerSoundEffect")
	muffle.LowGain, muffle.MidGain, muffle.HighGain = 0, -12, -32
	muffle.Parent = ring
	local buzz = sound("Radio_Buzz", 0.56, true)
	local cues = {
		{ 0.08, ring }, { GRAB_AT, raise }, { ON_AT, on }, { OFF_AT, off }, { LOWER_AT, lower },
	}
	buzz:Play()

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char, radio.model }
	rayParams.IgnoreWater = true
	rayParams.RespectCanCollide = true

	local t0, last = os.clock(), 0
	local reach, reachShot, reachAt
	local function clockNow()
		local frozen = RunService:IsStudio() and workspace:GetAttribute("PoisonCoveRadioDebugT")
		return frozen or (os.clock() - t0)
	end
	workspace:SetAttribute("PoisonCoveRadioTime", 0)

	table.insert(connections, RunService.PreSimulation:Connect(function()
		if not (hrp.Parent and rig.hand.Parent) then return end
		hideHeld(char, hiddenParts)
		applyPose(rig, radio, clockNow())
	end))

	RunService:BindToRenderStep(CAMERA_BIND, Enum.RenderPriority.Camera.Value + 1, function()
		local t = clockNow()
		-- Тело видно целиком, даже если модуль камеры ещё считает вид от первого лица.
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and not hiddenParts[part] and part.LocalTransparencyModifier ~= 0 then
				part.LocalTransparencyModifier = 0
			end
		end
		if t >= TOTAL or not hrp.Parent or hum.Health <= 0 then finish() return end
		workspace:SetAttribute("PoisonCoveRadioTime", t)
		for label in pairs(hiddenLabels) do
			if label.Parent and label.Enabled then label.Enabled = false end
		end
		opts.setHud(true, hud)
		ui.skip.Visible = t > 1.2
		for _, cue in ipairs(cues) do
			if cue[2] and last < cue[1] and t >= cue[1] then cue[2]:Play() end
		end
		last = t
		local talking = t >= ON_AT and t < OFF_AT
		buzz.Volume += ((buzzOn(t) and 0.85 or 0) - buzz.Volume) * 0.6
		if t >= GRAB_AT and buzz.IsPlaying then
			buzz:Stop()
			ring:Stop()
		end
		radio.glow.Brightness = talking and 1.3 or 0
		local text = ""
		for _, line in ipairs(SUBTITLES) do
			if t >= line[1] and t < line[2] then text = line[3] end
		end
		subtitle.Text = text

		local look = hrp.CFrame.LookVector
		local basis = CFrame.new(hrp.Position) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
		local posL, lookL, shotFov, shotId = shot(t)
		-- В лицо игроку: локальный -Z смотрит вперёд, камера стоит перед ним.
		local target = basis * lookL
		local wanted = basis * posL
		local origin = target
		local headPos = rig.head.Position
		local focusOn = headPos
		local islandPos = opts.islandPos and opts.islandPos()
		local toIsland = islandPos and Vector3.new(islandPos.X - hrp.Position.X, 0, islandPos.Z - hrp.Position.Z)
		local dir = toIsland and toIsland.Magnitude > 1 and toIsland.Unit or Vector3.new(look.X, 0, look.Z).Unit
		rig.islandDir = dir
		if shotId == 3 then
			-- Крупные планы строим от головы: так лицо в кадре при любом росте аватара.
			target = headPos + basis:VectorToWorldSpace(lookL)
			wanted = headPos + basis:VectorToWorldSpace(posL)
			origin = target
		elseif shotId == 1 then
			-- Коротко показываем карман, где вибрирует рация.
			local handle = radio.model:FindFirstChild("Handle")
			target = handle.Position + Vector3.new(0, 0.15, 0)
			wanted = target + basis:VectorToWorldSpace(Vector3.new(1.9, 0.55, -3.1))
			origin, focusOn = target, handle.Position
		elseif shotId == 6 then
			-- Из-за плеча на остров: игрок слышит задачу и видит цель.
			local a = smooth((t - TARGET_SHOT_AT) / (TOTAL - TARGET_SHOT_AT))
			local right = dir:Cross(Vector3.yAxis).Unit
			wanted = headPos - dir * (6.2 + 2.6 * a) + right * (1.84 + 0.48 * a) + Vector3.new(0, 0.46 + 0.74 * a, 0)
			target = islandPos and (islandPos + Vector3.new(0, 6, 0)) or (hrp.Position + dir * 80 + Vector3.new(0, 6, 0))
			origin = headPos
		end
		local offset = wanted - origin
		local hit = workspace:Raycast(origin, offset, rayParams)
		local free = hit and math.max(1.2, (hit.Position - origin).Magnitude - 0.5) or offset.Magnitude
		local now = os.clock()
		if reachShot ~= shotId then
			reachShot, reach = shotId, free
		else
			local tau = free < reach and 0.08 or 0.45
			reach += (free - reach) * (1 - math.exp(-(now - reachAt) / tau))
		end
		reachAt = now
		local camPos = origin + offset.Unit * math.min(reach, offset.Magnitude)
		-- Лёгкое дыхание камеры, как при съёмке с рук.
		local cf = CFrame.lookAt(camPos, target)
			* CFrame.Angles(math.sin(now * 0.7) * 0.004, math.sin(now * 0.53) * 0.005, math.sin(now * 0.41) * 0.004)
		dof.FocusDistance = (camPos - focusOn).Magnitude
		dof.FarIntensity = shotId == 6 and 0 or 0.5
		local shownFov = shotFov
		if t > TOTAL - RETURN_TIME then
			local a = smooth((t - (TOTAL - RETURN_TIME)) / RETURN_TIME)
			local behind = hrp.CFrame * CFrame.new(0, 2.5, 11)
			local home = opts.home and hrp.CFrame * opts.home
				or CFrame.lookAt(behind.Position, hrp.Position + Vector3.new(0, 1.5, 0))
			cf, shownFov = cf:Lerp(home, a), shotFov + (fov - shotFov) * a
		end
		cam.CFrame, cam.FieldOfView = cf, shownFov
	end)
end

-- Музыка идёт, пока миссия активна и остров на месте.
local music
function M.startMission(soundId, islandAlive)
	if music then return end
	music = Instance.new("Sound")
	music.Name = "PoisonCove_MissionMusic"
	music.SoundId = soundId("Mission_Music")
	music.Looped, music.Volume = true, 0
	music.Parent = SoundService
	music:Play()
	TweenService:Create(music, TweenInfo.new(2.5), { Volume = 0.22 }):Play()
	task.spawn(function()
		repeat task.wait(1) until not islandAlive() or player:GetAttribute("PoisonCoveMissionActive") == false
		local old = music
		music = nil
		TweenService:Create(old, TweenInfo.new(2), { Volume = 0 }):Play()
		task.wait(2.1)
		old:Destroy()
	end)
end

return M
