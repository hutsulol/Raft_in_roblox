-- Используем те же часы, луч и метки, что и у старого флота.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local source=fs.readFile("tests/ally_watch.luau")
local setup=source:sub(1,assert(source:find("for _,k in {",source:find("env.require",1,true),true))-1)
local world,env,modules,rs,server,storage,child,obstruct=luau.load(setup..
	"return world,env,modules,rs,server,storage,child,function(v) obstruction=v end",
	{environment={require=function(k)
		if k=="../src/ReplicatedStorage/GunDefs" then return require("../src/ReplicatedStorage/GunDefs") end
		if k=="../src/ReplicatedStorage/WeaponUpgradeConfig" then return require("../src/ReplicatedStorage/WeaponUpgradeConfig") end
		if k=="../src/ReplicatedStorage/AllyBoatDefs" then return require("../src/ReplicatedStorage/AllyBoatDefs") end
		return require(k)
	end}})()
local V,C=r.Vector3,r.CFrame
local D=modules.GunDefs.defense
D.enabled=true
modules.GunDefs=luau.load(fs.readFile("src/ReplicatedStorage/GunDefs.lua"),{environment={require=function() return D end}})()
local E=require("../src/ServerScriptService/DefenseEconomy")
modules.DefenseEconomy=E
child("ModuleScript","DefenseEconomy",server)
r.deserializeModel(fs.readFile("src/ServerStorage/DefenseBoatModels.rbxm"))[1].Parent=storage
for _,k in {"CombatBoat","AllyBoatLogic","AllyBoatRig","AllyBoatFire"} do
	child("ModuleScript",k,server)
	modules[k]=luau.load(fs.readFile("src/ServerScriptService/"..k..".lua"),{environment=env,debugName=k})()
end
local seen=0
local function shot() seen+=1 end
local shots=modules.AllyBoatFire
modules.GunShots.launch=shot
local target
modules.GunShots.closest=function() return {pos=target,velocity=V.zero} end
local foe=child("Model","Enemy",world)
local e={boat={folder=foe,heading=V.zero},speed=0}
local function fire(hull,id,i,yaw,blocked)
	local slot=modules.AllyBoatDefs.slots[i]
	local def=modules.GunDefs.byId[id]
	local g={id=id,level=0,ammo=1}
	local ship={id=hull,def=modules.AllyBoatDefs.byId[hull],item={stars=1,guns={[slot]=id}},ammo={[slot]=g}}
	local m=modules.AllyBoatRig.new(ship)
	m.PrimaryPart.CFrame=C.identity
	m.Parent=world
	local mark=m.PrimaryPart[slot].CFrame
	local pivot=m:GetAttribute(i==1 and "TurretYawPivot" or "TurretYawPivot2")
	assert(math.abs(pivot.Y-(D.pedestal(id) and mark.Y or 1.48))<.001)
	assert(m.Collision["Socket"..i].CanCollide==D.pedestal(id))
	target=mark.Position*V.new(1,0,1)+V.yAxis*2+(mark*C.Angles(0,math.rad(yaw),0)).LookVector*39
	e.pos=target
	local before=seen
	obstruct(blocked and world.Raft.PrimaryPart or nil)
	for j=1,130 do shots.aim(ship,e,.1,j*.1,V.xAxis*400,24,{},6,{FireAllClients=shot}) end
	local expected=blocked and 0 or def.count
	assert(seen-before==expected,hull.." "..id.." "..yaw.." fired "..(seen-before).."/"..expected)
	assert(g.ammo==(blocked and 1 or 0))
	m:Destroy()
end
for hull,b in modules.AllyBoatDefs.byId do
	for _,id in D.order do
		for _,yaw in {-75,0,75} do fire(hull,id,1,yaw,false) end
		if b.mounts==2 then fire(hull,id,2,-52,false) end
	end
end
for _,id in D.paid do
	if id=="Battleship" then continue end
	for hull in modules.AllyBoatDefs.byId do
		for _,yaw in {-75,0,75} do fire(hull,id,1,yaw,false) end
	end
	fire("Patrol",id,2,-52,false)
end
fire("Launch","Cannon",1,0,true)
print("OK: три угла носа × 70, 14 кормовых, стволы, заряды, перехват, свободный и перекрытый луч")
