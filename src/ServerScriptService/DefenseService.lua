-- Единственная точка записи общего склада. Вызывается из цикла существующего флота.
local RS=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local Guns=require(RS.GunDefs)
local D=Guns.defense
local Defs=require(RS.AllyBoatDefs)
local Mount=require(RS.GunMount)
local Check=require(RS.PlaceCheck)
local E=require(script.Parent.DefenseEconomy)
local C=E.crew
local Shop=require(script.Parent.DefenseWorkshop)
local Rig=require(script.Parent.AllyBoatRig)
local Upgrade=require(RS.WeaponUpgradeConfig)
local Receipts=require(script.Parent.DefenseReceipts)
Receipts.start(D)
local Service={}
local opened=Instance.new("RemoteEvent")
opened.Name,opened.Parent="OpenDefense",RS
local access=setmetatable({},{__mode="k"})
local site,action,offer
local s,owner,raft,boats,active,building
local models,roster={},{}
local revision=0
local last=setmetatable({},{__mode="k"})
local function day()
	return _G.GetDayCount and _G.GetDayCount() or 1
end

local verifiedOwner
local function live()
	return s and verifiedOwner==owner and s==_G.DefenseSave and boats==_G.OwnedBoats and owner and owner.Parent==Players
		and _G.IsRaftOwner(owner) and owner:GetAttribute("RaftSaveApplied") and not workspace:GetAttribute("RebirthEnding")
end

local function grid()
	local cells,flat=Mount.cells(raft)
	local map,occupied={},{}
	local function key(x,z) return math.round(x)..","..math.round(z) end
	for _,cell in cells do
		local p=cell.localPos
		occupied[key(p.X,p.Z)]=true
	end
	-- Только подсветка. Точное место перед постановкой всё равно проверит Mount.snap.
	for _,cell in cells do
		if not cell.net then
			local p=cell.localPos
			local x,z=p.X,p.Z
			local edge=not (occupied[key(x+10,z)] and occupied[key(x-10,z)] and occupied[key(x,z+10)] and occupied[key(x,z-10)])
			map[key(x,z)]={x=x,z=z,pos=cell.pos,edge=edge}
		end
	end
	return map,cells,flat
end

local function attach(m)
	building=m
	Shop.attach(m,raft)
	Shop.entrance(m,function(p)
		local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if m~=building or not live() or not root or not Shop.inside(m,root.Position) then return end
		access[p]=m
		opened:FireClient(p)
	end)
end

local function initialize(verified)
	local mounted={}
	for _,m in raft:GetChildren() do
		local id=m:GetAttribute("GunId")
		if Guns.byId[id] and not m:GetAttribute("NoSave") and m:IsA("Model") and m.PrimaryPart then
			table.insert(mounted,{id=id,uid=m:GetAttribute("DefenseUID"),level=m:GetAttribute("GunLevel"),model=m})
		end
	end
	s=E.read(_G.DefenseSave,boats,mounted,verified)
	if site then site:Destroy() site=nil end
	_G.DefenseSave=s
	models={}
	for _,r in mounted do
		if r.uid then
			models[r.uid]=r.model
			r.model:SetAttribute("DefenseUID",r.uid)
		else r.model:Destroy() end
	end
	if building then building:Destroy() building=nil end
	if s.level>0 then
		local map,_,flat=grid()
		local cell=map[math.round(s.x)..","..math.round(s.z)]
		if cell then
			attach(Shop.make(CFrame.new(cell.pos)*flat.Rotation))
		end
	end
	revision+=1
end

-- Пушки старых сохранений из рюкзака капитана переезжают в тот же снимок, что и плот.
local function importTools()
	local changed=false
	for _,bag in {owner.Character,owner:FindFirstChildOfClass("Backpack")} do
		if not bag then continue end
		for _,tool in bag:GetChildren() do
			if tool:IsA("Tool") and D.guns[tool.Name] and not D.products[tool.Name] then
				E.give(s,tool.Name)
				tool:Destroy()
				changed=true
			end
		end
	end
	if changed then
		_G.RefreshToolSnapshot(owner)
		if _G.SendInventory then task.defer(_G.SendInventory,owner) end
		revision+=1
	end
end

-- Пост, временно занятый игроком, не даёт бонусов даже соседнему катеру.
function Service.soldier(place)
	if not live() then return end
	local d=C.active(s,place)
	if not d then return end
	local id,role=place:match("^(%w+)/(%w+)$")
	if id=="raft" then
		local m=models[role]
		if m and m.Parent==raft and not m:GetAttribute("GunBusy") then return d end
	else
		local b=active[id]
		if not b or b.show or b.item.hp<=0 or not b.folder.Parent then return end
		local seat=role=="driver" and b.folder.DriverSeat or b.folder.GunnerSeat
		if seat and not seat.Occupant and (role=="driver" or next(b.item.guns)) then return d end
	end
