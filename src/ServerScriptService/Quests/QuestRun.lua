local QuestRun = {}
local maps = { "active", "permanentlyCompleted", "pendingRewards", "unlocked" }

local function story(id, catalog, archive)
	local def = catalog and catalog.get(id)
	if def then return def.kind == "story" end
	-- В бете часть старого каталога выключена.
	return archive[id] ~= nil or id == "lostInTheWoods" or id == "strandedSurvivor"
		or id:match("^plan_") ~= nil or id:match("^onboarding_") ~= nil
		or id:match("^order_") ~= nil
end

local function entries(t)
	return type(t) == "table" and t or {}
end

function QuestRun.split(s, catalog, archive)
	local run = { radioDay = s.radioDay, radioReply = s.radioReply, chosenQuest = s.chosenQuest,
		untrackedByUser = s.untrackedByUser, historyLog = {},
		orderDay = s.orderDay, orderId = s.orderId, joinDay = s.joinDay }
	local profile = { lastDailyDate = s.lastDailyDate, dailySelection = s.dailySelection, historyLog = {} }
	for _, field in ipairs(maps) do
		run[field], profile[field] = {}, {}
		for id, value in pairs(entries(s[field])) do
			if type(id) == "string" then
				local target = story(id, catalog, archive) and run or profile
				target[field][id] = value
			end
		end
	end
	for _, entry in ipairs(entries(s.historyLog)) do
		if type(entry) == "table" and type(entry.id) == "string" then
			local target = story(entry.id, catalog, archive) and run or profile
			table.insert(target.historyLog, entry)
		end
	end
	return run, profile
end

-- Старый общий сюжет резервируем за первым продолженным слотом. До записи
-- вещей оставляем копию для повтора загрузки при сбое сохранения.
function QuestRun.profile(old, current, catalog, archive)
	local legacy, profile = QuestRun.split(old, catalog, archive)
	if current then
		local _, account = QuestRun.split(current, catalog, archive)
		profile = account
	end
	profile.legacyRun = old.legacyRun
	profile.legacyQuests = old.legacyQuests
	if not old.legacyRun and (next(legacy.active) or next(legacy.permanentlyCompleted)
		or next(legacy.pendingRewards) or next(legacy.unlocked) or #legacy.historyLog > 0
		or legacy.radioReply or (tonumber(legacy.radioDay) or 0) > 0) then
		profile.legacyQuests = legacy
	end
	return profile
end

function QuestRun.combine(profile, record, key)
	local run = record and record.quests
	if record and not run and profile.legacyRun == key then run = profile.legacyQuests end
	run = run or {}
	for _, field in ipairs(maps) do
		for id, value in pairs(entries(run[field])) do profile[field][id] = value end
	end
	profile.radioDay, profile.radioReply = run.radioDay, run.radioReply
	profile.chosenQuest, profile.untrackedByUser = run.chosenQuest, run.untrackedByUser
	profile.orderDay, profile.orderId, profile.joinDay = run.orderDay, run.orderId, run.joinDay
	for _, entry in ipairs(entries(run.historyLog)) do
		if type(entry) == "table" then table.insert(profile.historyLog, entry) end
	end
	table.sort(profile.historyLog, function(a, b)
		return (tonumber(a.completedAt) or 0) > (tonumber(b.completedAt) or 0)
	end)
	while #profile.historyLog > 50 do table.remove(profile.historyLog) end
	return profile
end

return QuestRun
