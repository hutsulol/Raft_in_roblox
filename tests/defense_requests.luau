-- Настоящий RemoteFunction. Порядок двух клиентов, повтор старого снимка и разрыв связи.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local V,C=r.Vector3,r.CFrame
local Guns=require("../src/ReplicatedStorage/GunDefs")
local D=Guns.defense
D.enabled=true
local E=require("../src/ServerScriptService/DefenseEconomy")
local players={}
local function player()
	local char={HumanoidRootPart={Position=V.zero}}
	function char:FindFirstChild(name) return self[name] end
	function char:FindFirstChildOfClass() return {Health=100} end
	function char:GetChildren() return {} end
	local p={Character=char,Parent=players}
	function p:GetAttribute(k) return k=="RaftSaveApplied" end
	function p:FindFirstChildOfClass() end
	return p
end
local owner,guest=player(),player()
local raft={PrimaryPart={}}
function raft:GetChildren() return {} end
local boat={guns={},hp=165,stars=1}
local boats={Launch=boat}
local b={item=boat,docked=true,folder={Parent=true,GunnerSeat={}}}
local active={Launch=b}
local roster={a={name="А",level=1},b={name="Б",level=2}}
local inv={Plank=100,Iron_Ingot=25,Stone=25}
local api={IsRaftOwner=function(p) return p==owner end,OwnedBoats=boats,GetDayCount=function() return 30 end,
	DefenseCrew=function() return roster end,GetInventory=function() return inv end,
	RemoveResourceFromInventory=function(p,k,n) assert(p==owner and inv[k]>=n) inv[k]-=n return n end}
local time,remote,construct,enter=0
local deps={WeaponUpgradeConfig=require("../src/ReplicatedStorage/WeaponUpgradeConfig"),GunDefs=Guns,DefenseDefs=D,AllyBoatDefs=require("../src/ReplicatedStorage/AllyBoatDefs"),
	DefenseEconomy=E,DefenseReceipts=require("../src/ServerScriptService/DefenseReceipts"),AllyBoatRig={equip=function() end,figure=function() end},PlaceCheck={blocked=function() return false end,refuseIfBlocked=function() return false end},
	GunMount={cells=function() return {{pos=V.zero,localPos=V.zero}},C.identity end,snap=function() return C.identity end}}
local folder=setmetatable({},{__index=function(_,k) return k end})
local env={_G=api,Vector3=V,CFrame=C,workspace={GetAttribute=function() end,FindFirstChild=function() end},
	game={GetService=function(_,k) return if k=="Players" then players else folder end},script={Parent=folder},
	Instance={new=function(k) if k=="RemoteEvent" then return {FireClient=function() end} end assert(k=="RemoteFunction") remote={} return remote end},
	require=function(k) return assert(deps[k],k) end,os={clock=function() return time end}}
local function load(k)
	return luau.load(fs.readFile("src/ServerScriptService/"..k..".lua"),{environment=env,debugName=k})()
end
deps.DefenseWorkshop=load("DefenseWorkshop")
deps.DefenseWorkshop.make=function()
	return {PivotTo=function() end,FindFirstChild=function() end,Base={CFrame=C.identity,Position=V.zero,Master={},Progress={BillboardGui={Status={}}}},SetAttribute=function() end,Destroy=function() end}
end
deps.DefenseWorkshop.attach=function(m) m.Parent=raft end
deps.DefenseWorkshop.entrance=function(_,f) enter=f end
deps.DefenseWorkshop.offer=function(_,_,f)
	construct=f
	return {Parent=raft,WorldPosition=V.zero,Destroy=function(self) self.Parent=nil end}
end
local service=load("DefenseService")
local function tick() service.tick(owner,raft,boats,active,1) end
tick()
local function send(p,...)
	time+=.2
	return remote.OnServerInvoke(p,...)
