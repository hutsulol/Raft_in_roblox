local Mock = require("./save_mock")
local key = "player_1"
local function server()
	local db = Mock.store()
	db.values[key] = { pirate = 100, session = "legacy", sessionDelta = 27, daysRecord = 8 }
	local e = Mock.environment(db)
	e.script.Parent.PirateSessions = require("../src/ServerScriptService/PirateSessions")
	e.require = function(k)
		if k == e.script.Parent.PirateSessions then return k end
		assert(k == "WeaponUpgradeConfig")
		return { KEY_PREFIX = "player_", BALANCE_ATTR = "Pirate", DAYS_RECORD_ATTR = "DaysRecord", Weapons = {} }
	end
	Mock.run(e, Mock.section("PirateCurrency"))
	Mock.run(e, Mock.section("PirateProgression"))
	local function join()
		local p = Mock.player(1)
		p.attrs.RaftSaveApplied = true
		e.game.Players:add(p)
		return p
	end
	return db, e, join
end

for _, amount in {20, -20} do
	local db, e, join = server()
	local a = join()
	if amount > 0 then e._G.AddPirate(a, amount) else assert(e._G.SpendPirate(a, -amount)) end
	e.task.step(120)
	assert(db.values[key].pirate == 100 + amount)
	local active, peak = 0, 0
	db.writeHook = function()
		active += 1
		peak = math.max(peak, active)
		if peak == 1 then e.task.wait(1) end
		active -= 1
	end
	e.game.Players:remove(a)
	local b = join()
	e._G.AddPirate(b, 5)
	e.game.Players:remove(b)
	e.task.step(4)
	assert(db.values[key].pirate == 105 + amount, "После перезахода Pirate = " .. db.values[key].pirate)
	assert(peak == 1 and db.values[key].daysRecord == 8)
end
local Sessions = require("../src/ServerScriptService/PirateSessions")
for _, delta in {20, -20} do
	local data = { pirate = 100 + delta, session = "a", sessionDelta = delta }
	assert(Sessions.apply(data, "b", 5, 0))
	assert(Sessions.apply(data, "a", delta, 0))
	assert(data.pirate == 105 + delta)
	assert(Sessions.apply(data, "a", delta + 3, 0))
	assert(data.pirate == 108 + delta)
end

local data = { pirate = 123.5, session = "legacy", sessionDelta = -17 }
assert(Sessions.apply(data, "live", 0, 0) and data.pirate == 123.5)
assert(Sessions.apply(data, "live", 2, data.sessionSerial))
local serial = data.sessionSerial
assert(Sessions.apply(data, "old", 3, serial, true))
local balance = data.pirate
for n = 1, 50 do
	assert(Sessions.apply(data, tostring(n), 0, data.sessionSerial, true))
end
assert(#data.pirateSessions <= 16 and data.pirate == balance)
assert(not Sessions.apply(data, "old", 3, serial, true) and data.pirate == balance)
assert(Sessions.apply(data, "live", 4, 0) and data.pirate == balance + 2)

print("OK Pirate: перезаход во время записи, доходы и расходы")
