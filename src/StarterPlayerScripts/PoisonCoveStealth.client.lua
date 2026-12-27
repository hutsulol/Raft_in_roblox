--[[
	СКРЫТНОСТЬ НА ЯДОВИТОМ ОСТРОВЕ (клиент).

	• Шкала обнаружения: дуга вокруг центра экрана с той стороны, откуда смотрит пират.
	  Заполняется, пока пират видит игрока; полная — звук и тревога на сервере.
	• Тревога: пират достаёт рацию и зовёт подмогу, на бегу — с одышкой.
	• Освобождение: игрок подходит к пленному, ножом режет верёвки, подаёт руку.
	  Поза рук игрока видна только ему самому.
]]
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local soundId = require(ReplicatedStorage:WaitForChild("PoisonCoveSounds")).id
local remote = ReplicatedStorage:WaitForChild("PoisonCovePirate")
local player = Players.LocalPlayer

local ISLAND_NAME = "StartIsle_SCENE"
local VIEW_RANGE = 48
local VIEW_HALF_ANGLE = math.rad(62)
local NOTICE_MIN, NOTICE_MAX = 0.45, 3.0 -- секунд до тревоги вплотную и на краю дальности
local DECAY = 0.35
local SEGMENTS, ARC, RADIUS = 9, math.rad(46), 165
local FREE_POINT = 2.7

local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

------------------------------------------------------------------------
-- ИНТЕРФЕЙС
------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "PoisonCoveStealthGui"
gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = true, false, 60
local pivot = Instance.new("Frame")
pivot.AnchorPoint, pivot.Position, pivot.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(0, 0)
pivot.BackgroundTransparency = 1
pivot.Visible = false
pivot.Parent = gui
local segments = {}
for i = 1, SEGMENTS do
	local a = (i - (SEGMENTS + 1) / 2) / (SEGMENTS - 1) * ARC
	local seg = Instance.new("Frame")
	seg.AnchorPoint = Vector2.new(0.5, 0.5)
	seg.Position = UDim2.fromOffset(math.sin(a) * RADIUS, -math.cos(a) * RADIUS)
	seg.Size = UDim2.fromOffset(2 * math.pi * RADIUS * (ARC / (2 * math.pi)) / SEGMENTS - 3, 7)
	seg.Rotation = math.deg(a)
	seg.BorderSizePixel = 0
	seg.Parent = pivot
	Instance.new("UICorner", seg).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness, stroke.Transparency = Color3.new(0, 0, 0), 1.5, 0.45
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = seg
	segments[i] = { frame = seg, order = math.abs(i - (SEGMENTS + 1) / 2) }
end
local mark = Instance.new("TextLabel")
mark.AnchorPoint, mark.Position, mark.Size = Vector2.new(0.5, 0.5), UDim2.fromOffset(0, -RADIUS - 24), UDim2.fromOffset(40, 40)
mark.BackgroundTransparency = 1
mark.Font, mark.Text, mark.TextSize = Enum.Font.GothamBlack, "!", 30
mark.TextStrokeTransparency = 0.3
mark.Parent = pivot
local banner = Instance.new("TextLabel")
banner.AnchorPoint, banner.Position, banner.Size = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.2), UDim2.fromOffset(700, 70)
banner.BackgroundTransparency = 1
banner.Font, banner.TextSize, banner.TextWrapped = Enum.Font.GothamBlack, 30, true
banner.TextColor3, banner.TextStrokeTransparency = Color3.fromRGB(255, 92, 70), 0.25
banner.TextTransparency = 1
banner.Parent = gui
local subtitle = Instance.new("TextLabel")
subtitle.AnchorPoint, subtitle.Position, subtitle.Size = Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.86), UDim2.fromOffset(800, 40)
subtitle.BackgroundTransparency = 1
subtitle.Font, subtitle.TextSize, subtitle.Text = Enum.Font.GothamBold, 24, ""
subtitle.TextColor3, subtitle.TextStrokeTransparency = Color3.fromRGB(240, 245, 235), 0.35
subtitle.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")

