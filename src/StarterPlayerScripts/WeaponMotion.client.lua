--[[
	Ставит позы оружия на своего и остальных игроков. Для остроги и ручного
	оружия верхний слой R15 рассчитывается по суставам конкретного аватара.

	⚠️ ПОЗУ АНИМАТОРА ЧИТАЕМ В PreSimulation. Там она свежая; в кадре отрисовки в
	Transform уже лежит наша, и смешивание с ней накапливалось бы. Повтор перед
	отрисовкой нужен ригам на AnimationConstraint (см. HammerSwing).
]]
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Motion = require(RS:WaitForChild("WeaponMotion"))
local R15 = require(RS:WaitForChild("ArmR15"))
local ArmDefs = require(RS:WaitForChild("ArmDefs"))
local Arms = (ArmDefs.ARMS_ENABLED or ArmDefs.studio) and require(script.Parent:WaitForChild("ArmView"))
local AxeTools = require(RS:WaitForChild("AxeTools"))
local me = Players.LocalPlayer
local FLAT = Vector3.new(1, 0, 1)

local NAMES = { "Root", "Waist", "Neck", "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "LeftWrist",
	"RightHip", "RightKnee", "RightAnkle", "LeftHip", "LeftKnee", "LeftAnkle" }
local LIMB = {
	Torso = "Root", LowerTorso = "Root", UpperTorso = "Waist", Head = "Neck",
	["Right Arm"] = "RightShoulder", ["Left Arm"] = "LeftShoulder", ["Right Leg"] = "RightHip", ["Left Leg"] = "LeftHip",
	RightUpperArm = "RightShoulder", RightLowerArm = "RightElbow", RightHand = "RightWrist",
	LeftUpperArm = "LeftShoulder", LeftLowerArm = "LeftElbow", LeftHand = "LeftWrist",
	RightUpperLeg = "RightHip", RightLowerLeg = "RightKnee", RightFoot = "RightAnkle",
	LeftUpperLeg = "LeftHip", LeftLowerLeg = "LeftKnee", LeftFoot = "LeftAnkle",
}
local LOWER = { RightHip = true, RightKnee = true, RightAnkle = true, LeftHip = true, LeftKnee = true, LeftAnkle = true }

-- скелет персонажа: суставы любого вида (Motor6D или AnimationConstraint)
local function readRig(char, hum)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then return nil end
	local r6 = hum.RigType == Enum.HumanoidRigType.R6
	local joints, j = {}, {}
	for _, d in char:GetDescendants() do
		local limb, c0, c1
		if d:IsA("Motor6D") and d.Part1 then
			limb, c0, c1 = d.Part1, d.C0, d.C1
		elseif d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1 then
			limb, c0, c1 = d.Attachment1.Parent, d.Attachment0.CFrame, d.Attachment1.CFrame
		end
		local name = limb and limb.Parent == char and LIMB[limb.Name]
		if name and not (joints[name] and joints[name]:IsA("AnimationConstraint")) then
			joints[name], j[name] = d, { c0, c1 }
		end
	end
	for _, n in NAMES do
		if not j[n] and not (r6 and (n == "Waist" or n:find("Elbow") or n:find("Wrist") or n:find("Knee") or n:find("Ankle"))) then return nil end
	end
	local rig = { r6 = r6, j = j }
	if r6 then
		rig.k = char.Torso.Size.Y / 2
		rig.floor = hum.HipHeight + root.Size.Y / 2 + char["Left Leg"].Size.Y
	else
		rig.floor = hum.HipHeight + root.Size.Y / 2
		rig.k = rig.floor / 3
		local hand, foot = char.RightHand, char.RightFoot
		local grip = hand:FindFirstChild("RightGripAttachment")
		rig.fist = grip and math.max(.05, j.RightWrist[2].Position.Y - grip.Position.Y) or hand.Size.Y / 2
		rig.sole = j.RightAnkle[2].Position.Y + foot.Size.Y / 2
	end
	return { rig = rig, joints = joints, root = root, hum = hum, char = char }
end

