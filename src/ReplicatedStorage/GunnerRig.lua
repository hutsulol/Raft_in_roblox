-- Поза стрелка расчётом: руки держат рукоятки, ступни стоят на палубе. Без загруженных анимаций,
-- поэтому подходит любому телу R15 и R6. Здесь только математика, части не трогаем.
local Rig = {}
local V, CF = Vector3.new, CFrame.new
local function flat(v, axis) return v - axis*v:Dot(axis) end
local function unit(v, other) return v.Magnitude > 1e-4 and v.Unit or other end
-- поворот, при котором местные «вниз» и «вперёд» смотрят в заданные стороны
local function basis(down, front)
	local y = -down.Unit
	local z = unit(flat(-front, y), unit(flat(V(0,1,0), y), V(1,0,0)))
	return CFrame.fromMatrix(Vector3.zero, y:Cross(z), y, z)
end
local function limb(localDown, down, front)
	return basis(down, front)*basis(localDown, V(0,0,-1)):Inverse()
end

local R15 = {"Root","Waist","Neck","RightShoulder","RightElbow","RightWrist","LeftShoulder","LeftElbow","LeftWrist",
	"RightHip","RightKnee","RightAnkle","LeftHip","LeftKnee","LeftAnkle"}
local R6 = {"RootJoint","Neck","Right Shoulder","Left Shoulder","Right Hip","Left Hip"}

-- Motor6D и новый AnimationConstraint понимаем одинаково
function Rig.read(char)
	local rig = {j={}, foot=.3}
	for _, m in char:GetDescendants() do
		local motor, spring = m:IsA("Motor6D"), m:IsA("AnimationConstraint")
		if motor or spring then
			local p1 = motor and m.Part1 or m.Attachment1 and m.Attachment1.Parent
			if p1 then
				rig.j[m.Name] = {m=m, c0=motor and m.C0 or m.Attachment0.CFrame, c1=motor and m.C1 or m.Attachment1.CFrame, part=p1.Name}
				if m.Name == "RightAnkle" then rig.foot = p1.Size.Y/2 end
			end
		end
	end
	return Rig.kind(rig)
end
function Rig.kind(rig)
	local function all(list) for _, n in list do if not rig.j[n] then return false end end return true end
	rig.type = all(R15) and "R15" or all(R6) and "R6" or nil
	return rig.type and rig or nil
end

local function solver(rig, out, parts)
	local function origin(p0, n) return p0*rig.j[n].c0 end
	local function put(p0, n, target)
		local j = rig.j[n]
		out[n] = (p0*j.c0):Inverse()*target*j.c1
		if parts then parts[j.part] = target end
		return target
	end
	return origin, put
end
local function look(joint, at, body, limit)
	local d = unit(body:VectorToObjectSpace(at-joint), V(0,0,-1))
	local yaw = math.clamp(math.atan2(-d.X,-d.Z), -limit, limit)
	return CFrame.Angles(0,yaw,0)*CFrame.Angles(math.clamp(math.asin(math.clamp(d.Y,-1,1)),-.7,.7),0,0)
end

local function bend(S, target, a, b, pole)
	local D = target-S
	local dist = math.clamp(D.Magnitude, math.abs(a-b)+.05, a+b-.01)
	local dir = unit(D, V(0,-1,0))
	local p = unit(flat(pole,dir), unit(flat(V(0,0,1),dir), V(1,0,0)))
	local c = math.clamp((a*a+dist*dist-b*b)/(2*a*dist),-1,1)
	local E = S+dir*(a*c)+p*(a*math.sqrt(1-c*c))
	return E, S+dir*dist, p, dir
end

