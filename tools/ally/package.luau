-- После Blender: lune run tools/ally/package.luau
local fs, serde, r = require("@lune/fs"), require("@lune/serde"), require("@lune/roblox")
local V, C = r.Vector3, r.CFrame
local function new(kind, name, parent)
	local p = r.Instance.new(kind)
	p.Name, p.Parent = name, parent
	return p
end
local function xyz(a, i)
	return V.new(a[i], a[i+2], -a[i+1])
end
local function size(a, i)
	return V.new(a[i], a[i+2], a[i+1])
end
local function part(parent, name, cf, dims, class)
	local p = new(class or "Part", name, parent)
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	p.Size, p.CFrame, p.Transparency = dims, cf, 1
	return p
end
local defense = require("@lune/process").args[1]=="defense"
local name = defense and "DefenseBoatModels" or "AllyBoatModels"
local folder = new("Folder", name)
local basis = C.Angles(-math.pi/2,0,0)
for id, d in serde.decode("json",fs.readFile(defense and "out/defense/assembly.json" or "out/assembly.json")) do
	local m = new("Model", id, folder)
	m.PrimaryPart = part(m,"WaterlineRoot",C.identity,V.new(4,2,8))
	m:SetAttribute("Waterline",0)
	m:SetAttribute("Length",d.length)
	m:SetAttribute("Beam",d.beam)
	for k,a in d.attrs do m:SetAttribute(k,xyz(a,1)) end
	m:SetAttribute("MountCount",#d.mounts)
	for i,a in d.mounts do
		local marker = new("Attachment",i==1 and "GunMount" or "GunMount2",m.PrimaryPart)
		marker.CFrame = C.new(xyz(a,1))*C.Angles(0,i==1 and math.pi or 0,0)
	end
	local visual = new("Folder","Visual",m)
	for _,a in d.parts do
		local cf = C.new(xyz(a,4))*basis*C.new(0,0,0,table.unpack(a,10,18))
		local p = part(visual,a[1],cf,V.new(a[7],a[8],a[9]))
		if a[3] > 0 then
			p.Shape = r.Enum.PartType.Cylinder
			p.Size, p.CFrame = V.new(a[9],a[8],a[7]), cf*C.Angles(0,-math.pi/2,0)
		end
		p.Transparency,p.Color = a[1]=="Glass" and .43 or 0,r.Color3.fromHex(a[2])
		p.Material = r.Enum.Material[a[19]]
		p:SetAttribute("Group",a[1])
	end
	for key,a in d.mesh do
		visual:SetAttribute(key.."_Center",xyz(a,2))
		visual:SetAttribute(key.."_Size",size(a,5))
	end
	local coll = new("Folder","Collision",m)
	for _,a in d.collision do
		local p = part(coll,a[1],C.new(xyz(a,2))*C.Angles(0,a[8],0),size(a,5))
		p.CanCollide,p.CanQuery=true,true
	end
	for key,cls in {DriverSeat="VehicleSeat",GunnerSeat="Seat"} do
		local seat = part(m,key,C.new(xyz(d[key],1))*C.Angles(0,math.pi,0),V.new(1.65,.18,1.5),cls)
		if key=="DriverSeat" then seat.HeadsUpDisplay=false seat.MaxSpeed=0 seat.Torque=0 seat.TurnSpeed=0 end
	end
end
fs.writeFile("src/ServerStorage/"..name..".rbxm",r.serializeModel({folder}))
