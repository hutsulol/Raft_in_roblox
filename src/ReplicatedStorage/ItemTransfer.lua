-- Общие правила подсказки, передачи и ручного выброса. Решение принимает сервер.
local Transfer = { DISTANCE = 8 }

function Transfer.liveRoot(player)
	local char = player.Character
	if not char or not char.Parent or char:GetAttribute("RescueState") then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or not (hum.Health > 0) then return nil end
	return char:FindFirstChild("HumanoidRootPart")
end

function Transfer.near(giver, receiver)
	if giver == receiver or giver.Team ~= receiver.Team then return false end
	local a, b = Transfer.liveRoot(giver), Transfer.liveRoot(receiver)
	return a and b and (a.Position - b.Position).Magnitude <= Transfer.DISTANCE
end

function Transfer.canDrop(tool)
	-- Еда и семена выданы в долг из стака и возвращаются при снятии с рук.
	return tool.CanBeDropped and tool:GetAttribute("Durability") ~= 0
		and not tool:GetAttribute("QuestBound") and not tool:GetAttribute("QuestItem")
		and not tool:GetAttribute("NoDrop") and not tool:GetAttribute("StarterSalvage")
		and not tool:GetAttribute("RelocateItem") and not tool:GetAttribute("FoodResource")
		and not tool:GetAttribute("BushSeedResource") and not tool:GetAttribute("FromSeedBag")
end

-- Эти дубликаты DuplicateWeaponGuard уничтожил бы в конце кадра.
local unique = { PirateGun = true, Revolver = true, Torch = true }
function Transfer.weaponKey(tool)
	local key = tool.Name:gsub("%s*%(%d+%)%s*$", ""):gsub("_", "")
	return unique[key] and key or nil
end

function Transfer.canReceiveTool(receiver, bag, tool)
	local key = Transfer.weaponKey(tool)
	if key then
		for _, container in { bag, receiver.Character } do
			for _, other in container:GetChildren() do
				if other:IsA("Tool") and Transfer.weaponKey(other) == key then return false end
			end
		end
	end
	return true
end

-- Сервер хранит сумму, раскладка задаёт только разбиение. Пока суммы
-- расходятся (например, только что выбросили часть), не угадываем размер.
function Transfer.stack(layout, index, name, owned, unlocked, limit)
	if not layout or type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > unlocked then return nil end
	local total, selected = 0, nil
	for i = 1, unlocked do
		local slot = layout[tostring(i)]
		if slot and slot.type == "resource" and slot.name == name then
			local n = slot.count
			if type(n) ~= "number" or n % 1 ~= 0 or n < 1 or n > limit then return nil end
			total += n
			if i == index then selected = n end
		end
	end
	if total == owned then return selected end
	return nil
end

-- Раскладка получателя может отстать от выдачи инструмента или завысить
-- место в неполном стаке. Проверяем ещё и итог по серверным количествам.
function Transfer.fits(inv, layout, unlocked, tools, name, amount, limit)
	local stacks = {}
	if layout then
		for i = 1, unlocked do
			local slot = layout[tostring(i)]
			if slot and slot.type == "resource" then
				stacks[slot.name] = (stacks[slot.name] or 0) + 1
			end
		end
	end
	local used = tools + (if name then 0 else 1)
	for kind, count in inv do
		local after = count + (if kind == name then amount else 0)
		used += math.max(stacks[kind] or 0, math.ceil(after / limit))
	end
	return used <= unlocked
end

return Transfer
