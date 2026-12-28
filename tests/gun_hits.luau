-- Реальный обработчик ShipCombat с управляемыми часами и лучом.
local fs,luau,R=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local V,CF=R.Vector3,R.CFrame
local now,step,hit,added=0
local boats,events={},{}
local world={GetDescendants=function() return {} end}
world.DescendantAdded={Connect=function(_,f) added=f end}
function world:Raycast(origin,delta)
	if hit and hit.Position.Z<=origin.Z and hit.Position.Z>=origin.Z+delta.Z then
		return {Instance=hit,Position=hit.Position}
	end
end
function world:GetPartBoundsInRadius(pos,range)
	local out={}
	for m in boats do
		if (m.PrimaryPart.Position-pos).Magnitude<=range then
			table.insert(out,m.PrimaryPart)
			table.insert(out,m.PrimaryPart)
		end
	end
	return out
end
local services={
	ReplicatedStorage={WaitForChild=function(_,key) return key end},
	Players={GetPlayers=function() return {} end,GetPlayerFromCharacter=function(_,m) return m.player end},
	RunService={Heartbeat={Connect=function(_,f) step=f end}},
}
local event={FireAllClients=function(_,...) table.insert(events,{...}) end}
local env={
	game={GetService=function(_,key) return services[key] end},workspace=world,
	Instance={new=function(key) assert(key=="RemoteEvent") return event end},
	require=function(key)
		if key=="GunDefs" then return Guns end
		assert(key=="RaiderCombat")
		return {getBoat=function(m) return boats[m] end}
	end,
	os={clock=function() return now end},Enum=R.Enum,Vector3=V,CFrame=CF,
	RaycastParams={new=function() return {} end},OverlapParams={new=function() return {} end},
}
local Shots=luau.load(fs.readFile("src/ServerScriptService/GunShots.lua"),{environment=env})()
Shots.bind(function() return nil end,function() error("не корабль") end)
local function model(pos)
	local m={Parent=world,BoatType="CombatL1"}
	function m:GetAttribute(k) return self[k] end
	function m:SetAttribute(k,v) self[k]=v end
	function m:IsA(k) return k=="Model" end
	function m:IsDescendantOf(p) return p==world end
	function m:FindFirstChild() end
	function m:FindFirstChildOfClass() end
	local p={Position=pos,Parent=m,CFrame=CF.new(pos),AssemblyLinearVelocity=V.zero}
	function p:GetAttribute(k) return self[k] end
	function p:IsA(k) return k=="BasePart" end
	function p:IsDescendantOf(other) return other==m end
	function p:Destroy() self.Parent=nil end
	m.PrimaryPart=p
	return m
end
local function enemy(x,z)
	local m=model(V.new(x,3,-z))
	local b={hullOnly=true,damage=0}
	function b:hullHit(_,mult) self.damage+=mult*100 end
	boats[m]=b
	added(m)
	return m,b
end
local gun=model(V.zero)
gun.Parent=model(V.zero)
local function shoot(id,full)
	Shots.launch(gun,Guns.byId[id],nil,V.new(0,3,0),-V.zAxis,1,1,full)
end
local function advance(n)
	for _=1,n do now+=.04 step(.04) end
end
local a,ba=enemy(0,18)
hit=a.PrimaryPart
shoot("MagmaCannon")
advance(15)
assert(ba.damage==100)
advance(90)
assert(ba.damage==136)
shoot("Ballista")
advance(6)
assert(ba.damage==266 and a.GunSpeed==.5)
advance(60)
assert(not a.GunSpeed)
shoot("IceCannon",true)
advance(2)
assert(a.GunSpeed==0 and ba.damage==306)
advance(15)
assert(a.GunSpeed==.6)
advance(35)
assert(not a.GunSpeed)
hit=nil
local _,bb=enemy(8,19)
local _,bc=enemy(14,32)
local _,bd=enemy(22,42)
advance(5)
shoot("StormBeacon")
assert(ba.damage==376 and bb.damage==70 and bc.damage==70 and bd.damage==0)
hit=a.PrimaryPart
shoot("Big_Magma_Cannon")
advance(9)
assert(ba.damage==576 and bb.damage==270 and bc.damage==70)
advance(90)
assert(ba.damage==648)
-- В демонстрации нельзя повредить живой катер. На большой дальности луч обрезается.
gun.NoSave=true
shoot("Cannon")
advance(15)
assert(ba.damage==648)
gun.NoSave=nil
local far,bf=enemy(0,216)
hit=far.PrimaryPart
shoot("Pulemet_lvl_1")
advance(25)
assert(bf.damage==0)
a.player=true
hit=a.PrimaryPart
shoot("Cannon")
advance(15)
assert(ba.damage==648)
hit=nil
local shell=model(V.new(0,4,-35)).PrimaryPart
Shots.shells[shell]=true
shoot("Deffender")
advance(10)
assert(not shell.Parent and #events>10)
print("OK серверные попадания, ПВО, ожог, лёд, цепь, граница дальности, игрок и изоляция съёмки")
