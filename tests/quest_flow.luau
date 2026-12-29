-- Настоящие RaftSaveSystem и QuestState вместе: какой квест на трекере, «дело
-- плота» раз в день, выплата по частям, перезаход, гость и старые сейвы.
local Mock = require("./save_mock")
local raft = require("./raft_mock")
local Rewards = require("../src/ServerScriptService/Quests/QuestRewards")
local Director = require("../src/ServerScriptService/Quests/QuestDirector")
Rewards.FINDS_ENABLED = false   -- здесь считаем точную награду; находка — ниже и в quest_find

-- ── Выбор ──
do
	local function ids(...)
		local t = {}
		for _, id in ipairs({ ... }) do table.insert(t, { id = id }) end
		return t
	end
	assert(Director.pick(ids("onboarding_beet", "plan_hook_press", "onboarding_raft")) == "onboarding_raft")
	assert(Director.pick(ids("plan_hook_press", "poisoncove_pirate", "onboarding_raft")) == "poisoncove_pirate", "сцена идёт сейчас")
	assert(Director.pick(ids("storage_box", "onboarding_purifier")) == "onboarding_purifier", "вода важнее ящика")
	local first, second = Director.pick({ { id = "onboarding_beet", waiting = true }, { id = "order_hook", order = true } })
	assert(first == "order_hook" and second == "onboarding_beet", "пока растёт урожай, показываем дело")
	assert(Director.pick({}) == nil)
	local world = { fisher = true, boats = true, loot = true }
	local last
	for day = 1, 60 do
		local id = Director.order(day, world, last)
		assert((id == nil) == (day < 4) and (not id or id ~= last), "день " .. day)
		assert(id ~= "order_boat" or day >= 6)
		last = id or last
		local bare = Director.order(day, {}, nil)
		assert(not bare or bare == "order_hook" or bare == "order_deck" or bare == "order_press")
	end
	assert(Director.order(9, {}, nil, false, { order_hook = true, order_deck = true, order_press = true }) == nil)
end

local names = { "QuestRewards", "QuestDirector", "QuestPlan", "PlanRadio", "QuestRun" }
local function server(db)
	local e = raft.server(db)
	local rs = e.game.ReplicatedStorage
	rs.DayCount = { Value = 1, Changed = Mock.signal() }
	rs.QuestState = { OnServerEvent = Mock.signal(), FireClient = function(_, p, action, data)
		if action == "state" then p.view = data elseif action ~= "book" then table.insert(p.rewards, data) end
	end }
	function rs:FindFirstChild(name) return self[name] end
	function rs:WaitForChild(name) return self[name] or name end
	function e.workspace:GetAttributeChangedSignal() return Mock.signal() end
	e.game.ServerStorage = { MechanicArchive = { Quests = {} } }
	local env = table.clone(e)
	env.os.date = os.date
	env.require = function(k)
		if k == "QuestGraph" then return require("../src/ReplicatedStorage/QuestGraph") end
		if table.find(names, k) then return require("../src/ServerScriptService/Quests/" .. k) end
		if k == "ResourceNamesRu" then return function(name) return name end end
		return k
	end
	local g = e._G
	-- Как в InventoryManager: у всех известных ресурсов есть ключ, иначе сейв их не вернёт.
	g.GetInventory = function(p)
		for _, name in ipairs({ "Log", "Plastic", "Stone", "Leaves", "Compost", "Rope", "Beet" }) do p.inv[name] = p.inv[name] or 0 end
		return p.inv
	end
	g.GetInventoryCapacity = function(p) return p.room or 90 end
	g.AddResourceToInventory = function(p, name, n)
		p.inv[name] = (p.inv[name] or 0) + n
		return n, 0
	end
	g.AddPirate = function(p, n)
		p.attrs.Pirate = (p.attrs.Pirate or 0) + n
		return p.attrs.Pirate
	end
	Mock.run(env, Mock.section("Quests/QuestCatalog"))
	Mock.run(env, Mock.section("Quests/QuestState"))
	function e:ask(p, action, id)
		rs.QuestState.OnServerEvent:fire(p, action or "getState", id)
		self.task.step(1)
	end
	function e:enter(id, resume, ownerId)
		local p = self:join(id, 1, resume, ownerId)
		p.rewards = {}
		function p:FindFirstChildOfClass() return self.bp end
		self.task.step(5)
		self:ask(p)
		return p, g.GetQuestState(p)
	end
	function e:day(n)
		rs.DayCount.Value = n
		rs.DayCount.Changed:fire()
		self.task.step(1)
	end
	function e:did(p, name, n)
		g.OnQuestEvent(p, name, n or 1)
		self.task.step(1)
	end
	return e
end
local function card(p, id) for _, q in ipairs(p.view.quests) do if q.id == id then return q end end end
local function tracked(p) for _, q in ipairs(p.view.quests) do if q.tracked then return q.id end end end
local function openOrder(p)
	local found
	for _, q in ipairs(p.view.quests) do
		if q.order and not q.rewardPending then assert(not found, "два дела за день") found = q end
	end
	return found
