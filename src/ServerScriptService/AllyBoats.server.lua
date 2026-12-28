-- Один флот на общий плот. В очередь ночных врагов попадают только катера WaveDirector.
local RS=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Lighting=game:GetService("Lighting")
local Defs=require(RS:WaitForChild("AllyBoatDefs"))
local Guns=require(RS.GunDefs)
local Patrol=require(script.Parent.PatrolLogic)
local A=require(script.Parent.AllyBoatLogic)
local Rig=require(script.Parent.AllyBoatRig)
local Fire=require(script.Parent.AllyBoatFire)
local Defense=Guns.defense.enabled and require(script.Parent.DefenseService)
local Stars=Defense and require(RS.StarCrewDefs)
if Defense then require(script.Parent.StarCrewWorld).start(Defense) end
local event=Instance.new("RemoteEvent")
event.Name,event.Parent="AllyBoats",RS
local active,owned,watch={},nil,nil
_G.AllyBoatPatrol=active
local command,preview="Кругом",0
local captain,helm,raft,day
local flip=CFrame.Angles(0,math.pi,0)
local flat=Vector3.new(1,0,1)
local function sync()
	for _,id in Defs.order do
		for _,key in Defs.slots do
			event:SetAttribute(id..key,owned[id] and owned[id].guns[key] or nil)
		end
		event:SetAttribute(id,owned[id] and owned[id].stars or 0)
		event:SetAttribute(id.."HP",owned[id] and math.ceil(owned[id].hp) or nil)
	end
	event:SetAttribute("Order",command)
	event:SetAttribute("Captain",captain and captain.UserId)
end

local function selectBoat(id)
	local index=table.find(watch.order,id)
	if index then table.remove(watch.order,index) end
	table.insert(watch.order,1,id)
end

_G.GiveBoat=function(id)
	id=Defs.legacy[id] and Defs.legacy[id][1] or id
	local d=Defs.byId[id]
	if not d or not owned then return false end
	owned[id]=owned[id] or {stars=1,hp=d.hull,guns={}}
	selectBoat(id)
	preview=0
	sync()
	return true
end
_G.BoatShow=function(mode)
	preview=if mode=="all" then os.clock()+60 else 0
end

_G.AllyBoatCover=function(origin,point)
	local best,dist=nil,100
	for _,b in active do
		if b.item.hp<=0 or b.show or not b.folder.Parent then continue end
		local p=b.originCF.Position
		local gap=(p-origin).Magnitude
		local shield=b.id=="Patrol" and A.segment(origin,point,p,b.halfHull+12)
		if gap<100 and (shield or gap<dist and gap<(point-origin).Magnitude+8) then
			best,dist=b.folder.PrimaryPart,gap
			if shield then break end
		end
	end
	return best
end

_G.AllyBoatHit=function(root,damage)
	for _,b in active do
		if b.folder.PrimaryPart==root and not b.show then
			if Defense then
				local d=Defense.soldier(b.id.."/driver")
				if d and d.bonus=="dodge" and math.random()<d.value then return end
				Defense.wound(b.id,damage,damage>=b.item.hp)
			end
			A.hit(b.item,damage,day)
			if Defense and b.item.hp<=0 then Defense.sink(b.id) end
			sync()
			break
		end
	end
end

local function pay(rescue)
	if not captain or not captain:GetAttribute("RaftSaveApplied") then return false end
	if rescue then return _G.SpendPirate and _G.SpendPirate(captain,Defs.returnPrice) end
	if not _G.GetInventory or not _G.RemoveResourceFromInventory then return false end
	local inv=_G.GetInventory(captain)
	if (inv.Plank or 0)<2 or (inv.Iron_Ore or 0)<1 then return false end
	-- Обе проверки и списания синхронные, без ожидания репликации инвентаря.
	if _G.RemoveResourceFromInventory(captain,"Plank",2)~=2 then return false end
	if _G.RemoveResourceFromInventory(captain,"Iron_Ore",1)~=1 then
		_G.AddResourceToInventory(captain,"Plank",2)
		return false
	end
	if _G.SendInventory then _G.SendInventory(captain) end
	return true
end

if Defense then
	Defense.fix=function(id)
		local b=active[id]
		if not b or b.show or b.item.hp<=0 or not b.docked then return false end
		local before=b.item.hp
		A.repair(b.item,b.def,day,true,true,pay)
		return b.item.hp>before
	end
end

