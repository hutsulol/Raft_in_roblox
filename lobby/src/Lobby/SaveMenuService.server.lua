--------------------------------------------------------------------
-- SaveMenuService.server.lua (лобби)
-- Меню сохранений: мульти-слот, доступ к плоту (все/друзья), запуск.
-- База — общая с игрой RaftSaveData_v1 (ключи из RaftSaveShared):
--   слот N   → слой сейва (слот 1 = старый ключ, совместимость);
--   индекс   → список слотов + режим доступа + активный слот.
-- Пад "SaveMenuPad" (Touched) открывает UI. Запуск слота телепортит
-- игрока в океан: loadSave (если слот занят), saveSlot, accessMode;
-- при доступе "друзья" — приватный (reserved) сервер.
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local DataStoreService  = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService         = game:GetService("RunService")

local RaftShared = require(ReplicatedStorage:WaitForChild("RaftSaveShared"))

--[[ ⚠️ ID ОКЕАНА БЕРЁМ ИЗ ОБЩЕЙ КАРТЫ МЕСТ, А НЕ ВПИСЫВАЕМ РУКАМИ.
     Это число стояло в пяти файлах каждого лобби, а лобби три — полтора
     десятка копий, обязанных совпадать между собой и с реальностью. Ошибка в
     одной означает, что игрок уезжает в чужую среду и узнаёт об этом уже в
     океане. BuildInfo знает пары «лобби ↔ океан» и отдаёт океан ЭТОЙ среды.
     Число ниже — запасное, на случай Studio с чужим или нулевым PlaceId; там
     карта промолчит, и всё работает как раньше.
     Ждём модуль с таймаутом и под pcall: обязательный WaitForChild без срока
     однажды уже подвесил весь интерфейс лобби. ]]
local OCEAN_PLACE_ID = 77272676169005
do
	local ok, BuildInfo = pcall(function()
		return require(ReplicatedStorage:WaitForChild("BuildInfo", 5))
	end)
	if ok and BuildInfo and BuildInfo.oceanPlace then
		OCEAN_PLACE_ID = BuildInfo.oceanPlace(OCEAN_PLACE_ID)
	end
end
if game.PlaceId == OCEAN_PLACE_ID then return end -- только в лобби

local LOG_TAG = "[SaveMenu]"

local store
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(RaftShared.STORE_NAME)
	end)
	if not ok then
		warn(LOG_TAG .. " DataStore недоступен: " .. tostring(err))
	end
end

local function ensureRemote(name, className)
	local r = ReplicatedStorage:FindFirstChild(name)
	if not r then
		r = Instance.new(className)
		r.Name = name
		r.Parent = ReplicatedStorage
	end
	return r
end

local action = ensureRemote("SaveMenuAction", "RemoteFunction")
local openEvent = ensureRemote("SaveMenuOpen", "RemoteEvent")

local busy = {} -- [player] = true во время операции

Players.PlayerRemoving:Connect(function(player)
	busy[player] = nil
end)

---------------------------------------------------------------- чтение состояния

-- собрать состояние слотов игрока (с учётом старого сейва как слота 1)
local function readState(userId)
	if not store then return nil end
	local ok, rawIndex = pcall(function()
		return store:GetAsync(RaftShared.indexKey(userId))
	end)
	if not ok then
		warn(LOG_TAG .. " чтение индекса не удалось: " .. tostring(rawIndex))
		return nil
	end
	local idx = RaftShared.normalizeIndex(rawIndex)

	-- Правда о занятости — САМИ ключи слотов, а не только индекс: при
	-- автосейве на выходе сервер может успеть записать плот, но не успеть
	-- обновить индекс (сервер закрылся между двумя записями). Поэтому для
	-- каждого слота без записи в индексе читаем его ключ и, если там есть
	-- плот, помечаем слот занятым (и восстанавливаем savedAt).
	for i = 1, RaftShared.MAX_SLOTS do
		if not idx.slots[i] then
			local ok2, data = pcall(function()
				return store:GetAsync(RaftShared.slotKey(userId, i))
			end)
			if ok2 and type(data) == "table" and data.raft then
				idx.slots[i] = { name = RaftShared.defaultSlotName(i), savedAt = tonumber(data.savedAt) or 0 }
			end
		end
	end
	return idx
end

-- продублировать режим доступа + активный слот в атрибуты игрока,
-- чтобы LobbyServer читал их мгновенно (без обращения к базе)
local function stampAttributes(player, idx)
	player:SetAttribute(RaftShared.ATTR_ACCESS, idx.access)
	player:SetAttribute(RaftShared.ATTR_SLOT, idx.activeSlot)
end

