local r, fs, luau = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau")
local defs = require("../src/ServerScriptService/HouseLootDefs")
local places = require("../src/ServerScriptService/HouseLootPlaces")
local build = luau.load(fs.readFile("src/ServerScriptService/HouseFurniture.lua"),{environment=r})()
local G = require("../tools/house_loot/Geometry")
local _, _, shoal = G.load("Sandy_Shoal_Island",require("@lune/process").args[1])
local template = assert(shoal:FindFirstChild("ChestTemplate",true))
local CF, V = r.CFrame, r.Vector3
local counts = {}
for kind, def in defs do
	counts[kind] = {}
	for variant=1,3 do
		local m = r.Instance.new("Model")
		local box, joints = build(m,CF.identity,kind,def,variant,false,template)
		assert(box.Anchored and box.CanCollide and box.CanQuery and next(joints))
		for joint, goal in joints do assert(joint.C0~=goal and not joint.Part1.Anchored) end
		for _, p in m:GetChildren() do
			assert(not p.CanTouch and (p==box or (not p.CanCollide and not p.CanQuery)))
		end
		local count = #m:GetChildren()
		assert(if kind=="Cache" then count==4 else count>=15 and count<=40)
		counts[kind][variant] = count
		local _, opened = build(r.Instance.new("Model"),CF.identity,kind,def,variant,true,template)
		for joint, goal in opened do
			local diff = goal:ToObjectSpace(joint.C0)
			assert(diff.Position.Magnitude<.001 and diff.LookVector.Z<-.999)
		end
	end
