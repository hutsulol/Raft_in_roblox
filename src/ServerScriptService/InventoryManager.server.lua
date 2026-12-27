-- InventoryManager.server.lua
-- Centralized inventory: stores data, enforces capacity, persists via DataStore.
-- Defines _G.GetInventory, _G.SendInventory, _G.AddResourceToInventory,
-- _G.GetInventoryCapacity. All other scripts use these globals.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Transfer = require(ReplicatedStorage:WaitForChild("ItemTransfer"))

-- ─── Constants ───
local MAX_STACK = 30
local TOTAL_SLOTS = 28
local DEFAULT_HOTBAR_SLOTS = 8
local DEFAULT_BASE_GRID_SLOTS = 5
local DEFAULT_UNLOCKED = DEFAULT_HOTBAR_SLOTS + DEFAULT_BASE_GRID_SLOTS -- 13
local AUTO_SAVE_INTERVAL = 120 -- seconds

-- All known resource names (keys the inventory can hold).
-- Items missing from this list still get added to the inv table by
-- AddResourceToInventory — Lua doesn't care about schema — but they
-- (a) aren't restored on respawn / re-join because loadInventory only
-- reads RESOURCE_SET-listed names from DataStore, and (b) aren't
-- counted by getTotalResourceStacks so the trim guard skips them
-- which can leave the player's slot count silently inconsistent. So
-- every resource the player can legitimately end up holding must be
-- registered here.
--
-- Seeds (Banana_Seed / Coconut_Seed / Pineapple_Seed) are intentionally
-- absent — they live exclusively in the leaf bag Tool (see
-- SeedBagSystem.server.lua) rather than the main inventory.
-- Pineapple_Bush_Seed IS a regular inventory item — bush seeds are
-- separate from tree seeds (no bag involvement) and equip-to-place
-- mirrors the berry-bush Tool flow.
local RESOURCE_NAMES = {
	"Log", "Plastic", "Stone", "Plank", "Leaves", "Rope",
	"Compost",   -- из океана, вдвое реже листвы; идёт на грядку
	"Wool",      -- шерсть с фермы (FarmSystem): фермер стрижёт овец, игрок забирает со склада
	"Sand", "Clay", "Wet_Brick", "Dry_Brick",
	"Iron_Ore", "Iron_Ingot",
	"Blue_Fish", "Carp_Fish", "Fish_Bones", "Foil_Fish",
	"Jelly_Fish", "Legendary_Fish", "Seabass_Fish", "Tilapia_Fish",
	"Meat",
	-- Cooked fish variants (produced by the campfire). Must be
	-- registered so they sync to the client UI, persist, and count
	-- toward stacks like any other resource.
	"Blue_Fish_Cooked", "Carp_Fish_Cooked", "Foil_Fish_Cooked",
	"Jelly_Fish_Cooked", "Legendary_Fish_Cooked", "Seabass_Fish_Cooked",
	"Tilapia_Fish_Cooked", "Meat_Cooked",
	-- Овощи с грядки: сырые и печёные. Обе пары обязаны быть здесь, иначе
	-- ресурс не синхронизируется с клиентом и не сохраняется.
	"Potato", "Beet", "Potato_Cooked", "Beet_Cooked",
	"Banana", "Coconut", "Pineapple",
	"Pineapple_Bush_Seed",
	"Rubbish",
	"Nail",   -- гвозди: куются из хлама (InventoryCrafting), 3 за крафт
	-- Плавильня (SmelterSystem): водоросли — сырьё, клей — продукт их плавки
	"Seaweed", "Glue",
	-- ЭКИПИРОВКА. Надеваемые вещи лежат в инвентаре обычным ресурсом по одной
	-- штуке: так их можно таскать по слотам, класть в сундук и надевать
	-- перетаскиванием (см. EquipmentDefs). Без регистрации здесь предмет не
	-- дошёл бы до клиента и не сохранялся бы.
	"DivingMask",
	-- добыча с крабов (CrabGroupAI/CrabLoot): стак в один слот, а не Tool на каждую
	"Crab_Claw",
	-- добыча с животных (AnimalLife, SeagullAI): без регистрации пропадала при
	-- перезаходе и не синхронизировалась
	"Chicken_drumstick", "Chicken_feather", "Cow_Hide",
}

