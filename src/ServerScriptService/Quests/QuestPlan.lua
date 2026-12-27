-- Только порядок и сверка уже сделанного на плоту. Прогресс, выдача и
-- сохранение остаются у QuestState, в тех же записях, что и у других историй.
local Plan = {}

function Plan.nextId(rows, day, completed, outpostCleared)
	for number, row in ipairs(rows) do
		if number > day then break end
		if row.needs then continue end
		if row.link then
			for _, id in ipairs(row.link) do
				if not completed[id] then return id end
			end
			-- После двенадцатого куста могут оставаться бочки. За финал
			-- освобождения отвечает IslandClearSystem и его карточка острова.
			if row.requireClear and not outpostCleared then return nil end
		elseif not completed[row.id] then
			return row.id
		end
	end
	return nil
end

-- Общие счётчики — абсолютные значения, повторный вход их не прибавляет.
function Plan.restoreShared(def, progress, totals)
	local done, changed = true, false
	for i, obj in ipairs(def.objectives) do
		local total = obj.shared and totals[obj.eventType]
		if total and math.min(total, obj.goal) > (progress[i] or 0) then
			progress[i] = math.min(total, obj.goal)
			changed = true
		end
		if (progress[i] or 0) < obj.goal then done = false end
	end
	return done, changed
end

return Plan