-- goal: hands {R,L}, feet {R,L} — точки в мире; off, lean, twist, roll — корпус; look — точка взгляда
function Rig.solve(rig, hrp, goal, parts)
	local out = {}
	local origin, put = solver(rig, out, parts)
	local big = rig.type == "R15"
	local shift = goal.off or Vector3.zero
	local lean, twist, roll = goal.lean or 0, goal.twist or 0, goal.roll or 0
	local torso, hips, sides, reach
	local function trunk()
		if big then
			local j = rig.j.Root
			local rest = hrp:ToObjectSpace(hrp*j.c0*j.c1:Inverse())
			hips = hrp*CF(shift)*CF(rest.Position)*CFrame.Angles(lean*.45,twist*.35,0)*rest.Rotation
			torso = hips*rig.j.Waist.c0*CFrame.Angles(lean*.55,twist*.65,roll)*rig.j.Waist.c1:Inverse()
		else
			torso = hrp*CF(shift)*CF(0,-1,0)*CFrame.Angles(lean,twist,roll)*CF(0,1,0)
			hips = torso
		end
	end
	local function shoulder(side)
		if big then return origin(torso, side=="R" and "RightShoulder" or "LeftShoulder").Position end
		return torso*V(side=="R" and 1.5 or -1.5,.5,0)
	end
	local function lens(side)
		local n = side=="R" and "Right" or "Left"
		local s,e,w = rig.j[n.."Shoulder"],rig.j[n.."Elbow"],rig.j[n.."Wrist"]
		return (e.c0.Position-s.c1.Position).Magnitude, (w.c0.Position-e.c1.Position).Magnitude+math.abs(w.c1.Position.Y)+.12
	end
	-- не достаёт рукой — корпус сам подаётся к рукоятке
	for _=1,3 do
		trunk()
		local need = Vector3.zero
		for _, side in {"R","L"} do
			local d = goal.hands[side]-shoulder(side)
			local far
			if big then local a,b=lens(side) far=(a+b)*.96 else far=2.0 end
			if d.Magnitude > far then need += hrp:VectorToObjectSpace(d.Unit)*(d.Magnitude-far)*.75 end
		end
		shift += V(math.clamp(need.X,-.5,.5), math.clamp(need.Y,-.45,.12), math.clamp(need.Z,-.6,.35))
		shift = V(math.clamp(shift.X,-.75,.75), math.clamp(shift.Y,-.75,.2), math.clamp(shift.Z,-.95,.6))
	end
	trunk()
	put(hrp, big and "Root" or "RootJoint", hips)
	if big then put(hips, "Waist", torso) end
	do
		local j = rig.j.Neck
		local at = torso*j.c0
		local rest = torso:ToObjectSpace(at*j.c1:Inverse())
		local turn = look(at.Position, goal.look, torso, 1.15)
		local pivot = CF(torso:PointToObjectSpace(at.Position))
		local head = put(torso, "Neck", torso*pivot*turn*pivot:Inverse()*rest)
		if parts then parts.headJoint = head end
	end
	local err = 0
	for _, side in {"R","L"} do
		local sx = side=="R" and 1 or -1
		local n = side=="R" and "Right" or "Left"
		local target = goal.hands[side]
		if big then
			local s,e,w = rig.j[n.."Shoulder"],rig.j[n.."Elbow"],rig.j[n.."Wrist"]
			local a,b = lens(side)
			local S = shoulder(side)
			-- локоть вниз; сторону сгиба ведём плавно от прошлого кадра, чтобы он не перескакивал
			local want = torso:VectorToWorldSpace(V(sx*.75,-1,.35))
			local dirTo = unit(target-S, V(0,-1,0))
			want = unit(flat(want,dirTo), hrp.RightVector*sx)
			local old = rig.pole and rig.pole[side]
			if old and goal.dt then
				old = unit(flat(hrp:VectorToWorldSpace(old),dirTo), want)
				local angle = math.acos(math.clamp(old:Dot(want),-1,1))
				local step = math.min(angle, 7*goal.dt)
				if angle > 1e-3 then
					local axis = dirTo*(dirTo:Dot(old:Cross(want)) < 0 and -1 or 1)
					want = CFrame.fromAxisAngle(axis, step):VectorToWorldSpace(old)
				end
			end
			rig.pole = rig.pole or {}
			rig.pole[side] = hrp:VectorToObjectSpace(want)
			local E,T,p,dir = bend(S, target, a, b, want)
			local h = dir:Cross(p)
			local up, low = (E-S).Unit, (T-E).Unit
			local R1 = limb(e.c0.Position-s.c1.Position, up, up:Cross(h))
			local upper = put(torso, n.."Shoulder", R1*CF(-s.c1.Position)+S)
			local R2 = limb(w.c0.Position-e.c1.Position, low, low:Cross(h))
			local lower = put(upper, n.."Elbow", R2*CF(-e.c1.Position)+E)
			put(lower, n.."Wrist", lower*w.c0*w.c1:Inverse())
			err = math.max(err,(T-target).Magnitude)
		else
			local K = shoulder(side)
			local d = target-K
			local dir = unit(d, V(0,-1,0))
			local at = math.clamp(d.Magnitude, .95, 2.05)
			local R = limb(V(0,-1,0), dir, torso:VectorToWorldSpace(V(0,.35,-1)))
			put(torso, n.." Shoulder", R+(K+dir*(at-.95)))
			err = math.max(err, math.abs(at-d.Magnitude))
		end
		local sole = goal.feet[side]
		if big then
			local hp,k,an = rig.j[n.."Hip"],rig.j[n.."Knee"],rig.j[n.."Ankle"]
			local H = origin(hips, n.."Hip").Position
			local a,b = (k.c0.Position-hp.c1.Position).Magnitude,(an.c0.Position-k.c1.Position).Magnitude
			local ankle = sole+V(0,rig.foot+an.c1.Position.Y,0)
			local E,T,p,dir = bend(H, ankle, a, b, hrp:VectorToWorldSpace(V(sx*.28,.1,-1)))
			local h = dir:Cross(p)
			local up, low = (E-H).Unit,(T-E).Unit
			local upper = put(hips, n.."Hip", limb(k.c0.Position-hp.c1.Position, up, h:Cross(up))*CF(-hp.c1.Position)+H)
			local lower = put(upper, n.."Knee", limb(an.c0.Position-k.c1.Position, low, h:Cross(low))*CF(-k.c1.Position)+E)
			put(lower, n.."Ankle", hrp.Rotation*CFrame.Angles(0,-sx*.2,0)*CF(-an.c1.Position)+T)
		else
			local K = torso*V(sx*.5,-1,0)
			local d = sole-K
			local dir = unit(d, V(0,-1,0))
			local at = math.clamp(d.Magnitude, 1.45, 2.3)
			put(torso, n.." Hip", limb(V(0,-1,0), dir, hrp.LookVector+V(0,.2,0))+(K+dir*(at-1)))
		end
	end
	return out, err
end
return Rig
