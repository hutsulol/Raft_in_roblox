local Sessions = {}
local LIMIT = 16

-- Номер последней сессии, видимый при загрузке, переживает повторы UpdateAsync.
function Sessions.apply(data, id, delta, loadedSerial, finished)
	local list = data.pirateSessions
	local serial = tonumber(data.sessionSerial) or 0
	if type(list) ~= "table" then
		list = {}
		-- Старая дельта уже включена в баланс.
		if type(data.session) == "string" then
			serial += 1
			list[1] = { id = data.session, delta = tonumber(data.sessionDelta) or 0, serial = serial }
		end
	end

	local entry
	for _, item in list do
		if item.id == id then entry = item break end
	end
	if not entry then
		-- Удалённая метка могла принадлежать этому входу. Повторно начислять нельзя.
		if (data.retiredSession or 0) > loadedSerial then return false end
		serial += 1
		entry = { id = id, delta = 0, serial = serial }
		if #list >= LIMIT then
			local index = 1
			for i, item in list do
				if item.finished then index = i break end
			end
			local retired = table.remove(list, index)
			data.retiredSession = math.max(data.retiredSession or 0, retired.serial)
		end
		table.insert(list, entry)
	end

	local base = tonumber(data.pirate) or 0
	data.pirate = if delta == entry.delta then base else math.max(0, math.floor(base - entry.delta + delta))
	entry.delta = delta
	if finished then entry.finished = true end
	data.pirateSessions, data.sessionSerial = list, serial
	data.session, data.sessionDelta = id, delta
	return true
end

return Sessions
