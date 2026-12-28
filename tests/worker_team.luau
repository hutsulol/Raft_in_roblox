local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Rules = require("../src/ServerScriptService/WorkerRules")
local Rescue = require("../src/ServerScriptService/WorkerRescue")
local Brain = require("../src/ServerScriptService/WorkerBrain")
local V = rb.Vector3
local function player(id)
	local root, hum = {Position=V.new(6,-3,3)}, {Health=100}
	local ch = {FindFirstChild=function() return root end, FindFirstChildOfClass=function() return hum end,
		GetAttribute=function(self,k) return self[k] end}
	return {Name=tostring(id),UserId=id, Parent=true,Character=ch,root=root,hum=hum,RaftSaveApplied=true,
		GetAttribute=ch.GetAttribute,SetAttribute=function(self,k,v) self[k]=v end}
end
local p,q = player(11), player(22)
local b = {folder={Parent=true},phase="DERELICT",crew=1,aliveCrew=function(self) return self.crew end}
local c = {boat=b,hum={Health=100},model={Parent=true},rig={hrp={Position=V.zero}},loader=true}
b.civilian = c
assert(not Rescue.valid(c,p))
b.crew=0
assert(Rescue.valid(c,p))
for _, trip in {{p,"RaftSaveApplied",false},{p.Character,"RescueState","water"},{p.hum,"Health",0},{p.root,"Position",V.xAxis*21},
	{c,"fall",true},{b,"sinking",true},{b,"phase","WRECK"},{c.hum,"Health",0},{p,"Parent",false},{b,"damage",{depth=3}}} do
	local obj,k,v=table.unpack(trip)
	local old = obj[k]
	obj[k]=v
	assert(not Rescue.valid(c,p),k)
	obj[k]=old
end

local crews, api, world = {},{},{}
local players = {p,q}
local services = {Players={GetPlayers=function() return players end},HttpService={GenerateGUID=function() return "id123" end}}
local env = {LOG="test",game={GetService=function(_,k) return services[k] end},script={Parent={WorkerRules=Rules}},_G=api,workspace=world,
	require=function(m) return m end,task={spawn=function() end},print=function() end}
local function run(name,first,last,suffix)
	local s=fs.readFile("src/ServerScriptService/"..name..".lua")
	if first then
		local i=assert(s:find(first,1,true))
		s=s:sub(i,assert(s:find(last,i,true))-1)..(suffix or "")
	end
	return luau.load(s,{environment=env,injectGlobals=true})()
