-- Гонки на настоящих обработчиках входа, сохранения и выхода.
local Mock, raft = require("./save_mock"), require("./raft_mock")
local key, guest, index = raft.key, raft.guest, raft.index
local failures = 0
local function check(name, fn)
	local ok, err = pcall(fn)
	if not ok then failures += 1 warn(name, err) end
end

check("1. Передача при восстановлении", function()
	local db, e = raft.seeded()
	db.values[key].extra = { survival = {hunger = 77} }
	local p, q = e:join(1), e:join(2)
	e.task.step(1.7)
	if p.attrs.RaftSaveApplied and q.attrs.RaftSaveApplied then
		p.inv.Log -= 7
		q.inv.Log += 7
	end
	e.game.Players:remove(q)
	assert(p.inv.Log == 37 and db.values[guest].inventory.Log == 0)
	e.task.step(4)
	assert(p.attrs.RaftSaveApplied)
	p.inv.Log = 30
	e.game.Players:remove(p)
	assert(db.values[key].inventory.Log == 30)
end)

check("1. Мир ещё восстанавливается после перезахода", function()
	local db, e = raft.seeded()
	db.values[key].world = {islands = {{name = "Island", cf = raft.cf}}, villagers = 13}
	local spawn = e._G.SpawnIsland
	e._G.SpawnIsland = nil
	local p = e:join(1)
	e.task.step(2)
	e.game.Players:remove(p)
	local back = e:join(1)
	e.task.step(3)
	assert(not back.attrs.RaftSaveApplied)
	e._G.SpawnIsland = spawn
	e.task.step(4)
	assert(back.attrs.RaftSaveApplied and back.attrs.Villagers == 13)
end)

check("2. Общий снимок", function()
	local db, e = raft.seeded()
	local p, q = e:join(1), e:join(2)
	e.task.step(5)
	q.crew = {{id = "rose"}}
	db.writeHook = function(k)
		if k == key then
			p.inv.Log -= 7
			q.inv.Log += 7
			q.crew[1].id = "other"
			e.task.wait(1)
		elseif k == guest then e.task.wait(2) end
	end
	e:manual(p)
	e.task.step(1.2)
	assert(not p.reply)
	e.task.step(3)
	local a, b = db.values[key], db.values[guest]
	assert(p.reply and a.inventory.Log + b.inventory.Log == 37)
	assert(b.extra.crew[1].id == "rose")
	assert(a.saveId and a.saveId == b.saveId and a.runId and a.runId == b.runId)
end)

for _, failed in {guest, index} do
	check("2. Ошибка записи " .. failed, function()
		local db, e = raft.seeded()
		local p = e:join(1)
		e:join(2)
		e.task.step(5)
		local calls, message = 0, nil
		e._G.NotifyPlayer = function(_, data) message = data.body end
		db.writeHook = function(k)
			if k == failed then calls += 1 error("нет связи") end
		end
		e:manual(p)
		e.task.step(10)
		assert(p.reply == false and calls >= 2 and message)
	end)
end

check("2. Повтор и выход гостя во время записи", function()
	local db, e = raft.seeded()
	local p, q = e:join(1), e:join(2)
	e.task.step(5)
	local attempts, saveId = 0, nil
	db.writeHook = function(k, data)
		if k == key then e.task.wait(1) end
		if k ~= guest then return end
		attempts += 1
		if attempts == 1 then saveId = data.saveId error("обрыв") end
		if attempts == 2 then assert(data.saveId == saveId and data.inventory.Log == 0) end
	end
	e:manual(p)
	q.inv.Log = 7
	e.game.Players:remove(q)
	local back = e:join(2)
	e.task.step(8)
	assert(p.reply and attempts == 3 and db.writes[guest] == 2)
	assert(back.attrs.RaftSaveApplied and back.inv.Log == 7)
end)

check("2. Гость не выбирает чужой слот капитана", function()
	local db, e = raft.seeded()
	e:join(1, 1, false)
	db.values.player_1_s2 = {inventory = {Log = 81}}
	local q = e:join(2, 2)
	e.task.step(5)
	e:manual(q)
	assert(q.reply == false and db.values.player_1_s2.inventory.Log == 81 and not db.writes[index])
end)

check("4. Быстрый перезаход", function()
	local db, e = raft.seeded()
	local p = e:join(1)
	e.task.step(5)
	p.inv.Log = 72
	db.writeHook = function(k) if k == key then e.task.wait(3) end end
	e.game.Players:remove(p)
	local q = e:join(1)
	e.task.step(9)
	assert(q.attrs.RaftSaveApplied and q.inv.Log == 72)
	q.inv.Log = 100
	e.game.Players:remove(q)
	e.task.step(4)
	assert(db.values[key].inventory.Log == 100)
end)

check("4. Конфликт", function()
	local db, e = raft.seeded()
	local p = e:join(1)
	e.task.step(5)
	local message
	e._G.NotifyPlayer = function(_, data) message = data.body end
	db.conflict[key] = {inventory = {Log = 90}}
	e:manual(p)
	assert(p.reply == false and not p.attrs.RaftSaveApplied and message)
	e:close()
	assert(db.values[key].inventory.Log == 90)
end)

check("7. Смена мира", function()
	local db = Mock.store()
	local slot, other = "player_1_s3", "guest_2_1_3"
	db.values[other] = {runId = "old", inventory = {Log = 77}, extra = {crew = {{id = "rose"}}}}
	local e = raft.server(db)
	e:join(1, 3, false)
	e.task.step(5)
	e:close()
	local nextServer = raft.server(db)
	local q = nextServer:join(2, 3)
	nextServer.task.step(5)
	assert(q.inv.Log == 0 and not q.crew)
	nextServer:join(1, 3)
	nextServer.task.step(6)
	local id = db.values[slot].runId
	nextServer:close()
	assert(id and db.values[slot].runId == id and db.values[other].runId == id)
end)

