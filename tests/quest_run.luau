local Mock = require("./save_mock")
local raft = require("./raft_mock")
local function server(db)
	local e = raft.server(db)
	local rs = e.game.ReplicatedStorage
	rs.DayCount = {Value = 1, Changed = Mock.signal()}
	rs.QuestState = {OnServerEvent = Mock.signal(), FireClient = function() end}
	function rs:FindFirstChild(name) return self[name] end
	function rs:WaitForChild(name) return self[name] or name end
	function e.workspace:GetAttributeChangedSignal() return Mock.signal() end
	e.game.ServerStorage = {MechanicArchive = {Quests = {}}}
	local modules = {
		ResourceNamesRu = function(name) return name end,
		QuestPlan = require("../src/ServerScriptService/Quests/QuestPlan"),
		PlanRadio = require("../src/ServerScriptService/Quests/PlanRadio"),
	}
	local env = table.clone(e)
	env.os.date = os.date
	env.require = function(k)
		if k == "QuestRun" then return require("../src/ServerScriptService/Quests/QuestRun") end
		if k == "QuestRewards" then return require("../src/ServerScriptService/Quests/QuestRewards") end
		if k == "QuestGraph" then return require("../src/ReplicatedStorage/QuestGraph") end
		if k == "QuestDirector" then return require("../src/ServerScriptService/Quests/QuestDirector") end
		return modules[k] or k
	end
	e._G.GetInventoryCapacity = function() return 30 end
	e._G.AddResourceToInventory = function(p, name, n)
		p.inv[name] = (p.inv[name] or 0) + n
		return n, 0
	end
	Mock.run(env, Mock.section("Quests/QuestCatalog"))
	Mock.run(env, Mock.section("Quests/QuestState"))
	function e:load(id, slot, resume, ownerId)
		local p = self:join(id, slot, resume, ownerId)
		p.inv.Stone = 0
		function p:FindFirstChildOfClass() return self.bp end
		self.task.step(5)
		self.game.ReplicatedStorage.QuestState.OnServerEvent:fire(p, "getState")
		self.task.step(1)
		return p, self._G.GetQuestState(p)
	end
	return e
end

local db = Mock.store()
local profile = "Player_1"
db.values[profile] = {
	radioDay = 7, radioReply = "yes",
	active = {daily_logs = {progress = {4}}},
	lastDailyDate = os.date("*t").yday, dailySelection = {"daily_logs"},
	permanentlyCompleted = {onboarding_logs = true, daily_craft_workbench = true},
	pendingRewards = {onboarding_logs = true},
}
db.values.player_1 = {runId = "one", inventory = {Stone = 2}}
db.values.player_1_s2 = {runId = "two", inventory = {Stone = 8}}
local first = server(db)
local p, s = first:load(1, 1)
assert(s.radioReply == "yes" and p.inv.Stone == 5 and not s.pendingRewards.onboarding_logs)
first.game.Players:remove(p)
local second = server(db)
local q, other = second:load(1, 2)
assert(not other.radioReply and not other.permanentlyCompleted.onboarding_logs and q.inv.Stone == 8,
	"второй слот получил сюжет первого")
assert(other.active.daily_logs.progress[1] == 4 and other.permanentlyCompleted.daily_craft_workbench)
other.radioReply = "no"
second._G.MarkQuestDirty(q)
second.game.Players:remove(q)
local again = server(db)
local r, restored = again:load(1, 1)
assert(r.inv.Stone == 5 and restored.radioReply == "yes" and restored.permanentlyCompleted.onboarding_logs)
assert(not db.values[profile].permanentlyCompleted.onboarding_logs and not db.values.player_1.quests.active.daily_logs)
assert(db.values.player_1_s2.quests.radioReply == "no")

db.values.Player_2 = { radioReply = "yes", permanentlyCompleted = { outpost_burn = true } }
db.values.player_2 = { inventory = {Log = 4}, runId = "own" }
local fresh = server(db)
local guest, start = fresh:load(2, 1, false)
assert(not start.radioReply and not start.permanentlyCompleted.outpost_burn)
fresh.game.Players:remove(guest)
assert(db.values.guest_2_1_3.quests and not db.values.guest_2_1_3.quests.radioReply)
local own = server(db)
local player, original = own:load(2, 1, true, 2)
assert(player.inv.Log == 4 and original.radioReply == "yes" and original.permanentlyCompleted.outpost_burn)

-- Чтение профиля упало: даже рабочий слот нельзя заменить пустым сюжетом.
local broken = server(db)
db.fail[profile] = true
local blocked = broken:load(1, 1)
assert(not blocked.attrs.RaftSaveApplied)
broken.game.Players:remove(blocked)
assert(db.values.player_1.quests.radioReply == "yes" and db.values.player_1.inventory.Stone == 5)
db.fail[profile] = nil

-- Один и тот же слот капитана занят другим забегом.
db.values.guest_2_1_1 = {runId = "previous", villagers = 54, inventory = {Log = 90},
	quests = {radioReply = "yes", permanentlyCompleted = {outpost_burn = true}}}
local changed = server(db)
local visitor, clean = changed:load(2, 1)
assert(not clean.radioReply and not clean.permanentlyCompleted.outpost_burn and visitor.inv.Log == 0)
assert(visitor.attrs.Villagers ~= 54)
clean.radioDay = 3
visitor.inv.Log = 6
changed.game.Players:remove(visitor)
local returned = server(db)
local friend, story = returned:load(2, 1)
assert(story.radioDay == 3 and friend.inv.Log == 6)

-- Награда не поместилась, выход при обратном порядке PlayerRemoving.
local blockedDb = Mock.store()
blockedDb.values.player_1 = {inventory = {Stone = 2}}
blockedDb.values.Player_1 = {permanentlyCompleted = {onboarding_logs = true}, pendingRewards = {onboarding_logs = true}}
local full = server(blockedDb)
full._G.GetInventoryCapacity = function() return 0 end
local waiting = full:load(1, 1)
local handlers = full.game.Players.PlayerRemoving
handlers[1], handlers[2] = handlers[2], handlers[1]
full.game.Players:remove(waiting)
assert(blockedDb.values.player_1.quests.pendingRewards.onboarding_logs)
local enough = server(blockedDb)
local paid = enough:load(1, 1)
assert(paid.inv.Stone == 5)
enough.game.Players:remove(paid)
local final = server(blockedDb)
local back = final:load(1, 1)
assert(back.inv.Stone == 5 and not blockedDb.values.player_1.quests.pendingRewards.onboarding_logs)
print("OK quest_run")
