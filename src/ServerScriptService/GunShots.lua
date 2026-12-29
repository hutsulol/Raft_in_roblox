-- Расширение ShipCombat. Один проход по траекториям, без физических пуль, Touch и Explosion.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Guns = require(RS:WaitForChild("GunDefs"))
local Raider = require(RS:WaitForChild("RaiderCombat"))
local Shots = {shells={}}
local event = Instance.new("RemoteEvent")
event.Name, event.Parent = "GunFX", RS
Shots.event = event
local shipOf, hitShip
local active, burns, status = {}, {}, {}
local models, cache, refresh = {}, {}, 0
local serial = 0
local reserved = setmetatable({}, {__mode="k"})

local function hostile(m)
	if m:GetAttribute("Dead") or m:GetAttribute("RaidOver") or m:GetAttribute("Prisoner")
		or m:GetAttribute("Freed") or Players:GetPlayerFromCharacter(m) then return false end
	if m:GetAttribute("GunTarget") or Raider.getBoat(m) then return true end
	if m:GetAttribute("Flees") then return false end
	if shipOf and shipOf(m)==m then return true end
	local hum=m:FindFirstChildOfClass("Humanoid")
	return hum and hum.Health>0 and (m:GetAttribute("Hostile") or m:GetAttribute("IslandPost")
		or m:GetAttribute("BoarderHP") or m:GetAttribute("Boarding") or m.Name:match("^Pirate_")
		or m.Name=="Swimming_Hero" or m.Name=="drowning_Pirate")
end

local function target(part)
	local node=part
	while node and node~=workspace do
		if node:IsA("Model") and hostile(node) then
			return {key=node,part=part,pos=part.Position}
		end
		node=node.Parent
	end
end

local function track(p)
	local m
	if p:IsA("Humanoid") then m=p.Parent
	elseif p:IsA("Model") and (p:GetAttribute("BoatType") or p:GetAttribute("GunTarget") or shipOf(p)==p) then m=p end
	if m and m:IsA("Model") then models[m]=true end
end

local previous=setmetatable({},{__mode="k"})
local function targets(show)
	local now=os.clock()
	if now>=refresh then
		refresh=now+.12
		table.clear(cache)
		for m in models do
			if not m:IsDescendantOf(workspace) then models[m]=nil continue end
			if not hostile(m) then continue end
			local p=m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart",true)
			if not p then continue end
			local b=Raider.getBoat(m)
			local pos=if b and b.originCF then b.originCF.Position+Vector3.yAxis*1.6 else p.Position
			local prev=previous[m]
			local velocity=Vector3.zero
			if prev then
				local speed=(pos-prev.pos)/(now-prev.at)
				if speed.Magnitude<65 then velocity=prev.velocity:Lerp(speed,.65) end
			end
			previous[m]={pos=pos,at=now,velocity=velocity}
			table.insert(cache,{key=m,part=p,pos=pos,velocity=velocity})
		end
	end
	local list={}
	for _,t in cache do
		if t.key.Parent and t.part.Parent and (t.key:GetAttribute("GunTarget")==true)==show then table.insert(list,t) end
	end
	return list
end

local function inCone(from,dir,pos,range,cosine)
	local v=pos-from
	return v.Magnitude>.01 and v.Magnitude<=range and v.Unit:Dot(dir)>=cosine
end

function Shots.closest(from, dir, d, show, cone)
	local best,score=nil,-math.huge
	local function consider(t)
		local v=t.pos-from
		if not inCone(from,dir,t.pos,d.range,math.cos(math.rad(cone))) then return end
		local value=v.Unit:Dot(dir)-.14*v.Magnitude/d.range
		if value>score then best,score=t,value end
	end
	if d.effect=="aa" or d.intercept then
		for p in Shots.shells do
			if p.Parent and (p:GetAttribute("ShowShell")==true)==show and (reserved[p] or 0)<=os.clock() then
				consider({key=p,part=p,pos=p.Position,velocity=p.AssemblyLinearVelocity})
			end
		end
	end
	if d.effect~="aa" and not best then
		for _,t in targets(show) do consider(t) end
	end
	return best
end

local function impactStatus(t,d,full,dir)
	if not (d.slow or d.push) then return end
	local m,now=t.key,os.clock()
	local s=status[m] or {}
	status[m]=s
	if d.slow then Guns.slow(s,d,now,full) end
	if d.push and not m:FindFirstChildOfClass("Humanoid") then
		s.push=now+.32
		m:SetAttribute("GunPush",dir*Vector3.new(1,0,1)*d.push)
	end
end

function Shots.boatStatus(model,d,dir)
	impactStatus({key=model},d,true,dir)
end

function Shots.harpoon(model)
	impactStatus({key=model}, Guns.byId.Ballista, true)
end

