local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local AssetFind = require(RS:WaitForChild("AssetFind"))
local Transfer = require(RS:WaitForChild("ItemTransfer"))
local Burst = require(RS:WaitForChild("LootBurstFX"))
local build = require(script.Parent.HouseFurniture)
local places = require(script.Parent.HouseLootPlaces)
local defs = require(script.Parent.HouseLootDefs)
local Loot = require(script.Parent.HouseLoot)

local Search = {}
local last = setmetatable({}, {__mode="k"})
local icon = {
	Pirate="93617165412571", Ammo="109564189076821", Stone_Axe="112306255674133",
	Revolver="133241956272699", WaterBottle="128612985575989", Pineapple_Bush_Seed="128520746024640",
	Plastic="132919988751848", Nail="82878494424821", Iron_Ingot="72890243946368", Iron_Ore="78456892304314",
	Plank="118108820731466", Rope="78492721752628", Banana="95041000167181", Coconut="120321968340866",
}
local titles = {Harpoon="Острога", Stone_Axe="Каменный топор", Revolver="Револьвер", WaterBottle="Чистая вода", Ammo="Патроны", Pirate="Монеты"}
local function notify(player, title, body)
	if _G.NotifyPlayer then _G.NotifyPlayer(player, {type="info", title=title, body=body}) end
end

local function accessible(player, box, point, site)
	local root = Transfer.liveRoot(player)
	if not root or player.Parent ~= Players or not player:GetAttribute("RaftSaveApplied")
		or not box:IsDescendantOf(workspace) or (root.Position-point).Magnitude > 7 then return false end
	local ray = RaycastParams.new()
	ray.FilterDescendantsInstances = {player.Character, site and box or box.Parent}
	local head = player.Character:FindFirstChild("Head") or root
	return not workspace:Raycast(head.Position,point-head.Position,ray)
end

local function ammunition(player)
	local found, space, revolver = nil, 0, false
	for _, bag in {player.Character,player:FindFirstChildOfClass("Backpack")} do
		for _, tool in bag:GetChildren() do
			if not tool:IsA("Tool") then continue end
			local key = tool.Name:gsub("%s*%b()%s*$",""):gsub("_","")
			if key == "Revolver" then revolver = true elseif key ~= "PirateGun" then continue end
			local cfg = tool:FindFirstChild("Configs")
			local reserve = cfg and cfg:FindFirstChild("ReserveAmmo")
			if not reserve or not reserve:IsA("IntValue") or tool:GetAttribute("Durability")==0 then continue end
			local max = cfg:FindFirstChild("MaxReserveAmmo")
			local limit = (max and max.Value) or (key=="Revolver" and 18 or 9)
			if not found and limit and limit > reserve.Value then
				found, space = reserve, limit-reserve.Value
			end
		end
	end
	return found, space, revolver
end

local function give(player, item, amount, reserve, position)
	if item == "Empty" then return true end
	if item == "Ammo" then
		reserve.Value += amount
	elseif item == "Pirate" then
		if not _G.AddPirate then return false end
		_G.AddPirate(player,amount)
	elseif item == "WaterBottle" or item == "Revolver" or item == "Stone_Axe" or item == "Harpoon" then
		if not (_G.HasFreeToolSlot and _G.HasFreeToolSlot(player) and player:FindFirstChildOfClass("Backpack")) then return false end
		if item=="WaterBottle" then return _G.GiveWaterBottle and _G.GiveWaterBottle(player) end
		local template = AssetFind.find(item)
		if not (template and template:IsA("Tool") and _G.GiveToolOrDrop) then return false end
		local tool = template:Clone()
		if item=="Revolver" then
			-- Без RevInit при первом экипировании сервер добавил бы 6 + 18 патронов.
			local cfg = tool:FindFirstChild("Configs") or Instance.new("Folder")
			cfg.Name, cfg.Parent = "Configs", tool
			for key, n in {Ammo=1, ReserveAmmo=0, MagSize=6} do
				local v = cfg:FindFirstChild(key) or Instance.new("IntValue")
				v.Name, v.Value, v.Parent = key, n, cfg
			end
			tool:SetAttribute("RevInit",true)
		end
		_G.GiveToolOrDrop(player,tool,position)
	else
		if not (_G.GetInventoryCapacity and _G.AddResourceToInventory)
			or _G.GetInventoryCapacity(player,item)<amount then return false end
		return _G.AddResourceToInventory(player,item,amount,position)==amount
	end
	return true
end

