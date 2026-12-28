-- Все расстояния в системе катера. Для составных мешей пол и границы
-- прохода измерены в локальных осях Hull по PhysicalConfigData.
local Motion = require(script.Parent:WaitForChild("WorkerMotion"))
local Deck = {}
local C,V = CFrame.new,Vector3.new
local function axes(cf)
	return {cf.RightVector,cf.UpVector,-cf.LookVector}
end
function Deck.box(cf,size,wedge)
	local a, h = axes(cf),size*.5
	local b = {cf = cf, h = h, a = a, radius = h.Magnitude}
	if wedge then
		b.slope = (a[2]*h.Z-a[3]*h.Y).Unit
		b.edge = (a[2]*h.Y+a[3]*h.Z).Unit
	end
	return b
end
local function radius(b,n)
	local a,h = b.a,b.h
	return (b.sweep and math.abs(n:Dot(b.sweep)) or 0) + math.abs(n:Dot(a[1]))*h.X + math.abs(n:Dot(a[2]))*h.Y + math.abs(n:Dot(a[3]))*h.Z
end

-- Разделяющие оси OBB и клина. У WedgePart верхнее ребро на +Z.
function Deck.gap(a,b,threshold)
	local delta = b.cf.Position-a.cf.Position
	local gap = -math.huge
	local function test(n)
		local d,r = delta:Dot(n),radius(a,n)
		if b.slope then
			local x = math.abs(n:Dot(b.a[1]))*b.h.X
			local y,z = n:Dot(b.a[2])*b.h.Y,n:Dot(b.a[3])*b.h.Z
			gap = math.max(gap, d+math.min(-y-z,-y+z,y+z)-x-r, -d-math.max(-y-z,-y+z,y+z)-x-r)
		else
			gap = math.max(gap, math.abs(d)-r-radius(b,n))
		end
	end
	for _, n in a.a do test(n) end
	if gap > (threshold or .05) then return gap end
	for _, n in b.a do test(n) end
	if b.slope then test(b.slope) end
	if gap > (threshold or .05) then return gap end
	for _, u in a.a do
		for i = 1, b.edge and 4 or 3 do
			local cross = u:Cross(b.a[i] or b.edge)
			if cross.Magnitude > .0001 then test(cross.Unit) end
		end
	end
	return gap
end

function Deck.boxes(rig, pose, visit)
	for _, name in Motion.order do visit(pose[name],rig.joints[name].part.Size,name) end
	for _, e in rig.extras do
		if e.part.Name ~= "Crate" or pose.take > 0 then visit(Motion.extra(e,pose),e.part.Size,e.part.Name) end
	end
end

local function half(cf,size)
	local r,u,f = cf.RightVector,cf.UpVector,cf.LookVector
	return (r:Abs()*size.X+u:Abs()*size.Y+f:Abs()*size.Z)*.5
end
-- Для текущего кадра, включая поворот головы, шаг и смешивание клипов.
-- Габариты отбрасывают дальние детали, окончательная проверка остаётся по осям.
function Deck.near(frame, obstacles, points)
	local list, span = {},0
	for _, v in points or {} do span = math.max(span,(v-frame.Position).Magnitude) end
	local center = frame*V(0,3,-.4)
	for _, o in obstacles do
		o.extent = o.extent or half(o.cf,o.h*2)
		local v = (center-o.cf.Position):Abs()-o.extent
		if v.X<4+span and v.Y<4.2 and v.Z<4+span then table.insert(list,o) end
	end
	return list
end
function Deck.clearance(rig, frame, pose, obstacles, limit)
	local gap, hit = limit or math.huge,nil
	Deck.boxes(rig,pose,function(localCF,size,name)
		local cf = frame*localCF
		local h = half(cf,size)
		local box
		for _, o in obstacles do
			local v = (cf.Position-o.cf.Position):Abs()-h-o.extent
			if math.max(v.X,v.Y,v.Z) >= gap then continue end
			box = box or Deck.box(cf,size)
			local d = Deck.gap(box,o,gap)
			if d < gap then gap,hit = d,name.." / "..tostring(o.name) end
		end
	end)
	return gap,hit
end

