local r, fs = require("@lune/roblox"), require("@lune/fs")
local hulls = require("./Hulls")
local function native(p) return vector.create(p.X, p.Y, p.Z) end
local G = {}

-- Оболочка строится один раз, с нормалями наружу. Попарно обратные рёбра
-- видимых граней исчезают, по оставшемуся контуру добавляем новые грани.
local function planes(points)
	local a, b = points[1], points[2]
	local area, third = 0
	for i, c in points do
		local size = vector.magnitude(vector.cross(b-a,c-a))
		if size > area then area, third = size, i end
	end
	if not third then return {} end
	local faces = {}
	local function face(i, j, k)
		local p = points[i]
		local n = vector.cross(points[j]-p,points[k]-p)
		if vector.magnitude(n) > 0.000001 then
			table.insert(faces, {i, j, k, normal = vector.normalize(n), p = p})
		end
	end
	face(1, 2, third)
	face(2, 1, third)
	for i, v in points do
		if i <= 2 or i == third then continue end
		local edges = {}
		for j = #faces, 1, -1 do
			local f = faces[j]
			if vector.dot(f.normal,v-f.p) > 0.00001 then
				for e = 1, 3 do
					local u, w = f[e], f[e%3+1]
					local reverse = w*10000 + u
					if edges[reverse] then edges[reverse] = nil else edges[u*10000+w] = {u,w} end
				end
				table.remove(faces, j)
			end
		end
		for _, edge in edges do face(edge[1], edge[2], i) end
	end
	if #faces == 2 then
		local normal = faces[1].normal
		for i, p in points do
			for j, q in points do
				if i == j then continue end
				local n = vector.normalize(vector.cross(normal,q-p))
				local edge = true
				for _, v in points do
					if vector.dot(n,v-p) > 0.0001 then edge = false break end
				end
				if edge then table.insert(faces, {normal=n, p=p}) end
			end
		end
	end
	return faces
end

function G.add(list, name, points, decorative)
	for i, p in points do points[i] = native(p) end
	local lo, hi = points[1], points[1]
	for _, p in points do lo, hi = vector.min(lo,p), vector.max(hi,p) end
	table.insert(list, {name=name, decorative=decorative, lo=lo, hi=hi, points=points})
end

function G.near(list, x, z, radius)
	local out = {}
	for _, h in list do
		if x+radius >= h.lo.X and x-radius <= h.hi.X and z+radius >= h.lo.Z and z-radius <= h.hi.Z then
			if not h.faces then h.faces = planes(h.points) end
			table.insert(out, h)
		end
	end
	return out
end

function G.floor(list, x, z, ceiling)
	local top, source = -math.huge
	for _, h in list do
		if h.decorative or x<h.lo.X or x>h.hi.X or z<h.lo.Z or z>h.hi.Z or h.lo.Y>ceiling or h.hi.Y<=top then continue end
		local low, high = h.lo.Y, h.hi.Y
		for _, f in h.faces do
			local n, p = f.normal, f.p
			local d = (p.X-x)*n.X + (p.Z-z)*n.Z
			if n.Y > 0.00001 then high = math.min(high, p.Y+d/n.Y)
			elseif n.Y < -0.00001 then low = math.max(low, p.Y+d/n.Y)
			elseif d < -0.0001 then high = -math.huge break end
			if low > high+0.0001 then break end
		end
		if low <= high+0.0001 and high <= ceiling and high > top then top, source = high, h.name end
	end
	return top, source
end

-- Консервативная проверка коробки по опорным плоскостям и её собственным осям.
function G.blocked(list, cf, w, height, depth, capsule)
	local pos, right, back = native(cf.Position), native(cf.RightVector), native(-cf.LookVector)
	local x, y, z = w/2, height/2, depth/2
	local up = native(cf.UpVector)
	local extent = vector.abs(right)*x + vector.abs(up)*y + vector.abs(back)*z
	local dx, dy, dz = extent.X, extent.Y, extent.Z
	for _, h in list do
		if pos.X+dx<h.lo.X or pos.X-dx>h.hi.X or pos.Z+dz<h.lo.Z or pos.Z-dz>h.hi.Z
			or pos.Y+dy<h.lo.Y or pos.Y-dy>h.hi.Y then continue end
		local outside = false
		for _, f in h.faces do
			local n = f.normal
			local support = if capsule then 1 + 1.5*math.abs(n.Y)
				else x*math.abs(vector.dot(n,right))+y*math.abs(vector.dot(n,up))+z*math.abs(vector.dot(n,back))
			if vector.dot(n,pos-f.p) > support then
				outside = true break
			end
		end
		if outside then continue end
		for _, axis in {right, up, back} do
			local min, max = math.huge, -math.huge
			for _, p in h.points do
				local d = vector.dot(axis,p-pos)
				min, max = math.min(min,d), math.max(max,d)
			end
			local half = if axis == right then x elseif axis == up then y else z
			if min > half or max < -half then outside = true break end
		end
		if not outside then return h.name end
	end
