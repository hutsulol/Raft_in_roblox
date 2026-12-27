-- Одна воронка на аккаунт, сквозь слоты и новые забеги. В AnalyticsService
-- уходят только фиксированные имена, числа и две метки игрового дня.
local Analytics = {}
local steps = { "Backpack", "ThreeLogs", "FirstBuilding", "FirstUpgrade", "Island", "Day5", "Return" }
local quests = {
	["built:FarmBlock"] = "FirstBuilding",
	["built:FarmerHut"] = "FirstBuilding",
	["built:IslandHall"] = "FirstBuilding",
	["placed:FishingSpot"] = "FirstBuilding",
	["reached:StartIsle"] = "Island",
}

-- Остров можно посетить до улучшения. Запоминаем факт, но не перескакиваем
-- через пропуски: Roblox может засчитать и все предыдущие шаги.
local function completed(f)
	for i, name in ipairs(steps) do
		if not f[name] then return i - 1 end
	end
	return #steps
end

local function merge(saved, seen)
	local f = { logs = math.max(saved.logs or 0, seen.logs or 0) }
	for _, name in ipairs(steps) do
		if saved[name] == true or seen[name] == true then f[name] = true end
	end
	if f.logs >= 3 then f.ThreeLogs = true end
	return f
end

-- Отдельно проверяем старые плоты, появившиеся до общей базы прогресса.
-- Первый слот мог существовать ещё без индекса. При ошибке не зачисляем.
local function noOldRaft(player)
	local shared = require(game:GetService("ReplicatedStorage").RaftSaveShared)
	local store = game:GetService("DataStoreService"):GetDataStore(shared.STORE_NAME)
	local index = store:GetAsync(shared.indexKey(player.UserId))
	if index ~= nil and next(shared.normalizeIndex(index).slots) then return false end
	return store:GetAsync(shared.slotKey(player.UserId, 1)) == nil
end

-- Общий бюджет на скользящую минуту, включая неудачные попытки.
local times, warned = {}, {}
local function send(kind, log)
	local now = os.clock()
	while times[1] and times[1] <= now - 60 do table.remove(times, 1) end
	if #times >= 100 + 10 * #game:GetService("Players"):GetPlayers() then return end
	table.insert(times, now)
	local ok = pcall(function() log(game:GetService("AnalyticsService")) end)
	if not ok and not warned[kind] then
		warned[kind] = true
		warn("[OceanAnalytics] Не удалось отправить " .. kind)
	end
end

local function workers()
	local count = 0
	for _, farm in ipairs(_G.RaftFarmList()) do
		if farm.worker and farm.worker.Parent then count += 1 end
	end
	for _, spot in ipairs(_G.RaftFishingList()) do
		if spot.npc and spot.npc.Parent then count += 1 end
	end
	return count
end