local states = {}
local function kindOf(tool)
	if not tool then return nil end
	if Arms and tool:GetAttribute("ArmEpoch") then return "arm" end
	if tool.Name == "Harpoon" then return "spear" end
	return AxeTools.isAxe(tool) and "axe" or nil
end
-- оружие в системе «жало/обух вперёд, лезвие вверх» относительно Handle
local function toolFrame(tool, kind)
	if kind == "spear" then return CFrame.identity end
	local g = tool.Grip
	local shaft, edge = g.UpVector, g.LookVector
	return CFrame.fromMatrix(g.Position, edge:Cross(-shaft), edge, -shaft)
end

local function play(player, name)
	local s = states[player]
	if not s or not Motion.clips[name] then return end
	s.clip, s.clipT = name, 0
	s.from, s.fade = s.pose, 0
end
_G.PlayWeaponMotion = function(name) play(me, name) end
RS:WaitForChild("WeaponMotionPlay").OnClientEvent:Connect(play)

-- скорость относительно пола: плот сам едет, и бежать на месте нельзя
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude
local function ground(s, dt)
	s.groundT = (s.groundT or 0) - dt
	if s.groundT <= 0 then
		s.groundT = .1
		ray.FilterDescendantsInstances = { s.char }
		local hit = workspace:Raycast(s.root.Position, Vector3.new(0, -s.rig.floor - 2.5, 0), ray)
		s.floor = hit and hit.Instance or nil
	end
	local base = Vector3.zero
	if s.floor and s.floor.Parent and not s.floor:IsA("Terrain") then base = s.floor:GetVelocityAtPosition(s.root.Position) end
	local v = s.root.CFrame:VectorToObjectSpace((s.root.AssemblyLinearVelocity - base) * FLAT)
	s.v = s.v and s.v:Lerp(v, 1 - math.exp(-12 * dt)) or v
	return s.v
end

