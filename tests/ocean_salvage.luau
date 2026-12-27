-- Run with Lune from the repository root. No Studio or DataStore access.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local src = fs.readFile("src/ServerScriptService/ResourceSpawner.server.lua")
local function between(a,b)
	local i = assert(src:find(a,1,true))
	return src:sub(i,assert(src:find(b,i+1,true))-1)
end

-- The old campaign may use a sideways cylinder as primary. Its LookVector
-- projects to zero, precisely when the raft is stopped during boarding.
local deck = CFrame.new(144,1,325) * CFrame.Angles(0,1.3,0)
local root = {Position=deck.Position, CFrame=CFrame.Angles(math.pi/2,0,0), AssemblyLinearVelocity=Vector3.zero}
local fixture = {PrimaryPart=root, OceanDeck={CFrame=deck}}
local globals = {IslandPositions={}}
local env = {
	Vector3=Vector3, CFrame=CFrame, flat=Vector3.new(1,0,1), _G=globals,
	workspace={GetServerTimeNow=function() return 0 end}, raft=fixture, floating={},
}
local spawn = luau.load(
	between("local SPAWN_AHEAD_MIN","local INFECTED_FIRST_DAY")
	..between("local function spawnResource(kind)","local m = cargo.model(kind)")
	.."return origin end return function(n) spawnedTotal=n return spawnResource() end",
	{environment=env}
)()
math.randomseed(231)
for i=0,1000 do
	if i==500 then root.AssemblyLinearVelocity=deck.LookVector*8 end
	local p=assert(spawn(i))
	local delta=p-root.Position
	local ahead,side=delta:Dot(deck.LookVector),math.abs(delta:Dot(deck.RightVector))
	local near=i<3
	assert(ahead >= (near and 169.999 or 299.999) and ahead <= (near and 260.001 or 450.001))
	assert(side <= (near and 45.001 or 75.001))
end
globals.IslandPositions={{center=deck.Position,radius=500}}
assert(spawn(0)==nil and spawn(4)==nil)

-- A removed click target must never award inventory or skill progression.
local onClick
env.collectEvent={OnServerEvent={Connect=function(_,listener) onClick=listener end}}
env.CollectionService={HasTag=function() return true end}
env.typeof=function() return "Instance" end
env.user=function() return root end
env.COLLECT_RANGE=60
env.collectNotify={FireAllClients=function() end}
local earned=0
globals.AddStrengthXP=function() earned+=1 end
local attrs={ResourceHP=3, ResourceMaxHP=3}
local model={
	Position=deck.Position,
	FindFirstAncestor=function() return nil end, FindFirstAncestorOfClass=function() return nil end,
	IsA=function() return true end, IsDescendantOf=function() return true end,
	GetAttribute=function(_,k) return attrs[k] end, SetAttribute=function(_,k,v) attrs[k]=v end,
}
luau.load(between("local function getResourceFromPart","local floating, nets"),{environment=env})()
local p={}
for _=1,10 do onClick(p,model) end
assert(earned==0 and attrs.ResourceHP==3)
attrs.OctopusClickable=true
onClick(p,model)
assert(earned==1 and attrs.ResourceHP==2)

local raft=roblox.deserializeModel(fs.readFile("src/ServerStorage/OceanRaft.rbxmx"))[1]
assert(raft.PrimaryPart and #raft:GetChildren()==9)
local cells={}
for _,tile in raft:GetChildren() do
	local pos=tile.PrimaryPart.CFrame.Position-raft.PrimaryPart.CFrame.Position
	local x,z=math.round(pos.X/10),math.round(pos.Z/10)
	local k=x*3+z
	assert(tile.Name=="Raft_part" and math.abs(x)<=1 and math.abs(z)<=1 and not cells[k])
	assert((pos-Vector3.new(x*10,0,z*10)).Magnitude<.01)
	cells[k]=true
end
print("Ocean salvage: 1001 positions, island exclusion, click rejection, octopus combat and 3x3 deck OK")

-- A turn of the raft must leave the intake and outlet facing the crew.
src = fs.readFile("src/ServerScriptService/OceanGear.server.lua")
local pose = luau.load(between("local origin=", 'mill:SetAttribute("DeckPose"') .. "return origin", {
	environment={CFrame=CFrame, deck={Size=Vector3.new(29.8,1.8,29.8)}},
})()
local rig = roblox.deserializeModel(fs.readFile("src/ServerStorage/TideMill.rbxmx"))[1]
local outlet = rig.PrimaryPart.CFrame:ToObjectSpace(rig.Shutter.CFrame)
for _,heading in {0, math.pi/2, math.pi, -1.75} do
	local base = deck*CFrame.Angles(0,heading,0)
	local press = base*pose
	local centre = base*Vector3.new(0,.9,0)
	assert((press.Position-centre+base.LookVector*10).Magnitude < .001)
	assert((press*Vector3.new(0,0,1)-centre).Magnitude < 9.01)
	assert(((press*outlet).Position-centre).Magnitude < 10)
end
print("Stern mill: centre tile and inward discharge at four headings OK")
