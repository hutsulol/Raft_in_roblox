-- Реальные SitePlacer, DenSites и обработчики HouseSearch, сигналы и часы заменены.
local fs,rb,luau=require("@lune/fs"),require("@lune/roblox"),require("@lune/luau")
local env=table.clone(rb)
local V,C=rb.Vector3.new,rb.CFrame.new
local function signal()
	return {Connect=function(self,f) self.fire=f return {Disconnect=function() end} end}
end
local world=rb.Instance.new("Folder")
local store=rb.Instance.new("Folder")
local players={GetPlayers=function() return {1,2} end}
local function actor()
	local char=rb.Instance.new("Model")
	char.Parent=world
	local root=rb.Instance.new("Part")
	root.Name,root.Parent="HumanoidRootPart",char
	local hum=rb.Instance.new("Humanoid")
	hum.Health,hum.Parent=100,char
	return {Parent=players,Character=char,GetAttribute=function() return true end,FindFirstChildOfClass=function() end},root
end
local a,ra=actor()
local b,rbRoot=actor()
local now,blocked,coins,noise=0,false,0,0
local services={ServerStorage=store,Players=players,ReplicatedStorage={WaitForChild=function(_,key) return env[key] end},
	Debris={AddItem=function() end},RunService={IsStudio=function() return true end}}
env.game={GetService=function(_,k) return services[k] end}
env.script={Parent=env}
env.require=function(x) return assert(x) end
env._G={GetWorldSeed=function() return {seed=1711000,step=12} end,GetDayCount=function() return 12 end,
	AddPirate=function(_,n) coins+=n end,PirateIslandShot=function(_,r) if r>18 then noise+=1 end end}
env.os={clock=function() return now end}
env.task={spawn=function(fn) assert(coroutine.resume(coroutine.create(fn))) end,wait=coroutine.yield,delay=function() end}
env.RAYWORLD=world
env.workspace={Raycast=function() return blocked end,GetAttribute=function() return 0 end}
env.RaycastParams={new=function() return {} end}
env.HouseLoot=require("../src/ServerScriptService/HouseLoot")
env.DenLoot=require("../src/ServerScriptService/DenLoot")
env.ItemTransfer=require("../src/ReplicatedStorage/ItemTransfer")
env.AssetFind,env.LootBurstFX,env.HouseFurniture,env.HouseLootPlaces,env.HouseLootDefs={},{},{},{},{}
local prompts={}
local function load(k,search)
	local source=fs.readFile("src/ServerScriptService/"..k..".lua")
	local scope=table.clone(env)
	if search then
		source=source:gsub("box:IsDescendantOf%(workspace%)","box:IsDescendantOf(RAYWORLD)")
		scope.Instance={new=function(kind)
			if kind=="ProximityPrompt" then
				local p={PromptButtonHoldBegan=signal(),PromptButtonHoldEnded=signal(),Triggered=signal(),
					Destroy=function(self) self.dead=true self.Parent=nil end}
				table.insert(prompts,p)
				return p
			elseif kind=="Attachment" then
				return setmetatable({},{__index=function(t,n)
					if n=="WorldPosition" then return t.Parent.CFrame*t.Position end
				end})
			elseif kind=="Sound" then return {Play=function() end} end
			error(kind)
		end}
	end
	env[k]=luau.load(source,{environment=scope,injectGlobals=true,debugName=k})()
end
for _,k in {"SiteLayout","DenDefs","HomeDefs","BusinessDefs","BusinessChain","SitePlacer","HouseSearch","DenSites"} do load(k,k=="HouseSearch") end
local function visit(name,kind)
	table.clear(prompts)
	local island=rb.Instance.new("Model")
	island.Name,island.Parent=name,world
	local markers=rb.Instance.new("Folder")
	markers.Name,markers.Parent="Markers",island
	local folder=rb.Instance.new("Folder")
	folder.Name,folder.Parent=kind,markers
	local part=rb.Instance.new("Part")
	part.Name,part.CFrame,part.Parent="BuildingOrigin",C(101,2,-44)*rb.CFrame.Angles(0,1.3,0),folder
	local changed=signal()
	return island,changed
end
-- Lune не реализует сигналы атрибутов. Оставляем настоящий Model для Parent и подменяем только подписку.
local changed
rb.implementMethod("Instance","GetAttributeChangedSignal",function() return changed end)
local island
island,changed=visit("JawsIsle_SCENE","BusinessSite")
assert(not env.DenSites.setup(island))
env.SiteLayout.DENS_ENABLED=true
local guarded=env.DenSites.setup(island)
assert(guarded.posts.Pier and guarded.posts.Supply and guarded.posts.Watch and #prompts==0)
island,changed=visit("Camp","CampSite")
local camp=env.DenSites.setup(island)
assert(camp.posts.CampGuard and camp.posts.DenFire.sleep and camp.posts.Tower_Landing.lookout and #prompts==3)
for name,d in env.DenDefs do
	if name=="Camp_Small" then continue end
	island,changed=visit("Test","DenSite")
	island:SetAttribute("DenName",name)
	local spec=env.DenSites.setup(island)
	assert(spec.posts.Captain.boss and spec.prisoners.DenCaptive and #prompts==#d.loot-1)
	local safe
	for _,p in prompts do if p.ObjectText=="Сейф" then safe=p end end
	assert(safe.HoldDuration==12)
	local hit=safe.Parent.WorldPosition
	safe.Parent.Parent.Position=safe.Parent.Parent.CFrame.Position
	now+=20
	ra.Position=hit+V(0,0,25)
	safe.PromptButtonHoldBegan.fire(a)
	now+=12
	ra.Position,rbRoot.Position=hit,hit
	safe.Triggered.fire(a)
	assert(not safe.dead)
	safe.PromptButtonHoldBegan.fire(a)
	now+=1
	safe.Triggered.fire(a)
	assert(not safe.dead and noise>0)
	if name~="Den_Wreck" then
		island:SetAttribute("DenKey",true)
		changed.fire()
		assert(safe.HoldDuration==1)
	end
	local before=coins
	safe.PromptButtonHoldBegan.fire(a)
	safe.PromptButtonHoldBegan.fire(b)
	now+=safe.HoldDuration
	blocked=true
	safe.Triggered.fire(a)
	assert(coins==before)
	blocked=false
	safe.Triggered.fire(b)
	assert(coins>before and safe.dead)
	local after=coins
	safe.Triggered.fire(a)
	assert(coins==after)
end
-- На ровной суше большого острова должны появиться две разные постройки
-- и два отряда. С теми же маркерами на маленькой суше домов нет.
for _,radius in {100,145} do
	island,changed=visit("Big","DenSite")
	island:SetAttribute("LandRadius",radius)
	local biz=rb.Instance.new("Part")
	biz.Name,biz.CFrame,biz.Parent="BusinessSite",C(50,2,-44),island.Markers
	blocked={Normal=V(0,1,0),Position=V(0,2,0)}
	local spec=env.DenSites.setup(island)
	local homes,posts=0,0
	for _,model in island:GetChildren() do if env.HomeDefs[model.Name] then homes+=1 end end
	for _ in spec.posts do posts+=1 end
	assert(homes==(radius==145 and 2 or 0) and posts==(radius==145 and 8 or 5))
end
print("OK гарнизоны, длительность взлома, шум, ключ, дистанция, стена, общая выдача")