local RESOURCE_SET = {}
for _, name in RESOURCE_NAMES do
	RESOURCE_SET[name] = true
end

-- ─── DataStore ───
local inventoryStore = nil
pcall(function()
	inventoryStore = DataStoreService:GetDataStore("PlayerInventory_v1")
end)

-- ─── RemoteEvent ───
local inventoryEvent = ReplicatedStorage:FindFirstChild("InventoryUpdate")
if not inventoryEvent then
	inventoryEvent = Instance.new("RemoteEvent")
	inventoryEvent.Name = "InventoryUpdate"
	inventoryEvent.Parent = ReplicatedStorage
end

-- ─── Per-player inventory storage ───
local inventories = setmetatable({}, { __mode = "k" }) -- RaftSaveSystem читает и при выходе
local loadingInventory = {}
local backups = setmetatable({}, { __mode = "k" })
local leaving = setmetatable({}, { __mode = "k" })
local writable = setmetatable({}, { __mode = "k" })

-- ─── Helper: build a fresh empty inventory table ───
local function createEmptyInventory()
	local inv = {}
	for _, name in RESOURCE_NAMES do
		inv[name] = 0
	end
	return inv
end

-- ─── Helper: count each Tool instance the player holds ───
-- Client inventory now assigns one slot per Tool Instance (no more
-- name-based stacking), so the server's slot bookkeeping has to match:
-- three Machetes occupy three slots, not one.
local function countToolSlots(player)
	local n = 0
	local backpack = player:FindFirstChild("Backpack")
	if backpack then
		for _, tool in backpack:GetChildren() do
			if tool:IsA("Tool") then n = n + 1 end
		end
	end
	local char = player.Character
	if char then
		for _, tool in char:GetChildren() do
			if tool:IsA("Tool") then n = n + 1 end
		end
	end
	return n
end

-- ─── Helper: unlocked slot count (mirrors client clamping) ───
local function getUnlockedSlots(player)
	local chars = player:FindFirstChild("Characteristics")
	if chars then
		local unlocked = chars:FindFirstChild("UnlockedInventorySlots")
		if unlocked and typeof(unlocked.Value) == "number" then
			return math.clamp(unlocked.Value, DEFAULT_UNLOCKED, TOTAL_SLOTS)
		end
	end
	return DEFAULT_UNLOCKED
end

-- ─── Helper: total resource stacks in an inventory table ───
-- Only counts KNOWN resource names. Unknown keys (from legacy save data
-- or bugs elsewhere) are ignored so they don't occupy invisible slots
-- the client can't render.
local function getTotalResourceStacks(inv)
	local total = 0
	for _, name in RESOURCE_NAMES do
		local count = inv[name]
		if type(count) == "number" and count > 0 then
			total = total + math.ceil(count / MAX_STACK)
		end
	end
	return total
end

-- ─── Helper: max resource slots available (unlocked minus tools) ───
local function getMaxResourceSlots(player)
	return math.max(0, getUnlockedSlots(player) - countToolSlots(player))
end

-- ─── Helper: drop position in front of the player ───
-- Used by the trim guard and overflow drops. Returns a point ~5 studs
-- ahead of the character so items land on the ground in front of the
-- player instead of spawning inside the character's head.
local function getDropPosition(player)
	local char = player and player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	return hrp.Position + hrp.CFrame.LookVector * 5
end

-- ═══════════════════════════════════════════════════════════════════════
-- DataStore: load / save
-- ═══════════════════════════════════════════════════════════════════════