local function showBanner(text, seconds)
	banner.Text = text
	banner.TextTransparency = 0
	task.delay(seconds, function()
		if banner.Text == text then
			TweenService:Create(banner, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end)
end
local function showSubtitle(text, seconds)
	subtitle.Text = text
	task.delay(seconds, function() if subtitle.Text == text then subtitle.Text = "" end end)
end

local function sound(name, volume, parent)
	local s = Instance.new("Sound")
	s.Name = "PoisonCove_" .. name
	s.SoundId = soundId(name)
	s.Volume = volume
	if parent then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance, s.RollOffMaxDistance = 14, 110
	end
	s.Parent = parent or SoundService
	game:GetService("Debris"):AddItem(s, 15)
	return s
end

------------------------------------------------------------------------
-- РУКА ИГРОКА (только у себя)
------------------------------------------------------------------------
local function joint(parent, name)
	local m = parent and parent:FindFirstChild(name)
	if not m then return nil end
	if m:IsA("Motor6D") then return { inst = m, Part0 = m.Part0, C0 = m.C0, C1 = m.C1 } end
	if m:IsA("AnimationConstraint") and m.Attachment0 and m.Attachment1 then
		return { inst = m, Part0 = m.Attachment0.Parent, C0 = m.Attachment0.CFrame, C1 = m.Attachment1.CFrame }
	end
	return nil
end
local function aim(from, to)
	if from.Magnitude < 1e-4 or to.Magnitude < 1e-4 then return CFrame.identity end
	local a, b = from.Unit, to.Unit
	local cr = a:Cross(b)
	if cr.Magnitude < 1e-5 then return CFrame.identity end
	return CFrame.fromAxisAngle(cr.Unit, math.atan2(cr.Magnitude, a:Dot(b)))
end
local function findArm(char, hum, side)
	side = side or "Right"
	if hum.RigType == Enum.HumanoidRigType.R6 then
		local torso, hand = char:FindFirstChild("Torso"), char:FindFirstChild(side .. " Arm")
		local shoulder = joint(torso, side .. " Shoulder")
		if not (hand and shoulder) then return nil end
		return { hand = hand, shoulder = shoulder, handPoint = Vector3.new(0, -0.8, 0), grip = CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0) }
	end
	local upper, lower, hand = char:FindFirstChild(side .. "UpperArm"), char:FindFirstChild(side .. "LowerArm"), char:FindFirstChild(side .. "Hand")
	local shoulder, elbow, wrist = joint(upper, side .. "Shoulder"), joint(lower, side .. "Elbow"), joint(hand, side .. "Wrist")
	if not (shoulder and elbow and wrist) then return nil end
	local att = hand:FindFirstChild(side .. "GripAttachment")
	return { hand = hand, shoulder = shoulder, elbow = elbow, wrist = wrist, grip = att and att.CFrame or CFrame.Angles(-math.pi / 2, 0, 0) }
end

-- ТЕЛО ИГРОКА ДЛЯ ОСВОБОЖДЕНИЯ: опускается на одно колено и наклоняется к пленному.
-- Повороты задаются в пространстве родительской детали (как у R6-позы пирата) и
-- переводятся в систему сустава, поэтому одинаково работают для R6 и R15.
local function findBody(char, hum)
	local b = { r15 = hum.RigType == Enum.HumanoidRigType.R15, hip = hum.HipHeight }
	if b.r15 then
		b.root = joint(char:FindFirstChild("LowerTorso"), "Root")
		b.waist = joint(char:FindFirstChild("UpperTorso"), "Waist")
		b.neck = joint(char:FindFirstChild("Head"), "Neck")
		b.rHip = joint(char:FindFirstChild("RightUpperLeg"), "RightHip")
		b.rKnee = joint(char:FindFirstChild("RightLowerLeg"), "RightKnee")
		b.lHip = joint(char:FindFirstChild("LeftUpperLeg"), "LeftHip")
		b.lKnee = joint(char:FindFirstChild("LeftLowerLeg"), "LeftKnee")
		b.lAnkle = joint(char:FindFirstChild("LeftFoot"), "LeftAnkle")
	else
		local torso = char:FindFirstChild("Torso")
		b.root = joint(char:FindFirstChild("HumanoidRootPart"), "RootJoint")
		b.neck = joint(torso, "Neck")
		b.rHip = joint(torso, "Right Hip")
		b.lHip = joint(torso, "Left Hip")
	end
	return b.root and b or nil
