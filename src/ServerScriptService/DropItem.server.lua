local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Bricks = require(ReplicatedStorage:WaitForChild("Bricks"))
local Players = game:GetService("Players")
local Transfer = require(ReplicatedStorage:WaitForChild("ItemTransfer"))
local ItemNames = require(ReplicatedStorage:WaitForChild("ItemNamesRu"))
local SafeNumber = require(game:GetService("ServerScriptService"):WaitForChild("SafeNumber"))   -- числа от клиента (NaN/inf)

local dropEvent = Instance.new("RemoteEvent")
dropEvent.Name = "DropItem"
dropEvent.Parent = ReplicatedStorage

local pickupEvent = Instance.new("RemoteEvent")
pickupEvent.Name = "PickupDroppedItem"
pickupEvent.Parent = ReplicatedStorage

-- Map resource names to their 3D template names in ReplicatedStorage.
-- Missing entries fall through to FALLBACK_TEMPLATE below. The template
-- lookup tries a top-level `FindFirstChild` first and then a recursive
-- search, so templates nested inside folders (ReplicatedStorage.Fish,
-- ReplicatedStorage.MainModule, etc.) resolve without hard-coding paths.
local RESOURCE_TEMPLATES = {
	Log        = "Log",
	Plastic    = "plastic_model",
	Stone      = "stone",
	Iron_Ore   = "iron_model",
	Iron_Ingot = "box_model",
	Plank      = "plank",
	Leaves     = "leaves",
	-- Craftable / dug resources introduced after the initial set. They
	-- may not have dedicated 3D models yet; if the named template can't
	-- be found, the lookup silently falls back to FALLBACK_TEMPLATE so
	-- they still drop as a generic box until proper art is added.
	-- ⚠️ ВЕРЁВКА — В КОРОБКЕ. Своей модели у неё нет, а поиск по имени «Rope»
	-- находил чужую деталь (длинный канат из другой модели) — на плоту
	-- выброшенная верёвка висела палкой через полкарты.
	Rope       = "box_model",
	Sand       = "Sand",
	Clay       = "Clay",
	Wet_Brick  = "Wet_Brick",
	Dry_Brick  = "Dry_Brick",
	-- Fish (templates live in ReplicatedStorage.Fish, which the lookup
	-- below searches recursively so the space-in-name children resolve).
	Blue_Fish       = "Blue Fish",
	Carp_Fish       = "Carp Fish",
	Fish_Bones      = "Fish Bones",
	Foil_Fish       = "Foil Fish",
	Jelly_Fish      = "Jelly Fish",
	Legendary_Fish  = "Legendary Fish",
	Seabass_Fish    = "Seabass Fish",
	Tilapia_Fish    = "Tilapia Fish",
	Meat            = "Meat",
	-- Овощи с грядки: 3D-модели названы с префиксом Raft_, ключ ресурса — без
	-- него. Без этой пары выброшенная свёкла падала бы обычной коробкой-заглушкой.
	-- Держать равным FOOD_MODEL_NAMES в FoodSystem и FOOD_TEMPLATES в GrillSystem.
	Potato          = "Raft_potato",
	Beet            = "Raft_beet",
	-- Inventory resource is spelled correctly ("Rubbish") but the
	-- 3D template in ServerStorage.Resourses is named "Rubbsih"
	-- (author typo). Map through here instead of renaming the asset.
	Rubbish         = "Rubbsih",
	-- Новые ресурсы: имена моделей как у их спавнеров/крафта. Чего нет в
	-- ReplicatedStorage — упадёт коробкой-заглушкой, но ВЫБРОСИТСЯ.
	Compost         = "compost",
	Seaweed         = "Seaweed",
	Glue            = "Glue",
	Nail            = "Nail",
	Wool            = "Wool",
	Banana          = "Banana",
	Coconut         = "Coconut",
	Pineapple       = "Pineapple",
	Pineapple_Bush_Seed = "Pineapple_Bush_Seed",
	Chicken_drumstick = "Chicken_drumstick",
	Chicken_feather = "Chicken_feather",
	Cow_Hide        = "Cow_Hide",
	DivingMask      = "DivingMask",
}
-- Cooked fish ("<fish>_Cooked") re-drop using the same fish model as
-- their raw counterpart, so dropping a cooked fish from the inventory
-- spawns the fish (not the fallback box).
setmetatable(RESOURCE_TEMPLATES, {
	__index = function(t, k)
		if type(k) == "string" and #k > 7 and k:sub(-7) == "_Cooked" then
			return rawget(t, k:sub(1, #k - 7))
		end
		return nil
	end,
})

-- Known resource names (items stored as counts in inventory, not as
-- Tool instances in the backpack). Anything not in this set is handled
-- through the tool-drop branch below. Keep this list in sync with
-- ResourceSpawner.server.lua's `GetInventory` defaults and the client
-- inventory's RESOURCE_ICONS table.
local RESOURCE_ITEMS = {
	Log        = true,
	Plastic    = true,
	Stone      = true,
	Iron_Ore   = true,
	Iron_Ingot = true,
	Plank      = true,
	Leaves     = true,
	Rope       = true,
	Sand       = true,
	Clay       = true,
	Wet_Brick  = true,
	Dry_Brick  = true,
	Blue_Fish       = true,
	Carp_Fish       = true,
	Fish_Bones      = true,
	Foil_Fish       = true,
	Jelly_Fish      = true,
	Legendary_Fish  = true,
	Seabass_Fish    = true,
	Tilapia_Fish    = true,
	Meat            = true,
	Rubbish         = true,
}
-- Cooked fish behave as stackable resources just like their raw form.
setmetatable(RESOURCE_ITEMS, {
	__index = function(_, k)
		if type(k) == "string" and #k > 7 and k:sub(-7) == "_Cooked" then
			return true
		end
		return nil
	end,
})

-- Fallback template for any unmapped items (tools, etc.)
local FALLBACK_TEMPLATE = "box_model"

-- Shared helper: find a template by name, top-level first and then
-- recursively. Mirrors InventoryCrafting.server.lua so tools stored
-- inside subfolders (e.g. ReplicatedStorage.MainModule.FishingRod) are
-- picked up for both the physical drop and the pickup restore.
-- true if `inst` sits inside one of the WORLD-EVENT templates (Island_1/2/3, Radiation_event live
-- in ReplicatedStorage for WorldEventSpawner and are full of DECOR named like resources — a broken
-- ocean "Leaves" used to spawn its overflow drop as the ISLAND's decor leaves picked up by the old
-- recursive search)
local function insideWorldTemplate(inst)
	local p = inst.Parent
	while p and p ~= ReplicatedStorage and p ~= ServerStorage do
		if p.Name:match("^Island") or p.Name == "Radiation_event" then return true end
		p = p.Parent
	end
	return false
end

local function findTemplate(name)
	if type(name) ~= "string" or name == "" then return nil end
	local t = ReplicatedStorage:FindFirstChild(name)
	if not t then
		-- recursive + case-insensitive, but NEVER grab decor from inside the island/event templates
		local lower = name:lower()
		for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
			if d.Name:lower() == lower and (d:IsA("Model") or d:IsA("BasePart") or d:IsA("Tool"))
				and not insideWorldTemplate(d) then
				t = d
				break
			end
		end
	end
	-- Some resource templates live in ServerStorage.Resourses (e.g. the
	-- Rubbish model). Server-side drops can clone from anywhere, so
	-- fall through to that folder before giving up.
	if not t then
		local resourcesFolder = ServerStorage:FindFirstChild("Resourses")
		if resourcesFolder then
			t = resourcesFolder:FindFirstChild(name, true)
		end
	end
	if not t then
		t = ServerStorage:FindFirstChild(name, true)
	end
	return t
end

local DROP_COOLDOWN = 0.3
local DROPPED_LIFETIME = 120
local MAX_DROP_DISTANCE = 80
local PICKUP_DISTANCE = 15
local lastDropTime = {}
local TILAPIA_RAW_TEXTURE_ID = "rbxassetid://711628404"
local TILAPIA_COOKED_TEXTURE_ID = "rbxassetid://121725790433759"
local LEGENDARY_RAW_TEXTURE_ID = "http://www.roblox.com/asset/?id=155812542"
local LEGENDARY_COOKED_TEXTURE_ID = "rbxassetid://138934138408588"
local LEGENDARY_RAW_TEXTURE_NUM = "155812542"
local LEGENDARY_COOKED_TEXTURE_NUM = "138934138408588"

-- Spawn a physical dropped-item in the world near the player. Shared
-- between the explicit "drop from inventory" event and the
-- inventory-full overflow path (_G.SpawnResourceDrop below). Caller is
-- responsible for any inventory / tool bookkeeping before calling this.
local function spawnPhysicalDrop(player, itemName, amount, isToolDrop, dropPosition)
	if type(itemName) ~= "string" or itemName == "" then return nil end
	amount = tonumber(amount) or 0
	if amount <= 0 then return nil end

	local char = player and player.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end

	-- Find the template. Resources prefer their mapped name and fall
	-- back to FALLBACK_TEMPLATE; tool drops use the fallback box.
	local templateName = RESOURCE_TEMPLATES[itemName] or FALLBACK_TEMPLATE
	local brick = Bricks.isBrick(itemName)
	local harpoon = isToolDrop and itemName == "Harpoon"
	local template
	if harpoon then
		-- Отдельная оболочка для физики и луча подбора. Сам Tool хранится в AttachedTools.
		template = Instance.new("Model")
		template.Name = "HarpoonDrop"
		local handle = require(ReplicatedStorage.HarpoonModel).handle(template)
		handle.Size, handle.CanQuery = Vector3.new(.45, .46, 6.34), true
		template.PrimaryPart = handle
	elseif brick then
		template = Bricks.model(itemName=="Dry_Brick")
	else
		template = findTemplate(templateName)
	end
	if not template then
		template = findTemplate(FALLBACK_TEMPLATE)
	end
	if not template then return nil end

	-- Determine spawn position
	local spawnPos
	if typeof(dropPosition) == "Vector3"
		and (dropPosition - hrp.Position).Magnitude < MAX_DROP_DISTANCE then
		spawnPos = dropPosition + Vector3.new(0, 2, 0)
	else
		local lookDir = hrp.CFrame.LookVector
		spawnPos = hrp.Position + lookDir * 4 + Vector3.new(0, -1, 0)
	end

	local clone = if brick or harpoon then template else template:Clone()

	if clone:IsA("Model") and not clone.PrimaryPart then
		local first = clone:FindFirstChildWhichIsA("BasePart")
		if first then
			clone.PrimaryPart = first
		end
	end

	clone:SetAttribute("ResourceType", itemName)
	clone:SetAttribute("ResourceAmount", amount)
	clone:SetAttribute("IsToolDrop", isToolDrop and true or false)
	clone:SetAttribute("DropperUserId", player.UserId)

	-- Fish ship with both a "raw" and a "cooked" Decal authored visible,
	-- which overlap. Show only the one matching this drop's state so the
	-- fish looks raw (or cooked, if it's already a "_Cooked" variant).
	-- Names are normalized (trim + lowercase) because the raw decal is
	-- authored as " raw" with a leading space.
	local isCookedFish = itemName:sub(-7) == "_Cooked"
	for _, d in clone:GetDescendants() do
		if d:IsA("Decal") or d:IsA("Texture") then
			local n = (d.Name:gsub("[%s_]+", "")):lower()
			if n:find("raw", 1, true) then
				d.Transparency = isCookedFish and 1 or 0
			elseif n:find("cooked", 1, true) then
				d.Transparency = isCookedFish and 0 or 1
			end
		end
	end
	-- Mesh-authored fish need explicit raw/cooked texture enforcement,
	-- otherwise a stale authored texture can make a raw drop look cooked
	-- (or vice versa).
	for _, d in clone:GetDescendants() do
		if d:IsA("MeshPart") then
			if isCookedFish then
				if d.TextureID == TILAPIA_RAW_TEXTURE_ID then
					d.TextureID = TILAPIA_COOKED_TEXTURE_ID
				elseif type(d.TextureID) == "string" and d.TextureID:find(LEGENDARY_RAW_TEXTURE_NUM, 1, true) then
					d.TextureID = LEGENDARY_COOKED_TEXTURE_ID
				end
			else
				if d.TextureID == TILAPIA_COOKED_TEXTURE_ID then
					d.TextureID = TILAPIA_RAW_TEXTURE_ID
				elseif type(d.TextureID) == "string" and d.TextureID:find(LEGENDARY_COOKED_TEXTURE_NUM, 1, true) then
					d.TextureID = LEGENDARY_RAW_TEXTURE_ID
				end
			end
		elseif d:IsA("SpecialMesh") then
			if isCookedFish then
				if type(d.TextureId) == "string" and d.TextureId:find(LEGENDARY_RAW_TEXTURE_NUM, 1, true) then
					d.TextureId = LEGENDARY_COOKED_TEXTURE_ID
				end
			else
				if type(d.TextureId) == "string" and d.TextureId:find(LEGENDARY_COOKED_TEXTURE_NUM, 1, true) then
					d.TextureId = LEGENDARY_RAW_TEXTURE_ID
				end
			end
		end
	end
	if isCookedFish then
		clone:SetAttribute("Cooked", true)

		-- Cooked fish are "dead"/static; disable any authored movement
		-- scripts (flop/alive logic) so they don't animate on the ground.
		for _, d in clone:GetDescendants() do
			if d:IsA("Script") or d:IsA("LocalScript") then
				d.Disabled = true
			end
		end
	end

	-- Strip "Resource" tags and add "DroppedItem" BEFORE parenting to
	-- workspace. This closes the race window where a client could detect
	-- the clone with a stale "Resource" tag and fire CollectResource,
	-- bypassing the empty-slot pickup check.
	CollectionService:RemoveTag(clone, "Resource")
	for _, desc in clone:GetDescendants() do
		CollectionService:RemoveTag(desc, "Resource")
	end
	CollectionService:AddTag(clone, "DroppedItem")

	clone:PivotTo(CFrame.new(spawnPos))
	clone.Parent = workspace

	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") and (not harpoon or part == clone.PrimaryPart) then
			part.Anchored = false
			part.CanCollide = true
			part.Massless = true
			part:SetNetworkOwner(nil)
		end
	end
	-- Also handle the clone itself if it's a BasePart (not a Model)
	if clone:IsA("BasePart") then
		clone.Anchored = false
		clone.CanCollide = true
		clone.Massless = true
		clone:SetNetworkOwner(nil)
	end

	-- Inherit the raft's velocity so the item stays with the raft long
	-- enough to be detected by on-raft systems (e.g. sawmill log polling).
	local raft = workspace:FindFirstChild("Raft")
	local primaryClonePart = clone:IsA("BasePart") and clone or (clone:IsA("Model") and clone.PrimaryPart)
	if raft and raft.PrimaryPart and primaryClonePart then
		primaryClonePart.AssemblyLinearVelocity = raft.PrimaryPart.AssemblyLinearVelocity
	end

	task.delay(DROPPED_LIFETIME, function()
		if clone and clone.Parent then
			clone:Destroy()
		end
	end)

	return clone
end

-- Exposed so the inventory-add path can overflow directly to the world
-- without routing through the drop event.
_G.SpawnResourceDrop = function(player, itemName, amount, dropPosition)
	if not player:GetAttribute("RaftSaveApplied") then return end
	return spawnPhysicalDrop(player, itemName, amount, false, dropPosition)
end

-- Hide / reveal helpers for tools attached to a drop model. Tool
-- BaseParts still render in Workspace folders; if we left them visible
-- they'd clip through the box visual. Same pattern SmallContainerSystem
-- uses for chest storage.
local TOOL_DROP_HIDDEN_TAG = "DropHidden"

local function hideAttachedTool(tool)
	if tool:GetAttribute(TOOL_DROP_HIDDEN_TAG) then return end
	tool:SetAttribute(TOOL_DROP_HIDDEN_TAG, true)
	for _, d in tool:GetDescendants() do
		if d:IsA("BasePart") then
			d:SetAttribute("__dt", d.Transparency)
			d:SetAttribute("__dc", d.CanCollide)
			d:SetAttribute("__dq", d.CanQuery)
			d:SetAttribute("__dh", d.CanTouch)
			d:SetAttribute("__da", d.Anchored)
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Anchored = true
		end
	end
end

local function revealAttachedTool(tool)
	if not tool:GetAttribute(TOOL_DROP_HIDDEN_TAG) then return end
	tool:SetAttribute(TOOL_DROP_HIDDEN_TAG, nil)
	for _, d in tool:GetDescendants() do
		if d:IsA("BasePart") then
			local t = d:GetAttribute("__dt")
			local c = d:GetAttribute("__dc")
			local q = d:GetAttribute("__dq")
			local h = d:GetAttribute("__dh")
			local a = d:GetAttribute("__da")
			if t ~= nil then d.Transparency = t; d:SetAttribute("__dt", nil) end
			if c ~= nil then d.CanCollide = c; d:SetAttribute("__dc", nil) end
			if q ~= nil then d.CanQuery = q; d:SetAttribute("__dq", nil) end
			if h ~= nil then d.CanTouch = h; d:SetAttribute("__dh", nil) end
			if a ~= nil then d.Anchored = a; d:SetAttribute("__da", nil) end
		end
	end
end

-- Parent the Tool into the player's Backpack if there's a free slot.
-- Otherwise spawn a physical drop carrying THIS exact Tool instance so
-- pickup restores it intact — important for placeable stubs that have
-- no template in ReplicatedStorage. Returns true if the tool went into
-- Backpack, false if it dropped to the world.
_G.GiveToolOrDrop = function(player, tool, dropPosition)
	if not player:GetAttribute("RaftSaveApplied") then return false end
	if not tool or not tool:IsA("Tool") then return false end
	local backpack = player:FindFirstChild("Backpack")
	local hasSlot = _G.HasFreeToolSlot and _G.HasFreeToolSlot(player)
	if backpack and hasSlot then
		tool.Parent = backpack
		return true
	end

	local drop = spawnPhysicalDrop(player, tool.Name, 1, true, dropPosition)
	if not drop then
		-- No drop template available — last resort, drop into Backpack
		-- anyway so the item isn't destroyed.
		if backpack then tool.Parent = backpack end
		return false
	end

	local attached = drop:FindFirstChild("AttachedTools")
	if not attached then
		attached = Instance.new("Folder")
		attached.Name = "AttachedTools"
		attached.Parent = drop
	end
	hideAttachedTool(tool)
	tool.Parent = attached
	drop:SetAttribute("HasAttachedTool", true)
	return false
end

--[[ ⚠️ ИНСТРУМЕНТ ИЩЕМ ПО БАЗОВОМУ ИМЕНИ, А НЕ ТОЛЬКО ПО ТОЧНОМУ.
     Кружка при наполнении переименовывается: «Cup» → «Cup (Fresh Water)» /
     «Cup (Saltwater)» (ThirstSystem.setCupState), а слот хотбара шлёт серверу
     базовое «Cup». Строгий FindFirstChild не находил тул — сервер молча
     выходил, кружка оставалась в руках, иконка возвращалась в инвентарь.
     Совпадением считаем: точное имя, атрибут CupBase, либо имя вида
     «<имя> (…)». Сначала смотрим в руках, потом в рюкзаке. ]]
local function toolMatches(tool, itemName)
	if not (tool and tool:IsA("Tool")) then return false end
	if tool.Name == itemName then return true end
	if tool:GetAttribute("CupBase") == itemName then return true end
	return tool.Name:sub(1, #itemName + 2) == itemName .. " ("
end
local function findOwnedTool(player, char, itemName)
	if char then
		for _, t in ipairs(char:GetChildren()) do
			if toolMatches(t, itemName) then return t end
		end
	end
	local backpack = player:FindFirstChild("Backpack")
	if backpack then
		for _, t in ipairs(backpack:GetChildren()) do
			if toolMatches(t, itemName) then return t end
		end
	end
	return nil
end

-- Одна очередь действий с предметом: выброс и передача в одном кадре
-- не должны захватить второй одноимённый тул или соседний стак.
local function beginDrop(player)
	local now = tick()
	if lastDropTime[player] and now - lastDropTime[player] < DROP_COOLDOWN then return false end
	lastDropTime[player] = now
	return true
end

local handOver = Instance.new("RemoteEvent")
handOver.Name = "HandOverItem"
handOver.Parent = ReplicatedStorage
handOver.OnServerEvent:Connect(function(player, character, target, expected, index)
	if character ~= player.Character or typeof(target) ~= "Instance" or not target:IsA("Model") then return end
	local receiver = Players:GetPlayerFromCharacter(target)
	if not receiver or receiver.Character ~= target or not _G.TransferHeldItem or not beginDrop(player) then return end
	local name, amount, reason = _G.TransferHeldItem(player, receiver, expected, index)
	if not _G.NotifyPlayer then return end
	if not name then
		if reason then _G.NotifyPlayer(player, { type = "warn", title = reason, duration = 2 }) end
		return
	end
	local label = ItemNames.lookup(name) or "Предмет"
	if amount > 1 then label ..= " ×" .. amount end
	_G.NotifyPlayer(player, { type = "success", title = "Передано игроку " .. receiver.DisplayName, body = label, duration = 2 })
	_G.NotifyPlayer(receiver, { type = "success", title = "Получено от " .. player.DisplayName, body = label, duration = 2 })
end)

dropEvent.OnServerEvent:Connect(function(player, itemName, dropCount, dropPosition)
	if not player:GetAttribute("RaftSaveApplied") then return end
	local droppedTool = nil   -- тул, который уедет внутри дропа (см. ниже)
	if type(itemName) ~= "string" then return end
	if typeof(dropPosition) ~= "Vector3" then dropPosition = nil end

	-- ⚠️ NaN: `type(NaN) == "number"`, и math.clamp/math.floor его пропускали —
	-- проверка «хватает ли» ниже становилась ложной, счётчик ресурса — NaN,
	-- то есть бесконечным (аудит, п.1). SafeNumber отсекает NaN/inf.
	dropCount = SafeNumber.count(dropCount, 1, 30, true)
	if not dropCount then return end
	if dropPosition and not (SafeNumber.isFinite(dropPosition.X) and SafeNumber.isFinite(dropPosition.Y)
		and SafeNumber.isFinite(dropPosition.Z)) then
		dropPosition = nil
	end

	-- Cooldown
	if not beginDrop(player) then return end

	local char = player.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	--[[ ⚠️ ИНСТРУМЕНТ С ТАКИМ ИМЕНЕМ ВАЖНЕЕ РЕСУРСА. «Cup» — и предмет-ресурс
	     в списке крафта, и имя тула кружки (с водой или без). Запрос на выброс
	     кружки из рук уходил в ветку ресурса, ресурса «Cup» в инвентаре нет — и
	     сервер молча выходил: кружка оставалась в руках, иконка возвращалась.
	     Если у игрока есть Tool с этим именем — выбрасываем именно его. ]]
	-- Получение инвентаря при первом входе может ждать DataStore.
	-- После ожидания заново проверяем владельца и только тогда ищем тул.
	local invNow = _G.GetInventory and _G.GetInventory(player)
	if player.Character ~= char or player.Parent ~= Players then return end
	local ownedTool = findOwnedTool(player, char, itemName)
	--[[ ⚠️ РЕСУРС — ЭТО ТО, ЧТО ЛЕЖИТ СЧЁТЧИКОМ В ИНВЕНТАРЕ, А НЕ ТОЛЬКО СПИСОК ВЫШЕ.
	     Список RESOURCE_ITEMS отставал от InventoryManager на каждый новый ресурс:
	     водоросли, картошка, свёкла, компост, клей, гвозди, фрукты, шерсть шли в
	     ветку тулов, тула с таким именем нет — и сервер молча выходил, предмет
	     «не выкидывался». Теперь спрашиваем сам инвентарь: есть счётчик по этому
	     имени — ресурс. Список остаётся запасным на случай нулевого счётчика. ]]
	local counted = invNow and type(invNow[itemName]) == "number"
	local isResource = (RESOURCE_ITEMS[itemName] or counted) and not ownedTool

	if isResource then
		local inv = _G.GetInventory and _G.GetInventory(player)
		if not inv then return end
		if (inv[itemName] or 0) < dropCount then return end
		if _G.RemoveResourceFromInventory then
			_G.RemoveResourceFromInventory(player, itemName, dropCount)
		else
			inv[itemName] = inv[itemName] - dropCount
		end
	else
		-- Tool drop: find and remove the tool from backpack or character
		local tool = ownedTool or findOwnedTool(player, char, itemName)
		-- Последний удар ещё доигрывается. Пустой дроп выдал бы целый тул из шаблона.
		if tool and not Transfer.canDrop(tool) then
			if _G.SendInventory then _G.SendInventory(player) end
			return
		end
		if not tool then
			print(("[DropItem] %s: тул «%s» не найден ни в руках, ни в рюкзаке — выброс отменён"):format(player.Name, itemName))
			return
		end
		--[[ ⚠️ НЕ УНИЧТОЖАЕМ — ПРИКРЕПЛЯЕМ К ДРОПУ. Раньше тул удалялся, а подбор
		     клонировал его заново по шаблону из ReplicatedStorage. У ставящихся
		     построек (костёр, грядка, мангал) шаблона-тула там нет: подбор молча
		     выходил, и предмет пропадал навсегда («выкинул костёр, подобрал —
		     в инвентаре не появился»). Тот же приём, что у _G.GiveToolOrDrop:
		     прячем тул внутри дропа, подбор возвращает ровно его. ]]
		droppedTool = tool
	end

	local drop = spawnPhysicalDrop(player, itemName, dropCount, not isResource, dropPosition)
	if droppedTool then
		if not drop then return end   -- дропа не вышло — тул остаётся в рюкзаке
		local attached = drop:FindFirstChild("AttachedTools")
		if not attached then
			attached = Instance.new("Folder")
			attached.Name = "AttachedTools"
			attached.Parent = drop
		end
		hideAttachedTool(droppedTool)
		droppedTool.Parent = attached
		drop:SetAttribute("HasAttachedTool", true)
	end
	-- Sync inventory to client
	if _G.SendInventory then
		_G.SendInventory(player)
	end
end)

-- E-key instant pickup for dropped items
pickupEvent.OnServerEvent:Connect(function(player, targetPart)
	if not player:GetAttribute("RaftSaveApplied") then return end
	if typeof(targetPart) ~= "Instance" or not targetPart:IsDescendantOf(workspace) then return end

	-- Find the dropped item (could be a part or a model)
	local droppedItem = nil
	if CollectionService:HasTag(targetPart, "DroppedItem") then
		droppedItem = targetPart
	else
		local model = targetPart:FindFirstAncestorOfClass("Model")
		if model and CollectionService:HasTag(model, "DroppedItem") then
			droppedItem = model
		end
	end
	if not droppedItem then return end

	-- Distance check
	local char = player.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	local itemPos
	if droppedItem:IsA("Model") then
		itemPos = droppedItem:GetPivot().Position
	else
		itemPos = droppedItem.Position
	end
	if (hrp.Position - itemPos).Magnitude > PICKUP_DISTANCE then return end

	-- Get item info
	local resType = droppedItem:GetAttribute("ResourceType")
	local resAmount = droppedItem:GetAttribute("ResourceAmount") or 1
	local isToolDrop = droppedItem:GetAttribute("IsToolDrop")
	if not resType then return end

	if isToolDrop then
		local backpack = player:FindFirstChild("Backpack")
		if not backpack then return end

		-- Prefer the Tool instance attached to the drop (used by
		-- _G.GiveToolOrDrop overflow). Only fall back to template-
		-- cloning for drops that carry no instance, e.g. when a tool
		-- was explicitly world-dropped via DropItem and no longer
		-- exists as an object.
		local attached = droppedItem:FindFirstChild("AttachedTools")
		local moved = false
		if attached then
			for _, t in attached:GetChildren() do
				if t:IsA("Tool") then
					revealAttachedTool(t)
					t.Parent = backpack
					moved = true
					break
				end
			end
		end

		if not moved then
			local toolTemplate = findTemplate(resType)
			if not toolTemplate then return end
			local toolClone = toolTemplate:Clone()
			toolClone.Parent = backpack
		end

		droppedItem:Destroy()
		if _G.SendInventory then _G.SendInventory(player) end
	else
		-- Seeds (Banana_Seed / Coconut_Seed / Pineapple_Seed) live in
		-- the leaf bag rather than the main inventory. Route them
		-- through _G.AddSeedToBag and reject the pickup outright if
		-- the player has no bag at all — the client surfaces a hint
		-- so the player knows they need to craft one first.
		local isSeed = type(resType) == "string" and resType:find("_Seed$") ~= nil
		if isSeed and typeof(_G.AddSeedToBag) == "function" then
			if typeof(_G.PlayerHasSeedBag) == "function" and not _G.PlayerHasSeedBag(player) then
				pickupEvent:FireClient(player, "needSeedBag")
				return
			end
			local cap = typeof(_G.GetSeedBagSpace) == "function" and _G.GetSeedBagSpace(player, resType) or 0
			if cap <= 0 then
				pickupEvent:FireClient(player, "seedBagFull")
				return
			end
			local toPickup = math.min(resAmount, cap)
			local leftover = resAmount - toPickup
			_G.AddSeedToBag(player, resType, toPickup)
			if leftover > 0 then
				droppedItem:SetAttribute("ResourceAmount", leftover)
			else
				droppedItem:Destroy()
			end
			return
		end

		if not _G.AddResourceToInventory or not _G.GetInventoryCapacity then
			print("[DropItem] PICKUP BLOCKED: InventoryManager globals missing")
			return
		end

		local cap = _G.GetInventoryCapacity(player, resType) or 0
		-- Пока грузился инвентарь, сосед мог забрать часть стопки или всю.
		if not player.Parent or not droppedItem:IsDescendantOf(workspace) then return end
		resAmount = droppedItem:GetAttribute("ResourceAmount") or 1
		if cap <= 0 then
			pickupEvent:FireClient(player, "inventoryFull")
			return
		end

		local toPickup = math.min(resAmount, cap)
		local leftover = resAmount - toPickup

		_G.AddResourceToInventory(player, resType, toPickup)

		if leftover > 0 then
			droppedItem:SetAttribute("ResourceAmount", leftover)
		else
			droppedItem:Destroy()
		end
	end
end)

-- Cleanup on player leave
game:GetService("Players").PlayerRemoving:Connect(function(player)
	lastDropTime[player] = nil
end)

--[[ ⚠️ ВЫБРОШЕННЫЙ ПРЕДМЕТ УПАЛ В ВОДУ — НЕ ДАЁМ ЕМУ ВЫСТРЕЛИТЬ ВВЕРХ.
     У дропа все детали Massless (так он не давит на плот). Но вода террейна
     выталкивает каждую деталь по её ОБЪЁМУ, а массы у «невесомых» деталей нет:
     сила огромная, вес почти нулевой — коробку, столкнутую с плота, подбрасывало
     высоко вверх. Как только дроп оказался у воды (ниже WaterY + 1.5), детали
     получают обычную массу и плотность 0.5 — предмет мягко всплывает и качается,
     как поплавок. Скорость вверх в момент перехода срезаем, чтобы не было рывка.
     Спрятанный прицепленный инструмент (AttachedTools, заякорен) не трогаем. ]]
do
	local FLOAT_PROPS = PhysicalProperties.new(0.5, 0.3, 0.2)
	local MAX_UP = 4
	local acc = 0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then return end
		acc = 0
		local waterY = workspace:GetAttribute("WaterY")
		if type(waterY) ~= "number" then return end
		for _, drop in CollectionService:GetTagged("DroppedItem") do
			if drop.Parent and not drop:GetAttribute("WaterFloat") then
				local root = drop:IsA("BasePart") and drop or (drop:IsA("Model") and drop.PrimaryPart)
				if root and not root.Anchored and root.Position.Y < waterY + 1.5 then
					drop:SetAttribute("WaterFloat", true)
					local attached = drop:FindFirstChild("AttachedTools")
					local parts = drop:IsA("BasePart") and { drop } or {}
					for _, d in drop:GetDescendants() do
						if d:IsA("BasePart") then table.insert(parts, d) end
					end
					for _, p in parts do
						if not p.Anchored and not (attached and p:IsDescendantOf(attached)) then
							p.Massless = false
							p.CustomPhysicalProperties = FLOAT_PROPS
						end
					end
					local v = root.AssemblyLinearVelocity
					if v.Y > MAX_UP then
						root.AssemblyLinearVelocity = Vector3.new(v.X, MAX_UP, v.Z)
					end
				end
			end
		end
	end)
end