end
local sites = run("WorkerSites")
env.script.Parent.WorkerSites=sites
local team = run("WorkerTeam")
env.script.Parent.WorkerTeam=team
env.D={CATALOG={rose={}},SALARY_MAX=100}
env.crews,env.changed,env.unlocked=crews,{FireClient=function() end},{FireClient=function() end}
api.RaftEconomyReady=function() return true end
run("SurvivorService.server","local function cleanList","local function findSurvivor")
api.SurvivorCrewRestore(p,{list={{uid="cap",def="rose"}},daily={rose=true}})
api.SurvivorCrewRestore(q,{})
assert(api.SurvivorCrewSize(p)==1 and #crews[p].workers==0)
Rescue.begin(c,p,0)
Rescue.begin(c,q,0)
assert(Rescue.protected(c,1) and not Rescue.finish(c,p,1,api.GrantBoatWorker))
assert(Rescue.finish(c,p,1.8,api.GrantBoatWorker))
assert(not Rescue.finish(c,q,1.8,api.GrantBoatWorker) and #crews[q].workers==0)
p.Parent=false
local saved=api.SurvivorCrewExport(p)
assert(#saved.workers.list==1 and saved.daily.rose and saved.list[1].uid=="cap")
p.Parent=true
api.SurvivorCrewRestore(p,saved)
api.SurvivorCrewRestore(p,saved)
assert(#crews[p].workers==1 and crews[p].workers[1].trade=="loader")
local broken = {version=1,list={false,{uid=2},{uid="1",trade="loader",name={},site=42},{uid="1",trade="mechanic"},{uid="x",trade="admin"}}}
local clean = Rules.clean(broken)
assert(#clean==1 and clean[1].name==Rules.names[1] and not clean[1].site)
assert(#Rules.clean({version=0,list=clean})==0 and #Rules.clean(false)==0)
local list=crews[p].workers
for i=2,12 do assert(Rules.add(list,"mechanic",tostring(i),1)) end
local compensation=0
api.AddPirate=function(owner,n) assert(owner==p) compensation+=n end
services.HttpService.GenerateGUID=function() return "another" end
assert(api.GrantBoatWorker(p,"loader") and compensation==Rules.consolation and #list==12 and #crews[p].list==1)
assert(api.GrantBoatWorker(q,"mechanic"))
local function building(id,kind,owner)
	local model={Parent=world,Destroying={Once=function() end},GetAttribute=p.GetAttribute,SetAttribute=p.SetAttribute}
	sites.register(model,model,kind,owner,id,function() return 100,10 end)
	return model
end
local rig,farm,light = building("rig","rig",11),building("farm","farm",11),building("light","light")
assert(not team.assign(q,"id123","light").ok and not team.assign(q,"another","rig").ok)
assert(not team.assign(p,"id123",{}).ok and not team.assign(p,"id123","fake").ok)
assert(team.assign(p,"2","rig").ok and team.assign(p,"3","rig").ok)
assert(not team.assign(p,"4","rig").ok)
local coins,oil = sites.apply(p,rig,100,100)
assert(coins==130 and oil==130)
env.typeof = function(obj) if obj==p then return "Instance" end return typeof(obj) end
p.IsA = function(_,class) return class=="Player" end
run("PassiveIncome.server","local WorkerSites =","-- нефть —")
assert(api.PassiveIncomeAdd(p,4,10,rig))
local cash,ml=api.PassiveIncomePending(p)
assert(math.abs(cash-5.2)<.00001 and ml==13)
assert(api.PassiveIncomeAdd(p,4,10))
cash,ml=api.PassiveIncomePending(p)
assert(math.abs(cash-9.2)<.00001 and ml==23)
assert(team.assign(p,"id123","farm").ok)
assert(math.abs(sites.apply(p,farm,100,0)-110)<.001)
assert(team.assign(p,"2","farm").ok and math.abs(sites.apply(p,farm,100,0)-115)<.001)
assert(team.assign(p,"2",nil).ok and not list[2].site)
assert(team.assign(p,"id123","light").ok and team.assign(q,"another","light").ok)
assert(not team.assign(p,"3","light").ok and list[3].site=="rig")
assert(math.abs(sites.apply(p,light,100,0)+sites.apply(q,light,100,0)-215)<.001)
assert(sites.apply(p,light,0,0)==0)
saved=api.SurvivorCrewExport(p)
api.SurvivorCrewRestore(p,saved)
local state=team.state(p)
assert(#state.list==12 and #state.sites==3 and state.list[1].site=="light" and p.FreeWorkers==10)
light.Parent=nil
assert(team.state(p).list[1].site==nil and q.FreeWorkers==1 and p.FreeWorkers==11)
assert(#crews[p].workers==12)
local extra = {kind="rig",jobs={}}
for i=1,4 do table.insert(extra.jobs,{worker={trade="mechanic"}}) end
assert(Rules.bonus(extra)==30)
print("OK освобождение, личный сейв, лимит, общий маяк, доход, отзыв")

local clips=luau.load(fs.readFile("src/ServerScriptService/WorkerClips.lua"),{environment=rb})().clips
for _,loader in {true,false} do
	local brain=Brain.new(177777,loader)
	local function step(t,s)
		Brain.tick(brain,t,s or {},clips)
		return brain.state
	end
	assert(step(0)=="Work")
	assert(step(.1,{shot=.1})=="Work")
	assert(step(.52,{shot=.1})=="Notice")
	assert(step(1.5,{shot=.1,route=true})=="Flee")
	assert(step(2.2,{shot=.1})=="Cower")
	assert(step(2.8,{shot=.1})=="Peek")
	assert(step(3.3,{shot=2.9})=="Cower")
	assert(step(5,{loss=4.5})=="Grieve")
	assert(step(7,{warn=6.5})=="Warn")
	assert(step(9,{shot=8.5,hurt=8.5})=="Hurt")
	assert(step(10,{defeated=true})=="Surrender")
	assert(step(11,{defeated=true,close=true})=="Plead")
	assert(step(12,{freed=true})=="Freed")
	assert(step(13,{freed=true})=="Joy" and brain.untilT-13>=4 and brain.untilT-13<=6)
	assert(step(18,{freed=true})=="Thanks")
	assert(step(20,{freed=true})=="Farewell")
	step(22,{freed=true})
	assert(brain.finished)
end
print("OK переходы автомата")
