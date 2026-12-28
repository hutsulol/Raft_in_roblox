-- Реальный спавнер, экспорт и морпехи. Время, лучи и события задаёт стенд.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local I, V, C = r.Instance, r.Vector3, r.CFrame
local S = "src/ServerScriptService/"
local function child(kind, name, parent, frame)
	local obj = I.new(kind)
	obj.Name, obj.Parent = name, parent
	if frame then obj.CFrame, obj.Position = frame, frame.Position end
	return obj
end
local world, storage, rs = I.new("Workspace"), I.new("Folder"), I.new("Folder")
local raft = child("Model","Raft",world)
raft.PrimaryPart = child("Part","Raft_part",raft,C.identity)
local path = ... or "E:/Roblox-output/Astra-night-20261227/live/CombatBoats.rbxm"
local models = fs.isFile(path) and r.deserializeModel(fs.readFile(path))[1] or child("Folder","PirateCombatBoats")
local function fixture(level)
	local m = child("Model","PirateCombatBoat_Level"..level,models)
	m.PrimaryPart = child("Part","WaterlineRoot",m,C.identity)
	child("VehicleSeat","DriverSeat",m,C.new(0,2.55,-4))
	child("Seat","GunnerSeat",m,C.new(0,2.4,2))
	local collision = child("Folder","Collision",m)
	for i=1,63 do child("Part","Floor"..i,collision,C.new(0,1,16-i*.5)) end
	for _,group in {"TurretYaw","TurretPitch","TurretHousing","Mechanic","MechanicArm"} do
		if level==3 or not group:find("Mechanic") then
			child("MeshPart",group,m,C.identity):SetAttribute("Group",group)
		end
	end
	m:SetAttribute("Beam",10)
	m:SetAttribute("PropPivot",V.new(0,-1,-13))
	m:SetAttribute("TurretYawPivot",V.new(0,3,4.5))
	m:SetAttribute("TurretPitchPivot",V.new(0,4,4.5))
	m:SetAttribute("Muzzle",V.new(0,4,8))
	m:SetAttribute("MechanicShoulder",V.new(2,4,-10))
end
if not fs.isFile(path) then for i=1,3 do fixture(i) end end
models.Parent = storage
local marines = r.deserializeModel(fs.readFile("assets/models/MarineModels.rbxm"))[1]
marines.Parent = rs
for _,p in marines:GetDescendants() do if p:IsA("BasePart") then p.Position=p.CFrame.Position end end
local l0 = r.deserializeModel(fs.readFile("src/ServerStorage/PirateRaiderAssets.rbxmx"))[1]
l0.Parent = storage
for _,p in l0:GetDescendants() do if p:IsA("BasePart") then p.Position=p.CFrame.Position end end
local function noop() end
local now, crates, blasts, alerts, damage = 0,0,0,0,0
local signals = {}
r.implementProperty("Humanoid","HealthChanged",function(h)
	signals[h] = signals[h] or {}
	return {Connect=function(_,fn) table.insert(signals[h],fn) return {Disconnect=noop} end}
end)
local function kill(h)
	h.Health = 0
	for _, fn in signals[h] do fn(0) end
end
r.implementProperty("BasePart","Position",function(p) return p.CFrame.Position end)
r.implementMethod("Humanoid","GetState",function() return r.Enum.HumanoidStateType.Running end)
r.implementMethod("BasePart","GetVelocityAtPosition",function() return V.zero end)
r.implementMethod("Instance","WaitForChild",function(_,key) return key end)
r.implementMethod("Workspace","BulkMoveTo",function(_,ps,cs)
	for i,p in ps do p.CFrame, p.Position = cs[i], cs[i].Position end
end)
r.implementMethod("Workspace","GetServerTimeNow",function() return now end)
local player = child("Model","Target",world)
local root = child("Part","HumanoidRootPart",player,C.new(0,4,0))
root.AssemblyLinearVelocity = V.zero
child("Humanoid","Humanoid",player).Health = 100
local blocked, deck = nil, true
r.implementMethod("Workspace","Raycast",function(_,from,delta,params)
	if delta.Y < -100 then return nil end
	if params and params.FilterType==r.Enum.RaycastFilterType.Include then
		return deck and {Instance=raft.PrimaryPart} or nil
	end
	if blocked then return {Instance=blocked} end
	if params then return nil end
	return {Instance=if (from+delta).Y > 2 then root else raft.PrimaryPart}
end)
local api = {GetRaftRadius=function() return 14 end, EjectRewardCrate=function() crates+=1 end,
	DamageRaft=function(d) damage+=d end}
local services = {Workspace=world, ReplicatedStorage=rs, ServerStorage=storage,
	RunService={Heartbeat={Connect=noop}}, Debris={AddItem=noop}, Lighting={ClockTime=20},
	Players={GetPlayerByUserId=function() end,GetPlayers=function() return {{Character=player}} end}}
