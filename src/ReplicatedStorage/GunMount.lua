-- Одинаковая геометрия для призрака, постановки, восстановления и съёмки.
local RS = game:GetService("ReplicatedStorage")
local Guns = require(RS:WaitForChild("GunDefs"))
local Acts = require(RS:WaitForChild("GunnerActs"))
local Mount = {}
local function drop(d)
	return (Guns.defense.enabled or Guns.defense.range or Guns.defense.low) and not Guns.defense.pedestal(d.model) and -.325 or 0
end
-- без подставки пушка ниже, и стрелок стоит прямо на настиле
Mount.drop=drop
local V, CF = Vector3.new, CFrame.new
local function vec(a) return V(table.unpack(a)) end
local function part(parent, name, size, cf, color, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame = name, size, cf
	p.Anchored, p.CanCollide, p.CanTouch, p.Massless = true, false, false, true
	p.Color = Color3.fromHex(color or "254259")
	p.Material = Enum.Material.SmoothPlastic
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end
local function imported(name)
	local folder = RS:FindFirstChild("RaftGuns")
	local src = folder and folder:FindFirstChild(name)
	if not src or not (src:IsA("Model") or src:IsA("BasePart")) then return end
	local copy = src:Clone()
	for _, p in copy:GetDescendants() do
		if p:IsA("BaseScript") or p:IsA("JointInstance") or p:IsA("Constraint")
			or p:IsA("WeldConstraint") or p:IsA("ProximityPrompt") then p:Destroy() end
	end
	copy:PivotTo(CFrame.identity)
	return copy
end

function Mount.shell(d)
	local p = imported(d.shell)
	if not p then
		local sphere = d.effect == "ball" or d.burn or d.effect == "lob"
		p = part(nil, d.shell, vec(d.shellSize), CFrame.identity, nil, sphere and Enum.PartType.Ball or nil)
		if d.effect ~= "ball" then p.Material, p.Color = Enum.Material.Neon, Color3.fromHex(string.format("%06x",d.tint)) end
	end
	for _, v in p:IsA("BasePart") and {p} or p:GetDescendants() do
		if v:IsA("BasePart") then
			v.Anchored, v.CanCollide, v.CanQuery, v.CanTouch = true, false, false, false
		end
	end
	return p
end

local function nest(m)
	local base = imported("Nest_Base")
	if base then base.Name, base.Parent = "Nest", m return end
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Nest", m
	local w, h, z = table.unpack(Guns.deck)
	for i=-2,2 do
		part(folder, "Deck", V(w/5-.04,.36,z), CF(i*w/5,.18,0), i%2==0 and "af6539" or "d28b4d")
	end
	for _, x in {-1,1} do
		local side = x<0 and "L" or "R"
		part(folder,"Side_"..side,V(.55,.88,9.9), CF(x*4.68,.78,0),"673f30")
		part(folder,"Join_"..side,V(.62,.15,9.9), CF(x*4.69,.43,0),"f5b848")
	end
	part(folder,"Turntable",V(.35,5,5),CF(0,.51,-.45)*CFrame.Angles(0,0,math.pi/2),"455b70",Enum.PartType.Cylinder)
	part(folder,"Crate",V(1.3,1.3,1.5),CF(3.55,1.02,3.55),"814425")
	part(folder,"Lamp",V(.6,.9,.6),CF(3.55,2,3.55),"ffd469").Material=Enum.Material.Neon
	part(folder,"Tier_1",V(8,.55,.6),CF(0,.64,-4.55),"d3b47a")
	part(folder,"Tier_2",V(8,.17,.7),CF(0,1,-4.55),"ffa832")
	part(folder,"Tier_3",V(1.8,1.7,.3),CF(3.5,1.25,-4.8),"1c84ac")
	part(folder,"Tier_4",V(.16,h-.4,.16),CF(-4.2,(h+.4)/2,3.65),"804024")
	part(folder,"Tier_5",V(1.6,1,.15),CF(-3.4,h-.55,3.65),"ff5039")
end

local function standIn(m,d)
	local w,h,z = table.unpack(d.size)
	local tint = string.format("%06x", d.tint)
	local axis, tip = vec(d.axis), vec(d.muzzle)
	part(m,"carriage",V(math.min(w,3),1.6,math.min(z,3)),CF(0,1.48,-.45),"864634")
	part(m,"Main",V(w*.72,h*.45,z*.42),CF(axis),tint)
	local barrel = CF(axis,tip)*CF(0,0,-(tip-axis).Magnitude/2)
	local function tube(name,cf,width,length,color)
		part(m,name,V(length,width,width),cf*CFrame.Angles(0,math.pi/2,0),color,Enum.PartType.Cylinder)
	end
	if d.seat then
		for i=1,6 do
			tube("Pushka",barrel*CFrame.Angles(0,0,i*math.pi/3)*CF(0,.53,0),.38,(tip-axis).Magnitude,"253548")
		end
		part(m,"stul",V(1.8,.4,1.6),CF(0,2.2,1.82),"89492e")
	elseif d.effect=="fan" or d.effect=="aa" then
		for i=1,d.count do
			local a = (i-(d.count+1)/2)*.25
			local cf=CF(axis)*CFrame.Angles(0,0,-a)*CF(a*w*.54,1,-.38)*CFrame.Angles(.8,0,0)
			tube("Main",cf,.84,2,"263c5c")
			tube((d.turn>2 and "Wooden_Snaryad_" or "Rocket_")..i,cf*CF(0,0,-1.2),.65,.95,"ff4036")
		end
	elseif d.effect=="chain" then
		for i=1,4 do
			part(m,"Coil",V(.24,2.8,2.8),CF(0,1.8+i*.48,-.45)*CFrame.Angles(0,0,math.pi/2),"ffa531",Enum.PartType.Cylinder)
		end
		part(m,"Orb",V(2,2,2),CF(0,4.7,-.45),tint,Enum.PartType.Ball).Material=Enum.Material.Neon
	elseif d.effect=="rope" then
		part(m,"Main",V(w,.36,.48),CF(0,3.45,-1.9),"f4b457")
		part(m,"Harpoon",V(.29,.29,z),CF(0,3.75,-1),"afd6db")
	else
		tube("Main",barrel,w*.47,(tip-axis).Magnitude,"253548")
		tube("Main",CF(tip,tip+(tip-axis)),w*.54,.4,tint)
		tube("Main",CF(tip,tip+(tip-axis))*CF(0,0,-.22),w*.39,.08,"132039")
		for _,x in {-1,1} do
			part(m,"Main",V(.62,.7,.62),CF(axis+V(x*.88,.87,-.84)),"fff4d1",Enum.PartType.Ball)
			part(m,"Main",V(.29,.36,.25),CF(axis+V(x*.88,.9,-1.1)),"132039",Enum.PartType.Ball)
		end
		if d.effect=="lob" then part(m,"Mouth",V(2.6,.48,1.8),CF(0,2.48,-1.55),"fd5352") end
	end
end

function Mount.tiers(m, tier, left, right)
	local base=m:FindFirstChild("Nest")
	if not base then return end
	for _,p in base:GetDescendants() do
		if not p:IsA("BasePart") then continue end
		local i=tonumber(p.Name:match("^Tier_(%d+)"))
		local hidden=p.Name=="Cover" or (i and i>tier) or (p.Name=="Join_L" and not left)
			or (p.Name=="Join_R" and not right) or (p.Name=="Side_L" and left) or (p.Name=="Side_R" and right)
		if i or p.Name=="Cover" or p.Name:match("^Join_") or p.Name:match("^Side_") then
			p.Transparency = hidden and 1 or 0
			p.CanQuery = not hidden
		end
	end
end

function Mount.make(d,level,boat)
	local m=Instance.new("Model")
	m.Name=d.model
	m:SetAttribute("GunId",d.model)
	m:SetAttribute("GunLevel",level)
	m:SetAttribute("NoRaftWeld",true)
	local root=part(m,"GunRoot",V(.2,.2,.2),CFrame.identity)
	root.Transparency,root.CanQuery=1,false
	m.PrimaryPart=root
	nest(m)
	local body=imported(d.model)
	if body then body.Name,body.Parent="Weapon",m else standIn(m,d) end
	for _,p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored,p.Massless,p.CanCollide,p.CanTouch,p.RootPriority=true,true,false,false,-127
			if p.Name=="Muzzle" or p.Name=="wp_Gunner" or p.Name=="Seat" or p.Name:match("^bullet_") then
				p:Destroy()
			end
		end
	end
	if drop(d)~=0 and not boat then
		local plate=m.Nest:FindFirstChild("Turntable",true)
		if plate then plate:Destroy() end
		for _,p in m:GetDescendants() do
			if p:IsA("BasePart") and p~=root and not p:IsDescendantOf(m.Nest) then
				p.CFrame+=V(0,drop(d),0)
			end
		end
	end
	if d.seat then
		local seat=Instance.new("Seat")
		seat.Name,seat.Size,seat.CFrame="Seat",V(1.6,.16,1.5),CF(vec(d.post))
		seat.Massless,seat.Anchored,seat.Transparency,seat.CanCollide,seat.CanTouch=true,true,1,false,false
		seat.Parent=m
	end
	local post=Instance.new("Attachment")
	post.Name,post.Position,post.Parent="wp_Gunner",vec(d.post),root
	Mount.tiers(m,Guns.tier(d,level))
	return m
end

local function joint(a,b,name,cf,motor)
	local w=Instance.new(motor and "Motor6D" or "Weld")
	w.Name,w.Part0,w.Part1=name,a,b
	w.C0,w.C1=a.CFrame:ToObjectSpace(cf),b.CFrame:ToObjectSpace(cf)
	w.Parent=b
	return w
end

-- Две рукоятки сзади: за них стрелок водит пушку. У тяжёлых башен стоят на площадке, не качаются.
local function grips(m,d,axis,world)
	local spec=Acts.spec(d.model)
	local at=axis*CF(-vec(d.axis))
	for _,x in {-1,1} do
		local z=Acts.gripZ(d.model)
		for _,q in {{"Grip",V(.2,.62,.2),CF(x*.62,spec.y,z),"8a5a34"},{"GripBar",V(.16,.16,.6),CF(x*.62,spec.y-.2,z-.3),"3b4048"}} do
			local p=part(m,q[1],q[2],at*q[3],q[4])
			p.CanQuery,p.RootPriority=false,-127
			p:SetAttribute("Turn",spec.desk==true)
		end
	end
end

function Mount.attach(m,raft,world)
	m.ModelStreamingMode=Enum.ModelStreamingMode.Atomic
	local d=Guns.byId[m:GetAttribute("GunId")]
	local root=m.PrimaryPart
	m:PivotTo(world)
	local axis=world*CF(vec(d.axis)+V(0,drop(d),0))
	local pivot=part(m,"GunAxis",V(.1,.1,.1),axis)
	local deck=part(m,"GunDeck",V(.1,.1,.1),world)
	-- Площадка: сиденье и стрелок ходят вместе с пушкой, но не наклоняются со стволом
	local turn=part(m,"GunTurn",V(.1,.1,.1),world*CF(0,0,-.45))
	for _,p in {pivot,deck,turn} do p.Transparency,p.CanQuery=1,false end
	grips(m,d,axis,world)
	local pp=raft.PrimaryPart
	local lin,ang=pp.AssemblyLinearVelocity,pp.AssemblyAngularVelocity
	joint(pp,root,"GunAnchor",world)
	joint(root,deck,"NestRecoil",world,true)
	joint(deck,pivot,"CannonAim",axis,true)
	joint(deck,turn,"GunYaw",turn.CFrame,true)
	local muzzle=Instance.new("Attachment")
	muzzle.Name,muzzle.Position,muzzle.Parent="Muzzle",vec(d.muzzle)-vec(d.axis),pivot
	for _,p in m:GetDescendants() do
		if not p:IsA("BasePart") or p==root or p==deck or p==pivot or p==turn then continue end
		local n=p.Name
		local base=p:IsDescendantOf(m.Nest) or n=="carriage" or n=="main" or n=="Deffender"
			or n:match("^Wheel")
		local spin=n=="Barrels" and d.model=="Phalanx"
		local motor=n=="Mouth" or n=="Pushka" or spin
		local center=n=="Mouth" and world*CF(0,2.48,-.45) or axis
		if spin then center=axis*CF(0,.1,0) end
		local follow=n=="stul" or n=="Seat" or p:GetAttribute("Turn")
		joint(base and deck or follow and turn or pivot,p,spin and "AnimateBarrels" or motor and "Animate"..n or "Fixed",center,motor)
	end
	m:SetAttribute("RaftLocalCF",pp.CFrame:ToObjectSpace(world))
	for _,p in m:GetDescendants() do if p:IsA("BasePart") then p.Anchored=false end end
	m.Parent=raft
	pp.AssemblyLinearVelocity,pp.AssemblyAngularVelocity=lin,ang
end

-- Привязка по реальным доскам, включая старые без GridX/Z. Высота по проекции бокса.
function Mount.cells(raft)
	local cells={}
	local pp=raft.PrimaryPart
	local _,yaw=pp.CFrame:ToEulerAnglesYXZ()
	local flat=CF(pp.Position)*CFrame.Angles(0,pp:GetAttribute("RestYaw") or yaw,0)
	for _,p in raft:GetChildren() do
		if p.Name~="Raft_part" and p.Name~="Net_Part" and p:GetAttribute("BuildType")~="raft" then continue end
		local cf,size
		if p:IsA("Model") then cf,size=p:GetBoundingBox()
		elseif p:IsA("BasePart") then cf,size=p.CFrame,p.Size else continue end
		local pos=p:IsA("Model") and p.PrimaryPart and p.PrimaryPart.Position or cf.Position
		local h=(math.abs(cf.RightVector.Y)*size.X+math.abs(cf.UpVector.Y)*size.Y+math.abs(cf.LookVector.Y)*size.Z)*.5
		local center=V(pos.X,cf.Y+h,pos.Z)
		table.insert(cells,{pos=center,localPos=flat:PointToObjectSpace(center),net=p.Name=="Net_Part"})
	end
	return cells,flat
end

function Mount.snap(cells,flat,pos,turn)
	local cell,best=nil,7.3
	for _,v in cells do
		local delta=(v.pos-pos)*V(1,0,1)
		if delta.Magnitude<best then cell,best=v,delta.Magnitude end
	end
	if not cell or cell.net then return end
	local face,score=nil,-math.huge
	for i=0,3 do
		local dir=CFrame.Angles(0,i*math.pi/2,0).LookVector
		local free=true
		for _,v in cells do
			if ((v.localPos-cell.localPos-dir*10)*V(1,0,1)).Magnitude<3 then free=false break end
		end
		local s=dir:Dot(cell.localPos)
		if free and s>score then face,score=i,s end
	end
	if not face then return end
	return CF(cell.pos)*flat.Rotation*CFrame.Angles(0,(face+turn)*math.pi/2,0)
end

function Mount.pose(root,d,yaw,pitch)
	local rotation=CFrame.Angles(0,math.rad(yaw),0)*CFrame.Angles(math.rad(pitch),0,0)
	local offset=rotation*CFrame.Angles(-math.rad(d.rest or 0),0,0)
	local cf=root*CF(vec(d.axis)+V(0,drop(d),0))*offset
	return cf:PointToWorldSpace(vec(d.muzzle)-vec(d.axis)),(root*rotation).LookVector,CF(vec(d.axis)+V(0,drop(d),0))*offset
end

return Mount
