local Room = require("../src/ServerScriptService/RoomParty")
local Mock = require("./save_mock")
local slots = require("../src/ReplicatedStorage/RaftSaveShared").MAX_SLOTS
local function admit(p)
	return Room.admit(p, slots, false)
end

local data = {raftOwnerId = 11, saveSlot = 2, playerCount = 2, loadSave = true}
local broken = Mock.player(11)
function broken:GetJoinData() error("нет данных") end
assert(not admit(broken) and not admit(Mock.player(11)))
for _, bad in {false, "11", {}, {raftOwnerId = 11, saveSlot = 2}} do
	assert(not admit(Mock.player(11, bad)))
end
for field, values in {
	raftOwnerId = {"11", 0, -1, 1.5, 0/0, math.huge, 2^53},
	saveSlot = {"2", 0, 1.5, 0/0, slots + 1},
	playerCount = {-1, 0, 1.5, 6, math.huge},
	saveOwnerId = {22, "11"}, loadSave = {"false", 1},
} do
	for _, v in values do
		local td = table.clone(data)
		td[field] = v
		assert(not admit(Mock.player(11, td)), field)
	end
end

-- Отказ не занимает место и не меняется между двумя обработчиками входа.
local guest = Mock.player(22, data)
assert(admit(guest) and admit(guest))
local extra = Mock.player(33, {raftOwnerId = 11, saveSlot = 2, playerCount = 5})
assert(not admit(extra))
assert(not admit(Mock.player(44)))
local owner = Mock.player(11, data)
assert(admit(owner))
Room.leave(guest)
assert(not admit(extra))
Room.leave(extra)
Room.leave(owner)
assert(not admit(Mock.player(55, {raftOwnerId = 55, saveSlot = 2, playerCount = 2})))
local ok, td, capacity = admit(Mock.player(11))
assert(ok and td.raftOwnerId == 11 and td.saveSlot == 2 and capacity == 2)
assert(admit(Mock.player(22, data)))
print("OK RoomParty")
