-- Настоящий LivingService с сигналами здоровья. Корабельная пушка даёт 100 урона.
local fs,luau,rb=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local config=require("../src/ReplicatedStorage/LivingIsland")
local function signal()
	local callbacks={}
	return {Connect=function(_,fn) table.insert(callbacks,fn) end,
		fire=function(_,value) for _,fn in callbacks do fn(value) end end}
end
local world,humans,updates,loop,events=nil,{},0,nil,0
local function new(kind)
	local obj={Name=kind,attrs={},children={},ClassName=kind,HealthChanged=signal(),changed=signal()}
	function obj:GetAttribute(k) return self.attrs[k] end
	function obj:SetAttribute(k,v) self.attrs[k]=v self.changed:fire(v) end
	function obj:GetAttributeChangedSignal() return self.changed end
	function obj:IsA(k) return k==kind or (k=="BasePart" and kind=="Part") end
	function obj:FindFirstChild(name) return self[name] end
	function obj:FindFirstChildWhichIsA(name) return self[name] end
	function obj:GetChildren() return self.children end
	function obj:GetDescendants() return self.children end
	function obj:Destroy() self.Parent=nil end
	function obj:Clone() return new(kind) end
	function obj:PivotTo(cf) self.HumanoidRootPart.Position=cf.Position end
	function obj:FireAllClients(k,old,rate)
		assert(k=="free" and old==0 and rate==config.RATE)
		events+=1
	end
	function obj:FireClient(_,k,_,frame,cast)
		assert(k=="tick" and #cast==10 and frame.time>0)
		updates+=1
	end
	if kind=="Humanoid" then table.insert(humans,obj) end
	return setmetatable(obj,{__newindex=function(self,k,v)
		if k=="Parent" and v then
			v[self.Name]=self
			table.insert(v.children,self)
		end
		rawset(self,k,v)
	end})
end
world=new("Workspace")
world.Raycast=function() end
world.GetPartBoundsInRadius=function() return {} end
local rs=new("ReplicatedStorage")
rs.LivingIsland=config
rs.PirateIslandDefs=require("../src/ReplicatedStorage/PirateIslandDefs")
local map={starts={{-19,30,-101},{2,17,-89},{-8,17,-85},{17,17,-85},{13,8,2},{5,17,-99},
	{20,8,-11},{20,8,-8},{18,8,-6},{0,8,-4},{-7,17,-97}},rows={},heights={}}
for i=1,214 do map.rows[i]=string.rep(".",201) map.heights[i]=table.create(201,800) end
local root={Position=rb.Vector3.new(0,11,45),CFrame=rb.CFrame.identity}
local health={Health=100,MaxHealth=100,TakeDamage=function() end}
local char=new("Model")
char.HumanoidRootPart=root
char.FindFirstChildOfClass=function() return health end
local party={{Character=char,UserId=1},{Character=char,UserId=2}}
local services={ReplicatedStorage=rs,Players={GetPlayers=function() return party end},CollectionService={HasTag=function() return false end},
	Lighting={ClockTime=10},HttpService={JSONDecode=function() return map end}}
local env=table.clone(rb)
env.Instance={new=new}
env.workspace=world
env.RaycastParams={new=function() return {} end}
env.script={Parent={
	WorkerClips=new("ModuleScript"),WorkerMotion=new("ModuleScript"),
	LivingPaths=require("../src/ServerScriptService/LivingPaths"),LivingShift=require("../src/ServerScriptService/LivingShift"),
	PirateIslandBrain=require("../src/ServerScriptService/PirateIslandBrain"),PirateTactics=require("../src/ServerScriptService/PirateTactics"),
	IslandGarrison=require("../src/ServerScriptService/IslandGarrison")}}
env.game={GetService=function(_,k) return services[k] end}
env.require=function(m) return m end
env._G={}
env.task={defer=function(fn) loop=coroutine.create(fn) end,wait=coroutine.yield}
local service=luau.load(fs.readFile("src/ServerScriptService/LivingService.lua"),{environment=env,injectGlobals=true})()
local function mount(free)
	local model=new("Model")
	model.Navigation=new("Folder")
	model.Navigation.children={{Name="1",Value="{}"}}
	model.Surfaces={Datum={CFrame=rb.CFrame.identity}}
	model.Cast=new("Folder")
	model.Sites={Den_Shanty={Den_Body__black={}}}
	model:SetAttribute("Cleared",free)
	service.mount(model)
	model.Parent=world
	return model
end
local function tick()
	local ok,dt=coroutine.resume(loop)
	assert(ok,tostring(dt))
	return dt
end
local island=mount(false)
assert(#humans==6 and tick()==.2 and updates==2)
root.Position=rb.Vector3.new(0,11,500)
assert(tick()==1 and updates==2)
root.Position=rb.Vector3.new(0,11,45)
health.Health=0
assert(tick()==1 and updates==2)
health.Health=100
assert(tick()==.2 and updates==4)
for i,h in humans do
	h.Health=math.max(0,h.Health-100)
	h.HealthChanged:fire(h.Health)
	h.HealthChanged:fire(h.Health)
	assert(events==(i==6 and 1 or 0))
end
assert(island:GetAttribute("Cleared") and world:GetAttribute("FangsFreed"))
assert(island:GetAttribute("QuarryIncome")==config.RATE)
assert(tick()==.2 and updates==6)
island.Parent=nil
assert(tick()==nil)
local saved=config.save(world:GetAttribute("FangsFreed"))
local restored=mount(config.restore(saved))
assert(#humans==6 and tick()==.2 and events==1)
assert(restored.Sites.Den_Shanty.Den_Body__black.TextureID=="")
local intruder=new("Model")
intruder.Parent=new("Folder")
local victim={Parent=intruder,Health=100,TakeDamage=function(self,damage) self.Health-=damage end}
intruder.HumanoidRootPart={Name="HumanoidRootPart",Parent=intruder,Position=rb.Vector3.new(-10,19,-102)}
intruder.FindFirstChildOfClass=function() return victim end
services.Players.GetPlayerFromCharacter=function() end
world.GetPartBoundsInRadius=function() return {intruder.HumanoidRootPart} end
for _=1,5 do tick() end
assert(victim.Health==100)
intruder:SetAttribute("EnemyPower",1)
for _=1,5 do tick() end
assert(victim.Health==85)
print("OK LivingService — сон, смерть, возвращение, шесть попаданий, один экран и загрузка")
