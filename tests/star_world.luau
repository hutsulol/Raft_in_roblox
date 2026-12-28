-- Настоящие обработчики источников с заглушками вместо загружаемых FBX и Studio.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local S=require("../src/ReplicatedStorage/StarCrewDefs")
local C=require("../src/ServerScriptService/StarCrew")
local V,CF=r.Vector3,r.CFrame
local function signal()
	return {Connect=function(self,f) self.fire=f end}
end
local prompts={}
local function part(class)
	local v={Name=class,ClassName=class,Position=V.zero,CFrame=CF.identity,Triggered=signal(),attrs={}}
	function v:IsA(k) return k==class or class=="Part" and k=="BasePart" end
	function v:GetAttribute(k) return self.attrs[k] end
	function v:SetAttribute(k,val) self.attrs[k]=val end
	function v:Destroy() self.Parent=nil self.gone=true end
	function v:IsDescendantOf() return not self.gone end
	if class=="ProximityPrompt" then table.insert(prompts,v) end
	return v
end
local seller=part("Part")
seller.Name,seller.attrs.SoldierId="StarCrewHire","s2_1"
local world=part("Workspace")
world.DescendantAdded=signal()
function world:GetDescendants() return {seller} end
local storage={FindFirstChild=function() end}
local rs={StarCrewDefs=S,CharacterFace={},PirateIslandDefs={ISLAND_NAME="PirateIsland_SCENE"}}
local services={ReplicatedStorage=rs,ServerStorage=storage,Debris={AddItem=function() end}}
local hum={Health=100,WalkSpeed=16,UnequipTools=function() end}
local p,root,char=part("Player"),part("Part"),part("Model")
p.Character,p.Parent,p.attrs.RaftSaveApplied=char,world,true
root.Parent=char
function char:FindFirstChildOfClass() return hum end
function char:FindFirstChild() return root end
local time,day,bed=0,8,nil
local state={}
C.read(state,{})
local api={GetDayCount=function() return day end,DefenseSave=state,
	CrewRescueRules={pick=9,slow=.75,time=2.5,fraction=.4,nearBed=function() return bed end,available=function() return true end}}
local env={game={GetService=function(_,k) return services[k] end},_G=api,workspace=world,require=function(m) return m end,
	os={clock=function() return time end},Enum=r.Enum,CFrame=CF,Vector3=V,Color3=r.Color3,Instance={new=part}}
local World=luau.load(fs.readFile("src/ServerScriptService/StarCrewWorld.lua"),{environment=env})()
local paid,events=0,{}
local service={hire=function(player,id)
	assert(player==p)
	return C.hire(state,id,day,function(n) paid+=n return true end)
end,award=function(source)
	table.insert(events,source)
	return C.reward(state,source,math.random)
end,recover=C.revive}
World.start(service)
local raft={}
local arsenal={Parent=raft,Base=part("Part")}
local function tick() service.world(state,arsenal,raft,p) end
tick()
assert(#prompts==1 and not prompts[1].Enabled)
prompts[1].Triggered.fire(p)
assert(paid==0)
day=9
tick()
root.Position=V.xAxis*12
prompts[1].Triggered.fire(p)
assert(paid==0)
root.Position=V.zero
prompts[1].Triggered.fire(p)
assert(paid==S.hire[2])
local forged=part("Part")
forged.Name,forged.attrs.SoldierId="StarCrewHire","s5_1"
world.DescendantAdded.fire(forged)
assert(#prompts==1)
local island=part("Model")
island.Name=rs.PirateIslandDefs.ISLAND_NAME
api.StarCaptive(island)
api.StarCaptive(island)
assert(#events==1 and events[1]=="big")
service.swimmer(state,V.zero)
local rescue=prompts[2]
rescue.Triggered.fire(p)
rescue.Triggered.fire(p)
assert(#events==2 and events[2]=="water")
api.StarQuest(p,"order_boat")
assert(state.tasks.order_boat==1)
local uid="soldier:1"
state.soldiers[uid].hp=0
tick()
local lift=prompts[3]
lift.Triggered.fire(p)
assert(hum.WalkSpeed==12 and p.attrs.CarryingSoldier)
p.Parent=nil
tick()
assert(state.soldiers[uid].hp==0 and hum.WalkSpeed==16 and not p.attrs.CarryingSoldier)
p.Parent=world
tick()
prompts[#prompts].Triggered.fire(p)
bed={}
tick()
time=2
tick()
assert(state.soldiers[uid].hp==0)
bed=nil
tick()
time=4
bed={}
tick()
assert(state.soldiers[uid].hp==0)
time=7
tick()
assert(state.soldiers[uid].hp==50 and hum.WalkSpeed==16 and not p.attrs.CarryingSoldier)
print("OK: город, цена и расстояние, пленные, повтор спасения, квест, отключение, перенос к кровати")
