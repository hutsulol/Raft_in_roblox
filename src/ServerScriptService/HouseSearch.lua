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
local titles = {Stone_Axe="Каменный топор", Revolver="Револьвер", WaterBottle="Чистая вода", Ammo="Патроны", Pirate="Монеты"}
local function notify(player, title, body)
	if _G.NotifyPlayer then _G.NotifyPlayer(player, {type="info", title=title, body=body}) end
end

local function accessible(player, box, point)
	local root = Transfer.liveRoot(player)
	if not root or player.Parent ~= Players or not player:GetAttribute("RaftSaveApplied")
		or not box:IsDescendantOf(workspace) or (root.Position-point).Magnitude > 7 then return false end
	local ray = RaycastParams.new()
	ray.FilterDescendantsInstances = {player.Character, box.Parent}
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
	elseif item == "WaterBottle" or item == "Revolver" or item == "Stone_Axe" then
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
		local image = "rbxassetid://"..icon[item]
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

return Search
