local Clips = require(script.Parent.StartCoveActorClips)
local Animation = {}
local joints = {
	Torso = "RootJoint", Head = "Neck", ["Left Arm"] = "Left Shoulder", ["Right Arm"] = "Right Shoulder",
	["Left Leg"] = "Left Hip", ["Right Leg"] = "Right Hip",
}

function Animation.sample(name, t)
	local clip = Clips[name]
	t = clip.loop and t % clip.length or math.clamp(t, 0, clip.length)
	local low, high = 1, #clip.keys - 1
	while low < high do
		local mid = math.ceil((low + high) / 2)
		if clip.keys[mid].t <= t then low = mid else high = mid - 1 end
	end
	local a, b = clip.keys[low], clip.keys[low + 1]
	local alpha = math.clamp((t - a.t) / math.max(0.00001, b.t - a.t), 0, 1)
	local pose = {}
	for part, values in pairs(a.p) do
		pose[part] = CFrame.new(table.unpack(values)):Lerp(CFrame.new(table.unpack(b.p[part] or values)), alpha)
	end
	return pose
end

function Animation.bind(model)
	local motors = {}
	for part, name in pairs(joints) do
		local motor = model:FindFirstChild(name, true)
		if not motor or not motor:IsA("Motor6D") or not motor.Part0 or not motor.Part1 then return nil end
		local base = motor:GetAttribute("CoveBaseC0") or motor.C0
		motors[part] = { motor = motor, base = base, basis = base.Rotation }
	end
	return { model = model, role = model:GetAttribute("CoveActorRole"), motors = motors }
end

function Animation.apply(rig, t)
	if rig.model:GetAttribute("ActorAnimationEnabled") == false then return end
	local pose = Animation.sample(rig.role == "Pirate" and "PirateIdle" or "CaptiveIdle", t)
	for part, entry in pairs(rig.motors) do
		-- Native character-pack poses are in body axes; convert to the R6 joint basis.
		entry.motor.C0 = entry.base * entry.basis:Inverse() * (pose[part] or CFrame.identity) * entry.basis
		entry.motor.Transform = CFrame.identity
	end
end

return Animation