local cache = {}
function Deck.envelope(rig, narrow)
	local key = rig.model.Name .. tostring(narrow)
	if cache[key] then return cache[key] end
	local bounds = {}
	local function include(cf,size,name)
		local h = half(cf,size)
		local lo, hi = cf.Position-h,cf.Position+h
		if name:find("Arm") or name == "Wrench" then name ..= tostring(math.floor(lo.Y)) end
		local b = bounds[name]
		local samples = b and b[3] or {}
		table.insert(samples,{cf=cf,size=size})
		if b then lo,hi = lo:Min(b[1]),hi:Max(b[2]) end
		bounds[name] = {lo,hi,samples}
	end
	for name, clip in Motion.clips do
		if clip.business then continue end
		if rig.model.Name == "Crew_mechanic" and (name == "Lift" or name == "Lower" or name == "Carry") then continue end
		for i = 0, math.ceil(clip.length*12) do
			Deck.boxes(rig,Motion.pose(name,i/12,narrow),include)
		end
	end
	local list = {}
	for name,b in bounds do
		local pad = name:find("Leg") and V(.05,.01,.05) or V(.035,.035,.035)
		if name:find("Head") or name == "FacePlate" then pad += V(.065,0,.065) end
		table.insert(list, {cf = C((b[1]+b[2])*.5), size = b[2]-b[1]+pad*2, name = name, samples=b[3]})
	end
	cache[key] = list
	return list
end

function Deck.fits(frame, bounds, obstacles, delta)
	local min = math.huge
	for _, e in bounds do
		local cf,size = frame*e.cf,e.size
		if delta then
			cf += delta*.5
			size += frame:VectorToObjectSpace(delta):Abs()
		end
		local box = Deck.box(cf,size)
		for _, other in obstacles do
			local diff = cf.Position-other.cf.Position
			if math.abs(diff.X)>box.radius+other.radius+math.min(.02,min) or math.abs(diff.Z)>box.radius+other.radius+math.min(.02,min) then continue end
			local d = (cf.Position-other.cf.Position).Magnitude-box.radius-other.radius
			if d < min then
				local gap = Deck.gap(box,other)
				if gap < .035 and e.samples then
					gap = math.huge
					for _, sample in e.samples do
						local pose = frame*sample.cf
						if delta then pose += delta*.5 end
						local part = Deck.box(pose,sample.size)
						if delta then part.sweep = delta*.5 end
						local dPose = Deck.gap(part,other)
						gap = math.min(gap,dPose)
						if gap < .035 then break end
					end
					if gap < .035 then return false,gap,e.name,other.name end
				elseif gap < .015 then return false, gap, e.name, other.name end
				min = math.min(min,gap)
			end
		end
	end
	return true,min
end

local function facing(v,up)
	return CFrame.lookAt(Vector3.zero,v,up or Vector3.yAxis)
end
local function reserve(parts, posts)
	for _, post in posts do
		local points = {post.standV}
		if post.seatV then table.insert(points,post.seatV) end
		for _, v in post.fireV do table.insert(points,v) end
		for _, v in post.patrolV or {} do table.insert(points,v) end
		for i,a in points do
			for j = i,#points do
				local b = points[j]
				local v = (b-a)*V(1,0,1)
				local rot = v.Magnitude > .01 and facing(v) or CFrame.identity
				local box = Deck.box(C((a+b)*.5+V(0,2.55,0))*rot,V(3.6,5.1+math.abs(a.Y-b.Y),3.6+v.Magnitude))
				box.name = post.name
				table.insert(parts,box)
			end
		end
	end
end

