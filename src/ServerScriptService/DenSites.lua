local Layout=require(script.Parent.SiteLayout)
local Placer=require(script.Parent.SitePlacer)
local Dens=require(script.Parent.DenDefs)
local Homes=require(script.Parent.HomeDefs)
local Chain=require(script.Parent.BusinessChain)
local Businesses=require(script.Parent.BusinessDefs)
local Search=require(script.Parent.HouseSearch)
local Players=game:GetService("Players")
local Sites={}
local C,V=CFrame.new,Vector3.new

local function anchor(site)
	if not site then return end
	local p=site:FindFirstChild("BuildingOrigin") or site:FindFirstChild("PlotCenter") or site
	if p:IsA("BasePart") then return p.CFrame end
	if p:IsA("Attachment") then return p.WorldCFrame end
end

local function post(model,origin,name,point)
	local p=Instance.new("Part")
	p.Name,p.Size="Pt_"..name,V(.1,.1,.1)
	p.Anchored,p.CanCollide=true,false
	p.CanQuery,p.CanTouch,p.CastShadow=false,false,false
	p.Transparency,p.CFrame,p.Parent=1,origin*C(table.unpack(point)),model
	return p
end

local function guard(spec,model,origin,name,crew,point,route)
	local cfg={crew=crew,react=.5,marker=post(model,origin,name,point),site=true,route={}}
	for _,p in route or {} do table.insert(cfg.route,origin*V(table.unpack(p))) end
	spec.posts[name]=cfg
	return cfg
end

local function yard(spec,model,origin)
	guard(spec,model,origin,"Pier","Pirate_Bosun",{-12,0,-18})
	guard(spec,model,origin,"Supply","Pirate_Cutthroat",{12,0,-18})
	guard(spec,model,origin,"Watch","Pirate_Deckhand",{0,0,-10})
end

-- Примеряем две площадки на суше большого острова. Разметки домов от острова не требуем.
local function homes(island,origin,biz,seed)
	local params=RaycastParams.new()
	params.FilterType=Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances={island}
	params.RespectCanCollide=true
	local function ground(p)
		local hit=workspace:Raycast(p+V(0,55,0),V(0,-110,0),params)
		if hit and hit.Normal.Y>.95 and hit.Position.Y>(workspace:GetAttribute("WaterY") or 0)+.3 then return hit.Position.Y end
	end
	local first
	for i=0,47 do
		local cf=origin*CFrame.Angles(0,i*math.pi/8,0)*C(0,0,66+math.floor(i/16)*24)
		if (cf.Position-biz.Position).Magnitude<65 or first and (cf.Position-first).Magnitude<58 then continue end
		local y=ground(cf.Position)
		if not y then continue end
		local ok=true
		for x=-24,24,6 do
			for z=-15,15,5 do
				local h=ground(cf*V(x,0,z))
				if not h or math.abs(y-h)>.55 then ok=false break end
			end
			if not ok then break end
		end
		if not ok then continue end
		local def=Homes[Layout.homes[(seed+(first and 1 or 0))%5+1]]
		Placer.build(def,cf+V(0,y-cf.Y,0)).Parent=island
		if first then return end
		first=cf.Position
	end
	warn("[Логово] Не хватает ровных мест под жильё на "..island.Name)
end

function Sites.setup(island)
	local markers=island:FindFirstChild("Markers")
	local show=island:GetAttribute("DenPreview") and game:GetService("RunService"):IsStudio()
	if not markers or not (Layout.DENS_ENABLED or show) then return end
	local den=anchor(markers:FindFirstChild("DenSite"))
	local camp=anchor(markers:FindFirstChild("CampSite"))
	local biz=anchor(markers:FindFirstChild("BusinessSite"))
	local spec={ru="Пиратский лагерь",posts={}}
	local big=den and biz and (island:GetAttribute("LandRadius") or 0)>=135
	local world=_G.GetWorldSeed and _G.GetWorldSeed() or {}
	local choice,hash=Layout.pick(island.Name,world.seed or 1,_G.LastDen)
	local preview
	if biz and not camp then
		local id
		for k,d in Chain.defs do
			if d.island==island.Name then id=k break end
		end
		if id then big=false end
		if not id and big then id=({"stone","rope","juice","salt","smoked"})[hash%5+1] end
		if id and big then island:SetAttribute("DenBusinessIsland",Chain.defs[id].island) end
		if id and not island:GetAttribute("BusinessBuilt") then
			preview=Placer.build(Businesses["Biz_"..Layout.business[id].."_L0"],biz)
			preview.Name,preview.Parent="GuardedBusiness",island
			if not den or big then yard(spec,preview,biz) end
		end
	end
	local origin=den or camp
	if not origin then return preview and spec end
	if big then homes(island,den,biz,hash) end
	local saved=island:GetAttribute("DenName")
	local def=camp and Dens.Camp_Small or Dens[saved] or Dens[choice]
	if not saved and not camp and not show then _G.LastDen=def.name end
	local day=island:GetAttribute("DenDay") or (_G.GetDayCount and _G.GetDayCount() or 1)
	local players=island:GetAttribute("DenPlayers") or math.max(1,#Players:GetPlayers())
	local seed=island:GetAttribute("DenSeed") or (hash+(world.step or 0))%2147483646+1
	island:SetAttribute("DenName",def.name)
	island:SetAttribute("DenDay",day)
	island:SetAttribute("DenPlayers",players)
	island:SetAttribute("DenSeed",seed)
	local model=Placer.build(def,origin)
	Search.site(island,model,origin,def,seed,day,players)
	local p=Layout.posts(def)
	local n=#p
	local tower=camp and 1 or n-3
	guard(spec,model,origin,"Tower_Landing","Pirate_Gunner",p[tower]).lookout=true
	guard(spec,model,origin,"DenFire","Pirate_Deckhand",p[n-2]).sleep=true
	if camp then
		guard(spec,model,origin,"CampGuard","Pirate_Cutthroat",p[3],{p[3],p[4]})
	else
		guard(spec,model,origin,"Captain","Pirate_Captain",p[def.name=="Den_Wreck" and 2 or 1]).boss=true
		guard(spec,model,origin,"DenGate","Pirate_Bosun",p[n-1],{p[n-1],{0,0,-22},p[n]})
		local route=def.name=="Den_Wreck" and {p[3],{6,0,-8}} or {p[2],p[3],p[4]}
		-- На складе третий пост стоит на помосте с грузом, дозор идёт под ним.
		if def.name=="Den_Store" then route[2]={8,0,-11} end
		guard(spec,model,origin,"DenPatrol","Pirate_Cutthroat",route[1],route)
		for _,slot in def.loot do
			if slot.kind=="captive" then
				local captive=post(model,origin,"DenCaptive",slot.p)
				captive.CFrame*=CFrame.Angles(0,-math.rad(slot.yawDegrees),0)
				spec.prisoners={DenCaptive={role="Father",face="dad"}}
			end
		end
	end
	model.Parent=island
	if show then print(def.name,"экземпляров с постами и добычей",1+#model:GetDescendants()) end
	return spec
end
return Sites