local function updateStatus(now)
	for m,s in status do
		if not m.Parent then status[m]=nil continue end
		local k=Guns.factor(s,now)
		if k~=s.last then
			m:SetAttribute("GunSpeed",k)
			local hum=m:FindFirstChildOfClass("Humanoid")
			if hum then
				s.speed=s.speed or hum.WalkSpeed
				hum.WalkSpeed=s.speed*k
			end
			s.last=k
		end
		if s.push and now>=s.push then m:SetAttribute("GunPush",nil) s.push=nil end
		if k==1 and not s.push then status[m]=nil m:SetAttribute("GunSpeed",nil) end
	end
end

function Shots.isBoat(model)
	return Raider.getBoat(model)~=nil
end

local function damage(t,amount,q)
	if q.d.miss then return false end
	local m,p=t.key,q.player
	if not m.Parent or not hostile(m) or (m:GetAttribute("GunTarget")==true)~=q.show then return false end
	if q.show then
		m:SetAttribute("Hits",(m:GetAttribute("Hits") or 0)+1)
		return true
	end
	local boat=Raider.getBoat(m)
	if boat then
		if boat.hullOnly then boat:hullHit(t.pos,amount/100,false,p)
		else Raider.gunHit(boat,t.part,t.pos,amount,p) end
	elseif shipOf and shipOf(m)==m then
		hitShip(m,t.pos,p,amount/100)
	else
		local hum=m:FindFirstChildOfClass("Humanoid")
		if not hum then return false end
		m:SetAttribute("LastHitBy",p and p.UserId or nil)
		hum:TakeDamage(amount)
	end
	return true
end

local function around(pos,radius,q,fn)
	local seen={}
	for _,part in workspace:GetPartBoundsInRadius(pos,radius,q.overlap) do
		local t=target(part)
		if not t or seen[t.key] or (t.key:GetAttribute("GunTarget")==true)~=q.show then continue end
		seen[t.key]=true
		fn(t)
	end
end

local function hit(q,t,pos,water)
	local d=q.d
	local did=false
	local function apply(v)
		local amount=d.receiptOnly and Guns.power(d,_G.GetDayCount and _G.GetDayCount() or 1) or d.damage
		if not damage(v,amount*q.mult,q) then return end
		did=true
		impactStatus(v,d,q.full,q.dir)
	end
	if t then t.pos=pos apply(t) end
	if d.radius then
		around(pos,d.radius,q,function(v) if not t or t.key~=v.key then apply(v) end end)
	end
	if not d.miss and d.burn and #burns<48 then
		local ride=t and t.part
		table.insert(burns,{next=os.clock()+1,left=d.ticks,q=q,at=pos,ride=ride,
			offset=ride and ride.CFrame:PointToObjectSpace(pos),target=t})
	end
	event:FireAllClients("hit",q.id,q.model,d.model,pos,t and t.part,water,did,q.index)
end

local function updateBurns(now)
	for i=#burns,1,-1 do
		local b=burns[i]
		if not Guns.burnTick(b,now) then continue end
		local q,t=b.q,b.target
		if b.ride and b.ride.Parent then b.at=b.ride.CFrame:PointToWorldSpace(b.offset) end
		local function tickTarget(v) damage(v,q.d.burn*q.mult,q) end
		if t then t.pos=b.at tickTarget(t) end
		if q.d.pool then
			around(b.at,q.d.pool,q,function(v) if not t or t.key~=v.key then tickTarget(v) end end)
		end
		if b.left==0 then table.remove(burns,i) end
	end
end

local function visible(q,from,t,prior)
	local params=q.params
	if prior then
		local list=table.clone(params.FilterDescendantsInstances)
		table.insert(list,prior)
		params=RaycastParams.new()
		params.FilterDescendantsInstances=list
	end
	local res=workspace:Raycast(from,t.pos-from,params)
	return not res or res.Instance:IsDescendantOf(t.key)
end

