local fs, luau = require("@lune/fs"), require("@lune/luau")
local source = fs.readFile("src/ServerScriptService/RaftSaveSystem.server.lua")
local function slice(first, after)
	local i = assert(source:find(first, 1, true))
	return source:sub(i, assert(source:find(after, i + 1, true)) - 1)
end
local owner = { Name = "A", UserId = 11, Parent = true }
local guest = { Name = "B", UserId = 22, Parent = true, SetAttribute = function() end }
local loading, saved, applied, warnings = {}, {}, {}, {}
local store = {}
function store:GetAsync(key)
	assert(key == "guest_22_11_3")
	return coroutine.yield()
end
function store:SetAsync(key, data) saved[key] = data end
local env = {
	HammerTabs = { restore = function() end }, workspace = {},
	raftStore = store, loadingSave = loading, SESSION_ID = "current",
	playerIsRaftOwner = { [owner] = true, [guest] = false },
	playerSaveOwner = { [guest] = owner.UserId }, RaftShared = { MAX_SLOTS = 3 },
	autosaveSlot = function(_, slot) return slot end,
	restoreInventory = function(p, data) applied[p] = data.inventory end,
	restoreTools = function() end, restoreExtras = function() end,
	task = { wait = function() end, delay = function(_, fn) fn() end },
	warn = function(s) table.insert(warnings, s) end,
}
local restore, save = luau.load(
	slice("local function guestKey", "\nend\n") .. "\nend\n"
	.. slice("local function restoreGuest", "Players.PlayerAdded:Connect")
	.. slice("local function savePlayerData", 'workspace:SetAttribute("LastAutosaveAt"')
	.. "\nend\nreturn restoreGuest, savePlayerData", { environment = env })()
local function start(sameSession)
	loading[guest] = true
	local t = coroutine.create(restore)
	assert(coroutine.resume(t, guest, owner.UserId, 3, sameSession))
	assert(coroutine.status(t) == "suspended")
	return t
end
local pending = start(false)
assert(not save(guest, 3) and #warnings == 1 and not next(saved))
guest.Parent = false
assert(coroutine.resume(pending, { inventory = 7 }))
assert(not next(applied))
guest.Parent = true
assert(coroutine.resume(start(true), { session = "old", inventory = 12 }))
assert(not next(applied) and not loading[guest])
assert(coroutine.resume(start(true), { session = "current", inventory = 8 }))
assert(applied[guest] == 8 and not applied[owner] and not loading[guest])
assert(coroutine.resume(start(false), { inventory = 17 }))
assert(applied[guest] == 17 and not applied[owner])

-- Первым ответ получил гость. У мира и личного счётчика жителей один хозяин.
local calls = {}
env.workspace = { SetAttribute = function(_, k, v) assert(k == "GuestsCanDemolish" and not v) end }
env.rebuildRaft = function(p) assert(p == owner) table.insert(calls, "raft") end
env.restoreWorldData = function(p) assert(p == owner) table.insert(calls, "world") end
local first = luau.load("local raftRebuiltFromSave = false\nreturn function(player, worldOwner, saveData)\n"
	.. slice("if saveData and not raftRebuiltFromSave then", "local mono = saveData.monolith")
	.. "\nend\nend", { environment = env })()
local data = { world = {}, guestsCanDemolish = false }
first(guest, owner, data)
first(owner, owner, data)
assert(table.concat(calls, ",") == "raft,world")
print("PASS duo_save: ранний выход, старый ключ, сессия гостя, один мир у капитана")