end
local total = 0
for name, slots in places do
	local parts = 0
	for _, slot in slots do parts += counts[slot[2]][slot[3]] end
	print(name,#slots,parts)
	total += parts
end
print("BasePart",total)

-- Обработчики настоящего модуля с подменой служб Roblox, часов и сигналов.
local modules = {
	HouseLoot=require("../src/ServerScriptService/HouseLoot"), HouseFurniture=build,
	HouseLootPlaces=places, HouseLootDefs=defs, ItemTransfer=require("../src/ReplicatedStorage/ItemTransfer"),
	AssetFind={}, LootBurstFX={},
}
local time, wall, capacity, draws, amount, noise = 10, false, 0, 0, 0, 0
local receiver, prompt, draw, resource = nil, nil, .96, nil
local players = {}
function players:GetPlayers() return {1,2} end
local function actor()
	local char = r.Instance.new("Model")
	char.Parent = r.Instance.new("Folder")
	local root = r.Instance.new("Part")
	root.Position = V.zero
	root.Name, root.Parent = "HumanoidRootPart", char
	local hum = r.Instance.new("Humanoid")
	hum.Health, hum.Parent = 100, char
	local bag = r.Instance.new("Backpack")
	return {Character=char, Parent=players, GetAttribute=function() return true end,
		FindFirstChildOfClass=function() return bag end}, root, hum, bag
end
local a, root, hum, bag = actor()
local b = actor()
local api = {
	GetInventoryCapacity=function() return capacity end,
	AddResourceToInventory=function(p,item,n) receiver=p resource=item amount+=n return n end,
	GetDayCount=function() return 12 end,
	PirateIslandShot=function(_,radius) assert(radius==18) noise+=1 end,
	HasFreeToolSlot=function() return capacity>0 end,
	GiveToolOrDrop=function(_,tool) tool.Parent=bag end,
}
local function signal()
	return {Connect=function(self,f) self.fire=f end}
end
local function new(kind)
	if kind=="ProximityPrompt" then
		local obj = {PromptButtonHoldBegan=signal(),Triggered=signal(),Destroy=function(self) self.dead=true end}
		if not prompt then prompt=obj end
		return obj
	elseif kind=="Attachment" then return {WorldPosition=V.zero}
	elseif kind=="Sound" then return {Play=function() end} end
	return r.Instance.new(kind)
end
local services = {
	Players=players, ReplicatedStorage={WaitForChild=function(_,key) return modules[key] end},
	TweenService={Create=function() return {Play=function() end} end}, Debris={AddItem=function() end},
}
local env = {
	script={Parent=modules}, require=function(m) return m end, _G=api, Instance={new=new},
	game={GetService=function(_,k) return services[k] end}, os={clock=function() return time end},
	math={random=function() draws+=1 return draw end}, RaycastParams={new=function() return {} end},
	TweenInfo={new=function() end}, task={delay=function() end},
	workspace={Raycast=function() return wall end},
}
for k,v in r do if not env[k] then env[k]=v end end
local source = fs.readFile("src/ServerScriptService/HouseSearch.lua")
-- Lune не реализует Raycast и принадлежность к живому Workspace.
source = source:gsub("box:IsDescendantOf%(workspace%)","box.Parent")
local search = luau.load(source,{environment=env})()
local function spawn(saved)
	local island = r.Instance.new("Model")
	island.Name="BastionIsle_SCENE"
	if saved then island:SetAttribute("SearchedFurniture",saved) end
	prompt=nil
	search.populate(island,CF.identity)
	for _, m in island.Searchables:GetChildren() do m.PrimaryPart.Position=m.PrimaryPart.CFrame.Position end
	return island
end
local island = spawn()
local function try()
	time+=1
	prompt.PromptButtonHoldBegan.fire(a)
	time+=prompt.HoldDuration
	prompt.Triggered.fire(a)
end
root.Position=V.new(20,0,0)
try()
root.Position=V.zero
wall=true
try()
wall=false
hum.Health=0
try()
hum.Health=100
a.Character:SetAttribute("RescueState","Downed")
try()
a.Character:SetAttribute("RescueState",nil)
prompt.Triggered.fire(a)
assert(draws==0 and noise==0)
try()
local rolled=draws
assert(rolled>0 and amount==0 and not prompt.dead and not island:GetAttribute("SearchedFurniture"))
capacity=99
time+=1
prompt.PromptButtonHoldBegan.fire(a)
prompt.PromptButtonHoldBegan.fire(b)
time+=prompt.HoldDuration
prompt.Triggered.fire(b)
prompt.Triggered.fire(a)
assert(draws==rolled+1 and noise==1 and receiver==b and amount>0 and prompt.dead)
assert(island:GetAttribute("SearchedFurniture")=="1")
spawn("1")
assert(prompt.ObjectText==defs.Wardrobe.label)
spawn()
assert(prompt.ObjectText==defs.Arms.label)
modules.AssetFind.find=function(name)
	local tool=r.Instance.new("Tool")
	tool.Name=name
	return tool
end
-- Даже посторонний Configs.ReserveAmmo не превращает гарпун в огнестрел.
local harpoon = modules.AssetFind.find("Harpoon")
local cfg, reserve = r.Instance.new("Folder"), r.Instance.new("IntValue")
cfg.Name, cfg.Parent = "Configs", harpoon
reserve.Name, reserve.Value, reserve.Parent = "ReserveAmmo", 0, cfg
harpoon.Parent=bag
modules.AssetFind.find("Stone_Axe").Parent=bag
draw=.35
try()
assert(resource=="Nail" and reserve.Value==0)
draw=.10
local before = amount
local empty = spawn()
try()
assert(amount==before and empty:GetAttribute("SearchedFurniture")=="1" and prompt.dead)
draw=.281
capacity=0
spawn()
try()
assert(not prompt.dead and not bag:FindFirstChild("Revolver"))
capacity=99
try()
local gun = assert(bag:FindFirstChild("Revolver"))
assert(gun:GetAttribute("RevInit") and gun.Configs.Ammo.Value==1 and gun.Configs.ReserveAmmo.Value==0)
draw=.35
spawn()
try()
assert(gun.Configs.ReserveAmmo.Value==1)
gun.Configs.ReserveAmmo.Value=18
spawn()
try()
assert(gun.Configs.ReserveAmmo.Value==18)
print("OK house_search")