local env = table.clone(r)
local modules = {
	RaidRules=table.clone(require("../src/ServerScriptService/RaidRules")),
	RaiderCombat={register=noop, registerHull=function(b) b.hullOnly=true end, flood=function() return 0,0,0,1 end},
	BoatWreck={explode=function() blasts+=1 end}, DamageWithSource=function(_,amount) damage+=amount end,
	MarineCrew={pick=function(rank) return marines["Marine_"..(type(rank)=="table" and rank[1] or rank).."_1"] end,
		wire=noop, mood=noop},
	EnemyHealthBar={new=function() return {attach=noop,setVisible=noop,setHP=noop,setTracking=noop} end},
	WaterSpawn={pick=function(center,dir,dist) return center+dir*dist end},
}
for _, key in {"MuzzleFX","CombatSounds","PirateCrewClips"} do child("ModuleScript",key,rs) end
modules.MuzzleFX, modules.CombatSounds = {burst=noop}, {play=noop}
env.game, env.script = {GetService=function(_,k) return services[k] end}, {Parent=storage}
env.game.ReplicatedStorage = rs
env._G, env.workspace = api, world
env.require = function(k) return assert(modules[type(k)=="string" and k or k.Name],tostring(k)) end
env.task, env.os = {spawn=noop}, {clock=function() return now end}
env.RaycastParams = {new=function() return {} end}
env.print, env.warn = noop, function(msg)
	if msg:find("PirateCombatBoats") then alerts+=1
	elseif not msg:find("модель экипажа") then error(msg) end
