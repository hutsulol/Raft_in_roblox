-- Offline integration with the saved Roblox templates. Emulate the workspace and mesh API.
local fs,r,luau = require("@lune/fs"),require("@lune/roblox"),require("@lune/luau")
local set=require("./catalog")
local place = r.deserializePlace(fs.readFile(assert(require("@lune/process").args[1]).."/"..set.preview..".rbxl"))
local rs,sv=place.ReplicatedStorage,place.ServerScriptService
local world=r.Instance.new("Folder")
local raft,base=r.Instance.new("Model"),r.Instance.new("Part")
raft.Name,raft.Parent="Raft",world
base.CFrame,base.Parent=r.CFrame.new(51,17,-22),raft
base:SetAttribute("RestYaw",.83)
raft.PrimaryPart=base
world:SetAttribute("WaterY",15)
local function noOp() end
local events={}
local function connect(_,fn) table.insert(events,fn) end
r.implementProperty("BasePart","TestPosition",function(self) return self.CFrame.Position end)
r.implementMethod("Model","GetBoundingBox",function() return r.CFrame.new(),r.Vector3.new(3,5.5,2) end)
r.implementMethod("Instance","WaitForChild",function(self,id) return assert(self:FindFirstChild(id),id) end)
r.implementProperty("Folder","ChildAdded",function() return {Connect=connect} end)
r.implementProperty("Model","AncestryChanged",function() return {Once=noOp} end)
-- Lune has no physics. Move only the datum and bounds marker consumed by these scripts.
r.implementMethod("Model","PivotTo",function(self,cf)
    local root=self.PrimaryPart or self:FindFirstChild("HumanoidRootPart",true)
    local delta=cf*root.CFrame:Inverse()
    if self:FindFirstChild("Surfaces") then
        root.CFrame=cf
        for _,marker in self.Markers:GetDescendants() do
            if marker:IsA('BasePart') then marker.CFrame=delta*marker.CFrame end
        end
    else
        for _,p in self:GetDescendants() do if p:IsA("BasePart") then p.CFrame=delta*p.CFrame end end
    end
end)
local services={ReplicatedStorage=rs,Workspace=world,RunService={IsStudio=function() return true end},
    Players={GetPlayers=function() return {{Character={FindFirstChild=function() return base end}}} end}}
local g={GetRaftCenter=function() return base.CFrame.Position end}
local env={Instance=r.Instance,script=sv[set.preview],Enum=r.Enum,workspace=world, game={GetService=function(_,k) return assert(services[k],k) end},
    _G=g, CFrame=r.CFrame, Vector2=r.Vector2, Vector3=r.Vector3, Color3=r.Color3,
    task={wait=noOp,spawn=function(fn,...) fn(...) end},warn=error}
env.require=function(obj)
    if obj.Name=="AssetFind" then return {find=function(k) return rs:FindFirstChild(k) end} end
    if obj.Name=="BastionCrew" then return {} end
    if obj.Name=="PirateIslandDefs" then return luau.load(obj.Source,{environment=env})() end
    assert(obj.Name=="Geometry")
    return luau.load(obj.Source)()
end
local function run(code)
    return luau.load(code,{environment=env})()
