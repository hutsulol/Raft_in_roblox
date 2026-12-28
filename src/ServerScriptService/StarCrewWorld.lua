-- Только сервер. Импортированные модели необязательны, источники не принимают id от клиента.
local RS=game:GetService("ReplicatedStorage")
local Storage=game:GetService("ServerStorage")
local S=require(RS.StarCrewDefs)
local Face=require(RS.CharacterFace)
local World={}
local function near(p,part,distance)
	local char=p.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	local root=char and char:FindFirstChild("HumanoidRootPart")
	return root and hum and hum.Health>0 and not char:GetAttribute("RescueState")
		and p:GetAttribute("RaftSaveApplied") and part:IsDescendantOf(workspace)
		and (root.Position-part.Position).Magnitude<=distance and root
end

local function template(name)
	local folder=Storage:FindFirstChild("StarCrewModels")
	local model=folder and folder:FindFirstChild(name)
	return model and model:IsA("Model") and model:FindFirstChild("Torso") and model
end

-- Никаких скриптов, коллизий или сидений из импортированного FBX.
local function figure(name,parent,cf,anchor,tag)
	local src=template(name)
	if not src then return end
	local model=Instance.new("Model")
	model.Name=tag
	local frame=src.Torso.CFrame
	local feet=math.huge
	for _,p in src:GetDescendants() do
		if p:IsA("BasePart") and p.Name:find("Leg") then
			feet=math.min(feet,frame:PointToObjectSpace(p.Position).Y-p.Size.Y/2)
		end
	end
	if feet==math.huge then return end
	for _,p in src:GetDescendants() do
		if not p:IsA("BasePart") or p.Parent:IsA("Tool") and tag~="Watch" then continue end
		local copy=p:Clone()
		for _,c in copy:GetChildren() do
			if not c:IsA("SurfaceAppearance") and not c:IsA("Decal") and not c:IsA("SpecialMesh") then c:Destroy() end
		end
		copy.CFrame=cf*CFrame.new(0,-feet,0)*frame:ToObjectSpace(p.CFrame)
		copy.Massless,copy.CanTouch,copy.CanQuery,copy.CanCollide,copy.Anchored=true,false,false,false,not anchor
		copy.Parent=model
		if anchor then
			local w=Instance.new("WeldConstraint")
			w.Part0,w.Part1,w.Parent=anchor,copy,copy
		end
	end
	local frames=src:FindFirstChild("FaceTextures")
	if frames and model:FindFirstChild("FacePlate") then
		local textures=frames:Clone()
		textures:SetAttribute("FacePlate",true)
		textures.Parent=model
		Face.Set(model,tag=="Wounded" and "Sleeping" or "Idle")
	end
	model.Parent=parent
	return model
end

-- Стрелок у пушки: свои суставы целы, позу ставит GunnerPose, как матросу и игроку.
local function gunner(name,m,cf)
	local src=template(name)
	local turn=m:FindFirstChild("GunTurn")
	if not src or not turn then return end
	local model=src:Clone()
	model.Name="Gunner"
	for _,o in model:GetDescendants() do
		if o:IsA("BasePart") then
			o.Anchored,o.Massless,o.RootPriority=false,true,-127
			o.CanCollide,o.CanTouch,o.CanQuery=false,false,false
		elseif o:IsA("Humanoid") or o:IsA("LuaSourceContainer") or o:IsA("Tool") or o:IsA("Animation") or o.Name=="RightGrip" then
			o:Destroy()
		end
	end
	local hrp=model:FindFirstChild("HumanoidRootPart")
	if not hrp then model:Destroy() return end
	model.PrimaryPart=hrp
	model:PivotTo(cf)
	local w=Instance.new("Weld")
	w.Part0,w.Part1,w.C0=turn,hrp,turn.CFrame:ToObjectSpace(hrp.CFrame)
	w.Parent=hrp
	if model:FindFirstChild("FaceTextures") and model:FindFirstChild("FacePlate") then Face.Set(model,"Idle") end
	model.Parent=m
	return model
end

local function prompt(part,title,action,range)
	local p=Instance.new("ProximityPrompt")
	p.ObjectText,p.ActionText,p.MaxActivationDistance=title,action,range
	p.RequiresLineOfSight=false
	p.KeyboardKeyCode=Enum.KeyCode.R
	p.Parent=part
	return p
end

