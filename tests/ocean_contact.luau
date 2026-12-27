-- Lune, from the project root. Drive the actual heartbeat and line input.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local V, C = roblox.Vector3, roblox.CFrame
local flat = V.new(1,0,1)
local function event()
	local e = {}
	function e:Connect(fn) self.listener = fn end
	return e
end
local function object(kind)
	local obj = {Name=kind, Parent=true, attrs={}}
	if kind=="ProximityPrompt" then obj.Triggered=event() end
	function obj:SetAttribute(k,v) self.attrs[k]=v end
	function obj:GetAttribute(k) return self.attrs[k] end
	function obj:Destroy() self.Parent=nil end
	function obj:IsA(class) return class=="BasePart" end
	function obj:FindFirstChild() return nil end
	function obj:PivotTo(cf) self.cf=cf end
	function obj:ScaleTo(n) self.scale=n end
	return obj
end
local deck = {CFrame=C.identity, AssemblyLinearVelocity=V.zero, Size=V.new(29.8,1.8,29.8)}
local raft = {OceanDeck=deck, ChildAdded=event(), ChildRemoved=event()}
local floor = object("Raft_part")
floor.Position=V.zero
function raft:GetChildren() return {floor} end
local now=100
local world={Raft=raft, GetServerTimeNow=function() return now end}
local folder={WaitForChild=function() end}
local cargo=luau.load(fs.readFile("src/ReplicatedStorage/OceanGear/Cargo.lua"),{environment={
	game={GetService=function() return folder end},script={Parent=folder},require=function() end,CFrame=C,
}})()
cargo.float=function(m) return C.new(m.pos) end
local heartbeat=event()
local spawner=fs.readFile("src/ServerScriptService/ResourceSpawner.server.lua")
local function section(first,last)
	local i=assert(spawner:find(first,1,true))
	return spawner:sub(i,assert(spawner:find(last,i+1,true))-1)
end
local code=section("local floating, nets","local params = RaycastParams")
	..section("local elapsed = 0","local SPAWN_AHEAD_MIN")
	.."return floating,collect"
local bag={free=0,received=0}
local globals={
	GetInventoryCapacity=function() return bag.free end,
	AddResourceToInventory=function(_,_,n) bag.received+=n return n end,
}
local floating, collect=luau.load(code,{environment={
	raft=raft, workspace=world, RunService={Heartbeat=heartbeat}, Vector3=V, CFrame=C,
	cargo=cargo, Instance={new=object}, haul=function() end,
	_G=globals,user=function() return {Position=deck.CFrame.Position} end,
	Enum=roblox.Enum, message=function() end,gearRemote={FireClient=function() end,FireAllClients=function() end},
}})()
local function log(x,z)
	local m=object("Log")
	m.PrimaryPart={}
	m.pos=V.new(x,0,z)
	floating[m]={button=object("Prompt"), born=now, scale=1}
	return m
end
local function tick()
	now+=.071
	heartbeat.listener(.071)
end
local hit,miss,hook,barrel=log(0,12),log(7,12),log(0,0),log(0,0)
floating[hook].owner=true
floating[barrel].berth, floating[barrel].offset=now+35,C.identity
tick()
assert(hit.Parent and miss.Parent)
-- Move the boards completely past a stationary log in a single frame.
deck.CFrame=C.new(0,0,24)
floor.Position=deck.CFrame.Position
tick()
assert(not hit.Parent and not floating[hit] and hit.attrs.ResourceHP==0)
assert(miss.Parent and hook.Parent and barrel.Parent)
local net=object("Net_Part")
net.CFrame=deck.CFrame*C.new(10,0,0)
net.Position=net.CFrame.Position
raft.ChildAdded.listener(net)
local inNet=log(5,24)
tick()
assert(inNet.Parent and inNet.attrs.CaughtInNet and inNet.attrs.NetSlot==1)
for i=2,6 do
	local m=log(10,24)
	tick()
	assert(m.attrs.NetSlot==i)
end
local overflow=log(10,24)
tick()
assert(not overflow.Parent and inNet.Parent)
local loaded, fisher=log(0,24),{}
deck.Position=deck.CFrame.Position
loaded.PrimaryPart.Position=loaded.pos
loaded.attrs.ResourceAmount=1
floating[loaded].owner=fisher
local handled,credited=collect(fisher,loaded,fisher)
assert(handled and not credited)
tick()
assert(loaded.Parent and loaded.attrs.Moored and not floating[loaded].owner and bag.received==0)
bag.free=1
handled,credited=collect(fisher,loaded,nil)
assert(handled and credited and not collect(fisher,loaded,nil))
assert(not loaded.Parent and bag.received==1)
raft.ChildRemoved.listener(floor)
local gap=log(0,24)
tick()
assert(gap.Parent)
print("PASS: moving deck, near miss, occupied hook, moored barrel, net priority, capacity, full bag, removed tile")

