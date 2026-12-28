local RS = game:GetService("ReplicatedStorage")
local storage = game:GetService("ServerStorage")
local Defense = require(RS.GunDefs).defense
local templates = storage:WaitForChild(Defense.enabled and "DefenseBoatModels" or "AllyBoatModels")
local skins = Instance.new("Folder")
skins.Name, skins.Parent = "AllyBoatVisuals", RS
local Rig = {}
local Defs = require(RS.AllyBoatDefs)
local Guns = require(RS.GunDefs)
local Combat = require(script.Parent.CombatBoat)
local flip = CFrame.Angles(0,math.pi,0)

-- Не передаём по сети каждую доску на каждом шаге. Клиенту нужны только позы
-- ватерлинии и башен. Импортированные GLB могут заменить геометрию из деталей.
for _,model in templates:GetChildren() do
	local visual = model.Visual
	if Defense.enabled then
		for _,key in Defs.slots do
			local marker=model.PrimaryPart:FindFirstChild(key)
			if marker then visual:SetAttribute(key,marker.CFrame) end
		end
	end
	local source = storage:FindFirstChild(Defense.enabled and "DefenseBoatMeshes" or "AllyBoatMeshes")
	local replaced = {}
	if source then
		for _,mesh in source:GetDescendants() do
			if not mesh:IsA("MeshPart") then continue end
			local key = mesh.Name:gsub("_Node$",""):gsub("_Mesh$","")
			local center = visual:GetAttribute(key.."_Center")
			if not center then continue end
			local group = key:match("_(%w+)$")
			local part = mesh:Clone()
			part.Anchored,part.CanCollide,part.CanQuery,part.CanTouch = true,false,false,false
			part.Size,part.CFrame = visual:GetAttribute(key.."_Size"), CFrame.new(center)*flip
			part:SetAttribute("Group",group)
			part.Parent,replaced[group] = visual,true
		end
	end
	for _,p in visual:GetChildren() do
		if not p:IsA("MeshPart") and replaced[p.Name] then p:Destroy() end
	end
	visual.Name,visual.Parent = model.Name,skins
end

local function board(seat, key, title)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText = "BoardPrompt", title
	prompt.KeyboardKeyCode, prompt.RequiresLineOfSight, prompt.MaxActivationDistance = key,false,10
	prompt.Parent = seat
	prompt.Triggered:Connect(function(player)
		local char = player.Character
		local h = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and h and h.Health>0 and not seat.Occupant and not h.SeatPart
			and (root.Position-seat.Position).Magnitude<=10 and not seat.Parent:GetAttribute("Sinking") then
			seat:Sit(h)
		end
	end)
end

function Rig.new(b)
	local m = templates[b.id]:Clone()
	b.folder = m
	m.Name = "AllyBoat"
	m:SetAttribute("AllyId",b.id)
	m:SetAttribute("Friendly",true)
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	Combat.simplifyFloor(m)
	local core = Instance.new("Part")
	core.Name,core.Transparency,core.Anchored,core.CanCollide,core.CanTouch="Hull",1,true,false,false
	core.Size=Vector3.new(m:GetAttribute("Beam")*.84,3.8,m:GetAttribute("Length")*.76)
	core.CFrame,core.Parent=CFrame.new(0,.84,0),m.Collision
	board(m.DriverSeat,Enum.KeyCode.E,"За руль")
	board(m.GunnerSeat,Enum.KeyCode.F,"К турели")
	Rig.equip(b)
	return m
end

function Rig.equip(b)
	local m=b.folder
	b.turrets={}
	b.role,b.distance=b.id,42
	for i=1,b.def.mounts do
		local suffix=if i==1 then "" else "2"
		local key=Defs.slots[i]
		local id=b.item.guns and b.item.guns[key]
		if Defense.enabled then
			local socket=m.Collision:FindFirstChild("Socket"..i)
			if socket then socket.CanCollide,socket.CanQuery=Defense.pedestal(id),Defense.pedestal(id) end
		end
		m:SetAttribute(key,id)
		for _,name in {"TurretYaw","TurretPitch","TurretYawPivot","TurretPitchPivot","Muzzle"} do
			m:SetAttribute(name..suffix,nil)
		end
		if not id then continue end
		local gun=table.clone(Guns.byId[id])
		gun.yaw=Defense.enabled and 80 or Defs.arc
		local marker=Defense.marker(m.PrimaryPart[key].CFrame,id)
		local axis=marker.Rotation
		local base=axis:VectorToObjectSpace(marker.Position)
		local function socket(a)
			return base+(Vector3.new(table.unpack(a))+Vector3.new(0,-.685,.45))*Defs.scale
		end
		local rest=gun.rest or 0
		local t={gun=gun,key=key,base=base,axle=socket(gun.axis),tip=socket(gun.muzzle),
			yaw=0,pitch=0,moving={},axis=axis,suffix=suffix,tolerance=.06,yawLimit=math.rad(gun.yaw),
			restPitch=math.rad(rest),low=math.rad(gun.low-rest),high=math.rad(gun.high-rest)}
		m:SetAttribute("TurretYawPivot"..suffix,marker.Position)
		m:SetAttribute("TurretPitchPivot"..suffix,axis:VectorToWorldSpace(t.axle))
		m:SetAttribute("Muzzle"..suffix,axis:VectorToWorldSpace(t.tip))
		if #b.turrets==0 and b.id~="Patrol" then
			b.role=gun.effect
			b.distance=math.min(gun.range*.64,gun.effect=="lob" and 92 or 48)
		end
		table.insert(b.turrets,t)
	end
end

