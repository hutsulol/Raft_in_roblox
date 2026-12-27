-- Отсутствие поля допустимо для старых сейвов. Битый снимок нельзя
-- частично разобрать, а затем заменить результатом такого разбора.
local Guard = {}

local function finite(n)
	return type(n) == "number" and math.abs(n) < math.huge
end

local function vector(t, n)
	if type(t) ~= "table" or #t ~= n then return false end
	for i = 1, n do if not finite(t[i]) then return false end end
	return true
end

local function tables(t, keys)
	for _, k in keys do
		if t[k] ~= nil and type(t[k]) ~= "table" then return false end
	end
	return true
end

local function list(t, valid)
	if t == nil then return true end
	if type(t) ~= "table" then return false end
	local n = 0
	for i, v in t do
		if not finite(i) or i < 1 or i % 1 ~= 0 or i > #t or not valid(v) then return false end
		n += 1
	end
	return n == #t
end

local function named(rec)
	return type(rec) == "table" and type(rec.name) == "string"
end

function Guard.retired(name)
	return name == "Raft_repair_station" or name == "OilBarrel_SCENE"
end

local function toolState(rec)
	if not named(rec) or not tables(rec, {"attrs", "cfg", "numbers"}) then return false end
	if rec.icon ~= nil and type(rec.icon) ~= "string" then return false end
	for k, v in rec.cfg or {} do
		if type(k) ~= "string" or not finite(v) then return false end
	end
	return true
end

local function placed(rec)
	return named(rec) and (Guard.retired(rec.name) or (vector(rec.cf, 12) and tables(rec, {"attrs"})
		and list(rec.storedTools, toolState)))
end

local grid = {
	floors = {"gx", "gz"}, walls = {"gx", "gz", "side"}, beams = {"cx", "cz"},
	wallPanels = {"cx1", "cz1", "cx2", "cz2"}, wallArches = {"cx1", "cz1", "cx2", "cz2"},
	edgeWalls = {"cx1", "cz1", "cx2", "cz2"}, doors = {"cx1", "cz1", "cx2", "cz2"},
}

function Guard.valid(data)
	if data == nil then return true end
	if type(data) ~= "table" or not tables(data, {"raft", "inventory", "slotLayout", "world", "extra", "strength", "quests"}) then return false end
	if data.runId ~= nil and type(data.runId) ~= "string" then return false end
	if data.quests and not tables(data.quests, {"active", "permanentlyCompleted", "pendingRewards", "historyLog", "unlocked"}) then return false end
	if data.villagers ~= nil and not finite(data.villagers) then return false end
	for _, k in {"hasBackpack", "backpackTaken", "backpackHintHidden", "guestsCanDemolish"} do
		if data[k] ~= nil and type(data[k]) ~= "boolean" then return false end
	end
	for _, count in data.inventory or {} do
		if not finite(count) then return false end
	end
	if not list(data.tools, function(name) return type(name) == "string" end) then return false end
	if not list(data.toolsState, toolState) then return false end
	local r = data.raft or {}
	if not list(r.placed, placed) or not list(r.objects, placed) then return false end
	if r.raftPosition ~= nil and not vector(r.raftPosition, 12) then return false end
	for name, fields in grid do
		if not list(r[name], function(rec)
			if type(rec) ~= "table" then return false end
			for _, k in fields do if not finite(rec[k]) then return false end end
			return true
		end) then return false end
	end
	local w = data.world or {}
	if w.raftPos ~= nil and not vector(w.raftPos, 3) then return false end
	for _, name in {"islands", "houses", "rigs", "farms"} do
		if not list(w[name], function(rec)
			return type(rec) == "table" and vector(rec.cf, 12) and (rec.rel == nil or vector(rec.rel, 12))
				and (rec.burntCrops == nil or type(rec.burntCrops) == "string")
				and (rec.stationDisabled == nil or type(rec.stationDisabled) == "boolean")
		end) then return false end
	end
	local e = data.extra or {}
	if not tables(e, {"plrFlags", "wsFlags", "survival", "crates", "grills", "crew"}) then return false end
	for _, k in {"radiation", "health", "hunger", "thirst"} do
		if e.survival and e.survival[k] ~= nil and not finite(e.survival[k]) then return false end
	end
	return true
end

-- Версия живёт только на сервере. false означает прочитанный пустой ключ,
-- nil — первый снимок намеренно новой игры без чтения старого слота.
function Guard.version(info)
	return info and info.Version or false
end

function Guard.write(store, versions, key, snapshot)
	local expected = versions[key]
	-- Ответ на запись мог потеряться, хотя она прошла. По метке узнаём свой
	-- же снимок: иначе все следующие сохранения сессии ушли бы в отказ.
	snapshot.writer = versions.writer
	local saved, info = store:UpdateAsync(key, function(old, current)
		local version = Guard.version(current)
		local mine = snapshot.writer ~= nil and type(old) == "table" and old.writer == snapshot.writer
		if expected == nil then expected = version end
		if version ~= expected and not mine then return nil end
		return snapshot
	end)
	if saved == nil then
		versions.conflict = true
		versions[key] = expected -- повтор этой же сессии тоже не должен затереть чужую версию
		error("слот изменён другой сессией: " .. key)
	end
	versions[key] = Guard.version(info)
end

-- Экспорт команды и части мира возвращает живые таблицы.
function Guard.copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for k, v in value do result[k] = Guard.copy(v) end
	return result
end

function Guard.matches(data, runId)
	return not runId or not data.runId or data.runId == runId
end

return Guard