for _, missing in {"owner", "guest", "neither"} do
	check("7. Миграция " .. missing, function()
		local db, e = raft.seeded()
		if missing ~= "owner" then db.values[key].runId = "world" end
		db.values[guest] = {inventory = {Log = 18}}
		if missing ~= "guest" then db.values[guest].runId = "world" end
		local p, q = e:join(1), e:join(2)
		e.task.step(6)
		assert(q.inv.Log == 18)
		e:manual(p)
		local id = db.values[key].runId
		assert(p.reply and id and id == db.values[guest].runId)
		if missing ~= "owner" then assert(id == "world") end
	end)
end

check("17. Ранний вход", function()
	local db = raft.seeded()
	local e = raft.server(db, true)
	e.task.step(5)
	assert(e.early.attrs.RaftSaveApplied)
	e.task.spawn(function() e.game.Players.PlayerAdded:fire(e.early) end)
	e.task.step(6)
	assert(e.early.attrs.RaftSaveApplied and e.early.inv.Log == 37 and #e.early.ChildAdded == 1)
end)

check("17. DNA", function()
	local e = Mock.environment(Mock.store())
	e.Players, e.states = e.game.Players, {}
	local p, calls = Mock.player(1), 0
	e.Players:add(p)
	e.dnaStore, e.FRAGMENT_COUNT = Mock.store(), 3
	e.dnaStore.values.Player_1 = {pirate = {researchPoints = 7}}
	e.dnaStore.readHook = function() calls += 1 e.task.wait(1) end
	local name = "Mercenarys/DnaResearch"
	Mock.run(e, Mock.section(name, "local function freshMercState", "local function getOrCreateMercState")
		.. Mock.section(name, "local writable =", "-- ─── Capsule helpers")
		.. Mock.section(name, "-- ─── Player lifecycle", "Players.PlayerRemoving:Connect"))
	assert(calls == 1)
	for _, fn in e.Players.PlayerAdded do e.task.spawn(fn, p) end
	assert(calls == 1)
	e.task.step(2)
	assert(calls == 1 and e.states[p].pirate.researchPoints == 7)
end)

check("Раскладка", function()
	local db, e = raft.seeded()
	db.values[key].slotLayout = {["7"] = {name = "Log", type = "resource", count = 7}}
	local p = e:join(1)
	local sync = e.game.ReplicatedStorage.children[1].OnServerEvent
	e.task.step(1.2)
	sync:fire(p, {})
	e.task.step(4)
	assert(p.layout and p.layout["7"] and p.token)
	p.layout = nil
	sync:fire(p, "ready")
	assert(p.layout and p.layout["7"])
	sync:fire(p, "restored", "неверный")
	sync:fire(p, {})
	assert(e._G.GetClientSlotLayout(p)["7"])
	sync:fire(p, "restored", p.token)
	sync:fire(p, {})
	assert(not next(e._G.GetClientSlotLayout(p)))
end)

check("Личный рюкзак", function()
	for _, legacy in {false, true} do
		local db, e = raft.seeded()
		local s = db.values[key]
		s.backpackTaken = true
		if not legacy then s.hasBackpack, s.backpackTakenBy = false, "2" end
		local p = e:join(1)
		e.task.step(5)
		assert(e.workspace.attrs.BackpackTaken and (p.attrs.HasBackpack == true) == legacy)
	end
end)

check("Бой 6. Сохранение раньше обработчика спасения", function()
	local db, e = raft.seeded()
	local p = e:join(1)
	e.task.step(5)
	e.Players, e.downed, e.final, e.carrying = e.game.Players, {}, {}, {}
	e.downed[p] = {char = p.Character, player = p}
	e.release = function(s) e.downed[s.player] = nil end
	e.refresh, e.watch = function() end, function() end
	e._G.TeamDeath = function()
		e.workspace.attrs.TeamLivesSpent = (e.workspace.attrs.TeamLivesSpent or 0) + 1
	end
	Mock.run(e, Mock.section("RescueSystem", "local function chargeLife", "local function respawn")
		.. Mock.section("RescueSystem", "Players.PlayerAdded:Connect", "remote.OnServerEvent:Connect"))
	e.Players:remove(p)
	assert(e.workspace.attrs.TeamLivesSpent == 1 and db.values[key].extra.wsFlags.TeamLivesSpent == 1)
end)

check("Studio без базы: играть можно, записи нет", function()
	-- База закрыта: каждый запрос отвечает отказом в доступе.
	local db, e = raft.seeded()
	e._G.__studio = true
	db.readHook = function() error("Studio access to API access is not allowed") end
	local p, q = e:join(1), e:join(2)
	e.task.step(12)
	assert(p.attrs.RaftSaveApplied and q.attrs.RaftSaveApplied, "игрок заблокирован")
	e:manual(p)
	e:close()
	assert(p.reply == false and not db.writes[key] and db.values[key].inventory.Log == 37)
	-- Неопубликованный плейс: хранилища нет вовсе.
	local e2 = raft.server(nil)
	e2._G.__studio = true
	local a, b = e2:join(1, 1, false), e2:join(2, 1, false)
	e2.task.step(12)
	assert(a.attrs.RaftSaveApplied and b.attrs.RaftSaveApplied, "без хранилища заблокирован")
end)

assert(failures == 0, "Ошибок: " .. failures)
print("OK save_races")