-- НОВАЯ ИГРА ИЛИ ПРОДОЛЖЕНИЕ?
--
-- Лобби кладёт в TeleportData флаг loadSave: true — «продолжить сохранение»,
-- иначе игрок начал с нуля. Свой DataStore инвентаря об этом не знал и
-- восстанавливал прошлый стак ВСЕГДА — новая игра начиналась с полным рюкзаком
-- ресурсов от прошлой партии.
--
-- Читаем JoinData здесь, а не спрашиваем RaftSaveSystem: инвентарь грузится
-- лениво, при первом _G.GetInventory, и это может случиться раньше, чем сейв
-- успеет принять решение. JoinData доступен сразу с момента входа.
--
-- ⚠️ ПРЯМОЙ ЗАХОД = НОВАЯ ИГРА.
-- Сначала я считал заход без лобби продолжением, чтобы тестовый запуск в Studio
-- не обнулял рюкзак. Но правило простое и без исключений: инвентарь переносится
-- ТОЛЬКО когда игрок вошёл через сохранение. Заход напрямую (Studio, ссылка на
-- место) сохранением не является — значит начинаем с нуля.
local function wantsSavedInventory(player)
	local ok, joinData = pcall(function() return player:GetJoinData() end)
	if not ok or not joinData then return false end
	local td = joinData.TeleportData
	if type(td) ~= "table" then return false end -- прямой заход = новая игра
	if not td.loadSave then return false end     -- новая игра
	-- В группе сейв принадлежит одному игроку: остальные приходят «с нуля»,
	-- ровно как это делает восстановление плота (restoreInventory).
	local owner = td.saveOwnerId or td.raftOwnerId
	-- ⚠️ TeleportData подделывается клиентом (аудит, п.4): лобби всегда кладёт
	-- saveOwnerId == raftOwnerId, расхождение — подделка, сохранённое не отдаём
	if owner ~= nil and owner ~= td.raftOwnerId then return false end
	return (not owner) or (owner == player.UserId)
end

local function loadInventory(player)
	-- PlayerAdded и запрос вместимости могут пересечься на GetAsync.
	while loadingInventory[player] do task.wait() end
	if inventories[player] then return inventories[player] end
	local inv = createEmptyInventory()

	if inventoryStore and not wantsSavedInventory(player) then
		writable[inv] = true
		inventories[player] = inv
		print("[InventoryManager] " .. player.Name .. ": новая игра — инвентарь пуст")
		return inv
	end

	if inventoryStore then
		loadingInventory[player] = true
		local ok, data = pcall(function()
			return inventoryStore:GetAsync("Player_" .. player.UserId)
		end)
		loadingInventory[player] = nil
		if ok and (data == nil or type(data) == "table") then
			writable[inv] = true
		else
			warn("[InventoryManager] Ошибка чтения, запись отключена: " .. player.Name)
		end
		if ok and type(data) == "table" then
			local backup = {}
			backups[player] = backup
			for name, count in pairs(data) do
				if RESOURCE_SET[name] and type(count) == "number" then
					backup[name] = math.max(0, math.floor(count))
				end
			end
		end
	end

	inventories[player] = inv
	return inv
end

local function saveInventory(player)
	if not player:GetAttribute("RaftSaveApplied") then return end
	local inv = inventories[player]
	if not inv or not inventoryStore or not writable[inv] then return end

	local saveData = {}
	for name, count in pairs(inv) do
		if type(count) == "number" and count > 0 then
			saveData[name] = count
		end
	end

	pcall(function()
		inventoryStore:SetAsync("Player_" .. player.UserId, saveData)
	end)
end

-- ═══════════════════════════════════════════════════════════════════════
-- _G API — used by every other server script
-- ═══════════════════════════════════════════════════════════════════════

-- Резерв нужен только старым слотам без поля inventory.
_G.GetSaveInventory = function(player, legacy)
	local inv = loadInventory(player)
	if legacy and wantsSavedInventory(player) then
		if not writable[inv] then return nil end
		for name, count in backups[player] or {} do inv[name] = count end
	end
	backups[player] = nil
	return inv