end

function Service.aura(pos)
	if not live() then return end
	for place,uid in s.crew do
		local r=s.soldiers[uid]
		if not r or C.defs.byId[r.id].bonus~="aura" then continue end
		local d=Service.soldier(place)
		if d then
			local id,role=place:match("^(%w+)/(%w+)$")
			local part=id=="raft" and models[role].PrimaryPart or active[id].folder.PrimaryPart
			if (part.Position-pos).Magnitude<=C.defs.auraRadius then return d.value end
		end
	end
end

local function apply()
	E.capacity(s,Service.soldier)
	E.distribute(s,function(g)
		if not g.place then return false end
		local id=E.boat(g.place)
		if not id then return D.RAFT_AMMO end
		local b=active[id]
		return b and not b.show and b.docked and b.item.hp>0
	end)
	for uid,m in models do
		local g=s.items[uid]
		if not g or g.place~="raft/"..uid or m.Parent~=raft then
			models[uid]=nil
			if g and g.place=="raft/"..uid then g.place=nil s.crew["raft/"..uid]=nil end
			if m.Parent==raft then m:Destroy() end
		else
			local who=Service.person(g.place)
			m:SetAttribute("DefenseGunner",who and s.crew[g.place] or nil)
			m:SetAttribute("StarSoldier",who and who.soldier or nil)
			if D.RAFT_AMMO then
				m:SetAttribute("LowAmmo",g.ammo<D.guns[g.id].rounds*.5)
			end
		end
	end
	for id,item in boats do
		local b=active[id]
		local dirty=false
		for i=1,Defs.byId[id].mounts do
			local slot=Defs.slots[i]
			local uid,g=E.at(s,id.."/"..slot)
			local gun=g and g.id
			if item.guns[slot]~=gun then dirty=true end
			item.guns[slot]=gun
			if b and not b.show then
				b.ammo=b.ammo or {}
				if b.ammo[slot]~=g then dirty=true end
				b.ammo[slot]=g
			end
		end
		if b and not b.show and dirty then Rig.equip(b) end
	end
end

local function placeAllowed(place)
	local id=E.boat(place)
	if id then
		local b=active[id]
		return b and b.docked and not b.show and b.item.hp>0 and b.folder.Parent and not b.folder.GunnerSeat.Occupant
	end
	local uid=place:match("^raft/(g%d+)$")
	local m=models[uid]
	return uid and (not m or m.Parent==raft and not m:GetAttribute("GunBusy")
		and not (m:FindFirstChild("Seat") and m.Seat.Occupant))
end

local function refreshCrew()
	roster=_G.DefenseCrew and _G.DefenseCrew(owner) or {}
	C.roster(s,roster)
	local base=workspace:FindFirstChild("BastionIsle_SCENE")
	if base and base:GetAttribute("Cleared") then
		local names={Rebel_Bram="Брам",Rebel_Mara="Мара",Rebel_Diego="Диего"}
		for _,id in _G.RebelRoster and _G.RebelRoster() or {} do
			if RS:FindFirstChild(id) then roster["reserve:"..id]={name=names[id] or "Боец",level=1,reserve=id} end
		end
	end
	for place,uid in s.crew do
		if not roster[uid] and not (uid:match("^reserve:") and not _G.RebelRoster) then s.crew[place]=nil end
	end
end

function Service.person(place)
	if not live() then return end
	local who=roster[s.crew[place]]
	if who and (not who.soldier or C.active(s,place)) then return who end
end

local function changed(uid)
	revision+=1
	refreshCrew()
	apply()
	if uid and _G.NotifyPlayer then
		local who=roster[uid]
		task.defer(_G.NotifyPlayer,owner,{type="info",title="Новый боец",body=who.name.." · "..string.rep("★",who.level)})
	end
end

function Service.award(source,player)
	if not live() or player and player~=owner then return end
	local uid=C.reward(s,source,math.random)
	if uid or C.defs.quests[source] then changed(uid) end
	return uid
end

function Service.hire(player,id)
	if not live() or player~=owner or not _G.SpendPirate then return end
	local uid=C.hire(s,id,day(),function(price) return _G.SpendPirate(player,price) end)
	if uid then changed(uid) end
	return uid
end