end
local function price(q)
	local t = {}
	for _, part in ipairs(q.reward.parts) do t[part.name] = part.count end
	return t
end
local function finish(e, p, q) for _, o in ipairs(q.objectives) do e:did(p, o.eventType, o.goal) end end

-- ── Первый день ──
local db = Mock.store()
db.values.player_1 = { runId = "run", inventory = { Log = 0 } }
local e = server(db)
local p, s = e:enter(1)
assert(tracked(p) == "onboarding_logs" and price(card(p, "onboarding_logs")).Log == 4 and p.view.nextUp.title)
e:did(p, "resource:Log", 3)
assert(p.inv.Log == 4 and tracked(p) == "onboarding_raft" and p.rewards[1].quest == "onboarding_logs")
e:did(p, "crafted:Hammer")
e:did(p, "built:RaftFloor")
assert(p.inv.Beet == 2 and tracked(p) == "onboarding_beet", "свёкла обязательна для грядки")
e:did(p, "planted:Beet")
assert(tracked(p) == "plan_hook_press", "урожай растёт — трекер ведёт дальше")
e:did(p, "harvested:Beet")
e:did(p, "hook:landed", 10)
e:did(p, "press:cycle")
assert(not tracked(p) and p.view.nextUp.title == "Новое дело на рассвете")

-- ── Дело плота ──
e._G.MerchantStoryExport = function() return { stage = "done" } end
local spot = raft.node("Model", "Raft_fishing_spot", e.raft)
spot.attrs.Level = 0
s.permanentlyCompleted.plan_station, s.permanentlyCompleted.plan_harpoon = true, true
e:day(3)
assert(not openOrder(p), "до четвёртого дня дел нет")
e:day(4)
local q = assert(openOrder(p))
assert(tracked(p) == q.id and price(q).Coins == 140 and q.reward.why == "на улучшение рыбацкого места")
assert(p.view.goal.need == 400 and p.view.goal.have == 0)
local before = p.attrs.Pirate or 0
finish(e, p, q)
assert(p.attrs.Pirate == before + 140 and not openOrder(p))
finish(e, p, q)
for _ = 1, 3 do e:ask(p); e:ask(p, "claimReward", q.id) end
assert(p.attrs.Pirate == 140 and not openOrder(p), "второе дело или вторая выплата за день")

-- Перезаход в тот же день нового дела не даёт. Монеты между входами хранит
-- PirateProgression, здесь переносим их руками.
e.game.Players:remove(p)
local e2 = server(db)
e2._G.MerchantStoryExport = e._G.MerchantStoryExport
e2.game.ReplicatedStorage.DayCount.Value = 4
raft.node("Model", "Raft_fishing_spot", e2.raft).attrs.Level = 0
p, s = e2:enter(1)
e = e2
spot = e.raft:FindFirstChild("Raft_fishing_spot")
assert(s.orderDay == 4 and not openOrder(p), "перезаход выдал второе дело")

-- Нетронутое за день меняем, начатое оставляем вместе с обещанной ценой.
e:day(5)
local idle = openOrder(p)
e:day(6)
local other = openOrder(p)
assert(idle and other and other.id ~= idle.id and not s.unlocked[idle.id])
if other.objectives[1].goal == 1 then e:day(7) other = openOrder(p) end
e:did(p, other.objectives[1].eventType)
local promise = price(other).Coins
e:day(8)
local kept = openOrder(p)
assert(kept.id == other.id and kept.objectives[1].progress == 1 and price(kept).Coins == promise)

-- ── Накопили — просьба улучшить, награда материалами ──
p.attrs.Pirate = 400
e:ask(p)
local up = assert(card(p, "order_up_Raft_fishing_spot"))
assert(price(up).Log and not price(up).Coins)
p.attrs.Pirate = 0
spot.attrs.Building = true
e:ask(p)
assert(card(p, "order_up_Raft_fishing_spot"), "монеты списаны, стройка идёт")
spot.attrs.Building, spot.attrs.Level = false, 1
local logs = p.inv.Log or 0
e:did(p, "upgraded:Raft_fishing_spot")
assert(p.inv.Log == logs + price(up).Log and not card(p, "order_up_Raft_fishing_spot"))
e:did(p, "upgraded:Raft_fishing_spot")
assert(p.inv.Log == logs + price(up).Log)

-- ── Вторая часть награды не влезла: первую второй раз не платим ──
local id = "outpost_islands"
s.unlocked[id], s.active[id] = true, { progress = { 3 }, reward = { why = "x", coins = 50,
	items = { { name = "Rope", count = 2 }, { name = "Stone", count = 5 } }, find = { day = 8, coins = true, roll = 61 } } }