end

_G.GetInventory = function(player)
	if not player:GetAttribute("RaftSaveApplied") then return createEmptyInventory() end
	if not inventories[player] then
		loadInventory(player)
	end
	-- Ensure every known resource key exists
	local inv = inventories[player]
	for _, name in RESOURCE_NAMES do
		if inv[name] == nil then inv[name] = 0 end
	end
	-- Strip any unknown keys (e.g. from legacy save data or bugs elsewhere).
	-- Without this, they would count as invisible slots because the client
	-- can't render them but the server counts them in getTotalResourceStacks.
	for key, value in pairs(inv) do
		if not RESOURCE_SET[key] then
			print("[InventoryManager] Stripping unknown inventory key: " .. tostring(key))
			inv[key] = nil
		elseif type(value) ~= "number" or value ~= value or value == math.huge or value < 0 then
			-- NaN / inf / минус в счётчике — след эксплойта или битого сейва. С таким
			-- счётчиком проверки «хватает ли» проходят всегда (см. SafeNumber), поэтому
			-- обнуляем сразу, а не ждём, пока им воспользуются.
			warn(("[InventoryManager] %s: битый счётчик %s = %s → 0"):format(player.Name, tostring(key), tostring(value)))
			inv[key] = 0
		end
	end
	return inv
end

-- ─── Layout-based capacity ───
-- The client's cached layout is the source of truth for slot positions.
-- The server NEVER modifies it — only reads it.  Between client syncs,
-- we track how many items were added/removed per resource so the
-- capacity check stays accurate without touching the layout itself.

local pendingDeltas = {}  -- [player] = { [resName] = number }

local function getPendingDelta(player, resName)
	local pd = pendingDeltas[player]
	if not pd then return 0 end
	return pd[resName] or 0
end

local function addPendingDelta(player, resName, amount)
	if not pendingDeltas[player] then
		pendingDeltas[player] = {}
	end
	pendingDeltas[player][resName] = (pendingDeltas[player][resName] or 0) + amount
end

local function clearPendingDeltas(player)
	pendingDeltas[player] = nil
end

_G.ClearPendingDeltas = clearPendingDeltas

-- Called when the client syncs a fresh layout.  Instead of blindly
-- clearing deltas we compare the layout totals against the server's
-- actual inventory.  If the layout is short (client couldn't fit items
-- into slotData), we keep a positive delta for the difference so
-- capacity checks still block further pickups.
_G.ReconcilePendingDeltas = function(player)
	local inv = inventories[player]
	if not inv then
		clearPendingDeltas(player)
		return
	end

	local layout = _G.GetClientSlotLayout and _G.GetClientSlotLayout(player)
	if not layout then
		clearPendingDeltas(player)
		return
	end

	local unlocked = getUnlockedSlots(player)
	local newDeltas = nil

	for _, resName in RESOURCE_NAMES do
		local serverCount = inv[resName] or 0
		local layoutCount = 0
		for idx = 1, unlocked do
			local slot = layout[tostring(idx)]
			if slot and slot.type == "resource" and slot.name == resName
				and typeof(slot.count) == "number" then
				layoutCount = layoutCount + slot.count
			end
		end
		local diff = serverCount - layoutCount
		if diff > 0 then
			if not newDeltas then newDeltas = {} end
			newDeltas[resName] = diff
		end
	end

	pendingDeltas[player] = newDeltas
end

local function getLayout(player)
	return _G.GetClientSlotLayout and _G.GetClientSlotLayout(player)
end

