-- Одна подсказка на игрока. Слот ищем по конкретной выдаче, а освоенный
-- инструмент запоминаем по виду, в том числе после смены персонажа.
local Hint = {}
Hint.__index = Hint

function Hint.new()
	return setmetatable({ learned = {} }, Hint)
end

function Hint:equip(name)
	-- Кружка меняет имя при наполнении: Cup (Fresh Water).
	local key = name:match("^(.-)%s*%(") or name
	self.learned[key] = true
	if self.current and self.current.name == key then self.current = nil end
end

function Hint:start(name, id)
	if type(id) ~= "string" or id == "" or self.learned[name] then return nil end
	self.current = { name = name, id = id }
	return self.current
end

function Hint.findSlot(slots, limit, backpack, id)
	if not backpack or not id then return nil end
	for i = 1, limit do
		local entry = slots[i]
		local tool = entry and entry.type == "tool" and entry.toolInst
		if tool and tool.Parent == backpack then
			local marker = tool:FindFirstChild("CraftHintId")
			if marker and marker:IsA("StringValue") and marker.Value == id then return i end
		end
	end
	return nil
end

-- На геймпаде нет перетаскивания. При полной панели меняем местами
-- с последним слотом; и кнопка, и текст используют одно правило.
function Hint.padTarget(slots, count)
	for i = 1, count do
		if not slots[i] then return i, false end
	end
	return count, true
end

function Hint.text(slot, slots, count, device)
	if slot <= count then
		if device == "pad" then
			return ("Быстрый слот %d. Листай слоты кнопками L1 и R1."):format(slot)
		elseif device == "touch" then
			return ("Коснись слота %d слева на нижней панели."):format(slot)
		end
		return ("Быстрый слот %d. Нажми клавишу %d."):format(slot, slot)
	end
	if device == "pad" then
		local target, swap = Hint.padTarget(slots, count)
		local action = swap and "обмен с быстрым слотом" or "в быстрый слот"
		return ("В рюкзаке (X). Выбери и нажми A — %s %d."):format(action, target)
	elseif device == "touch" then
		return "В рюкзаке. Перетащи пальцем в слот на нижней панели."
	end
	return "В рюкзаке (E). Перетащи мышью в слот на нижней панели."
end

return Hint
