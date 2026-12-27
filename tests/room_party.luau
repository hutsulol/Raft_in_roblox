-- Чужая группа на занятом сервере: без прав, без записи, в свой мир.
local Mock, raft = require("./save_mock"), require("./raft_mock")
local slots = require("../src/ReplicatedStorage/RaftSaveShared").MAX_SLOTS
local luau, fs = require("@lune/luau"), require("@lune/fs")
local function room()
	local Room = luau.load(fs.readFile("src/ServerScriptService/RoomParty.lua"))()
	return Room, function(p) return Room.admit(p, slots) end
end

local data = {raftOwnerId = 11, saveSlot = 2, playerCount = 2, loadSave = true}
do
	local _, admit = room()
	assert(not admit(Mock.player(11, "11")))
	for field, values in {
		raftOwnerId = {"11", 0, -1, 1.5, 0/0, math.huge, 2^53},
		saveSlot = {"2", 0, 1.5, 0/0, slots + 1}, playerCount = {-1, 0, 1.5, 6, math.huge},
		saveOwnerId = {22, "11"}, loadSave = {"false", 1},
	} do
		for _, v in values do
			local td = table.clone(data)
			td[field] = v
			assert(not admit(Mock.player(11, td)), field)
		end
	end
	-- Отказ и мусор комнату не заняли. Старое лобби без новых полей проходит.
	local ok, td = admit(Mock.player(11, {raftOwnerId = 11}))
	assert(ok and td.saveSlot == 1)
end
do
	local Room, admit = room()
	local guest = Mock.player(22, data)
	assert(admit(guest) and admit(guest))
	local extra = Mock.player(33, {raftOwnerId = 11, saveSlot = 2, playerCount = 5})
	assert(not admit(extra) and not admit(Mock.player(44)), "место капитана занято")
	-- Быстрый перезаход: прежний объект игрока ещё не ушёл.
	local again = Mock.player(22, data)
	assert(admit(again))
	Room.leave(guest)
	assert(not admit(Mock.player(35, data)), "перезаход освободил место")
	local owner = Mock.player(11, data)
	assert(admit(owner))
	Room.leave(owner)
	assert(not admit(Mock.player(55, {raftOwnerId = 55, saveSlot = 2, playerCount = 2})))
	local ok, td, capacity = admit(Mock.player(11))
	assert(ok and td.raftOwnerId == 11 and td.saveSlot == 2 and capacity == 2)
end

for _, lock in {"before", "after"} do
	for _, full in {false, true} do
		local db = Mock.store()
		local e = raft.server(db, false, lock)
		local td = { raftOwnerId = 1, saveSlot = 1, playerCount = 2, loadSave = false }
		local owner, friend = e:arrive(1, td), e:arrive(2, td)
		e.task.step(6)
		if not full then e.game.Players:remove(friend) end
		local theirs = { raftOwnerId = 3, saveSlot = 1, playerCount = 2, loadSave = false, class = "x" }
		local a, b = e:arrive(3, theirs), e:arrive(4, theirs)
		e.task.step(3)
		-- Оба друга уезжают в один свой мир с прежними данными.
		assert(#e.sent == 2 and e.sent[1].player == a and e.sent[2].player == b and e.codes == 1)
		for _, s in e.sent do
			assert(s.place == 10 and s.options.ReservedServerAccessCode == "code1")
			assert(s.options.data.class == "x" and s.options.data.roomHop == 1)
		end
		for _, p in {a, b} do
			assert(not e.sessions[p] and not e._G.IsRaftOwner(p) and not p.attrs.RaftSaveApplied)
			e:manual(p)
			e.game.Players:remove(p)
		end
		assert(owner.attrs.RaftSaveApplied and e._G.IsRaftOwner(owner) and e.workspace.attrs.RoomCapacity == 2)
		e:close()
		for k in db.writes do assert(not k:find("player_3") and not k:find("_3_") and not k:find("_4_"), k) end
	end
end
do -- Своего сервера не выдали, лобби неизвестно: остаться хозяином чужого плота нельзя.
	local e = raft.server(Mock.store(), false, "before")
	e:arrive(1, { raftOwnerId = 1, saveSlot = 1, playerCount = 1 })
	e.noReserve = true
	local p = e:arrive(3, { raftOwnerId = 3, saveSlot = 1, playerCount = 1 })
	e.task.step(1)
	assert(p.kicked and not e.sessions[p])
end
do -- Прямой вход без данных никого не выгоняет.
	local e = raft.server(Mock.store(), false, "after")
	local a, b = e:arrive(1, nil), e:arrive(2, nil)
	e.task.step(6)
	assert(a.attrs.RaftSaveApplied and b.attrs.RaftSaveApplied and #e.sent == 0 and not b.kicked)
end
print("OK room_party")
