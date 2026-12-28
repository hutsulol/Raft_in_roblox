local RS=game:GetService("ReplicatedStorage")
local Combat=require(script.Parent.CombatBoat)
local Logic=require(script.Parent.AllyBoatLogic)
local Shots=require(script.Parent.GunShots)
local Guns=require(RS.GunDefs)
local Upgrade=require(RS.WeaponUpgradeConfig)
local Raider=require(RS.RaiderCombat)
local Fire={}
local up=Vector3.yAxis
local shells={}

local function active(m)
	return m.Parent==workspace and m:GetAttribute("NightRaid") and not m:GetAttribute("RaidOver")
		and ((m:GetAttribute("HullHP") or 0)>0 or m:GetAttribute("Flood")~=nil)
end

function Fire.scan()
	local enemies,nearby={},{}
	for _,m in workspace:GetChildren() do
		if m:IsA("Model") and m.PrimaryPart then
			local b=Raider.getBoat(m)
			if not b or not b.originCF or not b.halfHull then continue end
			table.insert(nearby,b)
			if active(m) and not b.warning and (b.hullOnly or b.damage) then
				local speed=math.min(b.currentSpeed or 0,40)
				table.insert(enemies,{boat=b,pos=b.originCF.Position+up*1.6,speed=speed,
					hp=b.hullHP or m:GetAttribute("RaidGoal") or 0,slow=(m:GetAttribute("GunSpeed") or 1)<1})
			end
		end
	end
	return enemies,nearby
end

local function impact(q,at,watch,day,count,part)
	local e=q.boat
	if not active(e.folder) or day~=q.day or not q.source.Parent then return end
	local budget=(workspace:GetAttribute("RaidGoal") or 0)
	local damage=Logic.damage(watch,day,budget,q.stars,Upgrade.DMG_PER_STAR,q.gun.damage)
	if damage<=0 then return end
	watch.spent+=math.clamp(e.hullHP or damage,0,damage)
	if e.hullOnly then e:takeHullDamage(at,damage,nil,true)
	else Raider.gunHit(e,part,at,damage,nil) end
	if active(e.folder) then
		if q.gun.effect=="rope" then Shots.harpoon(e.folder)
		elseif q.gun.slow or q.gun.push then Shots.boatStatus(e.folder,q.gun,q.velocity.Unit) end
	end
end

function Fire.step(dt,center,radius,watch,day,count,night)
	for i=#shells,1,-1 do
		local q=shells[i]
		if not night or not q.source.Parent or not active(q.boat.folder) then table.remove(shells,i) continue end
		q.time=math.min(q.time+dt,q.duration)
		local pos=Guns.arc(q.start,q.velocity,q.gravity,q.time)
		local hit=workspace:Raycast(q.pos,pos-q.pos,q.filter)
		if Logic.segment(q.pos,pos,center,radius) then
			table.remove(shells,i)
		elseif hit then
			if hit.Instance:IsDescendantOf(q.boat.folder) then impact(q,hit.Position,watch,day,count,hit.Instance) end
			table.remove(shells,i)
		elseif q.time>=q.duration then
			-- У экспортированных корпусов нет сплошной физической обшивки.
			local localHit=q.boat.originCF:PointToObjectSpace(pos)
			if math.abs(localHit.X)<4 and math.abs(localHit.Z)<8 and math.abs(localHit.Y)<3 then
				impact(q,pos,watch,day,count)
			end
			table.remove(shells,i)
		else q.pos=pos end
	end
end

-- Две итерации упреждения, затем точная дуга от среза ствола.
local function solve(gun,start,target)
	local delta=target-start
	local x=Vector3.new(delta.X,0,delta.Z).Magnitude
	local pitch=Guns.pitch(gun.speed,gun.gravity,x,delta.Y,gun.effect=="lob")
	if not pitch then return end
	return x/(gun.speed*math.cos(math.rad(pitch)))
end

function Fire.aim(b,e,dt,now,center,radius,watch,day,event)
	for _,t in b.turrets do
		local gun=t.gun
		local gravity=up*gun.gravity
		local frame=b.folder.PrimaryPart.CFrame*t.axis
		local start=frame:PointToWorldSpace(t.axle)
		local aa=gun.effect=="aa"
		local shell=aa and Shots.closest(start,frame.LookVector,gun,false,gun.yaw)
		if aa and not shell then continue end
		local target=if aa then shell.pos else e.pos
		local motion=if aa then shell.velocity else e.boat.heading*e.speed
		local point=target
		for _=1,2 do
			local time=solve(gun,start,point)
			if not time then break end
			point=target+motion*time
		end
		local duration=solve(gun,start,point)
		if not duration or not Guns.inRange(start,point,gun.range) then continue end
		local aim=point+gravity*(duration*duration*.5)
		local ready=Combat.turn(t,dt,frame:PointToObjectSpace(aim))
		b.folder:SetAttribute("TurretYaw"..t.suffix,t.axis*t.swivel*t.axis:Inverse())
		b.folder:SetAttribute("TurretPitch"..t.suffix,t.axis*t.barrel*t.axis:Inverse())
		if not ready then continue end
		if not aa and watch.day==day and watch.spent>=Logic.cap(workspace:GetAttribute("RaidGoal") or 0,b.item.stars,Upgrade.DMG_PER_STAR) then continue end
		local muzzle=frame:PointToWorldSpace(t.muzzle)
		duration=solve(gun,muzzle,point)
		if not duration or duration<.005 or Logic.segment(muzzle,point,center,radius) then continue end
		if not t.started or t.index>=gun.count then
			if not Guns.begin(t,gun,now,math.deg(t.yaw),math.deg(t.pitch+t.restPitch)) then continue end
		end
		local index=Guns.nextRound(t,gun,now)
		if not index then continue end
		local filter=RaycastParams.new()
		filter.FilterDescendantsInstances={b.folder}
		filter.IgnoreWater=true
		local velocity=(point-muzzle)/duration+gravity*(duration*.5)
		local prev=muzzle
		local blocked=false
		local steps=if gun.gravity>0 then 12 else 1
		for i=1,steps do
			local nextPoint=Guns.arc(muzzle,velocity,gravity,duration*i/steps)
			local hit=workspace:Raycast(prev,nextPoint-prev,filter)
			if hit and not (if aa then hit.Instance==shell.part else hit.Instance:IsDescendantOf(e.boat.folder)) then
				blocked=true
				break
			end
			prev=nextPoint
		end
		if blocked then continue end
		if aa then
			Shots.launch(b.folder,gun,nil,muzzle,velocity.Unit,index,1,true)
			continue
		end
		table.insert(shells,{source=b.folder,boat=e.boat,day=day,stars=b.item.stars,gun=gun,
			time=0,duration=duration,start=muzzle,pos=muzzle,velocity=velocity,gravity=gravity,filter=filter})
		event:FireAllClients(gun.model,muzzle,velocity,gravity,duration)
		if t.index==gun.count then b.fireUntil=0 end
	end
end
return Fire