local player=object("Player")
player.UserId=27
local plastic={Name="PlasticHook"}
local metal={Name="MetalHook"}
local stats=luau.load(fs.readFile("src/ReplicatedStorage/OceanGear/HookStats.lua"))()
assert(stats.MetalHook.durability==250 and stats.PlasticHook.durability==100)
local equipped=plastic
player.Character={FindFirstChildOfClass=function(_,name) return name=="Tool" and equipped end}
player.attrs.HookEquipped=true
local root=object("Root")
local input=event()
local wear=0
local hookCatch={Fire=function(_,tool)
	assert(tool==equipped)
	wear+=1
end}
local durability={WaitForChild=function(_,name) return name=="HookLandedCatch" and hookCatch end}
local server={WaitForChild=function(_,name) return name=="ToolDurabilitySystem" and durability end}
local stroke=luau.load(fs.readFile("src/ReplicatedStorage/OceanGear/HaulStroke.lua"))()
local services={ServerScriptService=server,Players={PlayerRemoving=event()}, ReplicatedStorage={
	Swell=function() return 0 end, Current={at=function() return V.new(0,0,2) end},
	OceanGear={HaulStroke=stroke,HookStats=stats,Cargo=cargo,Trade={OnServerEvent=input}},
}}
local marker
local init=luau.load(fs.readFile("src/ServerScriptService/Salvage/Tether.lua"),{environment={
	Vector3=V, CFrame=C, workspace=world, require=function(m) return m end,
	game={GetService=function(_,k) return services[k] end},
	Instance={new=function(k) local m=object(k) if k=="Part" then marker=m end return m end},
	typeof=function(v) return if type(v)=="string" then "string" else "Vector3" end,
}})()
local catch={}
local step=init(function() return root end,catch,collect,function() return false end,error)
local function send(k) input.listener(player,"Line",k) end
local function move(dt)
	now+=dt
	root.Position-=V.zAxis*(dt*6)
	deck.CFrame=C.new(root.Position*flat)
	step(now,dt)
end
for _,hz in {15,60} do
	root.Position=V.new(0,3,0)
	move(0)
	send("Wind")
	move(1.05)
	send(V.new(0,0,70))
	for _=1,60*hz do
		move(1/hz)
		assert(marker.Parent and not marker.attrs.PullAt)
	end
	local function span() return ((marker.Position-root.Position)*flat).Magnitude end
	assert(math.abs(span()-91)<.001)
	send("Reel")
	for _=1,hz do move(1/hz) end
	assert(marker.attrs.PullAt and span()<70)
	send("Stop")
	move(1/hz)
	assert(not marker.attrs.PullAt)
	send("Reel")
	for _=1,hz*4 do move(1/hz) end
	assert(not marker.Parent)
end
print("PASS: 60 seconds of silent towing, manual reel, stop and return at 15 and 60 Hz")
assert(wear==0)

-- A line owns its casting tool. Only credited cargo spends a use, once per cast.
cargo.towed=function(_,pos) return C.new(pos) end
local function haul(test)
	root.Position=V.new(0,3,0)
	move(0)
	send("Wind")
	move(1.05)
	send(V.new(0,0,45))
	for i=1,3 do
		local m=log(i*.25,45)
		m.attrs.ResourceAmount=1
		m.PrimaryPart.Position=m.pos
		function m:PivotTo(cf) self.PrimaryPart.Position=cf.Position end
		catch[m]=floating[m]
	end
	for _=1,70 do move(1/60) end
	assert(marker.attrs.Count==3)
	if test=="cancel" then send("Cancel")
	elseif test=="swap" then equipped=table.clone(plastic)
	else send("Reel") end
	for _=1,240 do move(1/60) end
	assert(not marker.Parent)
	equipped=plastic
	table.clear(catch)
end
bag.received,bag.free=0,0
haul("full")
bag.free=5
haul("cancel")
haul("swap")
assert(wear==0 and bag.received==0)
haul("success")
assert(wear==1 and bag.received==3)
print("PASS: one wear per successful haul, none for towing, cancellation, swap or full bag")
equipped=metal
haul("success")
assert(wear==2 and bag.received==6)
local function trial(tool,hz,aim)
	equipped=tool
	root.Position=V.new(0,3,0)
	move(0)
	now+=.4
	send("Wind")
	now+=1.1
	send(V.new(0,0,aim))
	local reach=marker.attrs.Target.Z
	now+=marker.attrs.Duration+.02
	step(now,1/hz)
	assert(marker.Parent and marker.attrs.Landed)
	send("Reel")
	for i=1,7*hz do
		now+=1/hz
		step(now,1/hz)
		if not marker.Parent then return reach,i/hz end
	end
	error("line did not return")
end
for _,hz in {15,60} do
	local near,slow=trial(plastic,hz,180)
	local far=trial(metal,hz,180)
	local _,fast=trial(metal,hz,near)
	assert(near==82 and far==120 and math.abs(slow/fast-1.4)<.07)
	print("PASS: reach",near,far,"same-distance haul times",slow,fast,"at",hz,"Hz")
end
assert(wear==2)
