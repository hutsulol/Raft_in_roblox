local G = require("../tools/house_loot/Geometry")
local sites = require("../tools/house_loot/Sites")
local places = require("../src/ServerScriptService/HouseLootPlaces")
local defs = require("../src/ServerScriptService/HouseLootDefs")
local r = require("@lune/roblox")
local V, CF = r.Vector3, r.CFrame
local file = require("@lune/process").args[1]
local errors, total = 0, 0
local function check(name, id, reason)
	errors += 1
	print(name,id,reason)
end

-- Прямой путь или обход через середину. Коробка охватывает капсулу R=1, H=5.
local walk = G.walk

for name, rooms in sites do
	local slots = assert(places[name],name)
	local expected = 0
	for _, room in rooms do expected += math.max(1,#room-6) end
	assert(#slots == expected,name)
	local all, pivot, island, count = G.load(name,file,slots)
	print(name, count, #slots)
	assert(#slots<=24)
	local markers, routes = {}, {}
	for _, p in island:GetDescendants() do
		if not p:IsA("BasePart") then continue end
		local path, index = p.Name:match("^(Pt_.+)_Way(%d+)$")
		if p.Parent.Parent.Name=="Routes" then path, index = p.Parent.Name, p.Name end
		if path then
			routes[path] = routes[path] or {}
			routes[path][tonumber(index)] = p.CFrame.Position
		end
		if path or p.Name:match("^Pt_") or p.Parent.Name=="Spawns" or p.Parent.Name=="ChestSpots"
			or p.Parent.Name=="Workstations" or (p.Parent.Name=="Markers" and p.Name~="island_terrain_Bounds") then
			markers[if path then p:GetFullName() else p.Name] = p.CFrame.Position
		end
	end
	local used = {}
	for _, slot in slots do
		local id, kind = slot[1], slot[2]
		assert(not used[id])
		used[id] = true
		local def = defs[kind]
		local cf = pivot * CF.new(unpack(slot,4))
		local part = r.Instance.new("Part")
		part.Size, part.CFrame = V.new(def.w,def.h,def.d), cf*CF.new(0,def.h/2,0)
		G.add(all,"Furniture"..id,require("../tools/house_loot/Hulls")(part)[1])
	end
	for _, slot in slots do
		local id, kind = slot[1], slot[2]
		local def = defs[kind]
		local cf = pivot * CF.new(unpack(slot,4))
		local near = G.near(all,cf.X,cf.Z,6)
		for j, h in near do if h.name == "Furniture"..id then table.remove(near,j) break end end
		for _, x in {-1,1} do
			for _, z in {-1,1} do
				local p = cf * V.new(x*def.w/2,0,z*def.d/2)
				local y,n = G.floor(near,p.X,p.Z,p.Y+0.5)
				if math.abs(y-p.Y)>0.05 then check(name,id,"пол "..tostring(n)) end
			end
		end
		local height = def.h + (kind == "Cache" and 1.2 or 0.8)
		local swingHeight = math.max(3.55,def.h)
		local obstruction = G.blocked(near,cf*CF.new(0,height/2+0.04,0),def.w,height,def.d)
			or G.blocked(near,cf*CF.new(0,swingHeight/2+.125,def.d/2+def.reach/2),def.w,swingHeight,def.reach)
		if obstruction then check(name,id,"объём "..obstruction) end
		local contact = G.sweep(near,cf,kind,def,slot[3],file)
		if contact then check(name,id,contact) end
		local stand = cf * V.new(0,0,def.d/2+def.reach+1.15)
		local room = sites[name][math.ceil(id/4)]
		local base = CF.new(room[1],room[2],room[3])*CF.Angles(0,-math.rad(room[4]),0)
		local entry = if room[5] then base * V.new(room[5],0,room[6]) else stand
		local route = G.near(all,cf.X,cf.Z,(entry-cf.Position).Magnitude+6)
		local why = walk(route,stand,entry)
		if not room[5] and not why then
			why = "подход к тайнику"
			for i = 0,7 do
				local approach = stand + V.new(math.sin(i*math.pi/4),0,math.cos(i*math.pi/4))*2.5
				if not walk(route,stand,approach) then why=nil break end
			end
		end
		if why and room[5] then
			local start = base:PointToObjectSpace(stand)
			for _, offset in {{start.X,room[6]},{room[5],start.Z},{-3,0},{3,0},{0,-3},{0,3},{room[5],room[6]*0.55},{room[5]*0.55,room[6]}} do
				local turn = base * V.new(offset[1],0,offset[2])
				if not walk(route,stand,turn) and not walk(route,turn,entry) then why=nil break end
			end
		end
		if why and room[5] and not walk(route,stand,base.Position) and not walk(route,base.Position,entry) then why=nil end
		if why then check(name,id,"путь "..why.." | "..tostring(stand).." → "..tostring(entry)) end
		local function occupied(p)
			local pos = cf:PointToObjectSpace(p)
			return math.abs(pos.X)<def.w/2+1.1 and math.abs(pos.Z)<def.d/2+1.1 and math.abs(pos.Y)<5
		end
		for label, p in markers do if occupied(p) then check(name,id,label) end end
		for label, points in routes do
			local a = markers[label] or points[1]
			for _, b in points do
				local steps = math.max(1,math.ceil((a-b).Magnitude/.25))
				for i=1,steps do
					if occupied(a:Lerp(b,i/steps)) then check(name,id,label.." маршрут") break end
				end
				a = b
			end
		end
		total += 1
	end
end
assert(errors==0,"Ошибок расстановки: "..errors)
print("OK house_placement",total)
