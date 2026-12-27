-- Run from the project root with lune run tests/inventory_recipe_groups.luau
local fs, luau = require("@lune/fs"), require("@lune/luau")
local src = fs.readFile("src/ReplicatedStorage/InventoryPanels.lua")
local start = assert(src:find("local sections =", 1, true))
local stop = assert(src:find("function Panels.categoryName", start, true))
local flags = {}
local player = {GetAttribute = function(_,key) return flags[key] end}
local group = luau.load(src:sub(start,stop-1).."return groupRecipes", {environment={player=player}})()

local hook = {name="PlasticHook"}
local upgrade = {name="MetalHook", requires="Unlocked"}
local recipes = {
	upgrade, {name="FishingRod"}, hook, {name="Hammer"}, {name="PlasticHook"},
	{name="PlasticContainer"}, {name="SmallContainer"}, {name="Raft_grill_barrel"}, {name="Raft_grill"},
	{name="RaftDecor_stool", requires="DecorPack_Default"}, {name="Raft_chair_leaf"}, {name="Raft_chair"},
	{name="RaftDecor_spool_table", requires="DecorPack_Default"}, {name="Raft_table_leaves"},
	{name="Z", category="Misc"}, {name="A", category="Misc"},
}
local rows,byKey = group(recipes)
assert(not byKey.MetalHook and not byKey.RaftDecor_stool)
assert(#rows[3]==3 and #rows[3][2].items==1 and rows[3][2].items[1]==hook)
assert(#rows[1]==1 and rows[1][1].items[1].name=="Raft_grill")
assert(#rows[2]==1 and rows[2][1].items[1].name=="SmallContainer")
assert(#rows[5]==2 and rows[5][1].items[1].name=="A")
assert(#rows[8]==2 and #rows[8][1].items==2 and #rows[8][2].items==1)
flags.Unlocked,flags.DecorPack_Default = true,true
rows,byKey = group(recipes)
local hooks = rows[3][2]
assert(hooks.slot.title=="Крючки" and #hooks.items==2)
assert(hooks.items[1]==hook and hooks.items[2]==upgrade and byKey.MetalHook==upgrade)
assert(#rows[8]==2 and #rows[8][1].items==3 and #rows[8][2].items==2)
print("Recipe groups OK")