local FREE = { [Enum.HumanoidStateType.Swimming] = true, [Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Seated] = true, [Enum.HumanoidStateType.Dead] = true, [Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true, [Enum.HumanoidStateType.FallingDown] = true }

local function put(s)
	if s.view then s.view:place(s.root.CFrame * (s.base or CFrame.identity)) end
	if s.stowed and s.stowFrame then s.stowed.CFrame=s.root.CFrame*s.stowFrame end
	for name, turn in s.out do
		local j = s.joints[name]
		if j and j.Parent then j.Transform = turn end
	end
	if s.weld and s.weld.Parent and s.gripC0 then s.weld.C0 = s.gripC0 end
end
local function release(player)
	local s = states[player]
	if not s then return end
	if s.view then s.view:destroy() end
	if s.stowed then s.stowed:Destroy() end
	for name in s.out or {} do
		local j = s.joints[name]
		if j and j.Parent then j.Transform = name=="Root" and s.walkRoot or CFrame.identity end
	end
	if s.visible then
		for part,old in s.visible do if part.Parent then part.LocalTransparencyModifier=old end end
	end
	if s.weld and s.weld.Parent and s.weldC0 then s.weld.C0 = s.weldC0 end
	states[player] = nil
end

local function melee(player, s, v, dt)
	local char, kind, k, speed = s.char, s.kind, s.rig.k, v.Magnitude / s.rig.k
	local aiming = kind == "spear" and char:GetAttribute("HarpoonAim") == true
	if player == me and _G.HarpoonAiming ~= nil then aiming = kind == "spear" and _G.HarpoonAiming end
	local pitch = player == me and _G.HarpoonPitch or char:GetAttribute("HarpoonPitch") or 0
	s.pitch = (s.pitch or pitch) + (pitch - (s.pitch or pitch)) * (1 - math.exp(-16 * dt))
	if aiming ~= (s.aiming or false) then
		s.aiming = aiming
		if aiming then play(player, "SpearDraw") elseif s.clip == "SpearDraw" then s.clip, s.from, s.fade = nil, s.pose, 0 end
	end
	local out = kind == "spear" and char:GetAttribute("HarpoonOut") == true
	-- Без промежуточного кадра стойки между броском и перехватом верёвки.
	if out and (not s.clip or s.clip == "SpearThrow" and s.clipT + dt >= Motion.clips.SpearThrow.length) then
		play(player, "SpearHaul")
	elseif not out and s.clip == "SpearHaul" then play(player, "SpearCatch") end

	if s.rig.arm15 then
		if s.clip then
			s.clipT += dt
			local length = R15.lengths[s.clip]
			if not length or s.clipT >= length and s.clip ~= "SpearHaul" then s.clip = nil end
		end
		s.aim += ((aiming and 1 or 0)-s.aim)*(1-math.exp(-14*dt))
		return R15.spear(s.rig.arm15,{clip=s.clip,time=s.clipT,clock=s.clock,aim=s.aim,pitch=s.pitch,
			phase=s.phase,speed=speed,equip=s.clock,away=s.away})
	end

	local base = Motion.locomotion(aiming and "aim" or kind, s.phase, v.X / k, v.Z / k, s.clock)
	local pose = base
	if s.clip then
		s.clipT += dt
		local c = Motion.clips[s.clip]
		if not c.loop and s.clipT >= c.length then
			s.clip = nil
		else
			local shot = Motion.sample(s.clip, s.clipT)
			-- на ходу ноги продолжают шагать, верх отыгрывает удар
			local walk = math.clamp((speed - 1) / 3, 0, 1)
			pose = Motion.mix(shot, base, walk, Motion.LEGS)
		end
	end
	if s.aiming or s.clip == "SpearThrow" and s.clipT < .2 then pose = Motion.pitch(pose, s.pitch) end
	if s.from then
		s.fade += dt / .09
		if s.fade >= 1 then s.from = nil else
			local u = s.fade
			pose = Motion.mix(s.from, pose, u * u * (3 - 2 * u))
		end
	end
	s.pose = pose

	return Motion.solve(s.rig, pose)
end

local function update(player, dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local tool = char and char:FindFirstChildOfClass("Tool")
	local kind = kindOf(tool)
	local s = states[player]
	-- При снятии Tool управление уже отключено. Доигрываем только визуальный выход.
	if s and not tool and s.char==char and s.rig.arm15 and (s.away or 0)<.24 then
		if not s.away and s.view then s.view:detach() end
		if not s.away and s.kind=="spear" and not char:GetAttribute("HarpoonOut") then
			local handle=s.tool:FindFirstChild("Handle")
			local look=handle and handle:FindFirstChild("HarpoonLook")
			if look and look.Archivable then
				local copy=look:Clone()
				for _,joint in copy:GetChildren() do
					if joint:IsA("JointInstance") or joint:IsA("Constraint") then joint:Destroy() end
				end
				copy.Anchored,copy.CanCollide,copy.CanQuery,copy.CanTouch=true,false,false,false
				copy.LocalTransparencyModifier=0
				s.stowed,s.offset=copy,handle.CFrame:ToObjectSpace(look.CFrame)
				copy.Parent=workspace
			end
		end
		s.away = (s.away or 0)+dt
		kind,tool = s.kind,s.tool
	end
	if not kind or not hum or hum.Health <= 0 or char:GetAttribute("Sleeping") or char:GetAttribute("RescueState") or char:GetAttribute("RescueCarrying") then
		if s then release(player) end
		return
	end
	if s and (s.char ~= char or s.tool ~= tool or s.away and tool.Parent==char or not s.away and s.view and s.view.epoch ~= tool:GetAttribute("ArmEpoch")) then release(player) s = nil end
	if not s then
		s = readRig(char, hum)
		if not s then return end
		s.tool, s.kind, s.clock, s.phase, s.legs, s.aim = tool, kind, 0, 0, 1, 0
		if not s.rig.r6 and kind~="axe" then
			s.rig.arm15 = R15.read(char,s.rig.j)
			if not s.rig.arm15 then return end
			s.rig.k = s.rig.arm15.k
			if player == me then s.visible = {} end
		end
		if kind == "arm" then
			s.view = Arms.new(s, player == me)
			if not s.view then return end
		else
			s.frame = toolFrame(tool, kind)
		end
		states[player] = s
	end
	local cam = workspace.CurrentCamera
	if player ~= me and cam and (cam.CFrame.Position - s.root.Position).Magnitude > 260 then
		if s.view then s.view.model.Parent = nil end
		s.out = nil
		return
	end

	s.clock += dt
	local v = ground(s, dt)
	local k = s.rig.k
	local speed = v.Magnitude / k
	s.phase = (s.phase + dt * Motion.cadence(speed) * math.min(speed / 1.5, 1)) % 1

	-- Сохраняем движение корня от Animator. Оружие следует той же базе, что и плечи.
	if s.rig.arm15 then
		local current=s.joints.Root.Transform
		if not s.out or current~=s.out.Root then s.walkRoot=current end
		local pivot=s.rig.j.Root[1]
		s.base=pivot*s.walkRoot*pivot:Inverse()
	end
	local r
	if s.view then
		local frame = s.view:update(s, v / k, dt)
		r = s.rig.r6 and Motion.solve(s.rig,frame,true) or frame
	else
		r = melee(player, s, v, dt)
	end
	if s.rig.arm15 then
		r.turn.Root=s.walkRoot*r.turn.Root
		if s.stowed then s.stowFrame=s.base*r.weapon*s.offset end
	end
	local state = hum:GetState()
	local air = state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
	local whole = FREE[state] and 0 or 1
	s.whole = (s.whole or whole) + (whole - (s.whole or whole)) * (1 - math.exp(-14 * dt))
	s.legs += ((air and 0 or 1) - s.legs) * (1 - math.exp(-14 * dt))
	s.out = s.out or {}
	for name in r.turn do
		local j = s.joints[name]
		local w = s.whole * (LOWER[name] and s.legs or 1)
		s.out[name] = w > .995 and r.turn[name] or j.Transform:Lerp(r.turn[name], w)
	end
	-- хват: оружие стоит ровно так, как задумано позой
	local hand = char:FindFirstChild(s.rig.r6 and "Right Arm" or "RightHand")
	local handle = tool:FindFirstChild("Handle")
	if not s.view and not (s.weld and s.weld.Parent) then
		s.weld = nil
		for _, w in hand and hand:GetChildren() or {} do
			if w:IsA("JointInstance") and w.Part1 == handle then s.weld, s.weldC0 = w, w.C0 end
		end
	end
	if s.weld then
		local part = r.parts[hand.Name]
		local want = part:Inverse() * r.weapon * s.frame:Inverse() * s.weld.C1
		s.gripC0 = s.whole > .995 and want or s.weldC0:Lerp(want, s.whole)
	end
	put(s)
end

Run.PreSimulation:Connect(function(dt)
	for _, p in Players:GetPlayers() do update(p, math.min(dt, .1)) end
	for p in states do if not p.Parent then release(p) end end
end)
-- После стандартного контроллера прозрачности возвращаем только руки и острогу.
local function closeView(s)
	local cam = workspace.CurrentCamera
	local close = cam and (cam.CFrame.Position-cam.Focus.Position).Magnitude < 1
	local function show(part)
		if part then
			if not s.visible[part] then s.visible[part] = part.LocalTransparencyModifier end
			part.LocalTransparencyModifier = 0
		end
	end
	if close then
		for _,name in {"RightUpperArm","RightLowerArm","RightHand","LeftUpperArm","LeftLowerArm","LeftHand"} do
			show(s.char:FindFirstChild(name))
		end
		if s.kind=="spear" then
			local handle=s.tool:FindFirstChild("Handle")
			if handle then show(handle:FindFirstChild("HarpoonLook") or handle) end
		end
	elseif next(s.visible) then
		for part in s.visible do if part.Parent then part.LocalTransparencyModifier=0 end end
		table.clear(s.visible)
	end
end
Run:BindToRenderStep("WeaponMotion", Enum.RenderPriority.Character.Value + 2, function()
	for _, s in states do
		if s.out then put(s) end
		if s.visible then closeView(s) end
	end
end)
print("[Оружие] движения готовы")