end

local game
function G.load(name, file, slots)
	local path = "src/ReplicatedStorage/"..name..".rbxm"
	local island
	if fs.isFile(path) then
		island = r.deserializeModel(fs.readFile(path))[1]
	else
		game = game or r.deserializePlace(fs.readFile(file or "E:/Roblox-output/Astra-night-20261227/place/AstraNight.rbxl"))
		island = assert(game.ReplicatedStorage:FindFirstChild(name, true), name)
	end
	local primary = island.PrimaryPart
	local pivot = if primary then primary.CFrame * primary.PivotOffset else island.WorldPivotData
	local list, count = {}, 0
	local focus = {}
	for _, slot in slots or {} do
		table.insert(focus, pivot * r.Vector3.new(slot[4],slot[5],slot[6]))
	end
	for _, part in island:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		count += 1
		if #focus > 0 then
			local center, radius = part.CFrame.Position, part.Size.Magnitude/2 + 38
			local near = false
			for _, p in focus do
				if (center-p).Magnitude <= radius then near=true break end
			end
			if not near then continue end
		end
		local n = part.Name
		-- Сводные визуальные меши дублируют отдельные коллайдеры стен, рам и грядок.
		if not part.CanCollide and (n:match("^GH_") or part.Transparency == 1 or n:match("^HP_") or n == "Grass" or n:match("^Ground_Detail") or n:match("^BurnGrass")) then continue end
		if n:match("^Pt_") or n:match("^Island_seabed") then continue end
		for _, points in hulls(part) do G.add(list, n, points, not part.CanCollide) end
	end
	return list, pivot, island, count
end
function G.walk(list, a, b)
	local CF = r.CFrame
	local steps = math.ceil((b-a).Magnitude/0.4)
	local y = a.Y
	for i = 0, steps do
		local p = a:Lerp(b,i/math.max(1,steps))
		local floor = G.floor(list,p.X,p.Z,y+1.1)
		if math.abs(floor-y)>1.15 then return "ступень "..tostring(p) end
		y = floor
		local obstacle = G.blocked(list,CF.new(p.X,y+2.65,p.Z),2,5,2,true)
		if obstacle then return obstacle.." "..tostring(p) end
	end
end

local build = require("@lune/luau").load(fs.readFile("src/ServerScriptService/HouseFurniture.lua"),{environment=r})()
local chest
-- Включаем ручки и кромки крышки за пределами корпуса. Повторяем вращение
-- вокруг петли вместе с приваренными деталями от закрытия до полного открытия.
function G.sweep(near, cf, kind, def, variant, file)
	if kind=="Cache" and not chest then
		local _, _, shoal = G.load("Sandy_Shoal_Island",file)
		chest = assert(shoal:FindFirstChild("ChestTemplate",true))
	end
	local m = r.Instance.new("Model")
	local box, joints = build(m,cf,kind,def,variant,false,chest)
	for joint, goal in joints do
		local moving = {joint.Part1}
		for _, weld in joint.Part1:GetChildren() do
			if weld:IsA("WeldConstraint") then table.insert(moving,weld.Part1) end
		end
		local pivot = box.CFrame*joint.C0
		for i=0,16 do
			local transform = box.CFrame*joint.C0:Lerp(goal,i/16)*pivot:Inverse()
			for _, p in moving do
				local obstacle = G.blocked(near,transform*p.CFrame,p.Size.X,p.Size.Y,p.Size.Z)
				if obstacle then return p.Name.." / "..obstacle.." шаг "..i end
			end
		end
	end
end

return G
