--------------------------------------------------------------------
-- EarlyStart (сервер): первые покупки у пресса и приход освобождённого.
-- Правила и цены — ReplicatedStorage.EarlyStart, экран — EarlyStart.client.
-- Состояние едет в сейв плота вместе с сюжетом торговца: st.early
--   done = { [id цели] = true }, map = карта открыта, arrived = житель на плоту.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local E = require(RS:WaitForChild("EarlyStart"))
if not E.ENABLED then return end
local LOG = "[Новое начало]"

local evt = Instance.new("RemoteEvent")
evt.Name = "EarlyStartEvent"
evt.Parent = RS
local call = Instance.new("RemoteFunction")
call.Name = "EarlyStartCall"
call.Parent = RS

local function story()
	if typeof(_G.MerchantStoryState) ~= "function" then return nil end
	local st, loaded = _G.MerchantStoryState()
	if not loaded then return nil end
	st.early = E.restore(st.early, st.stage)
	return st, st.early
end
local function day()
	local v = RS:FindFirstChild("DayCount")
	return v and v.Value or 1
end
local function raftNow()
	local raft = workspace:FindFirstChild("Raft")
	return raft and raft.PrimaryPart and raft or nil
end
local function aliveRoot(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and hum and hum.Health > 0) then return nil end
	return root, hum
end
local function notify(player, title, body, kind)
	if typeof(_G.NotifyPlayer) == "function" then
		_G.NotifyPlayer(player, { type = kind or "info", title = title, body = body })
	end
end

-- ближайшая цель видна всем: клиенты читают атрибут
local function refresh()
	local st, early = story()
	if not st then return end
	local g = E.next(early.done, st.stage)
	workspace:SetAttribute(E.GOAL_ATTR, g and g.id or "")
	if early.map then workspace:SetAttribute(E.MAP_ATTR, true) end
end

local function cellsFor(kind)
	if typeof(_G.RaftFreeCells) ~= "function" then return {} end
	local free, floor = _G.RaftFreeCells()
	return kind == "gift" and E.stationCells(free, floor) or free
end

-- ═══ покупка у пресса ═══
local function nearPress(player)
	local raft, root = raftNow(), aliveRoot(player)
	local mill = raft and raft:FindFirstChild("TideMill")
	return root and mill and mill.PrimaryPart and (root.Position - mill.PrimaryPart.Position).Magnitude < 22
end

local buying = false
local function buy(player, id, gx, gz)
	local st, early = story()
	if not st or not player:GetAttribute("RaftSaveApplied") then return false, "Подожди секунду" end
	local g = E.next(early.done, st.stage)
	if not g or g.id ~= id or not g.price then return false, "Уже куплено" end
	if not nearPress(player) then return false, "Подойди к прессу" end
	if buying then return false, "Подожди секунду" end
	buying = true
	local ok, res, why = pcall(function()
		if g.kind == "net" then
			if typeof(gx) ~= "number" or typeof(gz) ~= "number" or not E.has(cellsFor("net"), gx, gz) then
				return false, "Эта клетка занята"
			end
			-- сначала деньги, потом клетка: не встала — возвращаем
			if not _G.SpendPirate(player, g.price) then return false, "Не хватает монет" end
			if not _G.BuildRaftCell(player, "net", gx, gz) then
				_G.AddPirate(player, g.price)
				return false, "Сюда не встаёт, выбери другую клетку"
			end
			return true
		end
		return _G.MerchantStoryBuy(player, g.kind, function() return _G.SpendPirate(player, g.price) end)
	end)
	buying = false
	if not ok then warn(LOG .. " покупка: " .. tostring(res)) return false, "Не получилось, попробуй ещё раз" end
	if not res then return false, why end
	early.done[g.id] = true
	print(("%s %s купил «%s» за %d"):format(LOG, player.Name, g.name, g.price))
	if g.id == "net1" and typeof(_G.OnQuestEvent) == "function" then
		pcall(_G.OnQuestEvent, player, "bought:EarlyNet", 1)
	end
	refresh()
	return true
end

-- ═══ сцена освобождённого ═══
local scene = nil   -- { player, deadline, busy }

-- на острове его больше нет: он уже на плоту
local function hideOnIsland()
	local island = workspace:FindFirstChild("StartIsle_SCENE")
	if not island then return end
	local case = island:FindFirstChild("CaptiveSuitcase")
	if case then case:Destroy() end
	local actors = island:FindFirstChild("StartCoveActors")
	local cm = actors and actors:FindFirstChild("Captive_Prisoner")
	for _, d in ipairs(cm and cm:GetDescendants() or {}) do
		if d:IsA("BasePart") or d:IsA("Decal") then d.Transparency = 1 end
		if d:IsA("BasePart") then d.CanCollide, d.CanQuery = false, false end
		if d:IsA("ProximityPrompt") then d.Enabled = false end
	end
end