local last=setmetatable({},{__mode="k"})
event.OnServerEvent:Connect(function(player,action,value)
	local now=os.clock()
	if not owned or not helm or not helm.Parent or now<(last[player] or 0) then return end
	last[player]=now+.065
	local char=player.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	local root=char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health<=0 or not player:GetAttribute("RaftSaveApplied") then return end
	local driver,gunner
	for _,b in active do
		if b.item.hp<=0 or b.show or not b.folder.Parent then continue end
		if b.folder.DriverSeat.Occupant==hum then driver=b end
		if b.folder.GunnerSeat.Occupant==hum then gunner=b end
	end
	local near=(root.Position-helm.Position).Magnitude<=15
	if Defense then
		if action=="Купить" or table.find(Defs.commands,action) or table.find(Defs.slots,action) or owned~=_G.OwnedBoats then return end
		if not near and player==captain and action~="Ход" and action~="Огонь" then
			local cells=require(RS.GunMount).cells(raft)
			for _,cell in cells do
				if (cell.pos-root.Position).Magnitude<=12 then near=true break end
			end
		end
	end
	if not A.request(Defs,action,value,player==captain,near,
		driver~=nil,gunner~=nil) then return end
	if action=="Ход" then
		driver.input,driver.untilTime,driver.driver=value,now+.35,hum
	elseif action=="Огонь" then
		gunner.aim,gunner.fireUntil,gunner.gunner=value,now+1.95,hum
	elseif action=="Руль" or action=="Турель" then
		local b=active[value]
		if not b or not b.docked or b.show or b.item.hp<=0 or hum.SeatPart or not b.folder.Parent then return end
		local seat=if action=="Руль" then b.folder.DriverSeat else b.folder.GunnerSeat
		if not seat.Occupant then seat:Sit(hum) end
	elseif table.find(Defs.commands,action) then
		command=action
		sync()
	elseif table.find(Defs.slots,action) then
		local item,b=owned[value],active[value]
		if not item or item.hp<=0 or (b and (b.show or not b.docked)) then return end
		local old=item.guns[action]
		if old then
			if not _G.GiveGun then return end
			item.guns[action]=nil
			if not _G.GiveGun(old,player) then item.guns[action]=old return end
		else
			local tool=char:FindFirstChildWhichIsA("Tool")
			if not tool or not Defs.fits(Guns.byId[tool.Name]) then return end
			item.guns[action]=tool.Name
			tool:Destroy()
			if _G.SendInventory then _G.SendInventory(player) end
		end
		if _G.RefreshToolSnapshot then _G.RefreshToolSnapshot(player) end
		if b then Rig.equip(b) end
		sync()
	elseif action=="Купить" then
		if not owned[value] and _G.SpendPirate and _G.SpendPirate(player,Defs.byId[value].price) then
			_G.GiveBoat(value)
		end
	elseif action=="Улучшить" then
		local item=owned[value]
		if item and item.stars<5 and _G.SpendPirate and _G.SpendPirate(player,100*item.stars) then
			item.stars+=1
			sync()
		end
	elseif action=="Вывести" and owned[value] then
		selectBoat(value)
		preview=0
	end
end)

local function remove(b)
	for _,seat in {b.folder.DriverSeat,b.folder.GunnerSeat} do
		if seat.Occupant then seat.Occupant.Sit=false end
	end
	b.folder:Destroy()
	event:SetAttribute(b.id.."Dock",nil)
	event:SetAttribute(b.id.."Out",nil)
	active[b.id]=nil
end

