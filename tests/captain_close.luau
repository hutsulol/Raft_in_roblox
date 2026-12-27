local Mock = require("./save_mock")
local db = Mock.store()
local e = Mock.environment(db)
e.script.Parent.PirateSessions = require("../src/ServerScriptService/PirateSessions")
e.require = function(k)
	if k == e.script.Parent.PirateSessions then return k end
	assert(k == "WeaponUpgradeConfig")
	return { KEY_PREFIX = "player_" }
end
Mock.run(e, Mock.section("PirateProgression"))
local key = "player_1"
db.values[key] = { pirate = 37 }
local tries = 0
db.writeHook = function()
	tries += 1
	if tries == 1 then error("сбой") end
	e.task.wait(1)
end
local p = Mock.player(1)
e._G.SaveCaptain(p, "rose")
e._G.SaveCaptain(p, "coldcap")
local closed = false
e.task.spawn(function() e.game.close() closed = true end)
assert(not closed, "Закрытие не дождалось капитанов")
e.task.step(6)
local data = db.values[key]
assert(closed and data.pirate == 37 and data.captains.rose and data.captains.coldcap)
print("OK капитаны: закрытие ждёт записи и повтора")
