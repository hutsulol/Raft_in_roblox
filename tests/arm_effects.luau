-- Исполняем клиентские обработчики, включая отложенные всплески и возврат гильзы в пул.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, C = rb.Vector3,rb.CFrame
local defs = require("../src/ReplicatedStorage/ArmDefs")
local cues = require("../src/ReplicatedStorage/ArmCues")
local ids = require("../src/ReplicatedStorage/ArmSoundIds")
local mods = { ArmDefs=defs,ArmCues=cues,ArmModel={},ArmMotion={},ArmPad={},ArmSoundIds=ids,
	WatchSounds=require("../src/ReplicatedStorage/WatchSounds") }
local function signal()
	return {Connect=function(self,f) self.fire=f return {Disconnect=function() end} end}
end
local world = {CurrentCamera={CFrame=C.identity},Gravity=196.2}
local deck = {Parent=world,CFrame=C.Angles(0,0,1.57)}
function world:Raycast()
	return {Instance=deck,Position=V.zero,Normal=V.yAxis,Material=rb.Enum.Material.WoodPlanks}
end
local run = {Heartbeat=signal(),BindToRenderStep=function() end}
local remote = {OnClientEvent=signal()}
local rs = {WaitForChild=function(_,key) return key=="ArmCommand" and remote or key end}
local input = {}
local services = {ReplicatedStorage=rs,RunService=run,UserInputService=input,Players={LocalPlayer={GetMouse=function() end}}}
local queue, models, count, played = {},{},0,{}
local function drain()
	while #queue>0 do table.remove(queue,1)() end
end
local function new(kind)
	local part={}
	if kind=="Model" then
		function part:GetPivot() return self.PrimaryPart.CFrame end
		function part:GetExtentsSize() return self.PrimaryPart.Size end
		function part:PivotTo(cf) self.PrimaryPart.CFrame=cf end
		table.insert(models,part)
	elseif kind=="Sound" then
		function part:Play() table.insert(played,self.SoundId) end
		function part:Stop() end
	elseif kind=="ParticleEmitter" then
		function part:Emit(n) count+=n end
		function part:Clear() end
	end
	return part
end
local env = table.clone(rb)
env.RaycastParams = {new=function() return {} end}
env.workspace,env.script,env.Instance = world,{Parent=rs},{new=new}
env.game = {GetService=function(_,key) return services[key] end}
env.task = {delay=function(_,fn,...)
	local args=table.pack(...)
	table.insert(queue,function() fn(table.unpack(args,1,args.n)) end)
end}
env.require = function(key) return assert(mods[key],key) end
local function load(name)
	return luau.load(fs.readFile("src/StarterPlayerScripts/"..name..".lua"),{environment=env,injectGlobals=true})()
end
for _,mobile in {false,true} do
	input.TouchEnabled=mobile
	local fx = load("ArmFX")
	mods.ArmFX=fx
	for _,id in defs.order do
		local data = cues.effect(id,mobile)
		local hits = {}
		for i=1,data.pellets do
			table.insert(hits,{pos=V.new(1,1,-12),normal=V.yAxis,kind="water"})
		end
		count=0
		fx.fire({id=id,hits=hits},C.identity,true)
		drain()
		assert(count==data.smoke+data.trail+data.impact*data.pellets and count<=(mobile and 20 or 40),id)
	end
	ids.PM.far = 321
	fx.sound("PM","fire",V.new(0,0,-115))
	assert(played[#played]=="rbxassetid://321")
	local n=#played
	fx.sound("PM","fire",V.new(0,0,-500))
	assert(#played==n)
	drain()
end
mods.ArmR15=require("../tools/arms/Rig15").motion
local View=load("ArmView")
local self={char={},root={AssemblyLinearVelocity=V.zero},d=defs.byId.PM}
local from=C.new(2,4,0)
View.eject(self,from,1)
assert(#models==1 and models[1]:GetPivot()==from)
local n=#played
run.Heartbeat.fire(.02)
run.Heartbeat.fire(.05)
assert(#played==n+1 and models[1]:GetPivot().Position.Magnitude>.04)
drain()
assert(not models[1].Parent)
View.eject(self,from,6)
assert(#models==6 and models[1].Parent==world)
drain()
print("OK эффекты, бюджеты частиц, дальний звук, падение и повторное использование гильз")