local function reconcile(now,daylight)
	local showing=now<preview
	local wanted={}
	local list=if showing then Defs.order else watch.order
	for i=1,math.min(#list,showing and 5 or Defs.limit(day)) do wanted[list[i]]=i end
	for id,b in active do
		if not wanted[id] or showing~=b.show or not b.folder.Parent or b.item.hp<=0 and b.sink and now-b.sink>=6 then
			remove(b)
		end
	end
	if not showing then
		for id,item in owned do
			if item.hp==0 and not active[id] then A.repair(item,Defs.byId[id],day,daylight,false,pay) end
		end
	end
	for id,i in wanted do
		local def=Defs.byId[id]
		local item=if showing then {hp=def.hull,stars=1} else owned[id]
		if active[id] then
			active[id].index,active[id].side=i,i%2==1 and 1 or -1
			continue
		end
		if item.hp<=0 then continue end
		local b=setmetatable({id=id,item=item,def=def,show=showing,side=i%2==1 and 1 or -1,
			phase="WATCH",index=i}, {__index=Patrol.Boat})
		local m=Rig.new(b)
		b.halfHull=math.ceil(Vector3.new(m:GetAttribute("Beam")/2+1,0,m:GetAttribute("Length")/2+2).Magnitude)
		b.originCF=CFrame.new(0,-10000,0)
		active[id]=b
	end
	if not next(active) then return end
	local crew=not Defense and Rig.roster(captain)
	for _,id in list do
		local b=active[id]
		if not b then continue end
		local m=b.folder
		for _,seat in {m.DriverSeat,m.GunnerSeat} do
			if Defense and not b.show then
				local gun=seat==m.GunnerSeat
				local person=Defense.person(id..(gun and "/gunner" or "/driver"))
				Rig.post(b,seat,person,gun)
			else
				Rig.crew(seat,if not seat.Occupant and crew and #crew>0 then table.remove(crew,1) else nil)
			end
		end
		if not b.show then
			event:SetAttribute(id.."Out",true)
			event:SetAttribute(id.."Dock",b.docked and b.item.hp>0 or false)
			if now>=(b.repairAt or 0) and b.item.hp>0 and b.docked then
				A.repair(b.item,b.def,day,daylight,true,pay)
				local d=Defense and Defense.soldier(id.."/driver")
				b.repairAt=now+5/(d and d.bonus=="repair" and 1+d.value or 1)
			end
		end
	end
	sync()
end

local function place(b,pos,now,sunk)
	local y=b.water+.35+math.sin(now*1.15+b.index)*.32-sunk*22
	local p=Vector3.new(pos.X,y,pos.Z)
	b.originCF=CFrame.lookAt(p,p+b.heading)*CFrame.Angles(sunk*.45,0,math.sin(now)*.024+sunk*.72)
	local m=b.folder
	m:PivotTo(b.originCF*flip)
	m:SetAttribute("PlaceT",workspace:GetServerTimeNow())
	m:SetAttribute("HullHP",b.item.hp)
	m:SetAttribute("Smoke",A.retreat(b.item,b.def))
	if not m.Parent then m.Parent=workspace end
end

local function spawnAt(b,center,front,radius,water,now)
	for j=0,47 do
		local angle=(b.index-1)*math.pi*2/(b.show and 5 or 2)+j*math.pi/12
		local dir=CFrame.Angles(0,angle,0):VectorToWorldSpace(front)
		local gap=Defense and not b.show and #b.turrets==0 and 2 or 24
		local pos=center+dir*(radius+b.halfHull+gap+math.floor(j/24)*30)
		if A.clear(b,pos,pos) then
			local params=RaycastParams.new()
			params.FilterDescendantsInstances={raft,b.folder}
			local hit=workspace:Raycast(pos+Vector3.yAxis*(water+35),-Vector3.yAxis*100,params)
			b.water=if hit and hit.Material==Enum.Material.Water then hit.Position.Y else water
			b.heading=Vector3.new(-dir.Z,0,dir.X)
			place(b,pos,now,0)
			return true
		end
	end
	return false
end

local function obstacles(b,neighbors)
	local overlap=OverlapParams.new()
	local exclude={raft,b.folder}
	for _,other in neighbors do table.insert(exclude,other.folder) end
	overlap.FilterDescendantsInstances=exclude
	overlap.RespectCanCollide=true
	return function(a,p)
		local r=b.halfHull
		local mid=(a+p)/2+Vector3.yAxis*(b.water+2)
		local box=Vector3.new(2*r+math.abs(p.X-a.X),7,2*r+math.abs(p.Z-a.Z))
		for _,part in workspace:GetPartBoundsInBox(CFrame.new(mid),box,overlap) do
			if part.Anchored and not part:IsDescendantOf(workspace.Terrain) then return true end
		end
		return false
	end
end

local clock,refresh,scan,previous=0,0,0,os.clock()
local enemies,pirates={},{}
Run.Heartbeat:Connect(function(dt)
	clock+=dt
	if clock<1/15 then return end
	dt,clock=math.min(clock,.18),0
	local now=os.clock()
	raft=workspace:FindFirstChild("Raft")
	if not raft or not raft.PrimaryPart then return end
	day=(_G.GetDayCount and _G.GetDayCount()) or 1
	local hour=Lighting.ClockTime
	local night=hour>=18 or hour<6
	local dusk=hour>=17.5 or hour<6
	if now>=refresh or not owned or owned~=_G.OwnedBoats then
		refresh=now+1
		captain=nil
		for _,p in Players:GetPlayers() do
			if _G.IsRaftOwner and _G.IsRaftOwner(p) and p:GetAttribute("RaftSaveApplied") then captain=p break end
		end
		helm=Defs.helm(raft)
		if not owned or owned~=_G.OwnedBoats then
			for _,b in active do remove(b) end
			owned,watch=A.read(Defs,_G.OwnedBoats or {},_G.BoatWatch or {},Guns)
			_G.OwnedBoats,_G.BoatWatch=owned,watch
		end
		if Defense then
			Defense.tick(captain,raft,owned,active,math.min(now-previous,2))
			previous=now
		end
		sync()
		reconcile(now,not night)
	end
	if not next(active) then
		Fire.step(dt,Vector3.zero,0,watch,day,1,false)
		return
	end
	if now>=scan then
		scan=now+.2
		enemies,pirates=Fire.scan()
	end
	local center=(_G.GetRaftCenter and _G.GetRaftCenter() or raft.PrimaryPart.Position)*flat
	local radius=(_G.GetRaftRadius and _G.GetRaftRadius() or 15)*math.sqrt(2)
	local front=CFrame.Angles(0,raft.PrimaryPart:GetAttribute("RestYaw") or 0,0).LookVector
	local recall=captain and captain.Character and captain.Character:FindFirstChild("HumanoidRootPart")
	local count=math.max(1,math.min(#watch.order,Defs.limit(day)))
	Fire.step(dt,center,radius,watch,day,count,night)
	for _,b in active do
		local m=b.folder
		m:SetAttribute("Lanterns",dusk)
		if b.item.hp<=0 then
			if not b.sink then
				b.sink=now
				m:SetAttribute("Sinking",true)
				for _,seat in {m.DriverSeat,m.GunnerSeat} do
					if seat.Occupant then seat.Occupant.Sit=false end
					seat.BoardPrompt.Enabled=false
				end
			end
			place(b,b.originCF.Position,now,math.clamp((now-b.sink-1)/5,0,1))
			continue
		end
		local nearby=table.clone(pirates)
		for _,other in active do
			if other~=b and other.folder.Parent then table.insert(nearby,other) end
		end
		b.water=workspace:GetAttribute("WaterY") or b.water or raft.PrimaryPart.Position.Y
		b.blocked=obstacles(b,nearby)
		local islands=_G.IslandPositions or {}
		if not m.Parent then
			b.lastCtr,b.raftRad,b.islands,b.neighbours=center,radius,islands,nearby
			spawnAt(b,center,front,radius,b.water,now)
			continue
		end
		local pilot=Defense and not b.show and Defense.soldier(b.id.."/driver")
		b.accel=pilot and pilot.bonus=="accel" and pilot.value or nil
		local sight=pilot and Stars.sight(b.turrets,pilot,Defense.soldier(b.id.."/gunner"),Lighting.FogEnd)
		local enemy=night and not b.show and A.target(b.role,b.originCF.Position,center,enemies,nil,sight)
		local driver=m.DriverSeat.Occupant
		local input=driver and (if b.driver==driver and now<b.untilTime then b.input else Vector3.zero)
		local order=Defense and (Defense.order(b.id) or Defs.commands[1]) or command
		if Defense and not b.show then
			local ready=false
			for _,t in b.turrets do
				local g=b.ammo and b.ammo[t.key]
				if g and not g.broken and (g.ammo>0 or t.paid and t.index<t.gun.count and now<t.ready) then ready=true end
			end
			if not ready or not driver and not Defense.person(b.id.."/driver") then order="К борту" input=nil end
		end
		local pos=A.course(b,dt,center,front,radius,islands,nearby,dusk,enemy,order,recall and recall.Position*flat,input)
		if not pos then
			b.docked=false
			if not spawnAt(b,center,front,radius,b.water,now) then m.Parent=nil end
			continue
		end
		place(b,pos,now,0)
		b.docked=(pos-center).Magnitude<=radius+b.halfHull+6 and (order=="К борту" or A.retreat(b.item,b.def))
		local gunner=m.GunnerSeat.Occupant
		if gunner then
			enemy=enemy and gunner==b.gunner and now<b.fireUntil and A.target(b.role,pos,center,enemies,b.aim)
		end
		if Defense and not gunner and not Defense.person(b.id.."/gunner") then enemy=nil end
		if enemy and not A.retreat(b.item,b.def) and (order~="К борту" or gunner) then
			if Defense and not gunner then
				b.shooter=Defense.soldier(b.id.."/gunner")
				b.aura=Defense.aura(m.PrimaryPart.Position)
				b.automatic=true
			else b.shooter,b.aura,b.automatic=nil,nil,nil end
			Fire.aim(b,enemy,dt,now,center,radius,watch,day,event)
		end
	end
end)