local function computeLayoutCapacity(player, itemName)
	if not player:GetAttribute("RaftSaveApplied") then
		return { emptySlots = 0, partialSpace = 0, capacity = 0 }
	end
	local layout = getLayout(player)
	if not layout then
		-- Client hasn't synced its slot layout yet (typical for the
		-- first ~1-3s of a session, before Backpack spawns and the
		-- periodic sync task in InventoryUI starts firing). Returning
		-- 0 here would make StartingResources / E-pickups overflow to
		-- the ground until the client catches up. Fall back to the
		-- inventory-quantity math used by _G.HasFreeToolSlot so the
		-- server can still answer capacity questions before the layout
		-- arrives. Split stacks aren't a concern in this window
		-- because the player hasn't touched the UI yet.
		local unlocked = getUnlockedSlots(player)
		local tools = countToolSlots(player)
		local inv = _G.GetInventory(player)
		local stacks = getTotalResourceStacks(inv)
		local emptySlots = math.max(0, unlocked - tools - stacks)
		local partialSpace = 0
		if itemName then
			local current = inv[itemName] or 0
			if current > 0 then
				local lastStack = current - (math.ceil(current / MAX_STACK) - 1) * MAX_STACK
				partialSpace = MAX_STACK - lastStack
			end
		end
		return {
			emptySlots = emptySlots,
			partialSpace = partialSpace,
			capacity = emptySlots * MAX_STACK + partialSpace,
		}
	end

	local unlocked = getUnlockedSlots(player)

	-- Build per-resource totals from the layout, then apply pending
	-- deltas to get the effective counts.  This lets us figure out
	-- which slots are now empty (count dropped to 0 after removals)
	-- and which gained items (count increased after additions).
	local slotInfo = {}          -- [idx] = { name, count } (resource only)
	local partialSpaceSameType = 0
	local occupied = 0

	for idxStr, slot in pairs(layout) do
		local idx = tonumber(idxStr)
		if idx and idx >= 1 and idx <= unlocked then
			occupied = occupied + 1
			if slot.type == "resource" and typeof(slot.count) == "number" then
				slotInfo[idx] = { name = slot.name, count = slot.count }
			end
		end
	end

	-- Apply pending deltas to slot counts so we get accurate occupancy.
	local pd = pendingDeltas[player]
	if pd then
		for resName, delta in pairs(pd) do
			if delta > 0 then
				-- Items added: fill partial same-type slots, then empty slots
				local rem = delta
				for idx = 1, unlocked do
					if rem <= 0 then break end
					local si = slotInfo[idx]
					if si and si.name == resName then
						local space = MAX_STACK - si.count
						if space > 0 then
							local fit = math.min(rem, space)
							si.count = si.count + fit
							rem = rem - fit
						end
					end
				end
				-- Remaining goes into new (empty) slots
				for idx = 1, unlocked do
					if rem <= 0 then break end
					if not slotInfo[idx] and not layout[tostring(idx)] then
						local fit = math.min(rem, MAX_STACK)
						slotInfo[idx] = { name = resName, count = fit }
						occupied = occupied + 1
						rem = rem - fit
					end
				end
			elseif delta < 0 then
				-- Items removed: drain from last slots first
				local rem = -delta
				for idx = unlocked, 1, -1 do
					if rem <= 0 then break end
					local si = slotInfo[idx]
					if si and si.name == resName then
						if rem >= si.count then
							rem = rem - si.count
							slotInfo[idx] = nil
							occupied = occupied - 1
						else
							si.count = si.count - rem
							rem = 0
						end
					end
				end
			end
		end
	end

	-- Now compute final capacity from the adjusted slot picture
	local emptySlots = math.max(0, unlocked - occupied)
	--[[ ⚠️ РАСКЛАДКА — ОТ КЛИЕНТА, ПОЭТОМУ НЕ БОЛЬШЕ СЕРВЕРНОГО ПОТОЛКА (аудит, средние).
	     Пустая или урезанная раскладка (без инструментов, без части стеков)
	     показывала больше свободных слотов, чем есть: инвентарь переставал
	     ограничивать. По серверным количествам минимум занятых слотов известен
	     точно — инструменты плюс ceil(count/MAX_STACK) на ресурс; свободных не
	     может быть больше остатка. Деление стека на клиенте занимает слотов
	     больше, а не меньше, так что честную раскладку это не задевает. ]]
	do
		local inv = _G.GetInventory(player)
		local floorEmpty = math.max(0, unlocked - countToolSlots(player) - getTotalResourceStacks(inv))
		if emptySlots > floorEmpty then emptySlots = floorEmpty end
	end
	if itemName then
		for _, si in pairs(slotInfo) do
			if si.name == itemName then
				local space = MAX_STACK - si.count
				if space > 0 then
					partialSpaceSameType = partialSpaceSameType + space
				end
			end
		end
	end

	return {
		emptySlots = emptySlots,
		partialSpace = partialSpaceSameType,
		capacity = emptySlots * MAX_STACK + partialSpaceSameType,
	}