function Service.wound(id,amount,sunk)
	if not live() then return end
	local places={}
	for place in s.crew do
		if place:match("^(%w+)/")==id and Service.soldier(place) then table.insert(places,place) end
	end
	if #places==0 then return end
	if sunk then
		for _,place in places do C.hit(s,place,math.huge) end
	else C.hit(s,places[math.random(#places)],amount) end
	changed()
end

function Service.recover(snapshot,uid,fraction)
	if live() and snapshot==s and C.revive(s,uid,fraction) then changed() return true end
end

function Service.tick(captain,world,list,patrol,dt)
	owner,raft,active=captain,world,patrol
	if not owner then
		if Service.world then Service.world(s,building,raft,nil) end
		return
	end
	local verified=Receipts.read(owner,D)
	if not verified then return end
	if not s or boats~=list or s~=_G.DefenseSave or verifiedOwner~=owner then
		boats,verifiedOwner=list,owner
		initialize(verified)
	end
	if not live() then return end
	for _,id in D.paid do if E.claim(s,id,verified) then revision+=1 end end
	E.unlock(s,day())
	importTools()
	for _,id in {"FireworkBattery","StormBeacon"} do
		if not s.blueprints[id] and Upgrade.isUnlocked(owner,id) then
			s.blueprints[id]=true
			local found=false
			for _,g in s.items do if g.id==id then found=true break end end
			if not found then E.give(s,id) end
			revision+=1
		end
	end
	refreshCrew()
	apply()
	if Service.world then Service.world(s,building,raft,owner) end
	if not building or building.Parent~=raft then building=nil offer() return end
	for p in access do
		local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if not root or not Shop.inside(building,root.Position) then access[p]=nil end
	end
	local master=Service.person("master")
	local figure=building:FindFirstChild("Watch")
	if master and not figure then Rig.figure(building.Base.Master.WorldCFrame,building,"master",building.Base)
	elseif not master and figure then figure:Destroy() end
	if E.step(s,dt,master and master.level,_G.GiveBoat) then revision+=1 end
	local q=s.queue[1]
	local status="Мастерская · "..s.level
	if q then
		local title=(Guns.byId[q.id] or Defs.byId[q.id]).title
		status=title..(q.kind=="ammo" and " ×5" or "")..(master and " · "..math.ceil(q.left).." с" or " · нужен мастер")
	end
	building.Base.Progress.BillboardGui.Status.Text=status
	building:SetAttribute("Level",s.level)
	building:SetAttribute("Master",master and master.name)
end

function Service.sink(id)
	if s then E.sink(s,id) revision+=1 end
end

_G.DefenseVerifiedModel=function(model)
	local uid=model:GetAttribute("DefenseUID")
	local g=s and s.items[uid]
	return live() and models[uid]==model and g and g.id==model:GetAttribute("GunId")
end

_G.DefenseShot=function(model)
	local uid=model:GetAttribute("DefenseUID")
	if not live() or models[uid]~=model then return false end
	local g=s.items[uid]
	if not E.fire(g) then return false end
	model:SetAttribute("LowAmmo",g.ammo<D.guns[g.id].rounds*.5)
	return true
end

_G.DefenseBusy=function(p,uid)
	if p==owner and s then return Service.busy(uid) end
end
_G.DefenseRebel=function(id)
	return s and Service.busy("reserve:"..id)
end
function Service.busy(uid)
	for _,v in s.crew do if v==uid then return true end end
	return false
end

_G.DefenseReward=function(id,p)
	if not live() then return false end
	if D.guns[id] and not D.products[id] then
		E.give(s,id)
		if p and _G.GrantWeaponObtained then task.defer(_G.GrantWeaponObtained,p,id) end
	elseif id=="Part" or id=="Plan" then
		local result=E.loot(s,day(),id=="Plan",math.random)
		if _G.NotifyPlayer then
			task.defer(_G.NotifyPlayer,p or owner,{type="info",title="Склад",body=D.names[result] or "Чертёж · "..Guns.byId[result].title})
		end
	else return false end
	revision+=1
	return true
end

_G.DefenseWreck=function(pos)
	if not live() then return end
	if Service.swimmer and math.random()<C.defs.waterChance then Service.swimmer(s,pos) end
	local p=Instance.new("Part")
	p.Name,p.Size,p.Material="GunSalvage",Vector3.new(2.4,1.8,2),Enum.Material.WoodPlanks
	p.Color,p.Anchored,p.CanCollide=Color3.fromHex("B8793D"),true,false
	p.Position=Vector3.new(pos.X,(workspace:GetAttribute("WaterY") or pos.Y)+.6,pos.Z)
	local prompt=Instance.new("ProximityPrompt")
	prompt.ActionText,prompt.ObjectText,prompt.MaxActivationDistance="Поднять","Оружейный ящик",14
	prompt.Parent=p
	local taken=false
	prompt.Triggered:Connect(function(player)
		local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if taken or not p.Parent or not root or not player:GetAttribute("RaftSaveApplied")
			or not ((root.Position-p.Position).Magnitude<=15) or not live() then return end
		taken=true
		_G.DefenseReward("Part",player)
		if math.random()<.5 then
			local ids={}
			for _,g in s.items do table.insert(ids,D.ammoKey(g.id)) end
			local id=#ids>0 and ids[math.random(#ids)] or "Cannon"
			s.stock[id]+=1
		end
		p:Destroy()
	end)
	p.Parent=workspace
	game:GetService("Debris"):AddItem(p,150)
end

-- Чек лавки исполняется только для того же владельца. Заказанный корпус не продаём повторно.
_G.DefenseKit=function(p,id,deliver)
	if not live() or p~=owner or not D.boats[id] or day()<math.max(6,D.boats[id].day) then return false end
	if boats[id] then return deliver end
	for _,q in s.queue do if q.kind=="boat" and q.id==id then return false end end
	if not deliver then return true end
	return _G.GiveBoat(id)
end

function Service.order(id)
	return s and Defs.commands[s.orders[id]]
end

action=function(kind,a,b,c)
	if not building and kind~="build" then return false end
	local function pay(cost) return Shop.pay(owner,raft,s,cost) end
	if kind=="build" then
		local map,_,flat=grid()
		local cell=map[a]
		if building or not cell then return false end
		local m=Shop.make(CFrame.new(cell.pos)*flat.Rotation)
		if Check.refuseIfBlocked(m,raft,owner) then return false end
		if s.level==0 and not pay(D.levels[1]) then m:Destroy() return false end
		s.level,s.x,s.z=math.max(1,s.level),cell.x,cell.z
		attach(m)
		if site then site:Destroy() site=nil end
		return true
	elseif kind=="command" then
		local index=table.find(Defs.commands,b)
		if not boats[a] or not index then return false end
		s.orders[a]=index
		return true
	elseif kind=="fix" then
		return boats[a] and Service.fix and Service.fix(a)
	elseif kind=="upgrade" then
		if not building or s.level>=3 or not pay(D.levels[s.level+1]) then return false end
		s.level+=1
		return true
	elseif kind=="order" then
		return building and E.order(s,a,b,day(),boats,pay)
	elseif kind=="auto" then
		refreshCrew()
		local free={}
		for uid in roster do if not Service.busy(uid) then free[uid]=true end end
		local function fill(place,gun,specialist)
			if s.crew[place] then return end
			local uid=C.best(free,roster,place,gun)
			if not uid then return end
			local d=C.defs.byId[roster[uid].soldier]
			if specialist and (not d or not C.defs.pilot(d)) then return end
			free[uid]=nil
			if roster[uid].reserve then _G.RebelRoster(roster[uid].reserve) end
			E.assign(s,place,uid)
		end
		if building then fill("master") end
		for _,id in Defs.order do
			if boats[id] and placeAllowed(id.."/GunMount") then
				fill(id.."/driver",nil,true)
				local guns=boats[id].guns
				local gun=Guns.byId[guns.GunMount or guns.GunMount2]
				if gun then fill(id.."/gunner",gun) end
				fill(id.."/driver")
			end
		end
		local posts={}
		for uid in models do table.insert(posts,uid) end
		table.sort(posts,function(a,b)
			local x,y=D.guns[s.items[a].id].level,D.guns[s.items[b].id].level
			return x>y or x==y and a<b
		end)
		for _,uid in posts do fill("raft/"..uid,Guns.byId[s.items[uid].id]) end
		return true
	elseif kind=="crew" then
		refreshCrew()
		local id,role=a:match("^(%w+)/(%w+)$")
		local valid=a=="master" and building or id=="raft" and models[role]
			or boats[id] and (role=="driver" or role=="gunner") and placeAllowed(id.."/GunMount")
		if not valid or b and (not roster[b] or roster[b].down or a=="master" and roster[b].soldier) then return false end
		if b then
			for from,uid in s.crew do
				local boat=from:match("^(%w+)/")
				if uid==b and boats[boat] and not placeAllowed(boat.."/GunMount") then return false end
			end
		end
		if b and roster[b].reserve then _G.RebelRoster(roster[b].reserve) end
		E.assign(s,a,b)
		return true
	elseif kind=="level" then
		local g=s.items[a]
		if not building or not g or g.place or g.broken or not Guns.byId[g.id].robux
			or g.level>=Upgrade.maxLevelsFor(Upgrade.ById[g.id]) or not pay(D.guns[g.id].cost) then return false end
		g.level+=1
		return true
	elseif kind=="repair" then
		local g=s.items[a]
		if not building or not g or not g.broken or g.place and not placeAllowed(g.place) then return false end
		for _,part in D.parts do
			if pay(D.repair(g.id,part)) then g.broken=false return true end
		end
	elseif kind=="move" then
		local g=s.items[a]
		if not g or g.place~=c then return false end
		if b and not E.boat(b) then return false end
		return E.move(s,a,b,placeAllowed)
	elseif kind=="place" then
		local g=s.items[a]
		if not g or g.place~=c or g.broken or models[a] then return false end
		local map,cells,flat=grid()
		local m=Mount.make(Guns.byId[g.id],g.level)
		local replace=b and models[b]
		local cf
		if replace and placeAllowed("raft/"..b) then
			cf=replace.PrimaryPart.CFrame
		elseif b=="edge" then
			-- Координаты плота остаются на сервере. Ищем незанятую крайнюю доску.
			for _,cell in map do
				if not cell.edge then continue end
				local candidate=Mount.snap(cells,flat,cell.pos,0)
				if candidate then
					m:PivotTo(candidate)
					if not Check.blocked(m,raft) then cf=candidate break end
				end
			end
		elseif map[b] then
			cf=Mount.snap(cells,flat,map[b].pos,0)
		end
		if not cf then m:Destroy() return false end
		m:PivotTo(cf)
		if not replace and Check.refuseIfBlocked(m,raft,nil) then return false end
		if not E.move(s,a,"raft/"..a,placeAllowed) then m:Destroy() return false end
		if replace then
			local old=s.items[b]
			s.crew[g.place],s.crew[old.place]=s.crew[old.place],nil
			old.place=nil
			models[b]=nil
			replace:Destroy()
		end
		m:SetAttribute("DefenseUID",a)
		Mount.attach(m,raft,cf)
		models[a]=m
		return true
	end
	return false
end

offer=function()
	if site and site.Parent then return end
	local map,_,flat=grid()
	local m=Shop.make(CFrame.identity)
	for key,cell in map do
		m:PivotTo(CFrame.new(cell.pos)*flat.Rotation)
		if Check.blocked(m,raft) then continue end
		local anchor
		anchor=Shop.offer(raft,cell,function(p)
			local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if not live() or site~=anchor or p~=owner or not root or (root.Position-anchor.WorldPosition).Magnitude>10 then return end
			if action("build",key) then revision+=1
			elseif site then site:Destroy() site=nil end
		end)
		site=anchor
		break
	end
	m:Destroy()
end

local remote=Instance.new("RemoteFunction")
remote.Name="Defense"
remote.OnServerInvoke=function(p,kind,rev,a,b,c)
	if not live() or os.clock()<(last[p] or 0) or not p:GetAttribute("RaftSaveApplied") then return end
	last[p]=os.clock()+.12
	local char=p.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	local hrp=char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health<=0 or not hrp or not raft.PrimaryPart then return end
	if not building or access[p]~=building or not Shop.inside(building,hrp.Position) then access[p]=nil return end
	local map,_,flat=grid()
	local near=false
	for _,cell in map do if (hrp.Position-cell.pos).Magnitude<=12 then near=true break end end
	if not near then return end
	local ok
	if kind~="state" then
		if kind=="build" or p~=owner or rev~=revision or type(a)~="string" or #a>100
			or b~=nil and (type(b)~="string" or #b>100) or c~=nil and type(c)~="string" then return end
		ok=action(kind,a,b,c)==true
		if ok then revision+=1 apply() end
	end
	local coords,bounds={}, {x1=math.huge,x2=-math.huge,z1=math.huge,z2=-math.huge}
	for _,v in map do
		bounds.x1,bounds.x2=math.min(bounds.x1,v.x),math.max(bounds.x2,v.x)
		bounds.z1,bounds.z2=math.min(bounds.z1,v.z),math.max(bounds.z2,v.z)
	end
	for uid,m in models do
		local pos=flat:PointToObjectSpace(m.PrimaryPart.Position)
		coords[uid]={x=pos.X,z=pos.Z}
	end
	return {data=s,revision=revision,owner=p==owner,day=day(),ok=ok,boats=boats,roster=roster,
		built=building~=nil,inv=p==owner and Shop.inventory(owner,raft,s) or {},bounds=bounds,coords=coords}
end
remote.Parent=RS
return Service
