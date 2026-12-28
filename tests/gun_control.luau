-- Реальный серверный обработчик пульта. Нажатия, смена стрелка и автоогонь на часах теста.
local fs,luau,R=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local Guns=require("../src/ReplicatedStorage/GunDefs")
local Upgrade=require("../src/ReplicatedStorage/WeaponUpgradeConfig")
local V,CF=R.Vector3,R.CFrame
local function signal()
	return {Connect=function(self,f) self.fire=f end}
end
local now,prompt,shots,ai=0,nil,{},false
local rs={WaitForChild=function(_,key) return key end}
local run={Heartbeat=signal()}
local players={PlayerRemoving=signal()}
local remote={OnServerEvent=signal(),FireClient=function() end}
local raft={PrimaryPart={CFrame=CF.identity}}
local modules={GunDefs=Guns,WeaponUpgradeConfig=Upgrade,GunShow=function() end}
modules.GunShots={
	event={FireAllClients=function() end},
	launch=function(m,d,p,from,dir,index,mult,full)
		table.insert(shots,{id=d.model,player=p,dir=dir,index=index,mult=mult,full=full,time=now})
	end,
	closest=function(_,_,d)
		if ai then return {pos=V.new(0,1,d.freeze and -34 or -78)} end
	end,
}
local function get(self,k) return self[k] end
local function set(self,k,v) self[k]=v end
local env={
	game={GetService=function(_,k) return ({Players=players,RunService=run,ReplicatedStorage=rs})[k] end},
	workspace={Raft=raft,FindFirstChild=get,GetServerTimeNow=function() return now end},
	script={Parent={GunShots="GunShots",GunShow="GunShow"}},
	Instance={new=function(k)
		if k=="ProximityPrompt" then prompt={Triggered=signal()} return prompt end
		return {Destroy=function() end}
	end},
	require=function(k) return assert(modules[k],k) end,
	Vector3=V,CFrame=CF,Enum=R.Enum,Color3=R.Color3,os={clock=function() return now end},
}
local function load(path) return luau.load(fs.readFile("src/"..path..".lua"),{environment=env})() end
modules.GunnerActs=load("ReplicatedStorage/GunnerActs")
modules.GunMount=load("ReplicatedStorage/GunMount")
local control=load("ServerScriptService/CannonMountControl")
control.start(remote)
local function mount(id)
	local post={Position=V.new(0,0,3),WorldCFrame=CF.new(0,0,3)}
	local m={Parent=raft,GunId=id,PrimaryPart={Position=V.zero,CFrame=CF.identity,wp_Gunner=post},
		GunAxis={CannonAim={}},GunTurn={CFrame=CF.identity,GunYaw={}},Destroying=signal(),GetAttribute=get,SetAttribute=set,FindFirstChildOfClass=get}
	control.register(m)
	return m
end
local function advance(count)
	for _=1,count do now+=1/60 run.Heartbeat.fire(1/60) end
end
local char={FindFirstChild=get,FindFirstChildOfClass=get}
local hum={Parent=char,Health=100,AutoRotate=true,WalkSpeed=17,RigType=R.Enum.HumanoidRigType.R6,UnequipTools=function() end}
char.Humanoid,char.HumanoidRootPart=hum,{Parent=char,Position=V.xAxis*22}
local p={UserId=77,Parent=players,Character=char,GetAttribute=get,SetAttribute=set,WUpg_Cannon=2}
local m=mount("Cannon")
local input=remote.OnServerEvent.fire
prompt.Triggered.fire(p)
input(p,"gunAim",0,3,true)
advance(5)
assert(not m.GunBusy and #shots==0)
char.HumanoidRootPart.Position=V.zero
prompt.Triggered.fire(p)
assert(m.GunBusy and m.GunnerId==77 and hum.WalkSpeed==0)
input({},"gunAim",0,3,true)
input(p,"gunAim",0,3,100000)
input(p,"gunAim",0/0,3,true)
input(p,"gunAim",80,0,true)
input(p,"fire",9999,0,3)
advance(5)
assert(#shots==0)
for i=1,60 do input(p,"gunAim",0,3,true,99999) advance(1) end
assert(#shots==1 and shots[1].mult==1.3 and shots[1].player==p)
input(p,"gunExit")
assert(not m.GunBusy and not m.GunnerId and hum.WalkSpeed==17 and hum.AutoRotate)
prompt.Triggered.fire(p)
input(p,"gunAim",0,3,true)
advance(1)
assert(#shots==1,"пересадка сбросила перезарядку")
hum.Health=0
advance(1)
assert(not m.GunBusy and not p._CannonControl)
m.Destroying.fire()
ai=true
for _,id in Guns.order do
	local gun=mount(id)
	gun.Rolling=true
	local n=#shots
	advance(360)
	assert(#shots>=n+Guns.byId[id].count,id)
	for j=n+1,#shots do
		assert(shots[j].id==id and not shots[j].player)
		if j>n+1 and shots[j].index~=1 then
			assert(shots[j].time>shots[j-1].time)
		end
	end
	gun.Destroying.fire()
end
print("OK управление, чужой пульт, спам, смерть, смена стрелка и 11 автоматических залпов")