local function reveal(box, joints, item, def, y)
	for joint, goal in joints do
		TweenService:Create(joint,TweenInfo.new(.43,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{C0=goal}):Play()
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://9120242265" -- Water_Chest_Opti.Open
	sound.Volume, sound.RollOffMaxDistance, sound.Parent = .55, 24, box
	sound:Play()
	Debris:AddItem(sound,4)
	if item == "Empty" then return end
	task.delay(.38,function()
		if not box.Parent then return end
		local image = icon[item] and "rbxassetid://"..icon[item]
		if not image then
			local tool=AssetFind.find(item)
			image=tool and tool:IsA("Tool") and tool.TextureId
			if not image or image=="" then return end
		end
		local marker = Instance.new("Attachment")
		marker.Position = Vector3.new(0,y-def.h/2+.38,def.d/2)
		marker.Parent = box
		local gui = Instance.new("BillboardGui")
		gui.Size, gui.Adornee, gui.Parent = UDim2.fromScale(.88,.88), marker, marker
		local pic = Instance.new("ImageLabel")
		pic.BackgroundTransparency, pic.Image = 1, image
		pic.Size, pic.Parent = UDim2.fromScale(1,1), gui
		task.wait(.5)
		marker:Destroy()
		if box.Parent then Burst.play(box,{image},{heightOffset=y-def.h/2}) end
	end)
end

local function bind(island, slot, count, box, joints, y)
	local id, kind = slot[1], slot[2]
	local def = defs[kind]
	local hit = Instance.new("Attachment")
	hit.Position = Vector3.new(0,0,def.d/2+.1)
	hit.Parent = box
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = "Обыскать", def.label
	prompt.HoldDuration, prompt.MaxActivationDistance = def.hold, 6
	prompt.RequiresLineOfSight, prompt.Parent = true, hit
	local holds = setmetatable({}, {__mode="k"})
	local state = {}
	prompt.PromptButtonHoldBegan:Connect(function(player)
		local now = os.clock()
		if now-(last[player] or 0)<.28 then return end
		last[player] = now
		if accessible(player,box,hit.WorldPosition) then holds[player] = now end
	end)
	prompt.Triggered:Connect(function(player)
		local started, now = holds[player], os.clock()
		holds[player] = nil
		if not started or now-started<def.hold-.09 or now-started>def.hold+2
			or not accessible(player,box,hit.WorldPosition) then return end
		local item, amount
		local success = Loot.claim(state,function()
			if not state.item then
				local day = _G.GetDayCount and _G.GetDayCount() or 1
				state.item, state.amount = Loot.roll(kind,island.Name,day,#Players:GetPlayers(),count,math.random)
			end
			local reserve, space, hasRevolver = ammunition(player)
			item, amount = Loot.resolve(state.item,state.amount,space,hasRevolver)
			-- Инвентарь и флаг меняются до анимации, без паузы между ними.
			return give(player,item,amount,reserve,hit.WorldPosition)
		end)
		if not success then
			if not state.searched and not state.busy then notify(player,"Не удалось забрать","Освободи место в рюкзаке и попробуй снова.") end
			return
		end
		island:SetAttribute("SearchedFurniture",Loot.mark(island:GetAttribute("SearchedFurniture"),id))
		prompt:Destroy()
		if _G.OnQuestEvent then pcall(_G.OnQuestEvent,player,"searched:Furniture",1) end
		if _G.DefenseReward and kind=="Arms" and Loot.pirate[island.Name] then
			_G.DefenseReward(math.random()<.5 and "Plan" or "Part",player)
		end
		reveal(box,joints,item,def,y)
		if _G.PirateIslandShot then _G.PirateIslandShot(box.Position,18) end
		if item=="Empty" then notify(player,def.label,"Здесь пусто.")
		elseif titles[item] then notify(player,titles[item],"Найдено: "..amount) end
		local note = Loot.notes[island.Name]
		if note and item~="Empty" and math.random()<.14 then notify(player,"Старая записка",note) end
	end)
end

local cache
function Search.populate(island, authored)
	local markers=island:FindFirstChild("Markers")
	if markers and (markers:FindFirstChild("DenSite") or markers:FindFirstChild("CampSite"))
		and require(script.Parent.SiteLayout).DENS_ENABLED then return end
	local slots = places[island.Name]
	if not slots or island:FindFirstChild("Searchables") then return end
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Searchables", island
	local searched = Loot.read(island:GetAttribute("SearchedFurniture"))
	for _, slot in slots do
		local id, kind, variant = slot[1], slot[2], slot[3]
		if kind=="Cache" and not cache then
			local source = _G.ShoalIslandTemplate and _G.ShoalIslandTemplate() or RS:FindFirstChild("Sandy_Shoal_Island",true)
			cache = source and source:FindFirstChild("ChestTemplate",true)
			if not cache then warn("[HouseSearch] Нет шаблона сундука отмели") continue end
		end
		local model = Instance.new("Model")
		model.Name = kind.."_"..id
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local origin = authored*CFrame.new(table.unpack(slot,4))
		local box, joints, y = build(model,origin,kind,defs[kind],variant,searched[id],cache)
		if not searched[id] then bind(island,slot,#slots,box,joints,y) end
		model.Parent = folder
	end
end

local siteLabels={chest="Сундук",guns="Оружейный ящик",rack="Стойка оружия",
	safe="Сейф",ammo="Патроны",crate="Ящик припасов"}

function Search.site(island, model, origin, def, seed, day, players)
	local den=require(script.Parent.DenLoot)
	local rewards=den.roll(def,Loot,day,players,seed)
	if _G.DefenseReward then
		for i,slot in def.loot do
			if slot.kind=="guns" then table.insert(rewards[i],{"GunSupply",1}) end
		end
	end
	local searched=Loot.read(island:GetAttribute("SearchedFurniture"))
	for i,slot in def.loot do
		local kind=slot.kind
		if kind=="captive" then continue end
		local complete=true
		for j in rewards[i] do
			if not searched[1000+i*10+j] then complete=false break end
		end
		if complete then continue end
		local pos=origin*Vector3.new(table.unpack(slot.p))
		local box,best
		for j,b in def.colliders do
			local dist=(Vector3.new(b[1],b[2]-b[5]/2,b[3])-Vector3.new(table.unpack(slot.p))).Magnitude
			if not best or dist<best then best,box=dist,model:FindFirstChild("Box_"..j) end
		end
		local hit=Instance.new("Attachment")
		hit.Position=box.CFrame:PointToObjectSpace(pos+Vector3.yAxis*math.min(2,box.Size.Y*.8))
		hit.Parent=box
		local prompt=Instance.new("ProximityPrompt")
		prompt.ObjectText=siteLabels[kind]
		prompt.RequiresLineOfSight,prompt.MaxActivationDistance=false,6
		local function lock()
			local locked=kind=="safe" and not island:GetAttribute("DenKey")
			prompt.ActionText=locked and "Взломать с шумом" or kind=="safe" and "Открыть ключом" or "Обыскать"
			prompt.HoldDuration=locked and 12 or 1
		end
		lock()
		local key
		if kind=="safe" then key=island:GetAttributeChangedSignal("DenKey"):Connect(lock) end
		local holds,state=setmetatable({}, {__mode="k"}),{}
		prompt.PromptButtonHoldBegan:Connect(function(player)
			local now=os.clock()
			if now-(last[player] or 0)<.28 or not accessible(player,box,hit.WorldPosition,true) then return end
			last[player]=now
			local hold={start=now,duration=prompt.HoldDuration}
			holds[player]=hold
			if hold.duration==12 then
				task.spawn(function()
					while holds[player]==hold and os.clock()-now<12 and prompt.Parent do
						if not accessible(player,box,hit.WorldPosition,true) then holds[player]=nil break end
						if _G.PirateIslandShot then _G.PirateIslandShot(hit.WorldPosition,60) end
						local sound=Instance.new("Sound")
						sound.SoundId,sound.RollOffMaxDistance,sound.Parent="rbxassetid://9120242265",50,box
						sound:Play()
						Debris:AddItem(sound,2)
						task.wait(1)
					end
				end)
			end
		end)
		prompt.PromptButtonHoldEnded:Connect(function(player)
			local h=holds[player]
			if h and os.clock()-h.start<h.duration-.09 then holds[player]=nil end
		end)
		prompt.Triggered:Connect(function(player)
			local h=holds[player]
			holds[player]=nil
			if not h or os.clock()-h.start<h.duration-.09 or os.clock()-h.start>h.duration+2
				or not accessible(player,box,hit.WorldPosition,true) then return end
			local shown
			local success=den.take(state,rewards[i],i,Loot,island,function(id,n)
				if id=="GunSupply" then
					shown=id
					return _G.DefenseReward(math.random()<.5 and "Plan" or "Part",player)
				end
				local reserve,space,has=ammunition(player)
				if (id=="Ammo" or id=="Revolver" and has) and space==0 then id,n="Coconut",1 end
				id,n=Loot.resolve(id,n,space,has)
				if not give(player,id,n,reserve,hit.WorldPosition) then return false end
				shown=id
				if titles[id] then pcall(notify,player,titles[id],"Найдено: "..n) end
				return true
			end)
			if not success then
				if not state.searched and not state.busy then notify(player,"Не удалось забрать","Освободи место в рюкзаке.") end
				return
			end
			if key then key:Disconnect() end
			prompt:Destroy()
			if _G.OnQuestEvent then pcall(_G.OnQuestEvent,player,"searched:Furniture",1) end
			reveal(box,{},shown,{h=box.Size.Y,d=box.Size.Z},box.Size.Y)
			if shown=="Empty" then notify(player,siteLabels[kind],"Здесь пусто.") end
			if _G.PirateIslandShot then _G.PirateIslandShot(box.Position,18) end
		end)
		prompt.Parent=hit
	end
end

return Search