s.permanentlyCompleted[id], s.pendingRewards[id] = true, true
local money = p.attrs.Pirate
e._G.GetInventoryCapacity = function(_, name) return name == "Stone" and 0 or 90 end
for _ = 1, 3 do e:ask(p) end
assert(p.inv.Rope == 2 and p.inv.Stone == 0 and p.attrs.Pirate == money and s.pendingRewards[id])
e.game.Players:remove(p)
local e3 = server(db)
e3.game.ReplicatedStorage.DayCount.Value = 8
p, s = e3:enter(1)
assert(p.inv.Rope == 2 and p.inv.Stone == 5 and p.attrs.Pirate == 50 + 15 and p.rewards[#p.rewards].found.count == 15 and not s.pendingRewards[id],
	"после перезахода доплачиваем только остаток")
e3.game.Players:remove(p)

-- ── Находка: клиент видит только шансы; вещь не влезла — ждёт и после перезахода приходит один раз ──
do
	local e5 = server(db)
	e5.game.ReplicatedStorage.DayCount.Value = 8
	local p5, s5 = e5:enter(1)
	local q5 = "onboarding_raft"
	s5.unlocked[q5], s5.permanentlyCompleted[q5] = true, nil
	s5.active[q5] = { progress = { 0 }, reward = { why = "x", coins = 0, items = { { name = "Stone", count = 1 } }, find = { day = 8, coins = true, roll = 1 } } }
	e5:ask(p5)
	local shown = card(p5, q5).reward
	assert(#shown.finds == 4 and not shown.found)
	for _, row in ipairs(shown.finds) do assert(not row.roll and not row.won, "клиент узнал бросок") end
	local stone, rope = p5.inv.Stone, p5.inv.Rope
	s5.permanentlyCompleted[q5], s5.pendingRewards[q5] = true, true
	e5._G.GetInventoryCapacity = function(_, name) return name == "Rope" and 0 or 90 end
	for _ = 1, 3 do e5:ask(p5) end
	assert(p5.inv.Stone == stone + 1 and p5.inv.Rope == rope and s5.pendingRewards[q5])
	e5.game.Players:remove(p5)
	local e6 = server(db)
	e6.game.ReplicatedStorage.DayCount.Value = 30   -- день сменился, а находка обещана на восьмой
	p5, s5 = e6:enter(1)
	assert(p5.inv.Stone == stone + 1 and p5.inv.Rope == rope + 1 and not s5.pendingRewards[q5])
	e6:ask(p5)
	assert(p5.inv.Rope == rope + 1)
	e6.game.Players:remove(p5)
end

-- ── Гость: дело со следующего рассвета и без монет ──
db.values.player_7 = { runId = "host", inventory = {} }
local e4 = server(db)
e4._G.IsRaftOwner = function(x) return x.UserId == 7 end
e4._G.MerchantStoryExport = function() return { stage = "done" } end
e4.game.ReplicatedStorage.DayCount.Value = 20
raft.node("Model", "Raft_fishing_spot", e4.raft).attrs.Level = 1
local guest, gs = e4:enter(2, true, 7)
gs.permanentlyCompleted.onboarding_logs = true
e4:ask(guest)
assert(not openOrder(guest), "гость получил дело сразу на входе")
assert(not guest.view.goal)
e4:day(21)
local deed = assert(openOrder(guest))
for _, item in ipairs(guest.view.quests) do
	assert(not price(item).Coins, "монеты гостю: " .. item.id)
end
finish(e4, guest, deed)
assert(not guest.attrs.Pirate and #guest.rewards >= 1)

-- ── Старый сейв: пройденное не воскресает, снятые квесты доплачиваем один раз ──
db.values.Player_9 = {
	active = { onboarding_raft = { progress = { 1, 0 } }, lostInTheWoods = { progress = { 4, 2, 0 } } },
	unlocked = { onboarding_raft = true },
	permanentlyCompleted = { onboarding_logs = true, onboarding_bed = true, daily_craft_workbench = true, strandedSurvivor = true },
	pendingRewards = { daily_craft_workbench = true, strandedSurvivor = true, onboarding_bed = true },
	lastDailyDate = 1, dailySelection = { "daily_logs" },
}
db.values.player_9 = { runId = "old", inventory = { Log = 1 } }
local e5 = server(db)
local vet, vs = e5:enter(9, true, 9)
-- 15 за верстак, 10 вместо сундука, 5 за лежанку — столько обещали тогда.
assert(vet.inv.Log == 1 + 15 + 10 + 5, tostring(vet.inv.Log))
assert(vs.permanentlyCompleted.onboarding_bed and vs.permanentlyCompleted.daily_craft_workbench and not next(vs.pendingRewards))
assert(card(vet, "onboarding_raft").objectives[1].progress == 1 and not card(vet, "lostInTheWoods") and not card(vet, "onboarding_bed"))
e5.game.Players:remove(vet)
local e6 = server(db)
vet, vs = e6:enter(9, true, 9)
assert(vet.inv.Log == 31 and vs.permanentlyCompleted.onboarding_bed and vs.permanentlyCompleted.strandedSurvivor)
print("OK quest_flow")