-- Один раненый за раз в пункте сбора. При обрыве связи он снова ждёт у арсенала.
local function hospital(service)
	local body,uid,snapshot,root,carrier,tag,deadline,bed,speed
	local function reset()
		if body then body:Destroy() end
		if tag then tag:Destroy() end
		local hum=root and root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
		if hum and hum.WalkSpeed==speed*_G.CrewRescueRules.slow then hum.WalkSpeed=speed end
		if carrier then carrier:SetAttribute("CarryingSoldier",nil) end
		body,uid,snapshot,root,carrier,tag,deadline,bed=nil,nil,nil,nil,nil,nil,nil,nil
	end
	return function(s,m,raft,owner)
		local rules=_G.CrewRescueRules
		if not rules then return end
		if body and (s~=snapshot or not s.soldiers[uid] or s.soldiers[uid].hp>0 or not body.Parent
			or not m or body.Parent~=m or not owner) then reset() end
		if not owner or not m or m.Parent~=raft then return end
		if carrier then
			if not carrier.Parent or not carrier.Character or root.Parent~=carrier.Character or not rules.available(carrier) then
				reset()
				return
			end
			local at=rules.nearBed(root.Position)
			if not at or at~=bed then deadline=nil bed=at end
			if at then
				deadline=deadline or os.clock()+rules.time
				if os.clock()>=deadline then
					service.recover(s,uid,rules.fraction)
					reset()
				end
			end
			return
		end
		if body then return end
		for key,r in s.soldiers do
			if r.hp>0 then continue end
			snapshot,uid=s,key
			local d=S.byId[r.id]
			local part=Instance.new("Part")
			part.Name,part.Size="StarRescue",Vector3.new(2,1,4)
			part.Massless,part.CanCollide,part.CanQuery,part.CanTouch=true,false,false,false
			part.Color=Color3.fromHex("4385B2")
			local base=m.Base
			part.CFrame=base.CFrame*CFrame.new(2,.8,0)
			local w=Instance.new("WeldConstraint")
			w.Part0,w.Part1,w.Parent=base,part,part
			part.Parent=m
			body=part
			if figure(d.model,part,part.CFrame*CFrame.new(0,0,2)*CFrame.Angles(-math.pi/2,0,0),part,"Wounded") then
				part.Transparency=1
			end
			local pick=prompt(part,d.name.." · без сознания","Нести к кровати",rules.pick)
			pick.Triggered:Connect(function(player)
				local hrp=near(player,part,rules.pick)
				if body~=part or snapshot~=_G.DefenseSave or carrier or not hrp or not rules.available(player) then return end
				carrier,root=player,hrp
				player:SetAttribute("CarryingSoldier",true)
				local hum=hrp.Parent:FindFirstChildOfClass("Humanoid")
				speed=hum.WalkSpeed
				hum:UnequipTools()
				hum.WalkSpeed=speed*rules.slow
				tag=Instance.new("StringValue")
				tag.Name,tag.Parent="BedCooldown",hrp.Parent
				pick.Enabled=false
				local drop=prompt(part,d.name,"Вернуть в арсенал",rules.pick)
				drop.Triggered:Connect(function(p)
					if p==carrier and body==part and near(p,part,rules.pick) then reset() end
				end)
				w.Part0=nil
				part.CFrame=hrp.CFrame*CFrame.new(0,.35,-1.7)*CFrame.Angles(0,math.pi/2,0)
				w.Part0=hrp
				if _G.NotifyPlayer then _G.NotifyPlayer(player,{type="info",title=d.name,body="Донеси до кровати и постой рядом"}) end
			end)
			break
		end
	end
end

function World.start(service)
	local med=hospital(service)
	local city={}
	local function bind(part)
		if part.Name~="StarCrewHire" or not part:IsA("BasePart") or city[part] then return end
		local d=S.byId[part:GetAttribute("SoldierId")]
		if not d or not S.hire[d.stars] then return end
		local p=prompt(part,d.name.." "..string.rep("★",d.stars),"Нанять · "..S.hire[d.stars].." мон.",9)
		p.Enabled=false
		city[part]=p
		local busy=false
		p.Triggered:Connect(function(player)
			if busy or not p.Enabled or p.Parent~=part or not near(player,part,p.MaxActivationDistance) then return end
			busy=true
			local ok=service.hire(player,d.id)
			if not ok and _G.NotifyPlayer then _G.NotifyPlayer(player,{type="warn",title="Наём",body="Нужны монеты капитана"}) end
			busy=false
		end)
	end
	workspace.DescendantAdded:Connect(bind)
	for _,part in workspace:GetDescendants() do bind(part) end
	service.world=function(s,m,raft,owner)
		for part,p in city do
			if not part:IsDescendantOf(workspace) then p:Destroy() city[part]=nil
			else p.Enabled=owner~=nil and S.price(part:GetAttribute("SoldierId"),_G.GetDayCount and _G.GetDayCount() or 1)~=nil end
		end
		med(s,m,raft,owner)
	end
	_G.StarTemplate=template
	_G.StarWatch=figure
	_G.StarFigure=function(m,d,cf) return gunner(d.model,m,cf) end
	_G.StarRaftHit=function(n) service.wound("raft",n) end
	_G.StarQuest=function(p,id) service.award(S.quests[id] and id or "quest",p) end
	service.swimmer=function(snapshot,pos)
		local buoy=Instance.new("Part")
		buoy.Name,buoy.Shape,buoy.Size="StarSurvivor",Enum.PartType.Ball,Vector3.new(2,2,2)
		buoy.Color,buoy.Anchored,buoy.CanCollide=Color3.fromHex("FF973D"),true,false
		buoy.Position=Vector3.new(pos.X+4,(workspace:GetAttribute("WaterY") or pos.Y),pos.Z)
		local rescue=prompt(buoy,"Боец в воде","Спасти",14)
		local done=false
		rescue.Triggered:Connect(function(player)
			if done or snapshot~=_G.DefenseSave or not near(player,buoy,rescue.MaxActivationDistance) then return end
			done=true
			if service.award("water") then buoy:Destroy() else done=false end
		end)
		buoy.Parent=workspace
		game:GetService("Debris"):AddItem(buoy,150)
	end
	local large=require(RS.PirateIslandDefs).ISLAND_NAME
	_G.StarCaptive=function(island)
		if island:GetAttribute("DenPreview") or island:GetAttribute("StarRescued") then return end
		local den=island:GetAttribute("DenName")
		if not den and island.Name~=large and island.Name~="SmallIsle_SCENE" then return end
		island:SetAttribute("StarRescued",true)
		service.award((island.Name==large or den and den~="Camp_Small") and "big" or "camp")
	end
end
return World