-- состояние для клиента: массив слотов фиксированной длины
local function stateForClient(idx)
	local slots = {}
	for i = 1, RaftShared.MAX_SLOTS do
		local s = idx.slots[i]
		slots[i] = {
			slot = i,
			used = s ~= nil,
			name = s and s.name or RaftShared.defaultSlotName(i),
			savedAt = s and s.savedAt or 0,
		}
	end
	return { slots = slots, access = idx.access, activeSlot = idx.activeSlot }
end

---------------------------------------------------------------- RemoteFunction

action.OnServerInvoke = function(player, cmd, arg)
	if not store then
		return { ok = false, err = "База данных недоступна" }
	end
	if cmd == "get" then
		local idx = readState(player.UserId)
		if not idx then return { ok = false, err = "Не удалось прочитать" } end
		stampAttributes(player, idx)
		local st = stateForClient(idx)
		st.ok = true
		return st
	end

	if busy[player] then
		return { ok = false, err = "Подожди…" }
	end
	busy[player] = true
	local result

	if cmd == "setAccess" then
		local mode = RaftShared.normalizeAccess(arg)
		local ok, err = pcall(function()
			store:UpdateAsync(RaftShared.indexKey(player.UserId), function(old)
				local idx = RaftShared.normalizeIndex(old)
				idx.access = mode
				return idx
			end)
		end)
		if ok then player:SetAttribute(RaftShared.ATTR_ACCESS, mode) end
		result = ok and { ok = true, access = mode } or { ok = false, err = "Ошибка сохранения" }

	elseif cmd == "setActiveSlot" then
		-- кнопка «СОХРАНИТЬ»: закрепляет выбранный слот как активный
		-- (в него пойдёт автосейв и «продолжить»). Сам плот пишется в
		-- игре — здесь сохраняем выбор слота игрока.
		local slot = math.clamp(math.floor(tonumber(arg) or 1), 1, RaftShared.MAX_SLOTS)
		local ok, err = pcall(function()
			store:UpdateAsync(RaftShared.indexKey(player.UserId), function(old)
				local idx = RaftShared.normalizeIndex(old)
				idx.activeSlot = slot
				return idx
			end)
		end)
		if ok then player:SetAttribute(RaftShared.ATTR_SLOT, slot) end
		result = ok and { ok = true, activeSlot = slot } or { ok = false, err = "Ошибка сохранения" }

	elseif cmd == "delete" then
		local slot = math.clamp(math.floor(tonumber(arg) or 0), 1, RaftShared.MAX_SLOTS)
		local ok, err = pcall(function()
			store:RemoveAsync(RaftShared.slotKey(player.UserId, slot))
			store:UpdateAsync(RaftShared.indexKey(player.UserId), function(old)
				local idx = RaftShared.normalizeIndex(old)
				idx.slots[slot] = nil
				return idx
			end)
		end)
		if ok then
			local idx = readState(player.UserId)
			result = { ok = true, state = idx and stateForClient(idx) or nil }
		else
			result = { ok = false, err = "Ошибка удаления" }
		end

	elseif cmd == "play" then
		-- ЗАГРУЗИТЬ: НЕ телепорт сразу — входим в лобби ожидания на паде
		-- (StartRoomQueue): голова появляется в барах, ждём группу.
		-- Телепорт с загрузкой слота владельца делает StartRoomQueue.
		local slot = math.clamp(math.floor(tonumber(arg) or 1), 1, RaftShared.MAX_SLOTS)
		player:SetAttribute(RaftShared.ATTR_SLOT, slot) -- StartRoomQueue читает атрибут
		pcall(function()
			store:UpdateAsync(RaftShared.indexKey(player.UserId), function(old)
				local cur = RaftShared.normalizeIndex(old)
				cur.slots[slot] = cur.slots[slot] or { name = RaftShared.defaultSlotName(slot), savedAt = 0 }
				cur.activeSlot = slot
				return cur
			end)
		end)

		if typeof(_G.SaveRoomJoin) ~= "function" then
			result = { ok = false, err = "Лобби недоступно" }
		else
			local ok, reason = _G.SaveRoomJoin(player)
			if ok then
				result = { ok = true }
			elseif reason == "closed" then
				result = { ok = false, closed = true, err = "Это закрытая группа" }
			elseif reason == "no_room" then
				result = { ok = false, err = "Встань на пад загрузки" }
			elseif reason == "busy" then
				result = { ok = false, err = "Уже загружается" }
			elseif reason == "full" then
				result = { ok = false, err = "Группа заполнена" }
			else
				result = { ok = false, err = "Не удалось войти" }
			end
		end
	else
		result = { ok = false, err = "Неизвестное действие" }
	end

	busy[player] = nil
	return result
end

