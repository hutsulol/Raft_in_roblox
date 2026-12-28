local G = require("./Geometry")
local defs = require("../../src/ServerScriptService/HouseLootDefs")
local sites = require("./Sites")
local r, fs, process = require("@lune/roblox"), require("@lune/fs"), require("@lune/process")
local V, CF = r.Vector3, r.CFrame

local function fit(list, desired, def, outdoor)
	local pos = desired.Position
	local near = G.near(list, pos.X, pos.Z, outdoor and 7 or 5)
	local function height(u, v)
		local point = desired * V.new(u*def.w/2,0,v*def.d/2)
		return G.floor(near, point.X, point.Z, pos.Y + (outdoor and 8 or 1.5))
	end
	local a, b, c, d = height(-1,-1), height(1,-1), height(-1,1), height(1,1)
	local y = (a+b+c+d)/4
	if math.abs(y-pos.Y) > (outdoor and 8 or 1.5) or math.abs(a+d-b-c) > 0.13 then return end
	local right = desired.RightVector + V.yAxis*((b+d-a-c)/(2*def.w))
	local back = -desired.LookVector + V.yAxis*((c+d-a-b)/(2*def.d))
	local up = back:Cross(right).Unit
	if up.Y < (outdoor and 0.988 or 0.992) then return end
	local cf = CF.fromMatrix(V.new(pos.X,y,pos.Z),right.Unit,up)
	for _, x in {-1,1} do
		for _, z in {-1,1} do
			local p = cf * V.new(x*def.w/2,0,z*def.d/2)
			if math.abs(G.floor(near,p.X,p.Z,y+0.5)-p.Y) > 0.04 then return end
		end
	end
	local h = def.h + (outdoor and 1.2 or 0.8)
	if G.blocked(near,cf*CF.new(0,h/2+0.035,0),def.w,h,def.d) then return end
	local swingHeight = math.max(3.55,def.h)
	if G.blocked(near,cf*CF.new(0,swingHeight/2+.125,def.d/2+def.reach/2),def.w,swingHeight,def.reach) then return end
	local front = cf * V.new(0,0,def.d/2+def.reach+1.15)
	local floor = G.floor(near,front.X,front.Z,y+1)
	if math.abs(floor-y)>0.6 or G.blocked(near,CF.new(front.X,floor+2.6,front.Z),2,4.8,2) or G.blocked(near,CF.new(front.X,floor+2.65,front.Z),2,5,2,true) then return end
	if outdoor then
		local box = r.Instance.new("Part")
		box.Size, box.CFrame = V.new(def.w,def.h,def.d), cf*CF.new(0,def.h/2,0)
		G.add(near,"Furniture",require("./Hulls")(box)[1])
		near = G.near(near,pos.X,pos.Z,7)
		for i = 0,7 do
			local approach = front + V.new(math.sin(i*math.pi/4),0,math.cos(i*math.pi/4))*2.5
			if not G.walk(near,front,approach) then return cf end
		end
		return
	end
	return cf
end

local function find(list, base, slot, outdoor)
	local def = defs[slot[1]]
	for ring = 0, (slot[5] or 2)*2 do
		for i = 1, math.max(1,ring*6) do
			local angle = i*math.pi/(3*math.max(1,ring))
			local x, z = slot[2]+ring*.5*math.cos(angle), slot[3]+ring*.5*math.sin(angle)
			local pos = base * CF.new(x,0,z)
			local yaw = if outdoor then math.atan2(x,z) else math.rad(slot[4])
			local cf = fit(list, pos*CF.Angles(0,yaw,0),def,outdoor)
			if cf and not G.sweep(G.near(list,cf.X,cf.Z,6),cf,slot[1],def,1,process.args[2]) then
				local rel = base:PointToObjectSpace(cf.Position)
				if slot[6] and rel.Magnitude < slot[6] then continue end
				return cf
			end
		end
	end
end

local names = {}
for name in sites do table.insert(names,name) end
table.sort(names)
local out = {"-- tools/house_loot/Build.luau. Номер слота в сохранении, вид, отделка и CFrame от пивота.", "return {"}
for _, name in names do
	if process.args[1] and not name:match(process.args[1]) then continue end
	local list, pivot = G.load(name, process.args[2])
	local records = {}
	for roomId, room in sites[name] do
		local x,y,z,angle = unpack(room)
		local base = CF.new(x,y,z)*CF.Angles(0,-math.rad(angle),0)
		local outdoor = #room == 4
		if outdoor then room[5], room[6], room[7] = 0, 0, {"Cache",0,0,0,24} end
		for index=7,#room do
			local slot = room[index]
			local cf = find(G.near(list,x,z,if outdoor then 28 else 35), base, slot, outdoor)
			local id = (roomId-1)*4 + index-6
			assert(cf, ("Нет места %s %d %s"):format(name,id,slot[1]))
			local def = defs[slot[1]]
			local part = r.Instance.new("Part")
			part.Size, part.CFrame = V.new(def.w,def.h,def.d), cf*CF.new(0,def.h/2,0)
			G.add(list,"Furniture",require("./Hulls")(part)[1])
			local values = {pivot:ToObjectSpace(cf):GetComponents()}
			for j, v in values do values[j] = tostring(math.round(v*100000)/100000 + 0) end
			local line = ('		{%d, "%s", %d, %s},'):format(id,slot[1],1+(roomId+index)%3,table.concat(values,", "))
			print(name,id,slot[1],base:PointToObjectSpace(cf.Position))
			table.insert(records,line)
		end
	end
	table.insert(out,"	"..name.." = {\n"..table.concat(records,"\n").."\n	},")
end
table.insert(out,"}\n")
if not process.args[1] then fs.writeFile("src/ServerScriptService/HouseLootPlaces.lua", table.concat(out,"\n")) end