local function settle(player, gx, gz)
	local st, early = story()
	if not st or st.stage ~= "intro" then return false, "Он уже устроился" end
	if not E.has(cellsFor("gift"), gx, gz) then return false, "Сюда нельзя: нужна вода рядом" end
	local tile = _G.BuildRaftCell(player, "raft", gx, gz)
	if not tile then return false, "Сюда не встаёт, выбери другую клетку" end
	task.wait(0.1)   -- клетка приварилась, поза станции считается от неё
	local spot = _G.PlaceFishingSpot(player, tile)
	if not spot then
		tile:Destroy()
		return false, "Рыбаку нужна вода рядом, выбери другую клетку"
	end
	early.done.fishing, early.arrived, early.map = true, true, true
	_G.MerchantStorySettled()
	local granted, why = _G.GrantSurvivor(player, E.CAPTIVE, true)
	if not granted then warn(LOG .. " житель не выдан: " .. tostring(why)) end
	task.spawn(function()
		-- станция сначала получает уровень (BuildingUpgradeServer), потом попадает в список
		for _ = 1, 40 do
			local ok, err = _G.SurvivorAssignTo(player, E.CAPTIVE, spot)
			if ok then return end
			why = err
			task.wait(0.25)
		end
		warn(LOG .. " не встал на рыбацкое место: " .. tostring(why))
	end)
	print(("%s %s поселил освобождённого, клетка (%d,%d)"):format(LOG, player.Name, gx, gz))
	refresh()
	return true
end

local function finish()
	scene = nil
	evt:FireAllClients("open")
end

-- кто сейчас стоит на плоту: сперва тот, кто освободил
local function onRaft(player)
	local raft, root, hum = raftNow(), aliveRoot(player)
	if not (raft and root) or player:GetAttribute("PoisonCoveMissionActive") then return false end
	if raft:GetAttribute("Pilot") == player.UserId or (hum and hum.Sit) then return false end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { raft }
	return workspace:Raycast(root.Position, Vector3.new(0, -12, 0), params) ~= nil
end

local skipped = {}   -- [Player] = true: сцену уже показывали, но клетку он не выбрал
local function choose()
	local by = workspace:GetAttribute("CoveCaptiveFreedBy")
	local first = nil
	for _, p in ipairs(Players:GetPlayers()) do
		if onRaft(p) and not skipped[p] then
			if p.UserId == by then return p end
			first = first or p
		end
	end
	return first
end

local function autoSettle(player)
	for _, c in ipairs(cellsFor("gift")) do
		if settle(player, c.gx, c.gz) then return true end
	end
	return false
end

call.OnServerInvoke = function(player, action, a, b, c)
	if action == "cells" then
		local raft = raftNow()
		if not raft then return nil end
		local gift = a == "gift"
		if gift and not (scene and scene.player == player) then return nil end
		local free = cellsFor(gift and "gift" or "net")
		return free
	elseif action == "buy" then
		return buy(player, a, b, c)
	elseif action == "place" then
		if not scene or scene.player ~= player or scene.busy then return false, "Подожди секунду" end
		if typeof(a) ~= "number" or typeof(b) ~= "number" then return false, "Выбери клетку" end
		scene.busy = true
		local ok, res, why = pcall(settle, player, a, b)
		if scene then scene.busy = false end
		if not ok then warn(LOG .. " поселение: " .. tostring(res)) return false, "Не получилось, попробуй ещё раз" end
		if res then finish() end
		return res, why
	end
	return nil
end

-- сцена закрылась у игрока, а клетка не выбрана (умер, вышел): отдаём другому
evt.OnServerEvent:Connect(function(player, action)
	if action == "cancel" and scene and scene.player == player and not scene.busy then
		skipped[player] = true
		scene = nil
	end
end)
Players.PlayerRemoving:Connect(function(p)
	skipped[p] = nil
	if scene and scene.player == p then scene = nil end
end)

workspace:SetAttribute(E.GOAL_ATTR, "")
task.spawn(function()
	local freedAt = nil
	while true do
		task.wait(1)
		local st, early = story()
		if not st then continue end
		refresh()
		if st.stage ~= "intro" then
			if early.arrived then hideOnIsland() end
			continue
		end
		-- «Первое дерево» закрыто → зовём к прессу
		if not early.done.net1 and typeof(_G.GetQuestState) == "function" then
			for _, p in ipairs(Players:GetPlayers()) do
				local q = _G.GetQuestState(p)
				if q and q.permanentlyCompleted.onboarding_logs and not q.unlocked.early_first_building then
					_G.TrackQuest(p, "early_first_building")
				end
			end
		end
		local freed = workspace:GetAttribute("CoveCaptiveFreed") == true
		if not freed and day() < E.FALLBACK_DAY then continue end
		freedAt = freedAt or os.clock()
		if os.clock() - freedAt < 4 then continue end
		if scene then
			if os.clock() > scene.deadline and not scene.busy then
				local p = scene.player
				evt:FireClient(p, "close")
				if autoSettle(p) then finish() else scene = nil end
			end
			continue
		end
		local p = choose()
		if not p then
			-- все уже закрывали сцену — ставим сами, чтобы игра не застряла
			if next(skipped) then
				local any = nil
				for q in pairs(skipped) do if onRaft(q) then any = q end end
				if any and autoSettle(any) then finish() end
			end
			continue
		end
		scene = { player = p, deadline = os.clock() + E.SCENE_LIMIT, busy = false }
		hideOnIsland()
		evt:FireClient(p, "scene", freed and "CaptiveThanks" or "CaptiveEscaped")
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= p then
				notify(other, "Освобождённый пришёл на плот", p.DisplayName .. " выбирает ему место")
			end
		end
		print(("%s сцена у %s"):format(LOG, p.Name))
	end
end)
print(LOG .. " готово")
