local Clips = require(script.Parent:WaitForChild("WorkerClips"))
local Motion = {clips = Clips.clips, order = Clips.order}
local C, V = CFrame.new, Vector3.new
local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u*u*(3-2*u)
end

-- Ключи заданы в системе опоры. Интерполируем до перевода в Motor6D,
-- иначе между ключами корень тащит за собой опорную ногу.
function Motion.pose(name, t, narrow, previous, blend, look)
	local p = Clips.sample(name,t,narrow)
	local take = name == "Lift" and smooth(t/.82) or name == "Lower" and smooth((1.7-t)/.55)
		or (name == "Carry" or Clips.clips[name].carry) and 1 or 0
	local wrench = (name == "Wrench" or name == "Hammer") and smooth(math.min(t,Clips.clips[name].length-t)/.36) or 0
	p.take, p.tool = take, wrench
	if previous and blend < 1 then
		local u = smooth(blend)
		local start = narrow and Clips.clips[name].keys[1].narrow or Clips.clips[name].keys[1].p
		for _, k in Clips.order do
			local diff = start[k]:ToObjectSpace(previous[k])
			p[k] = C(previous[k].Position:Lerp(p[k].Position,u)) * p[k].Rotation * diff.Rotation:Lerp(CFrame.identity,u)
		end
		for _, k in {"take","tool","height","jump"} do p[k] = previous[k]*(1-u) + p[k]*u end
	end
	local yaw = (look or 0)*(previous and smooth(blend) or 1)
	if yaw ~= 0 and (name == "Point" or name == "Plead" or name == "LookAround" or name == "Thanks") then
		local turn = CFrame.Angles(0,yaw*.44,0)
		for _, k in {"Head","Torso","Left Arm","Right Arm"} do p[k] = turn*p[k] end
		yaw *= .56
	end
	p.Head *= CFrame.Angles(0,yaw,0)
	for _, s in {-1,1} do
		local leg = s < 0 and "Left Leg" or "Right Leg"
		local cf = p[leg]
		local bank = math.atan2(cf.RightVector.Y, cf.RightVector.X)
		local edge = bank > 0 and -.5 or .5
		local jump = p.jump
		p[leg] = C(.5*s+edge,jump,0)*CFrame.Angles(0,0,bank)*C(-edge,1,0)
		if previous and previous.step and blend < 1 then
			local offset = previous.step[leg]
			local u = smooth(blend)
			p[leg] += offset*(1-u) + Vector3.yAxis*(offset.Magnitude*u*(1-u))
		end
	end
	-- Ящик берут за боковины, ключ после работы остаётся на поясе.
	p.Crate = C(0,p.height,narrow and -1.32 or -1.55)
	if p.take > 0 then
		for _, s in {-1,1} do
			local key = s < 0 and "Left Arm" or "Right Arm"
			local hand = p.Crate.Position + V(s*.97,.09,0)
			local shoulder = p.Torso * V(s*1.35,.55,0)
			local axis = (shoulder-hand).Unit
			local right = axis:Cross(Vector3.zAxis)
			if right.Magnitude < .05 then right = Vector3.xAxis end
			local grip = CFrame.fromMatrix(hand+axis*.78,right.Unit,axis)
			p[key] = p[key]:Lerp(grip,p.take)
		end
	end
	p.Wrench = (C(1.09,2.24,0)*CFrame.Angles(1.44,0,0)):Lerp(p["Right Arm"]*C(0,-.8,-.25)*CFrame.Angles(-.55,0,0),p.tool)
	if narrow then
		for _, k in {"Left Arm","Right Arm","Wrench","Head","Torso"} do
			local cf = p[k]
			local size = k == "Wrench" and V(.18,.46,2.02) or k == "Torso" and V(2.12,2.25,1.32) or k == "Head" and V(1.82,1.83,1.94) or V(1.1,2.01,1.1)
			local h = (cf.RightVector:Abs()*size.X+cf.UpVector:Abs()*size.Y+cf.LookVector:Abs()*size.Z)*.5
			local pos = cf.Position
			local z = math.clamp(pos.Z,-2.02+h.Z,math.max(-2.02+h.Z,.96-h.Z))
			if k == "Head" then z = math.clamp(pos.Z,-.33,.04) end
			if k == "Wrench" or k:find("Arm") then
				local lower = math.clamp((1.99-pos.Y+h.Y)*2,0,1)
				z = math.max(z,h.Z-2.02+lower*.38)
			end
			p[k] = C(math.clamp(pos.X,h.X-1.92,1.92-h.X),math.max(pos.Y,h.Y+.02),z)*cf.Rotation
		end
	end
	return p
end

-- В каждом полушаге одна стопа остаётся на месте, другая догоняет следующую опору.
function Motion.stride(p, vector, u, count)
	p.step = {}
	local phase = math.min(u*count,count-.000001)
	local i, f = math.floor(phase), phase%1
	for j, key in {"Left Leg","Right Leg"} do
		local swing = j == i%2+1
		local a = math.max(0,i-1)/count
		local b = math.min(i+1,count)/count
		local at = swing and a+(b-a)*smooth(f) or i/count
		local lift = swing and .26*16*f*f*(1-f)*(1-f) or 0
		p.step[key] = vector*(at-u) + Vector3.yAxis*lift
		p[key] += p.step[key]
	end
end

function Motion.extra(e, pose)
	if e.part.Name == "Crate" or e.part.Name == "Wrench" then return pose[e.part.Name] end
	return pose[e.host]*e.offset
end

function Motion.apply(c, origin, p)
	local rig, transforms = c.rig, {}
	local root = C(0,3,0)
	for _, k in Clips.order do
		local j = rig.joints[k]
		local base = k == "Torso" and root or p.Torso
		transforms[k] = j.c0:Inverse()*base:ToObjectSpace(p[k])*j.c1i:Inverse()
	end
	for _, e in rig.extras do
		if e.part.Name == "Crate" or e.part.Name == "Wrench" then
			if e.part.Name == "Crate" then
				e.part.Transparency = (p.take > .001 or p.height > .665) and 0 or 1
			end
			if e.part:IsA("MeshPart") then e.offset = p[e.host]:ToObjectSpace(p[e.part.Name]) end
		end
	end
	rig:apply(origin*root,transforms)
end
return Motion