end
local function deg(p, y, r) return CFrame.fromEulerAnglesYXZ(math.rad(p), math.rad(y), math.rad(r or 0)) end
local function setJoint(j, rot, move, w)
	if not j or w <= 0 then return end
	local basis = j.C0.Rotation
	local target = basis:Inverse() * CFrame.new(move or Vector3.zero) * rot * basis
	j.inst.Transform = j.inst.Transform:Lerp(target, w)
end
local function kneelPose(b, w)
	if b.r15 then
		local drop = (b.hip > 0 and b.hip or 2) * 0.45
		setJoint(b.root, deg(-6, 0), Vector3.new(0, -drop, -0.2), w)
		setJoint(b.waist, deg(-30, 0), nil, w)
		setJoint(b.neck, deg(-16, 0), nil, w)
		setJoint(b.rHip, deg(78, 0, 0), nil, w)      -- передняя нога: бедро вперёд
		setJoint(b.rKnee, deg(-84, 0), nil, w)       -- голень вниз
		setJoint(b.lHip, deg(-4, 0, 0), nil, w)      -- задняя нога: бедро вниз
		setJoint(b.lKnee, deg(-90, 0), nil, w)       -- колено на земле, голень назад
		setJoint(b.lAnkle, deg(35, 0), nil, w)
	else
		-- У R6 нет колен: одна нога вперёд, другая назад, корпус ниже и наклонён.
		setJoint(b.root, deg(-22, 0), Vector3.new(0, -0.85, -0.2), w)
		setJoint(b.neck, deg(-14, 0), nil, w)
		setJoint(b.rHip, deg(72, 0), nil, w)
		setJoint(b.lHip, deg(-34, 0), nil, w)
	end
end
local function armTo(rig, target, w)
	local pivotCF = rig.shoulder.Part0.CFrame * rig.shoulder.C0
	local toTarget = pivotCF:PointToObjectSpace(target)
	if rig.elbow then
		local e, wr = rig.elbow, rig.wrist
		local upperLen = (e.C0.Position - rig.shoulder.C1.Position).Magnitude
		local lowerLen = (wr.C0.Position - e.C1.Position).Magnitude
		local d = math.clamp(toTarget.Magnitude, math.abs(upperLen - lowerLen) + 0.01, upperLen + lowerLen - 0.01)
		local inner = math.acos(math.clamp((upperLen ^ 2 + lowerLen ^ 2 - d ^ 2) / (2 * upperLen * lowerLen), -1, 1))
		local bend = CFrame.Angles(math.pi - inner, 0, 0)
		local forearm = e.C0 * bend * e.C1:Inverse() * wr.C0 * wr.C1:Inverse()
		rig.shoulder.inst.Transform = rig.shoulder.inst.Transform:Lerp(aim(rig.shoulder.C1:Inverse() * forearm.Position, toTarget), w)
		e.inst.Transform = e.inst.Transform:Lerp(bend, w)
	else
		local rest = rig.shoulder.C1:Inverse() * rig.handPoint
		rig.shoulder.inst.Transform = rig.shoulder.inst.Transform:Lerp(aim(rest, toTarget), w)
	end
end

------------------------------------------------------------------------
-- ОСТРОВ
------------------------------------------------------------------------
local island, pm, cm
local meter, alarmed = 0, false
local lastState, radioProp
local lastAttackAt
local voicesFired = {}
local ropesCut = false

local function isMissionActive()
	return player:GetAttribute("PoisonCoveMissionActive") == true
end