end
-- Load through ListMapIslands, stop before radiation and the continuous event loop.
local code=sv.WorldEventSpawner.Source:split("local cisterns =")[1]
code=code:gsub("d%.Position","d.CFrame.Position")
run(code)
run(sv[set.preview].Source)
assert(#g.IslandPositions==#set.ids,"preview islands were removed")
assert(#g.ListMapIslands()==0,"preview carried over to save")
local c=place.StarterPlayer.StarterPlayerScripts.CoveShore.Source
local shore=run(c)
local mesh={AddTriangle=noOp,SetFaceUVs=noOp,SetFaceColors=noOp,SetUV=noOp,SetColorAlpha=noOp}
local n=0
local function allocate() n+=1 return n end
mesh.AddVertex,mesh.AddColor,mesh.AddUV=allocate,allocate,allocate
for _,k in set.ids do
    local m=world[k.."Isle_SCENE"]
    assert(m:GetAttribute("MapIsland") and not m:FindFirstChild("Enemies"))
    assert(not g.SpawnIsland({name=m.Name}),"duplicate island")
    local cf=m.Surfaces.Datum.CFrame
    local pos=cf.Position
    assert(pos.Y==15 and cf.LookVector:Dot((pos-r.Vector3.new(51,15,-22)).Unit)>.99)
    if set.islands[k].site then
        local x,y,z=unpack(set.islands[k].site)
        local origin=m.Markers.BusinessSite.BuildingOrigin.CFrame
        assert((cf:PointToObjectSpace(origin.Position)-r.Vector3.new(x,y,z-6)).Magnitude<.01)
        assert(origin.LookVector:Dot(cf.LookVector)<-.99)
    end
    local coast=shore.current(pos)
    assert(coast and coast.home==cf and coast.light(pos.X,pos.Z)>0)
    local count=0
    mesh.SetPosition=function(_,_,v) assert(v.Magnitude<200) count+=1 end
    for _,t in {0,1.3,2.4} do
        shore.draw(mesh,pos,t,.6,1,pos,function(p) return 15+.3*math.sin(p.X*.5+t) end)
    end
    assert(count>0)
    print(m.Name,m:GetAttribute("MapName"),"foam positions",count,"OK")
end

if not set.pirate then return end
-- Run the real crew script and suspend each patrol during its dwell time.
table.clear(events)
local threads={}
local function tick()
    for _,thread in threads do
        local ok,delay=coroutine.resume(thread)
        assert(ok and delay>=6 and delay<=11,tostring(delay))
    end
end
-- Health defaults are implicit for several archived NPC templates. Lune has no
-- Humanoid default table. Supply missing values only in this simulated run.
for _,spec in set.islands do
    for _,crew in spec.crew do
        local hum=rs:FindFirstChild("Pirate_"..crew,true):FindFirstChildWhichIsA("Humanoid",true)
        if not pcall(function() return hum.Health end) then hum.Health=100 end
    end
end
env.script=sv.IslandCrews
env.task={defer=function(fn) fn() end,wait=coroutine.yield,spawn=function(fn)
    table.insert(threads,coroutine.create(fn))
end}
run((sv.IslandCrews.Source:gsub("%.Position",".TestPosition")))
assert(#threads==2*#set.ids and #events==1)
local function check(step)
    for _,id in set.ids do
        local spec=set.islands[id]
        local m=world[id.."Isle_SCENE"]
        assert(#m.Enemies:GetChildren()==2)
        for i,post in {"Shore","Keeper"} do
            local npc=m.Enemies["Pirate_"..spec.crew[i].."_"..post]
            assert(npc:FindFirstChildWhichIsA("Humanoid",true).Health>0)
            assert(npc:GetAttribute("IslandPost")==post)
            local index=step%#spec.posts[post]
            local mark=m.Markers["Pt_"..post..(if index==0 then "" else "_Way"..index)].CFrame.Position
            assert(math.abs(npc:GetAttribute("HomeX")-mark.X)<.001 and math.abs(npc:GetAttribute("HomeZ")-mark.Z)<.001)
            local damage=if npc:GetAttribute("WeaponKind")=="melee" then "MeleeDamage" else "ShotDamage"
            assert(npc:GetAttribute(damage)>0)
        end
    end
end
check(0)
for i=1,5 do tick() check(i) end
for _,id in set.ids do
    local m=world[id.."Isle_SCENE"]
    for _,npc in m.Enemies:GetChildren() do npc:SetAttribute("Detected",true) end
end
tick()
check(5)
for _,id in set.ids do
    local old=world[id.."Isle_SCENE"]
    local name,cf=old.Name,old.PrimaryPart.CFrame
    old:Destroy()
    local ok,reason,m=g.SpawnIsland({name=name,cleared=true,cframe=cf})
    assert(ok,reason)
    events[1](m)
    assert(m:GetAttribute("Cleared") and not m:FindFirstChild("Enemies"))
end
print("OK",#threads,"patrol loops, combat pauses, no garrison after cleared save")
