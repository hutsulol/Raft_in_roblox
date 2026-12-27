-- Только порядок и сверка уже сделанного на плоту. Прогресс, выдача и
-- сохранение остаются у QuestState, в тех же записях, что и у других историй.
local Plan = {}

-- Таверну продают независимо от того, успели ли поставить всю ферму.
function Plan.purchases(stage)
	local orders = {}
	if stage == "fishing" then orders.Raft_fishing_spot = 1 end
	if stage == "tavern" or stage == "tavern_build" or stage == "done" then
		orders.Raft_farm_block = 2
		orders.Raft_farmer_hut = 1
	end
	if stage == "tavern_build" or stage == "done" then orders.IslandHall = 1 end
	return orders
end

function Plan.buildings(raft)
	local counts = { Raft_fishing_spot = 0, Raft_farm_block = 0, Raft_farmer_hut = 0, IslandHall = 0 }
	for _, m in ipairs(raft:GetChildren()) do
		if counts[m.Name] and m:IsA("Model") and not m:GetAttribute("PlacementGhost") then
			counts[m.Name] += 1
		end
	end
	return counts
end

-- После сноса уже потраченную покупку заново не выдаём.
function Plan.remaining(st, buildings)
	local left = Plan.purchases(st.stage)
	for name, count in pairs(left) do
		left[name] = math.max(0, count - buildings[name])
	end
	if left.Raft_farm_block then
		left.Raft_farm_block = math.min(left.Raft_farm_block, 2 - (st.blocksBuilt or 0))
		if st.farmBuilt then left.Raft_farmer_hut = 0 end
	end
	if st.stage == "done" or st.tavernBuilt then left.IslandHall = 0 end
	return left
end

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
		-- Постройки могут снести. Для них до закрытия показываем текущее
		-- число клеток, для необратимых событий сохраняем лучший результат.
		local value = total and math.min(total, obj.goal)
		local current = progress[i] or 0
		if value and (value > current or (obj.live and value < current)) then
			progress[i] = value
			changed = true
		end
		if (progress[i] or 0) < obj.goal then done = false end
	end
	return done, changed
end

return Plan