local function geometry(spec,scale,posts,parts,hull)
	local origin, goal, extent
	local obs = {}
	for _, p in posts do if p.name == spec.anchor then goal = p.standV+spec.offsetM*scale end end
	for _, e in parts do
		local part = e.part
		if part == hull then origin, extent = e.rel,half(e.rel,part.Size) end
	end
	if not origin then return end
	local patch, width, length
	local function wall(cf,size,name,wedge)
		local b = Deck.box(cf,size,wedge)
		b.name = name
		table.insert(obs,b)
	end
	local compound = hull:IsA("MeshPart") and hull.Size.Z > 30
	if spec.combat then
		patch,width,length = C(0,1.47,-2.36),2.2,1.1
		wall(C(0,3,10.3),V(7.7,3,1.6),"Bench")
		wall(C(0,2.55,14.18),V(10,2.2,.35),"Transom")
	elseif compound and spec.model == "Crew_loader" then
		patch,width,length = origin*C(0,-2.05,8.45)*CFrame.Angles(-.093,0,0),3.1,1.12
		wall(origin*C(0,-1.16,3),V(6.2,2.5,6.1),"Cabin")
		wall(origin*C(0,1.68,2.34)*CFrame.Angles(-.12,0,0),V(6.55,3.8,5.46),"Glass")
		for _, s in {-1,1} do
			wall(origin*C(3.65*s,-.38,10.58)*CFrame.Angles(0,-s*.29,0),V(.23,3.35,3.8),"Rail")
		end
	elseif compound then
		patch,width,length = origin*C(0,-5.32,-16.98),4,.72
		wall(origin*C(0,-3.3,-13.6),V(10,4.2,3.36),"Seats")
		wall(origin*C(0,-4.43,-19.2),V(12,2,1.1),"Transom")
		wall(origin*C(0,0,-18.75),V(.38,10,.4),"Flag")
	elseif spec.anchor == "Stern" then
		patch,width,length = C(0,1.756,10.55),2.85,1.82
	elseif goal then
		patch,width,length = C(goal),math.min(3,extent.X-1.1),math.min(5,extent.Z-1.4)
	else return end
	for _, e in parts do
		local p,cf = e.part,e.rel
		if p == hull or p.Name:sub(1,3) == "Pt_" then continue end
		local group = p:GetAttribute("Group")
		if spec.combat and ({Hull=true,Deck=true,Armor=true,Hardware=true,Fenders=true})[group] then continue end
		if p.Transparency >= .95 and not (p:IsA("Seat") or p:IsA("VehicleSeat")
			or (spec.combat and p.Parent.Name == "Collision")) then continue end
		local h = half(cf,p.Size)
		if cf.Y+h.Y <= patch.Y+.002 or cf.Y-h.Y > patch.Y+7 then continue end
		if (cf.Position-patch.Position).Magnitude > h.Magnitude+width+length+8 then continue end
		wall(cf,p.Size,p.Name,p:IsA("WedgePart"))
	end
	reserve(obs,posts)
	return patch,width,length,obs
end

function Deck.plan(spec,scale,posts,parts,hull,rig,toward)
	local patch,w,l,obs = geometry(spec,scale,posts,parts,hull)
	if not patch then return end
	local candidates = {}
	local measured = spec.combat or (hull:IsA("MeshPart") and hull.Size.Z > 30) or spec.anchor == "Stern"
	local nearby = {}
	for _, o in obs do
		local rel = patch:PointToObjectSpace(o.cf.Position)
		if math.abs(rel.X) < w+3.6+o.radius and math.abs(rel.Z) < l+3.6+o.radius then table.insert(nearby,o) end
	end
	obs = nearby
	local target = toward or (spec.model == "Crew_loader" and -Vector3.zAxis or Vector3.zAxis)
	-- Опорные точки находятся на настиле, а не на габаритном ящике Hull.
	local function add(x,z)
		local v = patch*V(x,0,z)
		for _, face in {Vector3.zAxis,-Vector3.zAxis,Vector3.xAxis,-Vector3.xAxis} do
			local cf = C(v)*patch.Rotation*facing(face)
			local score = (x*x+z*z)*.16 - cf.LookVector:Dot(target)
			if not rig then score -= (v-patch.Position):Dot(face)*.2 end
			table.insert(candidates,{frame=cf,score=score})
		end
	end
	if spec.combat then
		for _, x in {0,-1.25,1.25} do add(x,-.25) end
	elseif spec.anchor == "Stern" then
		for _, x in {.86,1.65} do add(x,1) end
	elseif measured and spec.model == "Crew_loader" then
		add(-1.75,-.75)
	elseif measured then
		add(0,.4)
		add(-.85,.5)
		add(-1.25,.5)
		add(1.25,.5)
	else
		for x=-math.floor(w*2),math.floor(w*2) do
			for z=-math.floor(l*2),math.floor(l*2) do add(x/2,z/2) end
		end
	end
	table.sort(candidates,function(a,b) return a.score < b.score end)
	for _, narrow in (measured and not spec.combat and {true} or {false,true}) do
		local bounds = rig and Deck.envelope(rig,narrow) or {{cf=C(0,2.5,-.58), size=V(4.1,5,2.64), name="R6"}}
		local points, frame = {},nil
		for _, choice in candidates do
			if not measured and frame and #points >= 2 then break end
			local cf = choice.frame
			if frame and (cf.LookVector:Dot(frame.LookVector)<.99 or (cf.Position-frame.Position).Magnitude < .72) then continue end
			if not Deck.fits(cf,bounds,obs) then continue end
			local ok = true
			for _, v in points do
				if (v-cf.Position).Magnitude < .72 or not Deck.fits(cf,bounds,obs,v-cf.Position) then ok = false break end
			end
			if not ok then continue end
			table.insert(points,cf.Position)
			frame = frame or cf
			if #points == 4 or not rig then break end
		end
		if frame then return {frame=frame, points=points, narrow=narrow, obstacles=obs, bounds=bounds,
			nearby=Deck.near(frame,obs,points)} end
	end
end
return Deck