---------------------------------------------------------------- пад-триггер (зона входа)
-- Меню открывается, когда игрок ВХОДИТ в зону пада. Работает и для
-- BasePart, и для Model (по bounding box). Имена падов: сначала
-- Start_Squad_SaveGame (пад загрузки прошлых игр), затем SaveMenuPad.

local VSLACK = 8 -- запас по высоте зоны

-- все пады загрузки: контейнеры с "SaveGame" в имени (Start_Solo/Duo/
-- Trio/Squad_SaveGame и т.п.) + опциональный SaveMenuPad
local function findSavePads()
	local pads = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("Folder") or d:IsA("Model")) and type(d.Name) == "string" and d.Name:find("SaveGame") then
			table.insert(pads, d)
		end
	end
	local named = workspace:FindFirstChild("SaveMenuPad", true)
	if named then table.insert(pads, named) end
	return pads
end

-- зона пада: BasePart → его габарит; Model → bounding box; Folder или
-- любой контейнер → axis-aligned box по всем вложенным BasePart
local function zoneOf(inst)
	if inst:IsA("BasePart") then
		return inst.CFrame, Vector3.new(inst.Size.X, inst.Size.Y + VSLACK * 2, inst.Size.Z)
	end
	if inst:IsA("Model") then
		local ok, cf, size = pcall(function()
			local c, s = inst:GetBoundingBox()
			return c, s
		end)
		if ok and cf and size and size.Magnitude > 0 then
			return cf, Vector3.new(size.X, size.Y + VSLACK * 2, size.Z)
		end
	end
	-- Folder / контейнер: AABB по вложенным частям
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local found = false
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			found = true
			local cf, sz = d.CFrame, d.Size
			for _, sx in ipairs({ -0.5, 0.5 }) do
				for _, sy in ipairs({ -0.5, 0.5 }) do
					for _, szc in ipairs({ -0.5, 0.5 }) do
						local corner = cf:PointToWorldSpace(Vector3.new(sz.X * sx, sz.Y * sy, sz.Z * szc))
						minX = math.min(minX, corner.X); maxX = math.max(maxX, corner.X)
						minY = math.min(minY, corner.Y); maxY = math.max(maxY, corner.Y)
						minZ = math.min(minZ, corner.Z); maxZ = math.max(maxZ, corner.Z)
					end
				end
			end
		end
	end
	if not found then return nil end
	local center = Vector3.new((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2)
	return CFrame.new(center), Vector3.new(maxX - minX, (maxY - minY) + VSLACK * 2, maxZ - minZ)
end

local function pointInZone(point, cf, size)
	local lp = cf:PointToObjectSpace(point)
	return math.abs(lp.X) <= size.X / 2
		and math.abs(lp.Y) <= size.Y / 2
		and math.abs(lp.Z) <= size.Z / 2
end

-- зоны падов (лобби статично — считаем один раз). Предпочитаем части
-- Ring/Pad внутри пада — их зона совпадает с зоной очереди
-- StartRoomQueue, чтобы кнопка ЗАГРУЗИТЬ (по зоне Ring) всегда срабатывала.
local function collectZones(inst)
	local zones = {}
	if not inst:IsA("BasePart") then
		-- площадка пада = габарит частей внутри RingBeams (совпадает с
		-- зоной комнаты в StartRoomQueue, чтобы ЗАГРУЗИТЬ всегда срабатывал)
		local ringBeams = inst:FindFirstChild("RingBeams", true)
		if ringBeams then
			local cf, size = zoneOf(ringBeams)
			if cf then table.insert(zones, { cf = cf, size = size }) end
		end
	end
	if #zones == 0 then
		local cf, size = zoneOf(inst) -- запасной вариант: весь габарит
		if cf then table.insert(zones, { cf = cf, size = size }) end
	end
	return zones
end

local padZones = {}
for _, inst in ipairs(findSavePads()) do
	for _, z in ipairs(collectZones(inst)) do
		table.insert(padZones, z)
	end
	print(LOG_TAG .. " пад загрузки найден: " .. inst:GetFullName())
end
if #padZones == 0 then
	warn(LOG_TAG .. " пады загрузки не найдены (ожидаю контейнеры *SaveGame* в Workspace)")
end

local inside = {} -- [player] = true, пока стоит в зоне (открываем только на вход)
Players.PlayerRemoving:Connect(function(player)
	inside[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(0.2)
		if #padZones > 0 then
			for _, plr in ipairs(Players:GetPlayers()) do
				local char = plr.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				local isIn = false
				if hrp then
					for _, z in ipairs(padZones) do
						if pointInZone(hrp.Position, z.cf, z.size) then
							isIn = true
							break
						end
					end
				end
				if isIn and not inside[plr] then
					inside[plr] = true
					openEvent:FireClient(plr)
				elseif not isIn then
					inside[plr] = nil
				end
			end
		end
	end
end)

print(LOG_TAG .. " service started")