end
local function current() return send(owner,"state").revision end
local function doIt(...) return send(owner,...).ok end
local rev=1
assert(not send(owner,"state"))
construct(guest)
assert(not enter and inv.Plank==100)
assert(not send(guest,"build",rev,"0,0"))
assert(not send(owner,"crew",rev,"Launch/driver","a"))
assert(not send(owner,"build",rev,0/0))
local remove=api.RemoveResourceFromInventory
api.RemoveResourceFromInventory=function(p,k,n) return remove(p,k,k=="Plank" and n-1 or n) end
api.AddResourceToInventory=function(p,k,n) inv[k]+=n end
construct(owner)
assert(not enter and not send(owner,"build",rev,"0,0") and inv.Plank==100 and inv.Iron_Ingot==25)
tick()
api.RemoveResourceFromInventory=remove
construct(owner)
assert(enter and inv.Plank==94 and not send(owner,"state"))
owner.Character.HumanoidRootPart.Position=V.xAxis*4.1
enter(owner)
assert(not send(owner,"state"))
owner.Character.HumanoidRootPart.Position=V.zero
enter(owner)
enter(guest)
assert(doIt("command",current(),"Launch","К борту") and service.order("Launch")=="К борту")
assert(not doIt("command",current(),"Launch","телепорт"))
assert(not send(owner,"build",rev,"0,0"))
assert(not send(owner,"build",current(),"0,0"))
assert(not api.DefenseReward("Phalanx",owner))
assert(doIt("crew",current(),"master","a"))
assert(not doIt("crew",current(),"Launch/gunner","forged"))
assert(doIt("crew",current(),"Launch/gunner","a"))
assert(not api.DefenseSave.crew.master and api.DefenseBusy(owner,"a") and not api.DefenseBusy(guest,"a"))
assert(not doIt("order",current(),"gun","Cannon"))
assert(not doIt("order",current(),"ammo","NoGun"))
assert(inv.Plank==94 and inv.Stone==25)
rev=current()
assert(doIt("order",rev,"ammo","Cannon"))
assert(inv.Stone==10 and inv.Plank==89 and not send(owner,"order",rev,"ammo","Cannon"))
assert(not doIt("order",current(),"ammo","Cannon") and inv.Plank==89)
assert(api.DefenseReward("Cannon",owner))
local s=api.DefenseSave
rev=current()
assert(not send(guest,"move",rev,"g1","Launch/GunMount"))
assert(doIt("move",rev,"g1","Launch/GunMount"))
assert(not send(owner,"move",rev,"g1",nil,"Launch/GunMount"))
assert(boat.guns.GunMount=="Cannon" and not doIt("move",current(),"g1",nil,"Launch/GunMount2"))
assert(doIt("auto",current(),"") and s.crew.master=="b" and s.crew["Launch/gunner"]=="a")
assert(doIt("crew",current(),"master","b"))
for _=1,25 do tick() end
assert(s.items.g1.ammo==28 and s.stock.Cannon==3)
b.docked=false
assert(not doIt("move",current(),"g1",nil,"Launch/GunMount"))
service.sink("Launch")
assert(not doIt("move",current(),"g1",nil,"Launch/GunMount"))
assert(s.items.g1.broken and s.items.g1.ammo==0)
-- Отдельный флаг плота, подмена модели тем же номером и смена места после выстрела.
local mounted
deps.GunMount.make=function()
	mounted={PrimaryPart={Position=V.zero},PivotTo=function() end,FindFirstChild=function() end,
		GetAttribute=function(self,k) return self[k] end,SetAttribute=function(self,k,v) self[k]=v end,
		Destroy=function(self) self.Parent=nil end}
	return mounted
end
deps.GunMount.attach=function(m) m.Parent=raft end
assert(api.DefenseReward("Cannon",owner))
assert(doIt("place",current(),"g2","0,0") and s.stock.Cannon==3)
D.RAFT_AMMO=true
tick()
assert(s.stock.Cannon==1 and s.items.g2.ammo==28 and not api.DefenseShot(table.clone(mounted)))
for i=1,28 do assert(api.DefenseShot(mounted)) end
assert(mounted.LowAmmo and not api.DefenseShot(mounted))
assert(doIt("move",current(),"g2",nil,"raft/g2") and not mounted.Parent and not api.DefenseShot(mounted))
-- Наём и цепочки вызываются только серверными источниками. Нельзя снимать бойца с катера на ходу.
b.docked=true
boat.hp=150
b.folder.DriverSeat={}
s.items.g1.broken=false
local balance=500
api.SpendPirate=function(p,n) assert(p==owner) balance-=n return true end
assert(not service.hire(guest,"s1_1") and not service.hire(owner,"s5_1") and balance==500)
assert(not doIt("hire",current(),"s5_1") and not doIt("quest",current(),"order_boat"))
local uid=service.hire(owner,"s3_2")
assert(uid and balance==150 and not doIt("crew",current(),"master",uid))
assert(doIt("crew",current(),"Launch/driver",uid))
assert(service.soldier("Launch/driver").bonus=="crate")
b.folder.DriverSeat.Occupant=true
assert(not service.soldier("Launch/driver"))
b.folder.DriverSeat.Occupant=nil
b.docked=false
assert(not doIt("crew",current(),"Launch/gunner",uid))
service.wound("Launch",999,true)
assert(not service.person("Launch/driver") and not service.soldier("Launch/driver"))
b.docked=true
assert(not doIt("crew",current(),"Launch/gunner",uid))
assert(not service.recover({},uid,.4) and service.recover(s,uid,.4) and not service.recover(s,uid,.4))
assert(doIt("crew",current(),"Launch/gunner",uid) and not s.crew["Launch/driver"])
assert(not service.award("order_boat",guest) and s.tasks.order_boat==0)
rev=current()
owner.Parent=nil
assert(not send(owner,"order",rev,"ammo","Cannon") and not api.DefenseReward("Cannon",owner))
owner.Parent=players
owner.Character.HumanoidRootPart.Position=V.xAxis*20
assert(not send(owner,"move",rev,"g1",nil,"Launch/GunMount"))
print("OK: RemoteFunction, капитан/гость, дальность, повтор, занятие поста, списание, выход и затопление")
