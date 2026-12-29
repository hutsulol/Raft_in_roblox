-- Два клыка. Сервер хранит только решения, здоровье и невидимые цели для штатного оружия.
local RS=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local Lighting=game:GetService("Lighting")
local Collection=game:GetService("CollectionService")
local Http=game:GetService("HttpService")
local Island=require(RS.LivingIsland)
local Paths=require(script.Parent.LivingPaths)
local Shift=require(script.Parent.LivingShift)
local Brain=require(script.Parent.PirateIslandBrain)
local Tactics=require(script.Parent.PirateTactics)
local Combat=require(RS.PirateIslandDefs).COMBAT
local Garrison=require(script.Parent.IslandGarrison)
local Service={}

local function make(class,name,parent)
	local obj=Instance.new(class)
	obj.Name,obj.Parent=name,parent
	return obj
end
local event=make("RemoteEvent","LivingUpdate",RS)
local clips=make("Folder","LivingClips",RS)
for _,name in {"WorkerClips","WorkerMotion"} do
	script.Parent[name]:Clone().Parent=clips
end

local function point(base,s,dy)
	return base*Vector3.new(s.x,s.y+dy,s.z)
end

local function pirate(folder,s,base)
	local model=Instance.new("Model")
	model.Name=({"Дозорный","Часовой","Разведчик","Стрелок","Надсмотрщик","Капитан"})[s.id]
	for _,name in {"HumanoidRootPart","Head"} do
		local p=make("Part",name,model)
		p.Anchored,p.CanCollide,p.Transparency=true,false,1
		p.Size=name=="Head" and Vector3.new(1.9,1.8,1.75) or Vector3.new(3,4,1.65)
		p.CFrame=CFrame.new(point(base,s,name=="Head" and 4.7 or 2))
	end
	model.PrimaryPart=model.HumanoidRootPart
	local hum=Instance.new("Humanoid")
	hum.RequiresNeck,hum.BreakJointsOnDeath=false,false
	hum.Parent=model
	hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
	hum.MaxHealth=s.officer and 100 or 75
	hum.Health=hum.MaxHealth
	Garrison.arm(model)
	model.Parent=folder
	return hum
end

local function defend(base,s,now)
	if not s.uniform or s.climb or now<(s.nextShot or 0) then return end
	local origin=point(base,s,4)
	if now<(s.lookAt or 0) then return end
	s.lookAt=now+.6
	local best,dist
	for _,p in workspace:GetPartBoundsInRadius(origin,65) do
		if p.Name~="HumanoidRootPart" then continue end
		local model=p.Parent
		local hum=model and model:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health<=0 or Players:GetPlayerFromCharacter(model) then continue end
		if not Collection:HasTag(model,"HostilePirate") and not model:GetAttribute("EnemyPower")
			and not (model.Parent and (model.Parent.Name=="Enemies" or model.Parent:GetAttribute("Hostile"))) then continue end
		local delta=p.Position-origin
		if dist and delta.Magnitude>=dist then continue end
		local hit=workspace:Raycast(origin,delta)
		if not hit or hit.Instance:IsDescendantOf(model) then
			best,dist=hum,delta.Magnitude
		end
	end
	if best then
		local aim=base:PointToObjectSpace(best.Parent.HumanoidRootPart.Position)
		s.yaw=math.atan2(s.x-aim.X,s.z-aim.Z)
		s.shot,s.nextShot,s.clip,s.start=now,now+1.3,"Aim",now
		best:TakeDamage(15)
	end
end

