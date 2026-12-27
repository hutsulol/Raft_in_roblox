-- Один экземпляр на ночь. Бой общий для плота, начисления и рекорд — личные.
local NightSummary = {}
NightSummary.__index = NightSummary

function NightSummary.new()
	return setmetatable({
		boats = 0, pirates = 0,
		seen = setmetatable({}, { __mode = "k" }),
		income = setmetatable({}, { __mode = "k" }),
	}, NightSummary)
end

-- Один и тот же матрос после прыжка за борт может попасть в два обработчика смерти.
function NightSummary:kill(model)
	if self.seen[model] then return end
	self.seen[model] = true
	self.pirates += 1
end

function NightSummary:ignore(model)
	self.seen[model] = true
end

function NightSummary:sink(model)
	if self.seen[model] then return end
	self.seen[model] = true
	self.boats += 1
end

function NightSummary:earn(player, amount)
	if amount > 0 then
		self.income[player] = (self.income[player] or 0) + amount
	end
end

function NightSummary:forPlayer(player, record)
	local earned = self.income[player] or 0
	-- Сам по себе рекорд не повод показывать пустую сводку.
	if self.boats == 0 and self.pirates == 0 and earned == 0 then return nil end
	return { boats = self.boats, pirates = self.pirates, earned = earned, record = record }
end

return NightSummary