end

_G.GetInventoryCapacity = function(player, itemName)
	return computeLayoutCapacity(player, itemName).capacity
end

_G.GetEmptySlotCount = function(player)
	return computeLayoutCapacity(player, nil).emptySlots
end

-- True when the player can accept one more Tool instance. Uses the
-- client's actual slot layout so split stacks are counted as the
-- slots they really occupy — otherwise the raw resource count would
-- assume stacks are packed and miscount free cells.
_G.HasFreeToolSlot = function(player)
	if not player:GetAttribute("RaftSaveApplied") then return false end
	local layout = _G.GetClientSlotLayout and _G.GetClientSlotLayout(player)
	if layout then
		return (_G.GetEmptySlotCount(player) or 0) > 0
	end
	-- Fallback when the client hasn't synced a layout yet (e.g. very
	-- early in the session): count packed stacks + tool instances.
	local unlocked = getUnlockedSlots(player)
	local tools = countToolSlots(player)
	local inv = _G.GetInventory(player)
	local stacks = getTotalResourceStacks(inv)
	return (unlocked - tools - stacks) > 0
end

_G.SendInventory = function(player, handedSlot)
	if not player:GetAttribute("RaftSaveApplied") then
		-- До восстановления всех инструментов нельзя выбрасывать «лишнее».
		if inventories[player] then inventoryEvent:FireClient(player, inventories[player]) end
		return
	end
	-- Mirror only the count of physical cargo. No second inventory or save key.
	local inv = _G.GetInventory(player)
	local maxSlots = getMaxResourceSlots(player)
	local dropPos = getDropPosition(player)

	local totalStacks = getTotalResourceStacks(inv)
	if totalStacks > maxSlots then
		print("[InventoryManager] TRIM: totalStacks=" .. totalStacks .. " > maxSlots=" .. maxSlots .. " for " .. player.Name)
	end
	while totalStacks > maxSlots do
		local trimName = nil
		local trimAmount = MAX_STACK + 1
		for name, count in pairs(inv) do
			if type(count) == "number" and count > 0 then
				local stacks = math.ceil(count / MAX_STACK)
				local lastStack = count - (stacks - 1) * MAX_STACK
				if lastStack < trimAmount then
					trimAmount = lastStack
					trimName = name
				end
			end
		end
		if not trimName then break end

		inv[trimName] = inv[trimName] - trimAmount
		if inv[trimName] <= 0 then inv[trimName] = 0 end
		totalStacks = totalStacks - 1
		print("[InventoryManager] TRIMMED: " .. trimName .. " x" .. trimAmount .. " dropped for " .. player.Name)

		if trimAmount > 0 and _G.SpawnResourceDrop then
			_G.SpawnResourceDrop(player, trimName, trimAmount, dropPos)
		end
	end

	-- Pending deltas are NOT cleared here — they stay until the client
	-- syncs its fresh layout back (SlotLayoutSync), at which point
	-- RaftSaveSystem calls _G.ClearPendingDeltas.  This ensures that
	-- between SendInventory and the client round-trip, capacity checks
	-- still account for the items we just added/removed.
	-- Publish only the final quantities, after capacity overflow has been resolved.
	for _, kind in {"Log","Leaves","Plastic","Compost","Iron_Ore","Seaweed","Wet_Brick","Dry_Brick"} do
		local qty = inv[kind] or 0
		player:SetAttribute("Haul"..kind, qty)
		if qty <= 0 and player:GetAttribute("HeldCargo")==kind then player:SetAttribute("HeldCargo",nil) end
	end
	inventoryEvent:FireClient(player, inv, handedSlot)
