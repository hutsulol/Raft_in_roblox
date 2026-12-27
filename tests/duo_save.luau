local fs, luau = require("@lune/fs"), require("@lune/luau")
local source = fs.readFile("src/ServerScriptService/RaftSaveSystem.server.lua")
local function slice(first, after)
	local i = assert(source:find(first, 1, true))
	return source:sub(i, assert(source:find(after, i + 1, true)) - 1)
end
local owner = { Name = "A", UserId = 11, Parent = true }
local guest = { Name = "B", UserId = 22, Parent = true, SetAttribute = function(p, k, v) p[k] = v end }
local sessions, saved, applied, warnings = {}, {}, {}, {}
local store = {}
function store:GetAsync(key)
	assert(key == "guest_22_11_3")
	return coroutine.yield()
end
local env = {
	HammerTabs = { restore = function() end }, workspace = {},
	raftStore = store, sessions = sessions, restoring = {}, SESSION_ID = "current",
	Guard = require("../src/ServerScriptService/RaftSaveGuard"),
	saveSnapshot = function(p, slot, session, waitTurn)
		waitTurn()
		saved[p] = slot
		return true
	end,
	playerIsRaftOwner = { [owner] = true, [guest] = false },
	restoreInventory = function(p, data) applied[p] = data.inventory.Log return true end,
	restoreTools = function() return true end, restoreExtras = function() end,
	task = { wait = function() end },
	warn = function(s) table.insert(warnings, s) end,
}
local restore, save = luau.load(
	slice("local function guestKey", "\nend\n") .. "\nend\n"
	.. slice("local pendingSaves = 0", "--[[ ⚠️ ПЛОТ ПЕРЕНОСИМ")
	.. slice("local function restoreItems", "Players.PlayerAdded:Connect")
	.. "\nreturn restoreGuest, savePlayerData", { environment = env })()
local function start(sameSession)
	sessions[guest] = { versions = {}, turn = 1, next = 1 }
	guest.LoadingGuestItems = true
	local t = coroutine.create(restore)
	assert(coroutine.resume(t, guest, owner.UserId, 3, sameSession))
	assert(coroutine.status(t) == "suspended")
	return t
end
local pending = start(false)
assert(not save(guest, 3) and #warnings == 1 and not next(saved))
guest.Parent = false
assert(coroutine.resume(pending, { inventory = {Log = 7} }))
assert(not next(applied))
guest.Parent = true
assert(coroutine.resume(start(true), { session = "old", inventory = {Log = 12} }))
assert(not next(applied) and not guest.LoadingGuestItems)
assert(coroutine.resume(start(true), { session = "current", inventory = {Log = 8} }))
assert(applied[guest] == 8 and not applied[owner] and not guest.LoadingGuestItems)
assert(coroutine.resume(start(false), { inventory = {Log = 17} }, { Version = "v3" }))
assert(sessions[guest].versions.guest_22_11_3 == "v3")
assert(applied[guest] == 17 and not applied[owner])

-- Первым ответ получил гость. У мира и личного счётчика жителей один хозяин.
local calls = {}
env.workspace = { SetAttribute = function(_, k, v) assert(k == "GuestsCanDemolish" and not v) end }
env.rebuildRaft = function(p) assert(p == owner) table.insert(calls, "raft") return true end
env.restoreWorldData = function(p) assert(p == owner) table.insert(calls, "world") end
local first = luau.load("local raftRebuiltFromSave = false\n"
	.. slice("local function restoreShared", "local function tryGuestWorld")
	.. "\nreturn restoreShared", { environment = env })()
local data = { world = {}, guestsCanDemolish = false }
first(owner, {}, data)
first(owner, {}, data)
assert(table.concat(calls, ",") == "raft,world")
print("PASS duo_save: ранний выход, старый ключ, сессия гостя, один мир у капитана")
