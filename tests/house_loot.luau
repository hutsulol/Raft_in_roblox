local Loot = require("../src/ServerScriptService/HouseLoot")
local places = require("../src/ServerScriptService/HouseLootPlaces")
local defs = require("../src/ServerScriptService/HouseLootDefs")
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local state, winner = {}, nil
assert(not Loot.claim(state,function() return false end))
assert(not state.searched and not state.busy)
local first = coroutine.create(function()
	assert(Loot.claim(state,function()
		coroutine.yield()
		winner = "первый"
		return true
	end))
end)
assert(coroutine.resume(first))
assert(not Loot.claim(state,function() winner = "второй" return true end))
assert(coroutine.resume(first))
assert(winner=="первый" and state.searched)
assert(not Loot.claim(state,function() error("повторная выдача") end))
assert(next(Loot.read(nil))==nil)
local saved = Loot.mark(Loot.mark(nil,1),29)
local loaded = Loot.read(serde.decode("json",serde.encode("json",{searched=saved})).searched)
assert(loaded[1] and loaded[29] and not loaded[2])
local save = fs.readFile("src/ServerScriptService/RaftSaveSystem.server.lua")
assert(save:find('searched = m:GetAttribute("SearchedFurniture")',1,true))
assert(save:find("SearchedFurniture = rec.searched",1,true))

math.randomseed(4817)
local island = "BastionIsle_SCENE"
local allowed = {Empty=true, Ammo=true, WaterBottle=true, Pineapple_Bush_Seed=true, Coconut=true,
	Banana=true, Pirate=true, Revolver=true, Stone_Axe=true}
for kind, def in defs do
	assert(def.hold>=.6 and def.hold<=1.2)
	local counts = {}
	for i=1,10000 do
		local item, amount = Loot.roll(kind,island,10,1,5,math.random)
		assert(allowed[item] or Loot.values[item],item)
		assert(amount%1==0 and (amount>0 or item=="Empty"))
		counts[item] = (counts[item] or 0)+1
		assert(Loot.resolve(item,amount,0,false)~="Ammo")
	end
	assert(math.abs(counts.Empty-2000)<180 and math.abs(counts.Pirate-800)<120)
	if kind=="Arms" then
		assert(counts.Revolver>17 and counts.Revolver<65)
	else assert(not counts.Revolver) end
	print(kind,counts.Empty,counts.Pirate,counts.Ammo or 0,counts.Revolver or 0)
end
local function rare() return .281 end
assert(Loot.roll("Arms",island,5,1,5,rare)~="Revolver")
assert(Loot.roll("Arms","Island_1",10,1,3,rare)~="Revolver")
assert(Loot.roll("Arms",island,6,1,5,rare)=="Revolver")
assert(Loot.resolve("Revolver",1,0,true)=="Nail")
local item,n = Loot.resolve("Ammo",3,1,false)
assert(item=="Ammo" and n==1)

-- Стратифицируем первый бросок, чтобы редкие события не скрыли перекосы
-- на дешёвых ранних днях. Проверяем и пустой, и доступный резерв.
for name, slots in places do
	for _, players in {1,2,4} do
		for day=2,30 do
			local budget, gross = Loot.budget(name,day,players)
			local value, spare, maxAmmo = 0, 0, 0
			for _, slot in slots do
				local most = 0
				local draw
				local function random()
					if draw then local result = draw draw = nil return result end
					return math.random()
				end
				for i=1,1000 do
					draw = (i-.5)/1000
					local id, amount = Loot.roll(slot[2],name,day,players,#slots,random)
					if id=="Ammo" or id=="Revolver" then most = math.max(most,amount) end
					if id=="Ammo" then spare += 1 end
					value += (Loot.values[id] or (id=="Pirate" and 1 or 0))*amount
				end
				maxAmmo += most
			end
			assert(maxAmmo<=9)
			assert(math.abs(value/1000-budget)<.045*budget,name)
			assert(value/1000>=gross*.05 and (value+spare)/1000<=gross*.10,name.." "..day.." "..players.." "..value.." "..spare)
		end
	end
end
print("OK house_loot")