end

-- Inventory-add notification. Fires the "InventoryNotify" RemoteEvent
-- so a generic client UI (StarterPlayerScripts/InventoryNotify) can
-- render bottom-right "+N item" cards. Container takeouts pass
-- silent=true to skip — see SmallContainerSystem / PlasticContainerSystem
-- / MercenaryEquipment for those call sites.
local notifyEvent = ReplicatedStorage:FindFirstChild("InventoryNotify")
if not notifyEvent then
	notifyEvent = Instance.new("RemoteEvent")
	notifyEvent.Name = "InventoryNotify"
	notifyEvent.Parent = ReplicatedStorage
end

-- Первое переполнение рюкзака — атрибут игроку (его ждёт StorageQuestWatcher:
-- мысль «нет места» и квест про контейнер). Ставится один раз.
local function noteInventoryFull(player, overflow)
	if player:GetAttribute("InventoryFullOnce") then return end
	local empty = _G.GetEmptySlotCount and _G.GetEmptySlotCount(player) or 1
	if (overflow or 0) > 0 or empty <= 0 then
		player:SetAttribute("InventoryFullOnce", true)
	end
end

_G.AddResourceToInventory = function(player, itemName, amount, dropPosition, silent)
	if not player:GetAttribute("RaftSaveApplied") then return 0, 0 end
	if type(itemName) ~= "string" or itemName == "" then return 0, 0 end
	amount = tonumber(amount) or 0
	-- NaN проходит `amount <= 0` (сравнение ложно) — отсекаем явно, как и inf
	if amount ~= amount or amount == math.huge or amount <= 0 then return 0, 0 end

	local inv = _G.GetInventory(player)
	local cap = _G.GetInventoryCapacity(player, itemName)
	local toAdd = math.min(amount, math.max(0, cap))
	local overflow = amount - toAdd

	if overflow > 0 then
		print("[InventoryManager] OVERFLOW: " .. itemName .. " add=" .. toAdd .. " overflow=" .. overflow .. " cap=" .. cap .. " for " .. player.Name)
	end

	if toAdd > 0 then
		inv[itemName] = (inv[itemName] or 0) + toAdd
		addPendingDelta(player, itemName, toAdd)
		-- Generic "+N item" notification. Skipped for container /
		-- merc-backpack takeouts (silent flag) so chest extraction
		-- doesn't spam the corner with cards.
		if not silent then
			notifyEvent:FireClient(player, itemName, toAdd)
		end
	end

	if overflow > 0 and _G.SpawnResourceDrop then
		_G.SpawnResourceDrop(player, itemName, overflow, dropPosition)
	end

	_G.SendInventory(player)
	noteInventoryFull(player, overflow)
	return toAdd, overflow
end

-- Возвращает, сколько РЕАЛЬНО списано (0 — ничего). Раньше не возвращала ничего,
-- и вызывающие не могли узнать, что списали меньше, чем просили.
_G.RemoveResourceFromInventory = function(player, itemName, amount)
	if not player:GetAttribute("RaftSaveApplied") then return 0 end
	if type(itemName) ~= "string" or itemName == "" then return 0 end
	amount = tonumber(amount) or 0
	-- ⚠️ NaN: `NaN <= 0` ложно, math.min(NaN, x) = NaN, и счётчик становился
	-- `current - NaN` = NaN — бесконечный ресурс (аудит, п.1). Отсекаем явно.
	if amount ~= amount or amount <= 0 then return 0 end

	local inv = _G.GetInventory(player)
	local current = inv[itemName] or 0
	local toRemove = math.min(amount, current)
	if toRemove <= 0 then return 0 end

	inv[itemName] = current - toRemove
	addPendingDelta(player, itemName, -toRemove)
	return toRemove
