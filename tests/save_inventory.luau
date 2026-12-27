local Mock = require("./save_mock")
local function inventory()
	local db = Mock.store()
	local e = Mock.environment(db)
	local rs = e.game.ReplicatedStorage
	function rs:FindFirstChild() return {FireClient = function() end} end
	e.require = function() return require("../src/ReplicatedStorage/ItemTransfer") end
	Mock.run(e, Mock.section("InventoryManager"))
	local p = Mock.player(1, {loadSave = true})
	function p:FindFirstChild() return nil end
	db.values.Player_1 = {Log = 37, Rope = 6}
	e.game.Players:add(p)
	return p, e, db
end

local p, e, db = inventory()
local g = e._G
assert((g.GetInventory(p).Log or 0) == 0, "резерв виден до восстановления")
assert(g.AddResourceToInventory(p, "Log", 7) == 0 and g.GetInventoryCapacity(p, "Log") == 0)
assert(not g.HasFreeToolSlot(p) and g.RemoveResourceFromInventory(p, "Log", 1) == 0)
e.game.Players:remove(p)
assert(not db.writes.Player_1)
for _, legacy in {true, false} do
	local player, env = inventory()
	local api = env._G
	local restore = Mock.run(env, Mock.section("RaftSaveSystem", "local function restoreInventory", "-- ─── Restore tools")
		.. "return restoreInventory")
	assert(restore(player, if legacy then {} else {inventory = {Log = 5}}))
	player.attrs.RaftSaveApplied = true
	local inv = api.GetInventory(player)
	assert(inv.Log == (if legacy then 37 else 5) and inv.Rope == (if legacy then 6 else 0))
end
-- С тем же запросом после загрузки ресурс можно выбросить и скрафтить.
do
	local player, env = inventory()
	local drop, craft = {OnServerEvent = Mock.signal()}, {OnServerEvent = Mock.signal()}
	local dropped, crafted = 0, 0
	env.dropEvent, env.inventoryCraftEvent = drop, craft
	env.Players, env.rs = env.game.Players, env.game.ReplicatedStorage
	env.SafeNumber = require("../src/ServerScriptService/SafeNumber")
	env.RESOURCE_ITEMS = {Log = true}
	env.beginDrop = function() return true end
	env.findOwnedTool = function() return nil end
	env.spawnPhysicalDrop = function(_, _, n) dropped += n end
	env.Config, env.recipeUnlocked = {isAdmin = function() return false end}, function() return true end
	env.recipes = {{name = "Rope", craftType = "resource", costs = {Leaves = 4}}}
	function craft:FireClient(_, action) if action == "success" then crafted += 1 end end
	player.Character = {FindFirstChild = function() return {} end, GetChildren = function() return {} end}
	env._G.SendInventory = function() end
	local inv = env._G.GetSaveInventory(player)
	inv.Log, inv.Leaves = 37, 4
	Mock.run(env, Mock.section("DropItem", "dropEvent.OnServerEvent:Connect", "pickupEvent.OnServerEvent:Connect"))
	Mock.run(env, Mock.section("InventoryCrafting", "inventoryCraftEvent.OnServerEvent:Connect"))
	for _, ready in {false, true} do
		player.attrs.RaftSaveApplied = ready
		drop.OnServerEvent:fire(player, "Log", 7)
		craft.OnServerEvent:fire(player, "craft", "Rope")
		assert(dropped == (if ready then 7 else 0) and inv.Log == 37 - dropped)
		assert(crafted == (if ready then 1 else 0) and inv.Rope == crafted and inv.Leaves == 4 - 4 * crafted)
	end
end
print("OK save_inventory")
