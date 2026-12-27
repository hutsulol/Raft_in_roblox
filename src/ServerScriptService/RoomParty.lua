-- Чья это комната. RoomLock и RaftSaveSystem спрашивают независимо и должны
-- получить одно решение до первого ожидания, в любом порядке.
local RoomParty = {}
local MAX_GROUP_SIZE = 5 -- как в LobbyServer
local decisions, members, seats = {}, {}, {}
local owner, slot, capacity

local function integer(n, max)
	return type(n) == "number" and n >= 1 and n <= max and n % 1 == 0
end

local function guests(except)
	local n = 0
	for id in seats do
		if id ~= owner and id ~= except then n += 1 end
	end
	return n
end

local function check(player, maxSlots)
	local ok, data = pcall(function() return player:GetJoinData() end)
	local td = ok and type(data) == "table" and data.TeleportData or nil
	if td == nil then
		-- Прямой вход (Studio, Play): хозяина ещё нет, выгонять некого и незачем.
		if not owner then return true end
		-- При переподключении Roblox может не вернуть данные телепорта.
		td = members[player.UserId]
	end
	if type(td) ~= "table" then return false end
	td = table.clone(td)
	-- Лобби могло быть старее этих полей: отсутствие поля не подделка.
	if td.raftOwnerId == nil then td.raftOwnerId = player.UserId end
	if td.saveSlot == nil then td.saveSlot = 1 end
	if td.playerCount == nil then td.playerCount = MAX_GROUP_SIZE end
	--[[ ⚠️ TeleportData ИДЁТ ЧЕРЕЗ КЛИЕНТ — ЕГО МОЖНО ПОДДЕЛАТЬ (аудит 2026-11-22, п.4).
	     Лобби всегда кладёт saveOwnerId == raftOwnerId (сейв грузит хозяин пати),
	     поэтому расхождение — только подделка: так поднимали чужой плот. ]]
	if not integer(td.raftOwnerId, 2^53 - 1)
		or not integer(td.saveSlot, maxSlots) or not integer(td.playerCount, MAX_GROUP_SIZE)
		or (td.saveOwnerId ~= nil and td.saveOwnerId ~= td.raftOwnerId)
		or (td.loadSave ~= nil and type(td.loadSave) ~= "boolean") then
		return false
	end
	if owner and (td.raftOwnerId ~= owner or td.saveSlot ~= slot) then return false end
	-- Место капитана держим: он может приехать последним или перезайти.
	if player.UserId ~= td.raftOwnerId
		and guests(player.UserId) >= (capacity or td.playerCount) - 1 then return false end
	if not owner then
		owner, slot, capacity = td.raftOwnerId, td.saveSlot, td.playerCount
	end
	seats[player.UserId] = player
	members[player.UserId] = { raftOwnerId = owner, saveSlot = slot, playerCount = capacity, loadSave = td.loadSave,
		saveOwnerId = td.saveOwnerId }
	return td
end

function RoomParty.admit(player, maxSlots)
	if decisions[player] == nil then decisions[player] = check(player, maxSlots) end
	local result = decisions[player]
	return result ~= false, if type(result) == "table" then result else nil, capacity
end

-- Отказано игроку из этой же партии: он сверх мест, а не из чужой группы.
function RoomParty.isOwn(td)
	return owner ~= nil and type(td) == "table" and td.raftOwnerId == owner
end

function RoomParty.leave(player)
	-- При быстром перезаходе место уже занял новый объект того же игрока.
	if seats[player.UserId] == player then seats[player.UserId] = nil end
	decisions[player] = nil
end

return RoomParty