local function canSee(head, target, char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { pm, cm, char }
	params.IgnoreWater = true
	local hit = workspace:Raycast(head, target - head, params)
	return hit == nil or (hit.Instance and not hit.Instance.CanCollide and hit.Instance.Transparency > 0.5)
end

local function updateMeter(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local myHead = char and char:FindFirstChild("Head")
	local cam = workspace.CurrentCamera
	local active = pm and isMissionActive() and pm:GetAttribute("PirateState") == "Scene"
		and workspace:GetAttribute("PoisonCoveCutscenePlaying") ~= true and hum and hum.Health > 0 and myHead
	if not active then
		meter = math.max(0, meter - DECAY * dt)
		pivot.Visible = meter > 0.01 and not alarmed
		return
	end
	local root, head = pm:FindFirstChild("HumanoidRootPart"), pm:FindFirstChild("Head")
	local eye = head.Position
	local to = myHead.Position - eye
	local d = to.Magnitude
	local facing = flat(root.CFrame.LookVector)
	local angle = facing.Magnitude > 0.01 and math.acos(math.clamp(facing.Unit:Dot(flat(to).Unit), -1, 1)) or math.pi
	local seen = d < VIEW_RANGE and angle < VIEW_HALF_ANGLE and canSee(eye, myHead.Position, char)
	if seen then
		local edge = 1 - math.clamp((angle - VIEW_HALF_ANGLE * 0.6) / (VIEW_HALF_ANGLE * 0.4), 0, 1) * 0.5
		meter += dt / (NOTICE_MIN + (NOTICE_MAX - NOTICE_MIN) * (d / VIEW_RANGE)) * edge
	else
		meter = math.max(0, meter - DECAY * dt)
	end
	-- Дуга с той стороны, откуда смотрит пират.
	local v = cam.CFrame:VectorToObjectSpace(eye - cam.CFrame.Position)
	pivot.Rotation = math.deg(math.atan2(v.X, -v.Z))
	pivot.Visible = meter > 0.01
	local full = meter >= 1
	local color = full and Color3.fromRGB(255, 70, 55) or (meter > 0.66 and Color3.fromRGB(255, 170, 60) or Color3.new(1, 1, 1))
	local lit = meter * ((SEGMENTS + 1) / 2)
	for _, s in ipairs(segments) do
		local k = math.clamp(lit - s.order, 0, 1)
		s.frame.BackgroundColor3 = color
		s.frame.BackgroundTransparency = 0.78 - 0.73 * k
	end
	mark.TextColor3 = color
	mark.TextTransparency = 1 - smooth((meter - 0.35) / 0.3)
	if full and not alarmed then
		alarmed = true
		sound("Detected_Sting", 0.8):Play()
		-- The authoritative penalty flag shows the notice inside the quest tracker.
		remote:FireServer("alarm")
		task.delay(1.6, function() pivot.Visible = false end)
	end
end

-- Рация пирата: у уха во время звонка, потом в кармане.
local radioFollow -- { part, c0 }: куда ставить рацию в этом кадре
local function placeRadio(state)
	if state == "Scene" then
		if radioProp then radioProp:Destroy() radioProp = nil end
		return
	end
	if not radioProp then
		local template = ReplicatedStorage:FindFirstChild("MissionRadio")
		local copy = template and template:Clone()
		if not (copy and copy:FindFirstChild("Handle")) then return end
		radioProp = Instance.new("Model")
		radioProp.Name = "PirateRadio"
		for _, child in ipairs(copy:GetChildren()) do child.Parent = radioProp end
		copy:Destroy()
		for _, part in ipairs(radioProp:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, false, true
			end
		end
		-- Рация не на сварке, а заякорена и каждый кадр ставится в кулак или карман
		-- (см. RenderStepped): сварка к анимируемой на клиенте руке держала её не там.
		radioProp.Handle.Anchored = true
		radioProp.Parent = workspace
	end
	-- Пак анимаций с настоящей моделью знает, где у пирата кулак у уха и карман.
	local anim = require(ReplicatedStorage:WaitForChild("PirateAnimator"))
	if anim.radioHand and (state == "Ear" or state == "Hand") then
		radioFollow = { part = pm:FindFirstChild("Left Arm"), c0 = anim.radioHand }
	elseif anim.radioPocket and state == "Pocket" then
		radioFollow = { part = pm:FindFirstChild("Left Leg"), c0 = anim.radioPocket }
	elseif state == "Ear" then
		-- Прижата к левому уху: зеркало AT_EAR из катсцены игрока, по размеру головы.
		local head = pm:FindFirstChild("Head")
		local s = head and head.Size.Y or 1
		radioFollow = { part = head, c0 = CFrame.new(-(s * 0.6 + 0.3), -0.08 * s, -0.12 * s) * CFrame.Angles(0, math.rad(-90), math.rad(7)) }
	elseif state == "Hand" then
		radioFollow = { part = pm:FindFirstChild("Left Arm"), c0 = CFrame.new(0, -1.05, -0.15) * CFrame.Angles(math.rad(-90), 0, 0) }
	elseif state == "Dead" then
		radioProp:Destroy()
		radioProp = nil
	else
		local leg = pm:FindFirstChild("Left Leg")
		radioFollow = { part = leg, c0 = CFrame.new(-leg.Size.X / 2 - 0.12, 0.35, 0) * CFrame.Angles(0, math.rad(-90), 0) }
	end
end

-- Где рация в этот момент (тайминг как у поз пирата в PoisonCoveCutscene).
local lastRadioMode
local function updateRadio(state)
	local since = workspace:GetServerTimeNow() - (pm:GetAttribute("PirateStateAt") or 0)
	local mode = state
	-- Тайминг — метки клипа alarm из пака анимаций (radioHand, radioEar, radioEarEnd, radioPocket).
	if state == "Radio" then
		local anim = require(ReplicatedStorage:WaitForChild("PirateAnimator"))
		local inHand = anim.event("alarm", "radioHand") or 1.55
		local pocketAt = anim.event("alarm", "radioPocket") or 4.1
		if since >= (anim.event("alarm", "radioEar") or 1.95) and since < (anim.event("alarm", "radioEarEnd") or 3.95) then
			mode = "Ear"
		elseif since >= inHand and since < pocketAt then
			mode = "Hand"
		else
			mode = "Pocket"
		end
	elseif state == "Flee" then
		mode = "Ear"
	elseif state ~= "Scene" and state ~= "Dead" then
		mode = "Pocket"
	end
	if mode == lastRadioMode then return end
	lastRadioMode = mode
	placeRadio(mode)
end

local function onState(state)
	updateRadio(state)
	if state == lastState then return end
	lastState = state
	local head = pm:FindFirstChild("Head")
	if state == "Radio" then
		-- Сначала испуг и поиск рации, говорить начинает, когда поднёс её к уху.
		task.delay(2.0, function() sound("P_Alarm", 1, head):Play() end)
		alarmed = true
	elseif state == "Flee" then
		task.delay(0.3, function() sound("P_AlarmRun", 1, head):Play() end)
	elseif state == "Scene" then
		alarmed, meter = false, 0
	end
end

------------------------------------------------------------------------
-- ОСВОБОЖДЕНИЕ ПЛЕННОГО
------------------------------------------------------------------------
local freeing = false
local CaptiveBindings = require(ReplicatedStorage:WaitForChild("StartCoveCharacterAssets"):WaitForChild("CaptiveBindings"))
local bindings
local function cutRopes()
	if ropesCut then return end
	ropesCut = true
	if bindings then
		bindings:release(island)
		bindings = nil
	end
end

-- НОЖ: собран из двух деталей известного размера, клинок 0.75 ст. Каждый кадр
-- ставится в кулак игрока клинком к верёвке на запястьях пленного.
local KNIFE_HANDLE, KNIFE_BLADE = Vector3.new(0.2, 0.2, 0.5), Vector3.new(0.05, 0.16, 0.75)
local function makeKnife()
	local model = Instance.new("Model")
	model.Name = "PoisonCoveKnife"
	local function part(name, size, color, material)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color, p.Material = name, size, color, material
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Parent = model
		return p
	end
	part("Handle", KNIFE_HANDLE, Color3.fromRGB(92, 60, 36), Enum.Material.Wood)
	part("Blade", KNIFE_BLADE, Color3.fromRGB(196, 200, 206), Enum.Material.Metal)
	model.Parent = workspace
	return model
end
local function placeKnife(knife, gripPos, dir)
	local cf = CFrame.lookAt(gripPos, gripPos + dir)
	knife.Handle.CFrame = cf
	knife.Blade.CFrame = cf * CFrame.new(0, 0, -(KNIFE_HANDLE.Z + KNIFE_BLADE.Z) / 2)
end
-- Точка, где сжат кулак: у R6 низ руки, у R15 кисть.
local function fistPoint(rig)
	if rig.elbow then return rig.hand.Position - rig.hand.CFrame.UpVector * 0.15 end
	return (rig.hand.CFrame * Vector3.new(0, -0.85, 0))
end
-- Точку ножа совмещаем с новым узлом между запястьями.
local function captiveWrists()
	local l, r = cm:FindFirstChild("Left Arm"), cm:FindFirstChild("Right Arm")
	if bindings then return bindings.knot:GetPivot() * Vector3.new(0, 0, -0.145) end
	if not (l and r) then return cm.Torso.Position end
	return ((l.CFrame * Vector3.new(0, -0.46, 0)) + (r.CFrame * Vector3.new(0, -0.46, 0))) / 2
end

local function freeCaptive()
	if freeing then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local torso = cm:FindFirstChild("Torso")
	if not (hum and hrp and torso) or hum.Health <= 0 then return end
	freeing = true
	-- Точка прямо перед пленным; пока игрок не дошёл, он идёт сам, без телепорта.
	local seat = cm.HumanoidRootPart.CFrame
	local front = flat(seat.LookVector).Unit
	local point = Vector3.new(seat.X, hrp.Position.Y, seat.Z) + front * FREE_POINT
	ContextActionService:BindActionAtPriority("PoisonCoveFreeLock", function() return Enum.ContextActionResult.Sink end, false,
		Enum.ContextActionPriority.High.Value, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump)
	local started = os.clock()
	hum:MoveTo(point)
	while os.clock() - started < 7 and flat(hrp.Position - point).Magnitude > 0.9 and hum.Health > 0 do
		hum:MoveTo(point)
		task.wait(0.1)
	end
	local facing = Vector3.new(seat.X, hrp.Position.Y, seat.Z)
	hrp.CFrame = CFrame.lookAt(Vector3.new(point.X, hrp.Position.Y, point.Z), facing)
	hrp.Anchored = true
	hum.AutoRotate = false
	remote:FireServer("freeStart")

	local rig = findArm(char, hum)
	local leftRig = findArm(char, hum, "Left")
	local body = findBody(char, hum)
	local knife = rig and makeKnife()
	local knifeDir = flat(torso.Position - hrp.Position)
	knifeDir = knifeDir.Magnitude > 0.01 and knifeDir.Unit or hrp.CFrame.LookVector
	local knifeConn
	if knife then
		knifeConn = RunService.PreRender:Connect(function()
			if not knife or not knife.Parent then knifeConn:Disconnect() return end
			local fist = fistPoint(rig)
			local dir = captiveWrists() - fist
			dir = Vector3.new(dir.X, dir.Y * 0.35, dir.Z)
			placeKnife(knife, fist, dir.Magnitude > 0.01 and dir.Unit or knifeDir)
		end)
	end
	local hidden = {}
	for _, t in ipairs(char:GetChildren()) do
		if t:IsA("Tool") then
			for _, p in ipairs(t:GetDescendants()) do
				if p:IsA("BasePart") then p.LocalTransparencyModifier = 1; hidden[p] = true end
			end
		end
	end
	local waitStart = os.clock()
	while not cm:GetAttribute("FreeAt") and os.clock() - waitStart < 2 do task.wait() end
	local freeAt = cm:GetAttribute("FreeAt")
	local connection
	connection = RunService.PreSimulation:Connect(function()
		local t = freeAt and workspace:GetServerTimeNow() - freeAt or 9
		-- 0–0.55 встаёт на колено, 0.6–1.7 пилит, 1.7 верёвка лопается,
		-- 2.3–2.9 поднимается и подаёт пленному руку, тот встаёт вместе с ним.
		if body then
			kneelPose(body, smooth(t / 0.55) * (1 - smooth((t - 2.3) / 0.6)))
		end
		local wrists = captiveWrists()
		if leftRig then
			-- Левой придерживает связанные запястья, пока режет.
			local hold = wrists + knifeDir * 0.15 - torso.CFrame.RightVector * 0.35 + Vector3.new(0, 0.1, 0)
			armTo(leftRig, hold, smooth((t - 0.3) / 0.3) * (1 - smooth((t - 1.75) / 0.25)))
		end
		if rig then
			-- Кулак держим так, чтобы середина клинка легла на верёвку у запястий и пилила поперёк.
			local saw = t > 0.6 and math.sin((t - 0.6) * 16) * 0.16 or 0
			local cut = wrists - knifeDir * (KNIFE_HANDLE.Z * 0.5 + KNIFE_BLADE.Z * 0.55)
				+ torso.CFrame.RightVector * saw
			local hand = cm:FindFirstChild("Right Arm")
			local offer = hand and (hand.CFrame * Vector3.new(0, -1, 0)) or wrists
			local w = smooth((t - 0.2) / 0.4) * (1 - smooth((t - 4.6) / 0.5))
			armTo(rig, t < 1.8 and cut or offer, w)
		end
		if knife and t > 2.0 then knife:Destroy() knife = nil end
		if t >= 5.2 then
			connection:Disconnect()
			for p in pairs(hidden) do if p.Parent then p.LocalTransparencyModifier = 0 end end
			if knife then knife:Destroy() end
			hrp.Anchored = false
			hum.AutoRotate = true
			ContextActionService:UnbindAction("PoisonCoveFreeLock")
			freeing = false
		end
	end)
end

local function freeingTimeline()
	local at = cm:GetAttribute("FreeAt")
	if not at then return end
	local t = workspace:GetServerTimeNow() - at
	if t >= 0.6 and not voicesFired.cut then
		voicesFired.cut = true
		local saw = sound("Rope_Saw", 1, cm:FindFirstChild("Torso"))
		saw.Looped = true
		saw:Play()
		voicesFired.saw = saw
	end
	if t >= 1.7 and not voicesFired.snap then
		voicesFired.snap = true
		if voicesFired.saw then voicesFired.saw:Stop() end
		sound("Rope_Snap", 1, cm:FindFirstChild("Torso")):Play()
	end
	if t >= 1.7 then cutRopes() end
	if t >= 4.4 and not voicesFired.thanks then
		voicesFired.thanks = true
		sound("C_Thanks", 1, cm:FindFirstChild("Head")):Play()
		local myId = player.UserId
		if cm:GetAttribute("FreeBy") == myId or isMissionActive() then
			showSubtitle("Спасибо… Я обязан тебе жизнью.", 3)
		end
	end
	if cm:GetAttribute("Freed") and not voicesFired.done then
		voicesFired.done = true
		if cm:GetAttribute("FreeBy") == player.UserId then showBanner("Пленный освобождён", 3) end
	end
end

local function bind(model)
	local folder = model:WaitForChild("StartCoveActors", 60)
	pm = folder and folder:WaitForChild("Pirate_StationKeeper", 60)
	cm = folder and folder:WaitForChild("Captive_Prisoner", 60)
	if not (pm and cm) then return end
	island = model
	meter, alarmed, lastState, ropesCut, voicesFired = 0, false, nil, false, {}
	lastRadioMode = nil
	bindings = nil
	local prisoner = cm
	task.spawn(function()
		local rig = CaptiveBindings.new(prisoner)
		if cm ~= prisoner or not rig then return end
		if ropesCut or prisoner:GetAttribute("Freed") then
			rig:release(model)
		else
			bindings = rig
		end
	end)
	model.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") and d.Name == "FreeCaptivePrompt" then
			d.Triggered:Connect(function() task.spawn(freeCaptive) end)
		end
	end)
	local existing = cm:FindFirstChild("FreeCaptivePrompt", true)
	if existing then existing.Triggered:Connect(function() task.spawn(freeCaptive) end) end
end

workspace.ChildAdded:Connect(function(child)
	if child.Name == ISLAND_NAME and child:IsA("Model") then task.spawn(bind, child) end
end)
for _, child in ipairs(workspace:GetChildren()) do
	if child.Name == ISLAND_NAME and child:IsA("Model") then task.spawn(bind, child) end
end

RunService.RenderStepped:Connect(function(dt)
	if not (island and island.Parent and pm and pm.Parent and cm and cm.Parent) then
		pivot.Visible = false
		return
	end
	if bindings then bindings:follow() end
	onState(pm:GetAttribute("PirateState") or "Scene")
	if radioProp and radioProp.Parent and radioFollow and radioFollow.part then
		radioProp.Handle.CFrame = radioFollow.part.CFrame * radioFollow.c0
	end
	local attackAt = pm:GetAttribute("AttackAt")
	if attackAt and attackAt ~= lastAttackAt then
		lastAttackAt = attackAt
		sound("Sword_Swish", 0.8, pm:FindFirstChild("Right Arm")):Play()
	end
	updateMeter(dt)
	freeingTimeline()
end)
