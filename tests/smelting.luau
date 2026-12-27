-- Run from project root with lune run tests/smelting.luau.
local Smelt = require("../src/ReplicatedStorage/Smelting")
local inventory = {}
local stock = {Iron_Ore=2, Seaweed=2, Log=7}
local free, paid = 1, 0
local ingots = 0
function inventory.OnQuestResource(_, key, n)
	if key == "Iron_Ingot" then ingots += n end
end
function inventory.GetInventoryCapacity() return free end
function inventory.RemoveResourceFromInventory(_, key, n)
	if (stock[key] or 0) < n then return 0 end
	stock[key] -= n
	return n
end
function inventory.AddResourceToInventory(_, key, n)
	assert(free >= n, "overflow must stay in the furnace")
	stock[key] = (stock[key] or 0) + n
	paid += n
	return n
end
local function model(attrs)
	return {
		GetAttribute=function(_, key) return attrs[key] end,
		SetAttribute=function(_, key, value) attrs[key] = value end,
	}
end
local empty = model({})
local s = Smelt.restore(empty)
local function act(held)
	local action, key = Smelt.action(s,held)
	return Smelt.interact(s,held,action,key,s.revision,inventory)
end
local function close(a,b) assert(math.abs(a-b) < .00001, tostring(a).." vs "..tostring(b)) end

assert(act(nil) and s.fuel == 50)
assert(not Smelt.advance(s,200) and s.fuel == 50)
assert(not Smelt.interact(s,"Seaweed","place","Iron_Ore",s.revision,inventory))
assert(act("Iron_Ore") and stock.Iron_Ore == 1)
assert(not Smelt.interact(s,"Seaweed","place","Seaweed",s.revision,inventory))
assert(not Smelt.interact(s,nil,"fuel","Log",1,inventory))
assert(stock.Seaweed == 2 and stock.Log == 6)
Smelt.advance(s,65)
assert(s.Iron_Ore == 50 and s.fuel == 0)
assert(not Smelt.advance(s,20))
Smelt.save(empty,s)
s = Smelt.restore(empty)
assert(s.Iron_Ore == 50 and act(nil))
Smelt.advance(s,44)
assert(s.Iron_Ore==80 and s.fuel==20 and not Smelt.advance(s,10))
free=0
local rev = s.revision
local ok,why = act(nil)
assert(not ok and why=="full" and s.Iron_Ore==80 and paid==0)
assert(ingots == 0)
free=1
local add = inventory.AddResourceToInventory
inventory.AddResourceToInventory = function() return 0 end
assert(not act(nil) and ingots == 0 and s.revision == rev)
inventory.AddResourceToInventory = add
assert(act("Seaweed") and stock.Iron_Ingot==1)
assert(not Smelt.interact(s,nil,"collect","Iron_Ore",rev,inventory))
assert(paid==1 and s.fuel==20)
assert(ingots == 1, "Полученный слиток не засчитан ровно один раз")
assert(act("Seaweed") and act(nil))
for _=1,130 do Smelt.advance(s,.43) end
close(s.fuel,25)
assert(act(nil) and stock.Glue==1 and paid==2)
for _=1,3 do assert(act(nil)) end
assert(s.fuel>150 and s.fuel<200 and not act(nil))
assert(stock.Log==1)
assert(act("Iron_Ore"))
Smelt.advance(s,80)
assert(act(nil) and stock.Iron_Ingot==2)
assert(ingots == 2)
assert(not act("Iron_Ore") and s.Iron_Ore==nil)

local old = model({IronState="raw",IronProg=90,SeaweedState="raw",SeaweedProg=120,FireLeft=135})
s=Smelt.restore(old)
close(s.Iron_Ore,40)
close(s.Seaweed,30)
Smelt.advance(s,100)
close(s.fuel,95)
close(s.Seaweed,30)
Smelt.save(old,s)
s=Smelt.restore(old)
assert(act(nil) and stock.Iron_Ingot==3)
Smelt.advance(s,25)
assert(act(nil) and stock.Glue==2)
close(s.fuel,80)
s=Smelt.restore(model({IronState="raw",IronProg=45,SeaweedState="done",FireLeft=37}))
assert(not Smelt.advance(s,99) and act(nil) and stock.Glue==3 and s.Iron_Ore==20)
print("Smelter OK: pause/resume, idle, capacity, fractional ticks, full inventory, stale claims, both legacy layers")