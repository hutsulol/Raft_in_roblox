local Mock = require("./save_mock")
local name = "Phone_Menu/DailyQuests"
local key = "v1_1_today"
local function setup()
	local db = Mock.store()
	local e = Mock.environment(db)
	local event = Mock.signal()
	e.game.ReplicatedStorage.WaitForChild = function() return { OnServerEvent = event } end
	e.os.date = function() return "today" end
	e.tick = e.os.clock
	e.buildFolder = function() return {}, {} end
	e.syncFolder = function() end
	local iron = 0
	e._G.AddResourceToInventory = function(_, item, n)
		assert(item == "Iron_Ingot")
		iron += n
	end
	db.values[key] = { questIds = {"iron", "logs"}, progress = {iron = 2, logs = 5},
		rewardXP = 20, rewardIronIngots = 2, claimed = false }
	Mock.run(e, Mock.section(name, nil, "local function stringValue") .. Mock.section(name, "local function readSave"))
	local xp = { Value = 0 }
	local function join()
		local p = Mock.player(1)
		function p:FindFirstChild(k)
			if k == "Characteristics" then return { FindFirstChild = function() return xp end } end
		end
		e.game.Players:add(p)
		return p
	end
	local function claim(p)
		e.task.spawn(function() event:fire(p, "claimDailyReward") end)
	end
	local function rewards(count)
		assert(xp.Value == count * 20 and iron == count * 2, "XP = " .. xp.Value .. ", слитков = " .. iron)
	end
	return db, e, join, claim, rewards
end

do
	local db, e, join, claim, rewards = setup()
	local p = join()
	local tries = 0
	db.writeHook = function() tries += 1 error("запись отклонена") end
	claim(p)
	e.task.step(20)
	e.game.Players:remove(p)
	db.writeHook = nil
	claim(join())
	rewards(1)
	assert(tries >= 2 and db.values[key].claimed and db.values[key].grantId)
end

do
	local db, e, join, claim, rewards = setup()
	local p = join()
	db.writeHook = function() error("нет связи") end
	claim(p)
	claim(p)
	e.task.step(20)
	rewards(0)
	assert(not db.values[key].claimed)
	db.writeHook = nil
	claim(p)
	rewards(1)
end

do
	local db, e, join, claim, rewards = setup()
	local p = join()
	local update = db.UpdateAsync
	function db:UpdateAsync(k, fn)
		update(self, k, fn)
		self.UpdateAsync = update
		error("ответ потерян")
	end
	claim(p)
	claim(p)
	rewards(0)
	local closed = false
	e.task.spawn(function() e.game.close() closed = true end)
	assert(not closed)
	e.task.step(10)
	assert(closed and db.values[key].claimed and db.values[key].grantId)
	rewards(1)
	local nextDb, _, rejoin, retry, newRewards = setup()
	nextDb.values[key] = db.values[key]
	retry(rejoin())
	newRewards(0)
end

do
	local db, e, join, claim, rewards = setup()
	local p = join()
	local other = table.clone(db.values[key])
	other.claimed, other.grantId = true, "other"
	db.conflict[key] = other
	claim(p)
	rewards(0)
	assert(db.values[key].grantId == "other")
end

do
	local db, e, join, claim, rewards = setup()
	db.values[key].progress.iron = 1
	local p = join()
	claim(p)
	rewards(0)
	e._G.OnQuestResource(p, "Iron_Ingot", 1)
	db.writeHook = function(_, data)
		if not data.claimed then e.task.wait(2) end
	end
	e.task.step(5)
	claim(p)
	e.task.step(5)
	assert(db.values[key].claimed and db.values[key].grantId)
	rewards(1)
end

-- Сервер остановился после фиксации, до выдачи. Следующий вход не повторяет её.
do
	local db, _, join, claim, rewards = setup()
	local update = db.UpdateAsync
	function db:UpdateAsync(k, fn)
		update(self, k, fn)
		error("ответ потерян")
	end
	claim(join())
	rewards(0)
	assert(db.values[key].grantId)
	local nextDb, _, rejoin, retry, newRewards = setup()
	nextDb.values[key] = db.values[key]
	retry(rejoin())
	newRewards(0)
end

-- Запись прогресса началась до выхода и не прошла с трёх попыток.
do
	local db, e, join = setup()
	db.values[key].progress.iron = 0
	local p = join()
	e._G.OnQuestResource(p, "Iron_Ingot", 1)
	local tries = 0
	db.writeHook = function()
		tries += 1
		if tries <= 3 then error("запись отклонена") end
	end
	e.task.step(5)
	e._G.OnQuestResource(p, "Iron_Ingot", 1)
	e.game.Players:remove(p)
	local closed = false
	e.task.spawn(function() e.game.close() closed = true end)
	assert(not closed)
	e.task.step(10)
	assert(closed and db.values[key].progress.iron == 2 and not db.values[key].claimed)
end

-- Первое сохранение заданий ещё в пути к моменту закрытия.
do
	local db, e, join = setup()
	db.values[key] = nil
	db.writeHook = function() e.task.wait(1) end
	join()
	local closed = false
	e.task.spawn(function() e.game.close() closed = true end)
	assert(not closed)
	e.task.step(2)
	assert(closed and db.values[key].questIds)
end

print("OK ежедневка: сбои, повтор, закрытие, конфликт выдач и автосохранение")
