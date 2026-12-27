-- ROBLOX-73. Серверный опрос островов и реальные обработчики на заглушках Roblox.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Vector3 = require("@lune/roblox").Vector3
local Reward = require("../src/ServerScriptService/IslandReward")

local function ready() return true end
local function blocked() return false end
local a, b = {}, { armed = true }
assert(not Reward.tryClear(a, 2, false, ready) and not a.everHadLive)
a.armed = true
assert(not Reward.tryClear(a, 0, false, ready))
assert(not Reward.tryClear(a, 2, false, ready) and a.everHadLive)
assert(not Reward.tryClear(a, 1, false, ready))
assert(not Reward.tryClear(a, 0, true, ready))
assert(not Reward.tryClear(a, 0, false, blocked))
assert(Reward.tryClear(a, 0, false, ready))
assert(not Reward.tryClear(a, 0, false, ready))
assert(not Reward.tryClear(b, 0, false, ready))
assert(not Reward.tryClear(b, 1, false, ready))
assert(Reward.tryClear(b, 0, false, ready))
assert(Reward.amount(0) == 5 and Reward.amount(2) == 5 and Reward.amount(3) == 10 and Reward.amount(4) == 10)

local function part(name)
	return { Name = name, IsA = function(_, k) return k == "BasePart" end,
		GetAttribute = function(self, k) return self[k] end }
end
local drum, field, greenhouse = part("Virus_drum_1"), part("Virus_crop_sm2"), part("GH_BurnCrop_3")
local function stage(live)
	return Reward.stage(false, live, Reward.objectives({ drum, field, greenhouse, part("BurnGrass_1") }))
end
assert(stage(1) == "pirates" and stage(0) == "barrels")
field.Burnt, greenhouse.Burnt = true, true
assert(stage(0) == "barrels", "одна бочка после выгорания поля")
drum.Exploded, greenhouse.Burnt = true, false
assert(stage(0) == "crops")
greenhouse.Burnt = true
assert(stage(0) == "wait" and Reward.stage(true, 0, 0, 0) == "done")

local function signal()
	return { Connect = function(self, f) self.emit = f end }
end
local function remote()
	return { OnServerEvent = signal(), FireClient = function() end }
end
local players = { PlayerRemoving = signal(), PlayerAdded = signal(), GetPlayers = function() return {} end }
local rs = { DialogueEvent = remote(), DayCount = { GetPropertyChangedSignal = signal } }
function rs:FindFirstChild(name) return self[name] end
function rs:WaitForChild(name) return self[name] or name end
local game = { Players = players, ReplicatedStorage = rs, RunService = { IsStudio = function() return false end } }
function game:GetService(name) return self[name] end
local globals = {}
local function run(name, env)
	env.game, env._G = game, globals
	luau.load(fs.readFile("src/ServerScriptService/" .. name .. ".server.lua"), { environment = env })()
end

local player, other = { Parent = players }, { Parent = players }
function player:GetAttribute(k) return self[k] end
local grants = 0
globals.OnDialogueClaim = function(who, key, claim)
	assert(who == player and key == "story" and claim == "resident")
	grants += 1
	return true
end
local defs = { dialogues = { story = { lines = { { options = { { claim = "resident" } } } } } } }
run("DialogueService", { require = function(name) return if name == "DialogueDefs" then defs else {} end })
local claim = rs.DialogueEvent.OnServerEvent.emit
claim(player, "claim", "story", 1, 1)
assert(globals.StartDialogue(player, "story"))
claim(other, "claim", "story", 1, 1)
claim(player, "claim", "story", 1, 1)
assert(grants == 0, "награда до загрузки")
player.RaftSaveApplied = true
for _, index in { "01", {}, math.huge, 0/0, 1.5, 1e30 } do
	claim(player, "claim", "story", index, 1)
end
assert(grants == 0)
claim(player, "claim", "story", 1, 1)
claim(player, "claim", "story", 1, 1)
assert(grants == 1)
players.PlayerRemoving.emit(player)
claim(player, "claim", "story", 1, 1)
assert(grants == 1)

local story = remote()
local robot
local raft = { FindFirstChild = function() return robot end }
local root = { Position = Vector3.new(0, 0, 0) }
player.Character = { FindFirstChild = function() return root end }
function player:SetAttribute(k, v) self[k] = v end
function player:FindFirstChild(k) return self[k] end
player.Backpack = {}
local phones = 0
rs.Phone = { Clone = function()
	phones += 1
	return { IsA = function() return true end, FindFirstChild = function() return {} end, TextureId = "" }
end }
run("Story/RobotStory", {
	Instance = { new = function() return story end },
	workspace = { FindFirstChild = function() return raft end },
})
local function phone() story.OnServerEvent.emit(player, "claimRobotPhone") end
phone()
robot = { IsA = function(_, k) return k == "BasePart" end, Position = Vector3.new(21, 0, 0) }
phone()
assert(not player.RobotQuest1Done and phones == 0)
robot.Position = root.Position
phone()
phone()
assert(phones == 1 and player.RobotQuest1Done)

rs.PhoneMenuAction = remote()
run("Characteristics/Characteristics", { Instance = { new = remote } })
local xp = { Value = 0 }
player.Characteristics = { FindFirstChild = function() return xp end }
rs.PhoneMenuAction.OnServerEvent.emit(player, "devAddXP")
assert(xp.Value == 0)
print("OK remotes_rewards")
