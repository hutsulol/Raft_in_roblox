-- Реальный сервер на двух игроках, включая отложенные пакеты после смены рук.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Defs = require("../src/ReplicatedStorage/ArmDefs")
local State = require("../src/ServerScriptService/ArmState")
local Cues = require("../src/ReplicatedStorage/ArmCues")
local V, C = rb.Vector3, rb.CFrame
assert(not Defs.ARMS_ENABLED and #Defs.order == 11)
local rpg = State.new(Defs.byId.RPG,1,1)
assert(rpg:command(0,"fire") and rpg:command(.18,"reload"))
assert(rpg:command(.25,"cancel") and not rpg:command(.3,"fire"))
assert(rpg.ammo == 0 and rpg.reserve == 1)
for _, id in Defs.order do
	local d = Defs.byId[id]
	local function particles(mobile)
		local fx = Cues.effect(id,mobile)
		assert(fx.duration==.05 and fx.flash>=2 and fx.flash<=3)
		return fx.smoke + fx.trail + fx.impact*fx.pellets
	end
	assert(particles(false)<=40 and particles(true)*2==particles(false))
	for _,cue in Cues.reload(d,d.size) do
		assert(cue[1]>0 and cue[1]<=d.reload)
		assert(fs.isFile("tests/data/arms/audio/"..id.."_"..cue[2]..".ogg"))
	end
	for _,k in {"fire1","fire2","fire3","fire4","click","far"} do
		assert(fs.isFile("tests/data/arms/audio/"..id.."_"..k..".ogg"))
	end
	local a = State.new(d,0,d.size+1)
	assert(a:command(0,"fire") == "click" and not a:command(.01,"fire"))
	assert(a:command(1,"reload") and not a:command(1.1,"reload"))
	assert(not a:command(1.11,"fire") and a.reload)
	assert(a:command(1.12,"cancel"))
	a:advance(100)
	assert(a.ammo == 0 and a.reserve == d.size+1)
	a:command(101,"reload")
	a:advance(101+d.reload+.001)
	assert(not a.reload and a.ammo == d.size and a.reserve == 1)
	assert(not a:command(110,"reload"))
	assert(a:command(110,"fire") == "fire" and not a:command(110+.8/d.rate,"fire"))
	assert(a:command(112,"reload"))
	a:advance(130)
	a:advance(200)
	assert(a.ammo == d.size and a.reserve == 0)
end

local function signal()
	return { Connect=function(self,f) self.fire=f end }
end
local function obj(name)
	local o = { Name=name, attrs={} }
	function o:SetAttribute(k,v) self.attrs[k]=v end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:FindFirstChild(k) return self[k] end
	function o:WaitForChild(k) return k end
	return o
end
local function tool(id,n,reserve)
	local t = obj(id)
	t.Enabled, t.attrs.ArmId = true,id
	t.Configs = obj("Configs")
	t.Configs.Ammo, t.Configs.ReserveAmmo = {Value=n},{Value=reserve}
	function t:IsA(k) return k=="Tool" end
	return t
end
local function player()
	local p,c = obj("Игрок"),obj("Персонаж")
	p.CharacterAdded, p.Character = signal(),c
	c.Parent, c.ChildAdded, c.ChildRemoved = {},signal(),signal()
	c.HumanoidRootPart, c.Torso = { CFrame=C.identity },{Size=V.new(2,2,1)}
	c.Humanoid = { Health=100, RigType=rb.Enum.HumanoidRigType.R6 }
	function c:FindFirstChildOfClass(k) return self[k] end
	function c:GetChildren() return {} end
	function p:equip(t)
		local old = c.Tool
		if old then c.Tool,old.Parent = nil,nil c.ChildRemoved.fire(old) end
		if t then c.Tool,t.Parent = t,c c.ChildAdded.fire(t) end
	end
	return p
end
local p1,p2 = player(),player()
p1.UserId,p2.UserId = 1,2
local now,shots,damage = 15,0,0
local run = {Heartbeat=signal(),IsStudio=function() return false end}
local world,remote = obj("World"),{OnServerEvent=signal()}
function world:GetServerTimeNow() return now end
local wall
function world:Raycast(origin,delta)
	if wall then return {Instance=obj("Стена"),Material=rb.Enum.Material.Wood, Position=origin+delta/2,Normal=V.yAxis} end
	if delta.Magnitude > 10 then return {Instance="Цель",Position=origin+delta/2,Normal=V.zAxis} end
end
function remote:FireAllClients(_,_,event,_,_,_,trace)
	if event=="fire" then
		shots+=1
		assert(#trace.hits==(trace.id=="Rem" and 8 or 1))
		assert(trace.hits[1].kind==(wall and "wood" or "cloth"))
	end
end
local rs = obj("RS")
local services = { Players={GetPlayers=function() return {p1,p2} end, PlayerAdded=signal(),PlayerRemoving=signal()},
	ReplicatedStorage=rs,RunService=run }
local model = {Muzzle=V.new(0,.1,-1.2),Palm=V.zero,Grip2=V.new(0,0,-.7),boxes={}}
local mods = {
	ArmCues=require("../src/ReplicatedStorage/ArmCues"),
	ArmDefs=table.clone(Defs),ArmState=State,ArmTool={model=function() return model end},
	CombatTargets={meleeRay=function() return {} end, hostile=function(part)
		if part=="Цель" then return { TakeDamage=function(_,n) damage+=n end },obj("Цель") end
	end},
}
local env = {game={GetService=function(_,k) return services[k] end},script={Parent=rs},workspace=world,
	Instance={new=function(k) assert(k=="RemoteEvent") return remote end}, Vector3=V,CFrame=C,Enum=rb.Enum,
	require=function(k) return assert(mods[k],k) end}
for _,name in {"WeaponMotion","ArmMotion","ArmR15"} do
	mods[name]=luau.load(fs.readFile("src/ReplicatedStorage/"..name..".lua"),{environment=env})()
end
local function load() luau.load(fs.readFile("src/ServerScriptService/Arms.server.lua"),{environment=env})() end
load()
assert(not remote.OnServerEvent.fire and not run.Heartbeat.fire)
mods.ArmDefs.ARMS_ENABLED=true
load()
local ak,pm,rem = tool("AK",2,4),tool("PM",5,15),tool("Rem",0,6)
p1:equip(ak)
p2:equip(pm)
local function send(p,t,cmd,...)
	remote.OnServerEvent.fire(p,t,t.attrs.ArmEpoch,cmd,...)
end
local dir = -V.zAxis
local function tick(n) now+=n run.Heartbeat.fire() end
local function check(t,n,r)
	assert(t.Configs.Ammo.Value==n and t.Configs.ReserveAmmo.Value==r,t.Name)
end
send(p2,ak,"fire",dir)
send(p1,pm,"reload")
send(p1,ak,"fire",dir,999)
send(p1,ak,"reload",999)
send(p1,ak,"grant",1000)
for _,v in { V.zero,V.zAxis,V.yAxis,V.xAxis,V.new(0/0,0,0),V.new(math.huge,0,0),-V.zAxis*2,{},123 } do send(p1,ak,"fire",v) end
check(ak,2,4)
assert(not ak.attrs.ArmReload and shots==0 and damage==0)
send(p1,ak,"fire",dir)
send(p1,ak,"fire",dir)
assert(shots==1 and damage==Defs.byId.AK.damage)
local epoch = ak.attrs.ArmEpoch
p1:equip(rem)
p1:equip(ak)
send(p1,ak,"fire",dir)
tick(.2)
remote.OnServerEvent.fire(p1,ak,epoch,"fire",dir)
check(ak,1,4)
send(p1,ak,"reload")
send(p2,pm,"reload")
tick(.7)
p1:equip(rem)
send(p1,rem,"reload")
tick(1.42)
check(rem,2,4)
check(pm,8,12)
check(ak,1,4)
send(p1,rem,"cancel")
tick(10)
check(rem,2,4)
send(p1,rem,"reload")
tick(.9)
wall=true
send(p1,rem,"fire",dir)
assert(shots==2 and damage==Defs.byId.AK.damage and not rem.attrs.ArmReload)
tick(5)
check(rem,2,3)
send(p1,rem,"reload")
tick(.9)
-- KeepToolsOnDeath клонирует значения и атрибуты до UnequipTools.
local clone = tool("Rem",rem.Configs.Ammo.Value,rem.Configs.ReserveAmmo.Value)
clone.attrs = table.clone(rem.attrs)
p1.Character.Humanoid.Health=0
send(p1,rem,"fire",dir)
tick(10)
check(rem,3,2)
p1:equip(nil)
p1.Character.Humanoid.Health=100
p1:equip(clone)
tick(10)
check(clone,3,2)
assert(not clone.attrs.ArmReload and shots==2)
-- Сосед с другим типом скелета проходит тот же обработчик, без Torso R6.
local rig,grips = require("../tools/arms/Rig15").rig("slim")
local avatar,links = p2.Character,{}
avatar.Humanoid.RigType,avatar.Torso=rb.Enum.HumanoidRigType.R15,nil
local limbs={Root="LowerTorso",Waist="UpperTorso",Neck="Head"}
for _,side in {"Right","Left"} do
	limbs[side.."Shoulder"],limbs[side.."Elbow"],limbs[side.."Wrist"]=side.."UpperArm",side.."LowerArm",side.."Hand"
end
for n,pair in rig.j do
	local limb=obj(limbs[n])
	limb.Parent,avatar[limb.Name]=avatar,limb
	table.insert(links,{Part1=limb,C0=pair[1],C1=pair[2],IsA=function(_,k) return k=="Motor6D" end})
end
for side,pos in grips do avatar[side.."Hand"][side.."GripAttachment"]={Position=pos} end
function avatar:GetDescendants() return links end
wall=false
p2:equip(pm)
send(p2,pm,"fire",dir)
check(pm,7,12)
assert(shots==3 and damage==Defs.byId.AK.damage+Defs.byId.PM.damage)
send(p2,pm,"reload")
p2:equip(nil)
tick(10)
check(pm,7,12)
print("OK 11 стволов, КД, отмена, смена рук, смерть, два игрока, подделка команд и стена")