-- Не шлём отдельное событие на каждую монету или порцию. Баланс каждой
-- суммы — после последней операции этого направления за день.
local function flush(player, s, partial)
	local d = s.totals
	s.totals = {}
	if not s.day or s.skipped then return end
	local day = s.day
	local function fields()
		return {
			[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = day < 100 and tostring(day) or "100+",
			[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = partial and "Exit" or "Dawn",
		}
	end
	-- Последним должен уйти фактический конечный баланс.
	local order = d.last == "Income" and { "Spending", "Income" } or { "Income", "Spending" }
	for _, kind in ipairs(order) do
		if d[kind] then
			send(kind, function(service)
				local flow = Enum.AnalyticsEconomyFlowType
				service:LogEconomyEvent(player, kind == "Income" and flow.Source or flow.Sink,
					"Pirate", d[kind], d[kind .. "Balance"], Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
					"DayTotal", fields())
			end)
		end
	end
	send("FoodEaten", function(service)
		service:LogCustomEvent(player, "FoodEaten", d.Food or 0, fields())
	end)
	send("RaftWorkers", function(service)
		service:LogCustomEvent(player, "RaftWorkers", workers(), fields())
	end)
end

function Analytics.start(players, store, keyFor)
	if _G.OceanAnalytics then return end
	local sessions = {}

	-- Сначала атомарно занимаем шаги, затем отправляем. UpdateAsync вправе
	-- повторить callback, поэтому внутри него нет вызовов AnalyticsService.
	-- Сбой после фиксации может потерять событие, но не создаст дубль.
	local function persist(player, s)
		if s.fresh and not noOldRaft(player) then s.disabled = true return end
		repeat
			s.dirty = false
			local seen = table.clone(s.seen)
			local before
			local result = store:UpdateAsync(keyFor(player.UserId), function(old)
				-- После пустого Profile рекорд дня мог записаться раньше заданий.
				if s.fresh and s.newQuests then
					if old == nil then old = {} end
					if type(old) == "table" and old.oceanFunnel == nil then old.oceanFunnel = {} end
				end
				if type(old) ~= "table" or type(old.oceanFunnel) ~= "table" then return nil end
				before = completed(old.oceanFunnel)
				old.oceanFunnel = merge(old.oceanFunnel, seen)
				return old
			end)
			if not result then s.disabled = true return end
			s.fresh = false
			local last = completed(result.oceanFunnel)
			for i = before + 1, last do
				send("Onboarding", function(service)
					service:LogOnboardingFunnelStepEvent(player, i, steps[i])
				end)
			end
			if last == #steps then s.disabled = true end
		until not s.dirty or s.disabled
	end

	local function schedule(player, s)
		s.dirty = true
		if s.writing or s.disabled or not s.loaded or (s.fresh and not s.newQuests) then return end
		s.writing = true
		task.defer(function()
			local ok = pcall(persist, player, s)
			if not ok then
				task.wait(2)
				pcall(persist, player, s)
			end
			s.writing = false
		end)
	end

	local function record(player, event, value, extra)
		local s = sessions[player]
		if not s then return end
		local d = s.totals
		if event == "Income" or event == "Spending" then
			d[event] = (d[event] or 0) + value
			d[event .. "Balance"] = extra
			d.last = event
			return
		elseif event == "Food" then
			d.Food = (d.Food or 0) + 1
			return
		elseif event == "Day" then
			if not player:GetAttribute("RaftSaveApplied") or value < 1 then return end
			s.skipped = extra
			if s.day and value > s.day then flush(player, s, false) end
			s.day = value
			if s.skipped or value < 5 then return end
			event = "Day5"
		end

		if s.disabled then return end
		if event == "Profile" then
			if s.loaded then return end
			s.loaded = true
			s.fresh = value == nil
			if not s.fresh then
				-- Отсутствие поля у существующего профиля означает ветерана.
				local saved = type(value) == "table" and value.oceanFunnel
				if type(saved) ~= "table" or completed(saved) == #steps then s.disabled = true return end
				s.seen.logs = math.min(3, (saved.logs or 0) + (s.seen.logs or 0))
				s.seen = merge(saved, s.seen)
				-- Только новый вход после достижения пятого дня.
				if saved.Day5 and not saved.Return then s.seen.Return = true
				elseif not s.dirty then return end
			end
		elseif event == "NewQuests" then
			s.newQuests = value
			if not s.fresh then return end
		else
			if event == "Quest" then
				if value == "resource:Log" then
					local logs = s.seen.logs or 0
					if logs >= 3 or type(extra) ~= "number" or not (extra >= 1 and extra < math.huge) then return end
					s.seen.logs = math.min(3, logs + math.floor(extra))
					schedule(player, s)
					return
				end
				event = quests[value]
			end
			if not event or not table.find(steps, event) or s.seen[event] then return end
			s.seen[event] = true
		end
		schedule(player, s)
	end

	local function join(player)
		if sessions[player] then return end
		sessions[player] = { seen = {}, totals = {} }
		local function ready()
			pcall(function()
				local dc = game:GetService("ReplicatedStorage"):FindFirstChild("DayCount")
				record(player, "Day", _G.GetRunDays(player), dc and dc:GetAttribute("Skipped"))
			end)
		end
		if player:GetAttribute("RaftSaveApplied") then ready()
		else player:GetAttributeChangedSignal("RaftSaveApplied"):Once(ready) end
	end
	local function leave(player)
		local s = sessions[player]
		sessions[player] = nil
		if s then pcall(flush, player, s, true) end
	end
	players.PlayerAdded:Connect(function(player) pcall(join, player) end)
	players.PlayerRemoving:Connect(leave)
	for _, player in ipairs(players:GetPlayers()) do pcall(join, player) end
	game:BindToClose(function()
		for player in pairs(sessions) do leave(player) end
	end)
	_G.OceanAnalytics = record
end

return Analytics
