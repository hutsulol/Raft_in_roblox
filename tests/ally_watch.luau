-- Настоящие серверные обработчики. Два игрока, общий слот, покупка и возврат на рассвете.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local I,C,V=r.Instance,r.CFrame,r.Vector3
local world,rs,storage,server=I.new("Workspace"),I.new("Folder"),I.new("Folder"),I.new("Folder")
local function child(kind,name,parent)
	local obj=I.new(kind)
	obj.Name,obj.Parent=name,parent
	return obj
end
local raft=child("Model","Raft",world)
raft.PrimaryPart=child("Part","Floor",raft)
raft.PrimaryPart.CFrame,raft.PrimaryPart.Position=C.identity,V.zero
local models=r.deserializeModel(fs.readFile("src/ServerStorage/AllyBoatModels.rbxm"))[1]
models.Parent=storage
local now,day,spent=0,5,0
local tick,remote
local function player(id)
	local char=child("Model","Player"..id,world)
	local root=child("Part","HumanoidRootPart",char)
	root.CFrame,root.Position=C.identity,V.zero
	child("Humanoid","Humanoid",char).Health=100
	return {UserId=id,Character=char,GetAttribute=function(_,k) return k=="RaftSaveApplied" end}
end
local owner,guest=player(1),player(2)
local api={GetDayCount=function() return day end,IsRaftOwner=function(p) return p==owner end,
	SpendPirate=function(p,n) assert(p==owner) spent+=n return true end}
local function noop() end
r.implementMethod("Instance","WaitForChild",function(obj,key) return obj:FindFirstChild(key) or key end)
r.implementProperty("RemoteEvent","OnServerEvent",function() return {Connect=function(_,f) remote=f end} end)
r.implementProperty("ProximityPrompt","Triggered",function() return {Connect=noop} end)
r.implementProperty("BasePart","Position",function(p) return p.CFrame.Position end)
r.implementProperty("Seat","Occupant",function() return nil end)
r.implementProperty("VehicleSeat","Occupant",function() return nil end)
r.implementProperty("Humanoid","SeatPart",function() return nil end)
r.implementMethod("Workspace","GetServerTimeNow",function() return now end)
r.implementMethod("Workspace","GetPartBoundsInBox",function() return {} end)
local obstruction
r.implementMethod("Workspace","Raycast",function()
	if obstruction then return {Instance=obstruction,Position=V.zero} end
end)
r.implementMethod("Model","PivotTo",function(m,cf) m.PrimaryPart.CFrame=cf end)
local services={ReplicatedStorage=rs,ServerStorage=storage,Lighting={ClockTime=12},
	RunService={Heartbeat={Connect=function(_,f) tick=f end}},Players={GetPlayers=function() return {guest,owner} end}}
local env=table.clone(r)
env.game={GetService=function(_,k) return services[k] end}
env.script,env.workspace,env._G={Parent=server},world,api
env.os={clock=function() return now end}
env.OverlapParams,env.RaycastParams={new=function() return {} end},{new=function() return {} end}
local modules={AllyBoatDefs=require("../src/ReplicatedStorage/AllyBoatDefs"),
	GunDefs=require("../src/ReplicatedStorage/GunDefs"),WeaponUpgradeConfig=require("../src/ReplicatedStorage/WeaponUpgradeConfig"),
	GunShots={harpoon=noop},RaiderCombat={getBoat=noop}}
for k in modules do child("ModuleScript",k,rs) child("ModuleScript",k,server) end
env.require=function(obj) return assert(modules[obj.Name],obj.Name) end
for _,k in {"PatrolLogic","AllyBoatLogic","CombatBoat","AllyBoatRig","AllyBoatFire","AllyBoats.server"} do
	child("ModuleScript",k,server)
	modules[k]=luau.load(fs.readFile("src/ServerScriptService/"..k..".lua"),{environment=env,debugName=k})()
end
local function step(n)
	for _=1,n do now+=.1 tick(.1) end
	local count=0
	for _,m in world:GetChildren() do
		if m.Name=="AllyBoat" then
			assert(not m:GetAttribute("NightRaid") and not m:GetAttribute("Hostile"))
			assert(m.PrimaryPart and m.DriverSeat.Watch and m.GunnerSeat.Watch)
			count+=1
		end
	end
	return count
end
assert(step(2)==0)
remote(guest,"Купить","Chaika")
assert(spent==0)
remote(owner,"Купить","Chaika")
assert(step(20)==1 and spent==450)
remote(owner,"Купить","Chaika")
assert(spent==450)
assert(api.GiveBoat("Flagship") and step(15)==1)
day=20
assert(step(15)==2)
local function first() return api.AllyBoatPatrol.Flagship end
local b=first()
services.Lighting.ClockTime=19
assert(step(3)==2 and b.folder:GetAttribute("Lanterns"))
api.AllyBoatHit(b.folder.PrimaryPart,500)
assert(step(5)==2 and b.folder:GetAttribute("Sinking"))
assert(step(80)==1)
api.OwnedBoats=table.clone(api.OwnedBoats)
assert(step(20)==1 and spent==450)
day=21
services.Lighting.ClockTime=6
assert(step(30)==2 and spent==510 and first().item.hp==220)
api.BoatShow("all")
assert(step(14)==5)
api.BoatShow("off")
assert(step(14)==2 and spent==510)
remote(owner,"К борту")
assert(step(120)==2 and first().docked)
assert(step(120)==2)
assert(first().docked, "катер не подошёл к борту")
local count,slowed=0,0
modules.GunShots.harpoon=function() slowed+=1 end
local foe=child("Model","PiratePatrolBoat",world)
foe.PrimaryPart=child("Part","Hull",foe)
foe:SetAttribute("NightRaid",true)
foe:SetAttribute("HullHP",150)
world:SetAttribute("RaidGoal",112.5)
local enemy={folder=foe,hullHP=150,halfHull=13,heading=V.zAxis,hullOnly=true,originCF=C.new(70,0,-80)}
modules.RaiderCombat.getBoat=function(m) if m==foe then return enemy end end
function enemy:takeHullDamage(_,amount)
	assert(amount>0)
	self.hullHP-=amount
end
local shots=modules.AllyBoatFire
local e=shots.scan()[1]
local function fire(id,blocked)
	local ship={id=id,def=modules.AllyBoatDefs.byId[id],item={stars=1}}
	local m=modules.AllyBoatRig.new(ship)
	m.PrimaryPart.CFrame=C.new(70,0,0)*C.Angles(0,math.pi,0)
	m.Parent=world
	local calls={FireAllClients=function(_,key,_,_,gravity)
		count+=1
		assert((key=="Raskat")==(gravity.Y>0))
	end}
	local watch={}
	local before=count
	obstruction=blocked
	for i=1,130 do
		shots.aim(ship,e,.1,i*.1,V.zero,20,watch,21,calls)
		shots.step(.1,V.zero,20,watch,21,1,true)
	end
	obstruction=nil
	m:Destroy()
	if blocked then assert(count==before and not watch.spent)
	else assert(count>before and watch.spent>0,id) end
end
fire("Chaika",raft.PrimaryPart)
fire("Chaika",first().folder.PrimaryPart)
for _,id in modules.AllyBoatDefs.order do fire(id) end
assert(slowed>0)
print("OK: два игрока, покупка, смена флагмана, рассвет, загрузка, показ, борт, стрельба пяти моделей, укрытия")
