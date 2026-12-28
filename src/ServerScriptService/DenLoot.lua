-- Как в HouseLoot, бюджет на весь плот: монеты и материалы по ценам баланса.
-- Патроны, еда и редкое оружие учитываются отдельно.
local Loot = {}
local function put(list,id,n)
	table.insert(list,{id,n or 1})
end

function Loot.roll(def, house, day, players, seed)
	local function random()
		seed=(seed*48271)%2147483647
		return seed/2147483647
	end
	local budget=house.budget("Island_1",day,players)
	local camp=def.name=="Camp_Small"
	local total=math.floor(budget*(camp and .65 or 1.6)+random())
	local left=total
	local result,arms,crates,chests={},{},{},{}
	local safe
	local ammo=9
	local boxes=0
	for _,slot in def.loot do if slot.kind=="ammo" then boxes+=1 end end
	for i,slot in def.loot do
		local kind=slot.kind
		local list={}
		result[i]=list
		if kind=="safe" then safe=list
		elseif kind=="ammo" then
			local n=day>=10 and ammo>boxes and 2 or 1
			put(list,"Ammo",n)
			ammo-=n
			boxes-=1
		elseif kind=="guns" or kind=="rack" then table.insert(arms,list)
		elseif kind=="crate" then table.insert(crates,list)
		elseif kind=="chest" then table.insert(chests,list) end
	end
	local function material(list,item)
		local price=house.values[item]
		if left>=price then
			put(list,item)
			left-=price
			return true
		end
		return false
	end
	-- Сначала резервируем сейф и детали оружия. В бедные дни часть ящиков уже разграблена.
	local coins=safe and math.max(1,math.floor(total*.32)) or 0
	left-=coins
	for i,list in arms do
		local available=left-(#arms-i)
		if day>=3 and random()<.025 then
			put(list,day<6 and "Harpoon" or "Revolver")
		elseif day>=10 and available>=9 and random()<.5 then material(list,"Iron_Ingot")
		elseif available>=6 then material(list,"Rope")
		elseif available>=3 then material(list,"Plastic")
		else material(list,"Nail") end
	end
	for _,list in crates do
		if left>=3 then material(list,random()<.5 and "Plank" or "Iron_Ore")
		elseif not material(list,"Nail") then put(list,"Empty",0) end
	end
	for _,list in chests do
		put(list,random()<.5 and "Banana" or "Coconut")
		if not material(list,"Rope") and not material(list,"Plastic") then put(list,"Pineapple_Bush_Seed") end
		if random()<.4 then
			if ammo>0 then put(list,"Ammo") ammo-=1 else put(list,"Coconut") end
		end
	end
	if safe then put(safe,"Pirate",coins+left)
	elseif left>0 then
		local list=chests[1]
		if #list==3 then table.remove(list) end
		put(list,"Pirate",left)
	end
	return result,total
end

-- Номер обыска и номера отдельных вещей не пересекаются со старой мебелью.
-- Сохраняем даже частичную выдачу, если места хватило только для первой вещи.
function Loot.take(state, list, slot, house, island, give)
	return house.claim(state,function()
		local found=house.read(island:GetAttribute("SearchedFurniture"))
		for j,reward in list do
			local id=1000+slot*10+j
			if found[id] then continue end
			if not give(reward[1],reward[2]) then return false end
			island:SetAttribute("SearchedFurniture",house.mark(island:GetAttribute("SearchedFurniture"),id))
		end
		return true
	end)
end
return Loot