function Service.mount(model)
	if not Island.ENABLED or model:FindFirstChild("Enemies") then return end
	local chunks={}
	for _,chunk in model.Navigation:GetChildren() do chunks[tonumber(chunk.Name)]=chunk.Value end
	local map=Http:JSONDecode(table.concat(chunks))
	model.Navigation:Destroy()
	local datum=model.Surfaces.Datum
	for _,p in model.Cast:GetDescendants() do
		if p:IsA("BasePart") then p.Transparency=1 end
	end
	local function liberated()
		model:SetAttribute("QuarryIncome",Island.RATE)
		model:SetAttribute("PrisonersFreed",true)
		local cloth=model.Sites.Den_Shanty.Den_Body__black
		cloth.TextureID=""
		cloth.Color=Color3.fromRGB(31,150,247)
	end
	local free=model:GetAttribute("Cleared")==true
	local state=Shift.new(map,Paths.new(map),Brain,Tactics,Combat,free)
	local folder=make("Folder","Enemies",model)
	local roster={}
	local function claim()
		if not model.Parent or model:GetAttribute("Cleared") or not Island.cleared(roster) then return end
		model:SetAttribute("Cleared",true)
		model:SetAttribute("MapSeen",true)
		liberated()
		if not workspace:GetAttribute("FangsFreed") then
			workspace:SetAttribute("FangsFreed",true)
			event:FireAllClients("free",0,Island.RATE)
		end
		if _G.OnIslandCleared then task.defer(_G.OnIslandCleared,model) end
	end
	if free then
		workspace:SetAttribute("FangsFreed",true)
		liberated()
	else
		for i=1,6 do
			local s=state.people[i]
			local hum=pirate(folder,s,datum.CFrame)
			roster[i]=hum
			hum.HealthChanged:Connect(function(hp)
				s.hp=hp/hum.MaxHealth
				if hp<=0 then
					s.dead=true
					for _,p in hum.Parent:GetChildren() do
						if p:IsA("BasePart") then p.CanQuery,p.CanTouch=false,false end
					end
					claim()
				elseif hp<hum.MaxHealth then s.detected=true end
			end)
		end
	end

	local params=RaycastParams.new()
	params.FilterType=Enum.RaycastFilterType.Exclude
	local function tick()
		local base=datum.CFrame
		local players,ignore={}, {folder}
		for _,player in Players:GetPlayers() do
			local char=player.Character
			local root=char and char:FindFirstChild("HumanoidRootPart")
			local hum=char and char:FindFirstChildOfClass("Humanoid")
			if not root or not hum or hum.Health<=0 or char:GetAttribute("RescueState") then continue end
			local p=base:PointToObjectSpace(root.Position)
			if (p-Vector3.new(0,10,-43)).Magnitude>220 then continue end
			table.insert(ignore,char)
			local look=base:VectorToObjectSpace(root.CFrame.LookVector)
			table.insert(players,{x=p.X,y=p.Y-3,z=p.Z,id=player.UserId,player=player,hum=hum,
				lx=look.X,lz=look.Z,hp=hum.Health/math.max(1,hum.MaxHealth),aiming=char:GetAttribute("HarpoonAim")})
		end
		if #players==0 then
			if state.danger then state:standDown() end
			return false
		end
		params.FilterDescendantsInstances=ignore
		local function los(s,p)
			local from=point(base,s,4)
			return not workspace:Raycast(from,point(base,p,3)-from,params)
		end
		local noise
		for i,hum in roster do
			local npc=hum.Parent
			local s=state.people[i]
			local heard=npc:GetAttribute("HeardT")
			if heard and heard~=s.heard and os.clock()-heard<1 then
				s.heard=heard
				local p=base:PointToObjectSpace(Vector3.new(npc:GetAttribute("HeardX"),base.Y,npc:GetAttribute("HeardZ")))
				noise={x=p.X,y=s.y,z=p.Z,range=Combat.hearRadius}
			end
		end
		state:step(.2,players,Lighting.ClockTime>=18 or Lighting.ClockTime<6,los,noise)
		for i,hum in roster do
			local s=state.people[i]
			if s.dead then continue end
			local npc=hum.Parent
			npc:SetAttribute("Detected",s.detected==true)
			npc:PivotTo(base*CFrame.new(s.x,s.y+2,s.z)*CFrame.Angles(0,s.yaw,0))
			local p=s.order.fire
			if p and p.hum.Health>0 and los(s,p) then p.hum:TakeDamage(s.officer and 12 or 8) end
		end
		defend(base,state.people[8],state.time)
		local frame=state:snapshot()
		local cast={}
		for i=1,10 do cast[i],frame[i]=frame[i],nil end
		for _,p in players do event:FireClient(p.player,"tick",model,frame,cast) end
		return true
	end
	task.defer(function()
		while model.Parent do
			local active=tick()
			task.wait(active and .2 or 1)
		end
	end)
end
return Service
