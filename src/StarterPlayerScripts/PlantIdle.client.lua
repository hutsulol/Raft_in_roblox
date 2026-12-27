-- Local island foliage. One deforming mesh per species, shared by every patch.
-- The server's planting anchors, harvest targets and trunk colliders stay put.
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildInfo = require(ReplicatedStorage:WaitForChild("BuildInfo"))
if BuildInfo.isLobby() then return end
local weather = require(ReplicatedStorage:WaitForChild("Weather"))
local player = game:GetService("Players").LocalPlayer

local v = Vector3.new
local sin, cos, clamp = math.sin, math.cos, math.clamp
local function smooth(x)
	x = clamp(x, 0, 1)
	return x*x*(3-2*x)
end

-- The original profiles are the storm ceiling. Short ambient ribbons only
-- add a little movement during calm weather, even at their top speed.
local CALM_RATE, CALM_SWAY = 2/3, .50
local function windStrength(now)
	if player:GetAttribute("WindActive") then return 1 end
	local wind = workspace.GlobalWind
	local horizontal = math.sqrt(wind.X*wind.X + wind.Z*wind.Z)
	local gust = workspace:GetAttribute("OceanGustSpeed") or 0
	return clamp(math.max(weather(now), horizontal/16, .09*gust/16), 0, 1)
end

local windLevel = windStrength(workspace:GetServerTimeNow())
local motionTime = 0
local function advanceMotion(dt)
	local target = windStrength(workspace:GetServerTimeNow())
	windLevel += (target-windLevel)*(1-math.exp(-dt/.8))
	-- Integrate speed so a changing wind never skips or rewinds a wave.
	motionTime += dt * (CALM_RATE + (1-CALM_RATE)*windLevel)
	return motionTime, CALM_SWAY + (1-CALM_SWAY)*windLevel
end

-- speed in radians / second, travel as a fraction of height (crown width for palms).
-- The crown XZ offsets are relative to the mesh centre, in units of bounding size.
local profiles = {
	Grass = {speed=2.85, travel=.11, range=65},
	Tuft = {speed=3.15, travel=.135, range=58},
	Broad = {speed=2.1, travel=.067, range=60},
	Rosette = {speed=2.5, travel=.06, range=45},
	Cane = {speed=2, travel=.046, range=75},
	Palm = {speed=1.48, travel=.042, range=145, crown=Vector2.new(.07,-.034)},
	CrownPalm = {speed=1.64, travel=.046, range=145, crown=Vector2.new(.016,-.012)},
	CrookPalm = {speed=1.55, travel=.043, range=145, crown=Vector2.new(-.08,-.022)},
	Banana = {speed=1.91, travel=.057, range=89, crown=Vector2.new(.076,-.02)},
	KelpBed = {speed=1.86, travel=.185, range=64, sea=true},
	SurfGrass = {speed=1.76, travel=.19, range=65, sea=true},
	Meadow = {speed=1.94, travel=.16, range=65, sea=true},
	Ribbon = {speed=1.63, travel=.153, range=65, sea=true},
	SparseKelp = {speed=1.26, travel=.103, range=81, sea=true, stalk=true},
}
-- Both meshes use the same local axes, units and seabed anchor. Evaluate them
-- with one clock and one displacement field, including the harvestable whorl.
local kelp = {speed=1.12, travel=.106, range=81, sea=true, stalk=true}
profiles.KelpStem = kelp
profiles.CanopyKelp = kelp