local function instant(q)
	local d,from=q.d,q.pos
	local list={}
	for _,t in targets(q.show) do
		if (t.pos-from).Magnitude<=d.range then table.insert(list,t) end
	end
	if d.effect=="ice" then
		for _,t in list do
			if inCone(from,q.dir,t.pos,d.range,math.cos(math.rad(d.spread))) and visible(q,from,t) then
				if damage(t,d.damage*q.mult,q) then
					impactStatus(t,d,q.full,q.dir)
					event:FireAllClients("hit",q.id,q.model,d.model,t.pos,t.part,false,true,1)
				end
			end
		end
	else
		local first=Shots.closest(from,q.dir,d,q.show,12)
		local points,prior={from},nil
		if first then
			for _,t in Guns.chain(first,list,d.jumps,d.jumpRange) do
				if not visible(q,points[#points],t,prior) or not damage(t,d.damage*q.mult,q) then break end
				prior=t.key
				table.insert(points,t.pos)
			end
		end
		event:FireAllClients("chain",q.id,q.model,d.model,points,from+q.dir*d.range)
	end
end

function Shots.launch(model,d,player,from,dir,index,mult,full)
	if #active>=128 or not shipOf then return end
	local show=model:GetAttribute("NoSave")==true
	if d.intercept and index<=d.intercept then
		local aa=table.clone(d)
		aa.effect,aa.turn,aa.spread="aa",8,0
		if Shots.closest(from,dir,aa,show,48) then d=aa end
	end
	if d.turn then
		local prefix=d.effect=="aa" and "Wooden_Snaryad_" or "Rocket_"
		local ammo=model:FindFirstChild(prefix..index,true)
		if ammo and ammo:IsA("BasePart") then from=ammo.Position end
	end
	local seek=d.turn and Shots.closest(from,dir,d,show,d.effect=="aa" and 48 or 24)
	if seek and d.effect=="aa" then reserved[seek.part]=os.clock()+.55 end
	local spread=if d.turn then (index-(d.count+1)/2)*d.spread else (math.random()*2-1)*d.spread
	local boatAA=Guns.defense and Guns.defense.enabled and d.effect=="aa" and model:GetAttribute("Friendly")
	if d.effect~="ice" and not boatAA then
		dir=(CFrame.lookAt(from,from+dir)*CFrame.Angles(math.rad(d.effect=="fan" and 7 or 0),math.rad(spread),0)).LookVector
	end
	-- Для корабельного ПВО источником служит сам катер. Его родитель — весь Workspace.
	local platform=if d.effect=="aa" and model:GetAttribute("Friendly") then model else model.Parent
	local ignore={platform}
	for _,p in Players:GetPlayers() do if p.Character then table.insert(ignore,p.Character) end end
	local params,overlap=RaycastParams.new(),OverlapParams.new()
	params.FilterDescendantsInstances,overlap.FilterDescendantsInstances=ignore,ignore
	overlap.MaxParts=192
	serial+=1
	local q={id=serial,d=d,model=model,player=player,from=from,pos=from,dir=dir,age=0,show=show,
		boatAA=boatAA,target=seek and seek.part,params=params,overlap=overlap,mult=mult,full=full,index=index,
		level=model:GetAttribute("GunLevel") or 0,water=platform.PrimaryPart.Position.Y}
	event:FireAllClients("shot",q.id,model,d.model,from,dir,index,q.target)
	if d.effect=="ice" or d.effect=="chain" then instant(q) else table.insert(active,q) end
end

local function step(q,dt)
	if q.show and not q.model.Parent then event:FireAllClients("end",q.id) return true end
	local d,p=q.d,q.target
	local old=q.pos
	q.age+=dt
	if d.turn then
		if p and p.Parent and (not q.boatAA or (old-q.from).Magnitude>=9) then
			q.dir=Guns.seek(q.dir,p.Position-old,d.turn*dt)
		end
		q.pos+=q.dir*d.speed*dt
	else
		q.pos=Guns.arc(q.from,q.dir*d.speed,Vector3.yAxis*d.gravity,q.age)
	end
	local delta=q.pos-old
	local out=not Guns.inRange(q.from,q.pos,d.range) or q.age>6
	if out then
		local a,b=0,1
		for _=1,8 do
			local k=(a+b)*.5
			if not Guns.inRange(q.from,old+delta*k,d.range) then b=k else a=k end
		end
		delta*=a
	end
	local res=delta.Magnitude>.0001 and workspace:Raycast(old,delta,q.params)
	if d.effect=="aa" then
		if p and p.Parent and Shots.shells[p] then
			local f=math.clamp((p.Position-old):Dot(delta)/math.max(.0001,delta:Dot(delta)),0,1)
			if (p.Position-old-delta*f).Magnitude<=d.fuse*(1+.1*q.level)
				and (p.Position-q.from).Magnitude<=d.range and (not res or res.Instance==p) then
				event:FireAllClients("hit",q.id,q.model,d.model,p.Position,nil,false,true,q.index)
				p:Destroy()
				return true
			end
		end
		if res or out or q.pos.Y<=q.water then
			event:FireAllClients("hit",q.id,q.model,d.model,old+delta,nil,false,false,q.index)
			return true
		end
		return false
	end
	if res then
		hit(q,target(res.Instance),res.Position,res.Material==Enum.Material.Water)
		return true
	end
	if old.Y+delta.Y<=q.water and delta.Y<0 then
		hit(q,nil,old+delta*math.clamp((q.water-old.Y)/delta.Y,0,1),true)
		return true
	end
	if out then event:FireAllClients("end",q.id) return true end
end

function Shots.bind(resolve,apply)
	shipOf,hitShip=resolve,apply
	workspace.DescendantAdded:Connect(track)
	for _,p in workspace:GetDescendants() do track(p) end
	local elapsed=0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		elapsed+=dt
		if elapsed<1/35 then return end
		for i=#active,1,-1 do if step(active[i],elapsed) then table.remove(active,i) end end
		elapsed=0
		updateStatus(os.clock())
		updateBurns(os.clock())
	end)
end

return Shots