end
local function run(code) return luau.load(code,{environment=env,injectGlobals=true})() end
for _,name in {"CombatBoat","MarineFire","PatrolLogic","WorkerRules","WorkerClips","WorkerMotion","WorkerDeck","WorkerBrain","WorkerRescue","BoatCivilian"} do modules[name]=run(fs.readFile(S..name..".lua")) end
modules.PirateCrewClips = run(fs.readFile("src/ReplicatedStorage/PirateCrewClips.lua"))
local Combat, Fire = modules.CombatBoat, modules.MarineFire
local boats = run(fs.readFile(S.."PiratePatrolBoat.server.lua").."\nreturn activeBoats")
local function spawn(level, carrier)
	local m, why, launch = api.SpawnRaidBoat(V.zAxis,1.35,1,noop,level,{rounds=4,damage=3,pause=2,crewHP=40},carrier)
	assert(m,why)
	return boats[#boats], launch
end
local function step(b,n)
	for _=1,n do now+=.05 assert(b:update(.05)) end
end
local function remove(b)
	b:destroy()
	assert(not b.folder.Parent)
	table.remove(boats,table.find(boats,b))
end
-- Контракт прыжков и замедления при высадке сохраняется в старом режиме.
modules.RaidRules.BOARDING = true
math.randomseed(304)
for level=1,3 do
	local b, launch = spawn(level,true)
	local t = b.turret
	assert(t and b.hullOnly and b.hullHP==({120,200,280})[level] and b.spec.speed==({38,35,32})[level])
	assert(#b.crew==(level==1 and 2 or 3) and b:aliveCrew()==#b.crew and b.posts[1].standV.Z>0)
	assert(b.posts[2].standV.Z>t.base.Z and b.posts[2].standV.Z<0)
	assert(b.folder.PrimaryPart.CFrame.ZVector:Dot(b.heading)>.999 and launch()==false)
	for _,p in b.folder:GetDescendants() do
		assert(not p:IsA("BaseScript") and not p:IsA("ProximityPrompt") and not p:IsA("Seat") and not p:IsA("VehicleSeat"))
	end
	local src = models[b.spec.boatNames[1]]
	assert(src.DriverSeat and src.GunnerSeat)
	for i,seat in {src.DriverSeat, src.GunnerSeat} do
		local y = src.PrimaryPart.CFrame:ToObjectSpace(seat.CFrame).Y
		local p = b.crew[i]
		assert(p.localFace:Dot(-V.zAxis)>.999)
		assert(p.hum.MaxHealth==40 and math.abs(b.originCF:ToObjectSpace(p.rig.torso.CFrame).Y-y-1.15)<.35)
	end
	local names = {}
	for group in t.groups do table.insert(names, group) end
	table.sort(names)
	print(src.Name,src.DriverSeat.ClassName,src.GunnerSeat.ClassName,src:GetAttribute("TurretYawPivot"),table.concat(names,","))
	assert(#t.moving==3)
	assert(not Combat.turn(t,.05,t.axle+V.xAxis*60) and math.abs(t.yaw)<=.09501)
	for _,v in {V.zAxis, V.yAxis-V.zAxis, -V.yAxis-V.zAxis} do
		assert(not Combat.turn(t,3,t.axle+v*60))
		assert(math.abs(t.yaw)<=math.rad(100)+.0001 and t.pitch<=math.rad(28)+.0001 and t.pitch>=math.rad(-8)-.0001)
	end
	assert(Combat.turn(t,3,t.axle+V.xAxis*60))
	assert((t.muzzle-t.axle).Unit:Dot(V.xAxis)>.999)
	Combat.turn(t,3,t.axle-V.zAxis*60)
	blocked = child("Part","Wall",raft,C.identity)
	local before = damage
	for _=1,400 do step(b,1) if launch() then break end end
	local jump = assert(launch())
	assert(Combat.jump(jump,1,0)==jump.from and math.abs(Combat.jump(jump,1,.75).Y-1)<.001)
	step(b,10)
	assert(b.currentSpeed<4.1 and damage==before)
	blocked:Destroy()
	blocked = nil
	if level==1 then
		local a, c, p = {}, {}, b.gunner
		for _=1,45 do
			assert(Fire.claim(a,player,now) and Fire.claim(c,player,now))
			step(b,1)
			assert(not p.aiming and damage==before)
		end
		assert(p.target==root)
		Fire.cancel(c)
		Combat.trigger(p,Fire,now,player,false,b.raid.profile)
		assert(p.aiming and not Fire.claim(c,player,now))
		Fire.cancel(a)
		p:cancelAim()
		for _=1,120 do step(b,1) if p.aiming then break end end
		assert(p.aiming and p.target==root)
		step(b,8)
		blocked = b.folder.PrimaryPart
		step(b,1)
		assert(not p.aiming and damage==before)
		blocked = nil
		step(b,27)
		assert(not p.model:GetAttribute("ShotsFired"))
	end
	step(b,600)
	assert(b.originCF.Position.Magnitude<105 and b.originCF.Position.Magnitude>b.halfHull+19)
	assert(b.gunner.model:GetAttribute("ShotsFired") and damage>before)
	assert((b.gunner.localPos-t.swivel:PointToWorldSpace(b.gunner.post.standV)).Magnitude<.01)
	if level==3 then
		local c = assert(b.civilian)
		b:hullHit(V.zero,.5,false)
		step(b,90)
		assert(b.hullHP==230 and c.state=="Cower")
		step(b,500)
		assert(math.abs(b.hullHP-266)<.01)
		kill(c.hum)
		assert(not b.civilian and b:aliveCrew()==3)
		step(b,10)
		assert(math.abs(b.hullHP-266)<.01)
	else assert(not b.civilian) end
	local old = b.gunner
	kill(old.hum)
	step(b,118)
	assert(b.gunner==old and old.dead)
	step(b,50)
	assert(b.gunner~=old and not b.gunner.changingPost and b.gunner.post.name=="Bow")
	kill(b.gunner.hum)
	step(b,150)
	assert(b.gunner.dead)
	if level==1 then assert(b.phase=="DERELICT") end
	b:hullHit(V.zero,5,false)
	b:hullHit(V.zero,5,false)
	assert(b.phase=="WRECK" and b.folder:GetAttribute("RaidOver") and not b.folder:GetAttribute("NightRaid") and not launch())
	assert(crates==level and blasts==level)
	step(b,160)
	assert(not b:update(.5))
	remove(b)
end
local trio = {}
for i=1,3 do trio[i] = spawn(i,false) end
assert(not api.SpawnRaidBoat(V.zAxis,1,1,noop,1))
for _=1,650 do
	for i,b in trio do
		step(b,1)
		for j=1,i-1 do
			local other = trio[j]
			assert((b.originCF.Position-other.originCF.Position).Magnitude>=b.halfHull+other.halfHull)
		end
	end
end
api.DismissRaidBoats()
for _,b in trio do
	assert(b.phase=="LEAVE" and b.folder:GetAttribute("RaidOver"))
	remove(b)
end
do
	local b,launch = spawn(3,false)
	local island = {center=V.new(0,0,b.originCF.Position.Z*.55),radius=40}
	api.IslandPositions = {island}
	local deployed
	for i=1,700 do
		local at = V.new(0,0,-12*i*.05)
		raft.PrimaryPart.CFrame,raft.PrimaryPart.Position = C.new(at),at
		root.CFrame,root.Position = C.new(at+4*V.yAxis),at+4*V.yAxis
		step(b,1)
		deployed = deployed or launch()
		assert((island.center-b.originCF.Position).Magnitude>b.halfHull+island.radius)
	end
	assert(deployed and (raft.PrimaryPart.Position-b.originCF.Position).Magnitude<105)
	b:hullHit(V.zero,2.2,false)
	step(b,1)
	assert(b.phase=="LEAVE" and b.retreating and not launch() and crates==3)
	remove(b)
	api.IslandPositions = nil
end
models.Parent=nil
for _=1,2 do
	local b = spawn(1,false)
	assert(b.spec.id=="RaiderL0" and b.folder:GetAttribute("CrateGiven"))
	remove(b)
end
assert(alerts==1 and crates==3 and #boats==0)
print("OK — катера, посты, огонь, механик, высадка, потопление, отход и резерв")