end

-- Не запускаем ленивую загрузку из обмена: GetAsync между проверкой и
-- переносом позволил бы параллельно выбросить предмет или сохранить выход.
_G.TransferHeldItem = function(giver, receiver, expected, index)
	local from, to = inventories[giver], inventories[receiver]
	if not from or not to or leaving[giver] or leaving[receiver] then return end
	if giver.Parent ~= Players or receiver.Parent ~= Players or not Transfer.near(giver, receiver) then return end
	for _, p in { giver, receiver } do
		if not p:GetAttribute("RaftSaveApplied") or p:GetAttribute("LoadingGuestItems") then return end
	end
	local bag = receiver:FindFirstChildOfClass("Backpack")
	if not bag then return end
	local tool = giver.Character:FindFirstChildOfClass("Tool")
	local unlocked = getUnlockedSlots(receiver)
	local layout = getLayout(receiver)
	if tool then
		if tool ~= expected or not Transfer.canDrop(tool) then return end
		if not Transfer.canReceiveTool(receiver, bag, tool) then return nil, nil, "У напарника уже есть такое оружие" end
		if not _G.HasFreeToolSlot(receiver)
			or not Transfer.fits(to, layout, unlocked, countToolSlots(receiver), nil, 1, MAX_STACK) then
			return nil, nil, "У напарника нет места"
		end
		-- Один перенос исходного экземпляра вместе с Configs и атрибутами.
		tool.Parent = bag
		_G.RefreshToolSnapshot(giver)
		_G.RefreshToolSnapshot(receiver)
		return tool.Name, 1
	end

	local name = giver:GetAttribute("HeldCargo")
	if not name or expected ~= name or not RESOURCE_SET[name] or index ~= giver:GetAttribute("HeldCargoSlot") then return end
	local amount = Transfer.stack(getLayout(giver), index, name, from[name], getUnlockedSlots(giver), MAX_STACK)
	if not amount then return end
	if _G.GetInventoryCapacity(receiver, name) < amount
		or not Transfer.fits(to, layout, unlocked, countToolSlots(receiver), name, amount, MAX_STACK) then
		return nil, nil, "У напарника нет места для всего стака"
	end

	-- Без ожиданий, частичной выдачи или дропа излишка. Оба счётчика меняем
	-- до сигналов и синхронизации, дельты живут до следующей раскладки.
	from[name] -= amount
	to[name] += amount
	addPendingDelta(giver, name, -amount)
	addPendingDelta(receiver, name, amount)
	giver:SetAttribute("HeldCargo", nil)
	_G.SendInventory(giver, index)
	_G.SendInventory(receiver)
	return name, amount
end

-- ═══════════════════════════════════════════════════════════════════════
-- Player lifecycle
-- ═══════════════════════════════════════════════════════════════════════

Players.PlayerAdded:Connect(function(player)
	loadInventory(player)
	task.spawn(function()
		task.wait(2)
		if player.Parent then
			_G.SendInventory(player)
		end
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	leaving[player] = true
	saveInventory(player)
	pendingDeltas[player] = nil
end)

-- Save all on server shutdown
game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		saveInventory(player)
	end
end)

-- Auto-save every 2 minutes
task.spawn(function()
	while true do
		task.wait(AUTO_SAVE_INTERVAL)
		for _, player in Players:GetPlayers() do
			task.spawn(saveInventory, player)
		end
	end
end)

-- Handle players already in game (if script loads late)
for _, player in Players:GetPlayers() do
	if not inventories[player] then
		loadInventory(player)
	end
end

print("[InventoryManager] Loaded — _G API defined (GetInventory, SendInventory, AddResourceToInventory, GetInventoryCapacity, GetEmptySlotCount)")