-- Precompute the two travelling waves as sine/cosine coefficients. The hot
-- loop only updates flexible vertices, without trig, reading vertices or noise.
local function bake(mesh, spec, anchorRatio)
	local size, centre = mesh:GetSize(), mesh:GetCenter()
	local root = size * anchorRatio
	local height = if spec == kelp then 3.28 else size.Y*.5 - root.Y
	local points = {}
	for _,id in mesh:GetVertices() do
		local original = mesh:GetPosition(id)
		local pos = original - centre
		local x,z = pos.X/size.X, pos.Z/size.Z
		local h = clamp((pos.Y-root.Y)/height, 0, 1)
		local a,b,phase,ripple
		if spec.crown then
			local dx,dz = x-spec.crown.X, z-spec.crown.Y
			local reach = math.sqrt(dx*dx + dz*dz)
			local flex = smooth((reach-.065)*2.25) * smooth((h-.33)*3.3)
			local length = spec.travel * size.X * flex
			a = v(.49,.85,-.22)*length
			b = v(-.12,.31,.32)*length
			phase = -3.2*dx + 1.9*dz - 1.6*reach
			ripple = 6.7*dz - 4.3*reach + 2.1*dx
		elseif spec.stalk then
			local offset = pos - root
			local flex = height * spec.travel * h * (1.3-.3*h)
			local leaf = smooth((offset.X^2 + offset.Z^2)*6) * h
			a = v(flex, leaf*height*.022, .18*flex)
			b = v(.19*flex, leaf*height*.018, .34*flex)
			phase = -2.35*h + .51*offset.Z
			ripple = -4.7*h + 1.2*offset.X
		else
			local length = height * spec.travel * h^1.55
			a = v(1,-.12,.17)*length
			b = v(.28,.11,-.38)*length
			phase = -3.15*x + 1.73*z - h*(if spec.sea then 1.45 else .64)
			ripple = -5.3*z - 3.9*x - 1.7*h
		end
		if a.Magnitude > .0001 then
			points[#points+1] = {id,original,a*cos(phase),a*sin(phase),b*cos(ripple),b*sin(ripple)}
		end
	end
	return points
end

local function bend(piece, clock, weight)
	local t = clock*piece.spec.speed
	local ripple = 1.83*t + 1.1
	local strength = weight * (.84 + .16*sin(.49*t))
	local a,b,c,d = sin(t)*strength, cos(t)*strength, sin(ripple)*strength, cos(ripple)*strength
	local mesh = piece.mesh
	for _,p in piece.points do
		mesh:SetPosition(p[1], p[2] + p[3]*a + p[4]*b + p[5]*c + p[6]*d)
	end
end

local groups = {} -- one update clock per profile, including multipart kelp
local plants = {}
local loading = 0

local function prepare(piece, source, anchorRatio)
	loading += 1
	piece.state = "loading"
	task.spawn(function()
		local ok = pcall(function()
			local mesh = AssetService:CreateEditableMeshAsync(source, {FixedSize=true})
			assert(mesh)
			piece.mesh = mesh
			piece.points = bake(mesh, piece.spec, anchorRatio)
			piece.template = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			assert(piece.template)
		end)
		loading -= 1
		if not ok then
			if piece.mesh then piece.mesh:Destroy() end
			piece.mesh, piece.points = nil, nil
		end
		piece.state = if ok then "ready" else "fallback"
	end)
end

local function apply(part, template)
	local size, texture = part.Size, part.TextureContent
	part:ApplyMesh(template)
	part.Size = size
	part.TextureContent = texture
end

-- Older islands use separate fronds and small grass models. Their orientation
-- and meshes differ from the planted kit. Rotate them about the stem instead.
local fronds = {speed=1.55, range=126, tilt=.066}
local blade = {speed=2.86, range=63, tilt=.079}
local tree = {speed=1.33, range=130, tilt=.021}
local function legacy(part)
	local name = part.Name
	if name:match("^Palm_%d+_Leaves_%d+$") or (name == "Leaves" and part.Parent.Name == "Palm_Solo") then
		return fronds
	elseif name:match("^Tree_Palm_%d+_Batch_%d+$") then
		return tree
	elseif name:lower():match("^grass_%d+$") or name == "grass_big"
		or name:match("^Added_Grass_") or name:match("^BurnGrass_") then
		return blade
	end
end

local function isIsland(obj)
	local name = obj.Name
	return name:find("Island") or name:find("Isle") or name == "BambooCove_SCENE" or name == "Farmers_Game_Water"
end

local function register(part)
	if not part:IsA("MeshPart") or not part.Anchored or plants[part] then return end
	local spec = profiles[part.Name]
	if spec and (part.CanCollide or not part:FindFirstAncestor("Vegetation")) then return end
	spec = spec or legacy(part)
	if not spec then return end
	local root = part
	while root.Parent and root.Parent ~= workspace do root = root.Parent end
	if not isIsland(root) then return end
	local info = {spec=spec}
	if not spec.tilt then
		local rig = groups[spec]
		if not rig then
			rig = {pieces={}, weight=0, elapsed=0, distance=math.huge}
			groups[spec] = rig
		end
		local piece = rig.pieces[part.Name]
		if not piece then
			piece = {spec=spec, state="new"}
			rig.pieces[part.Name] = piece
		end
		info.rig, info.piece = rig, piece
	end
	plants[part] = info
end

-- Keep collision, touch and query geometry intact even on old solid leaves.
local function setUpPivot(part, info, anchor)
	local spec = info.spec
	local pivot = if anchor then anchor.Position else v(0, -.43*part.Size.Y, 0)
	if spec == fronds then pivot = Vector3.zero end
	if part.CanCollide then
		local copy = part:Clone()
		for _,child in copy:GetChildren() do
			if not child:IsA("SurfaceAppearance") then child:Destroy() end
		end
		copy.Name = "WindFoliage"
		copy.CanCollide, copy.CanTouch, copy.CanQuery = false, false, false
		info.opacity = part.LocalTransparencyModifier
		copy.LocalTransparencyModifier = info.opacity
		copy.Parent = part
		part.LocalTransparencyModifier = 1
		info.copy = copy
	end
	info.pivot = pivot
	info.rest = part.CFrame
end

local function reset(part, info)
	if info.copy then
		info.copy:Destroy()
		info.copy = nil
		part.LocalTransparencyModifier = info.opacity
	elseif info.last and part.CFrame:FuzzyEq(info.last, 1e-5) then
		part.CFrame = info.rest
	end
	info.last, info.pivot = nil, nil
end

local function wave(part, info, time, sway)
	local spec = info.spec
	local target = info.copy or part
	if info.copy then
		info.copy.Transparency = part.Transparency
		info.rest = part.CFrame
	elseif not info.last or not part.CFrame:FuzzyEq(info.last, 1e-5) then
		info.rest = part.CFrame -- the island was moved or a wave of streaming finished
	end
	local base = info.rest
	local root = base * info.pivot
	local phase = time*spec.speed - .21*root.X + .044*root.Z
	local strength = info.power * sway * (spec.tilt or (spec.stalk and .094) or (spec.crown and .023) or .045)
	local main = strength * (.76*sin(phase) + .24*sin(1.71*phase + 1.3))
	local side = strength * .36*cos(.84*phase)
	local turn = CFrame.Angles(side, main*.28, -main)
	local pose = turn * base.Rotation
	target.CFrame = pose + (root - pose:VectorToWorldSpace(info.pivot))
	info.last = target.CFrame
end

local near, nearby = {}, {}
local function refresh(eye)
	table.clear(near)
	table.clear(nearby)
	for _,rig in groups do
		rig.distance = math.huge
		rig.ready = false
		for _,piece in rig.pieces do piece.wanted = false end
	end
	local nextLoad, closest = nil, math.huge
	for part, info in plants do
		local rig, spec = info.rig, info.spec
		local anchor = if rig then part:FindFirstChild("GroundAnchor") else nil
		if rig and not anchor then continue end -- attachments can stream in later
		local centre = if spec == kelp then anchor.WorldPosition else part.Position
		local distance = (eye-centre).Magnitude
		if distance >= spec.range or not part.Anchored or part.Transparency >= 1 then
			if info.pivot then reset(part, info) end
			continue
		end
		info.power = smooth((1-distance/spec.range)*3)
		nearby[part] = info
		if rig then
			rig.distance = math.min(rig.distance, distance)
			info.piece.wanted = true
			if not rig.fallback and info.piece.state == "new" and distance < closest then
				nextLoad, closest = part, distance
			end
		end
	end
	if nextLoad and loading < 2 then
		prepare(plants[nextLoad].piece, nextLoad.MeshContent, nextLoad.GroundAnchor.Position/nextLoad.Size)
	end

	-- Swap the stem and its whorl in the same frame. If one fails, both
	-- use exactly the same pivot motion instead, even on a slow connection.
	for _,rig in groups do
		local waiting = false
		for _,piece in rig.pieces do
			if piece.state == "fallback" then rig.fallback = true end
			if piece.wanted and piece.state ~= "ready" then waiting = true end
		end
		rig.ready = not waiting and not rig.fallback
	end
	for part,info in nearby do
		local rig = info.rig
		if not rig or rig.fallback then
			if not info.pivot then setUpPivot(part, info, part:FindFirstChild("GroundAnchor")) end
			near[part] = info
		elseif rig.ready and not info.applied then
			apply(part, info.piece.template)
			info.applied = true
		end
	end
end

workspace.DescendantAdded:Connect(register)
workspace.DescendantRemoving:Connect(function(part)
	local info = plants[part]
	if not info then return end
	plants[part], near[part] = nil, nil
	if info.pivot then reset(part, info) end
end)
for _,island in workspace:GetChildren() do
	if isIsland(island) then
		for _,part in island:GetDescendants() do register(part) end
	end
end

local scan, pivotTime = 1, 0
RunService.Heartbeat:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then return end
	scan += dt
	if scan >= .24 then
		scan = 0
		refresh(camera.CFrame.Position)
	end
	local time, sway = advanceMotion(dt)
	pivotTime += dt
	if pivotTime >= 1/30 then
		pivotTime %= 1/30
		for part,info in near do wave(part, info, time, sway) end
	end
	for spec,rig in groups do
		local power = if rig.ready then smooth((1-rig.distance/spec.range)*3) else 0
		if power == 0 and rig.weight == 0 then continue end
		rig.elapsed += dt
		local interval = if rig.distance < 38 then 1/30 else 1/15
		if rig.elapsed < interval then continue end
		local step = rig.elapsed*2
		rig.weight += clamp(power-rig.weight, -step, step)
		rig.elapsed %= interval
		for _,piece in rig.pieces do
			if piece.state == "ready" then bend(piece, time, rig.weight*sway) end
		end
	end
end)