function Rig.roster(owner)
	local list={}
	if owner and _G.BoatResidents then
		for _,id in _G.BoatResidents(owner) do
			local template=_G.SurvivorWorkerTemplate(id)
			if template then table.insert(list,template) end
		end
	end
	local base=workspace:FindFirstChild("BastionIsle_SCENE")
	if base and base:GetAttribute("Cleared") then
		for id in string.gmatch(base:GetAttribute("BoatReserve") or "","[^,]+") do
			if RS:FindFirstChild(id) then table.insert(list,RS[id]) end
		end
	end
	return list
end

-- Манекены вахты не имеют Humanoid, не становятся целями и не занимают Seat.
function Rig.crew(seat,template)
	local old=seat:FindFirstChild("Watch")
	local key=template and template.Name or "Матрос"
	if old and not seat.Occupant and old:GetAttribute("Crew")==key then return end
	if old then old:Destroy() end
	if seat.Occupant then return end
	local model=Instance.new("Model")
	model.Name="Watch"
	model:SetAttribute("Crew",key)
	local function part(name,cf,size,color)
		local p=Instance.new("Part")
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
		p.Name,p.Size,p.Color,p.CFrame=name,size,Color3.fromHex(color),seat.CFrame*cf
		p.Parent=model
	end
	if template and template:FindFirstChild("Head") and template:FindFirstChild("Torso") then
		local copy=template:Clone()
		local center=copy.Torso.CFrame
		local frames=copy:FindFirstChild("FaceTextures")
		if frames and copy:FindFirstChild("FacePlate") then frames:SetAttribute("FacePlate",true) end
		for _,p in copy:GetDescendants() do
			if p:IsA("BaseScript") or p:IsA("JointInstance") or p:IsA("Constraint") or p:IsA("WeldConstraint")
				or p:IsA("Humanoid") or p:IsA("ProximityPrompt") or p:IsA("BillboardGui") then p:Destroy() end
		end
		for _,p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
				local rel=center:ToObjectSpace(p.CFrame)
				if p.Name:find(" Leg") then
					rel=CFrame.new(rel.X,-.65,-1)*CFrame.Angles(math.pi/2,0,0)
				elseif p.Name:find(" Arm") then
					rel=CFrame.new(rel.X,0,-.52)*CFrame.Angles(.7,0,0)
				end
				p.CFrame=seat.CFrame*CFrame.new(0,1.22,0)*rel
			end
		end
		copy.Parent=model
	else
		part("Torso",CFrame.new(0,1.2,0),Vector3.new(1.86,1.95,.94),"288AA7")
		part("Head",CFrame.new(0,2.7,0),Vector3.new(1.12,1.1,1.05),"FFBE60")
		part("Cap",CFrame.new(0,3.24,-.14),Vector3.new(1.33,.36,1.43),"FFF3D1")
		for _,s in {-1,1} do
			part("Eye",CFrame.new(s*.24,2.77,-.53),Vector3.new(.1,.18,.04),"243450")
			part("Arm",CFrame.new(s*1.25,1.32,-.48)*CFrame.Angles(.8,0,0),Vector3.new(.64,1.8,.72),"FFF3D1")
			part("Leg",CFrame.new(s*.47,.45,-1.13),Vector3.new(.88,.77,1.65),"253559")
		end
	end
	model.Parent=seat
end

-- Один стрелок обслуживает обе установки Патрульного.
function Rig.post(b,seat,person,gun)
	local old=seat:FindFirstChild("Watch")
	if not person or seat.Occupant or gun and #b.turrets==0 then
		if old then old:Destroy() end
		return
	end
	if not gun then
		local template=person.model and _G.StarTemplate and _G.StarTemplate(person.model)
			or person.reserve and RS:FindFirstChild(person.reserve)
			or person.def and _G.SurvivorWorkerTemplate(person.def)
		Rig.crew(seat,template)
		return
	end
	local t=b.turrets[1]
	local post=t.key.."/"..t.gun.model.."/"..(person.model or "")
	if old and old:GetAttribute("Post")==post then return end
	if old then old:Destroy() end
	local mark=b.folder.PrimaryPart[t.key].CFrame
	local cf=b.folder.PrimaryPart.CFrame*(mark+Vector3.yAxis*(Defense.deck-mark.Y))
		*CFrame.new(0,0,t.gun.seat and 2.28 or 2.79)
	local model=person.model and _G.StarWatch and _G.StarWatch(person.model,seat,cf,nil,"Watch")
	if model then model:SetAttribute("Post",post) else Rig.figure(cf,seat,post) end
end

function Rig.figure(cf,parent,post,anchor)
	local model=Instance.new("Model")
	model.Name="Watch"
	model:SetAttribute("Post",post)
	local function block(size,x,y,z,color)
		local p=Instance.new("Part")
		p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,false,false,false
		p.CFrame,p.Size,p.Color,p.Parent=cf*CFrame.new(x,y,z),size,Color3.fromHex(color),model
		if anchor then
			local w=Instance.new("WeldConstraint")
			w.Part0,w.Part1,w.Parent=anchor,p,p
			p.Massless,p.Anchored=true,false
		end
	end
	block(Vector3.new(1.7,1.7,1),0,2.4,0,"156095")
	block(Vector3.new(1.2,1.15,1.1),0,3.8,0,"ffa95b")
	block(Vector3.new(1.48,.42,1.35),0,4.35,0,"fff5cf")
	block(Vector3.new(1.3,.16,1.25),0,4.12,0,"bd3820")
	for _,side in {-1,1} do
		block(Vector3.new(.15,.16,.12),side*.27,3.8,-.56,"202333")
		block(Vector3.new(.7,1.6,.8),side*.42,.8,0,"26334e")
		block(Vector3.new(.55,.65,1.55),side,2.75,-.53,"ffa95b")
	end
	model.Parent=parent
end

return Rig
