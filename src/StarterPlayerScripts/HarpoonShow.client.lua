-- В Play из клиентской Command Bar: _G.HarpoonShow(). Повторный вызов останавливает показ.
local Run = game:GetService("RunService")
if not Run:IsStudio() then return end
local RS = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local Show = require(RS:WaitForChild("HarpoonShow"))
local Motion = require(RS:WaitForChild("WeaponMotion"))
local Flight = require(RS:WaitForChild("HarpoonFlight"))
local Model = require(RS:WaitForChild("HarpoonModel"))
local cancel

local function dummy(name, stage)
	local actor = RS:WaitForChild(name, 5):Clone()
	local hum = actor:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.RequiresNeck = false
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	for _, p in actor:GetDescendants() do
		if p:IsA("BaseScript") then p:Destroy()
		elseif p:IsA("BasePart") then
			p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			if p.Parent == actor then p.Anchored = true end
		end
	end
	actor.PrimaryPart = actor.HumanoidRootPart
	actor.Parent = stage
	return actor
end

_G.HarpoonShow = function()
	if cancel then cancel() return end
	local cam = workspace.CurrentCamera
	local mode, at, fov, focus = cam.CameraType, cam.CFrame, cam.FieldOfView, cam.Focus
	local stage = Instance.new("Folder")
	stage.Name, stage.Parent = "HarpoonShow", workspace
	local function stop()
		Run:UnbindFromRenderStep("HarpoonShow")
		stage:Destroy()
		cam.CFrame, cam.Focus, cam.FieldOfView, cam.CameraType = at, focus, fov, mode
		cancel = nil
	end
	cancel = stop
	local ok, err = pcall(function()
		local pos = player.Character:GetPivot().Position
		local origin = CFrame.new(pos.X + 100, (workspace:GetAttribute("WaterY") or pos.Y - 4) + 1, pos.Z)
		for z = -38, 48 do
			local p = Instance.new("Part")
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			p.Size, p.CFrame = Vector3.new(10, .36, .97), origin * CFrame.new(0, -.18, z)
			p.Material, p.Color, p.Parent = Enum.Material.Wood, Color3.fromHex(z % 2 == 0 and "C78B55" or "B87A4C"), stage
		end
		local hero = dummy("Fisherman_R6", stage)
		local pirate = dummy("SurvivorPirate", stage)
		local frame = Show.sequence(Show.rig(hero), Motion, Flight)
		for _, j in hero:GetDescendants() do
			if j:IsA("Motor6D") then j:Destroy() end
		end
		pirate:PivotTo(origin * frame(0).pirate)
		local body, offset = Model.look()
		if not stage.Parent then body:Destroy() return end
		body.Anchored, body.Parent = true, stage
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Parent, b.Parent = hero["Right Arm"], body
		b.Position = offset:PointToObjectSpace(Model.BUTT)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1, beam.Width0, beam.Width1 = a, b, .09, .09
		beam.Color, beam.FaceCamera, beam.Segments = ColorSequence.new(Color3.fromHex("CDB27A")), true, 16
		beam.Transparency, beam.Parent = NumberSequence.new(0), stage
		cam.CameraType = Enum.CameraType.Scriptable
		local start = os.clock()
		Run:BindToRenderStep("HarpoonShow", Enum.RenderPriority.Camera.Value + 10, function()
			local t = os.clock() - start
			if t >= Show.duration or workspace.CurrentCamera ~= cam then stop() return end
			local f = frame(t)
			hero.HumanoidRootPart.CFrame = origin * f.root
			for n, cf in f.parts do hero[n].CFrame = origin * f.root * cf end
			body.CFrame = origin * f.weapon * offset
			a.WorldCFrame = CFrame.new(origin * f.grip) * CFrame.Angles(0, 0, -math.pi / 2)
			beam.Enabled = f.rope
			beam.CurveSize0 = f.label == "Возврат" and .2 or math.min((b.WorldPosition - a.WorldPosition).Magnitude * .12, 4)
			cam.CFrame, cam.FieldOfView = origin * f.camera, f.fov
			cam.Focus = cam.CFrame * CFrame.new(0, 0, -10)
		end)
	end)
	if not ok then stop() warn("[Острога] " .. tostring(err)) end
end
