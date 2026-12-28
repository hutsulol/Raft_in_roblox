-- Находка: шансы те, что показаны, сейв её помнит, доход растёт не больше чем на десятую.
local R = require("../src/ServerScriptService/Quests/QuestRewards")
for _, day in ipairs({ 1, 3, 4, 10, 25, 30 }) do
	for _, coins in ipairs({ true, false }) do
		local rows, count, sum = R.findTable(day, coins), {}, 0
		for _, row in ipairs(rows) do
			sum += row.chance
			assert((row.name and row.count or row.coins) and row.label and row.art)
			assert(not row.coins or (coins and day >= R.COINS_FROM and row.coins % 5 == 0), "монеты только капитану с четвёртого дня")
			assert(R.ICONS[row.name or "Coins"])
		end
		assert(sum == 100)
		for roll = 1, 100 do
			local hit = R.openFind({ day = day, coins = coins, roll = roll })
			count[hit.tier] = (count[hit.tier] or 0) + 1
		end
		for _, row in ipairs(rows) do assert(count[row.tier] == row.chance, row.tier) end
	end
end
-- битый сейв
for _, f in ipairs({ { day = 3, roll = 101 }, { day = 3, roll = 0 }, { day = "x", roll = 5 }, { roll = 5 }, 7 }) do
	assert(not R.clean({ items = { { name = "Log", count = 1 } }, find = f }).find)
end
local b = R.clean({ items = { { name = "Log", count = 4 } }, find = { day = 5, roll = 99, coins = true } })
assert(b.find.roll == 99 and R.half(b).find == b.find and R.half(b).items[1].count == 2)
assert(#R.view(b).finds == 4)
b.find.paid = true
assert(not R.view(b).finds and R.clean(b).find.paid)
-- средняя прибавка монетами против точной награды
local extra, sure = 0, 0
for day = 4, 30 do
	for _, row in ipairs(R.findTable(day, true)) do extra += (row.coins or 0) * row.chance / 100 end
	sure += R.coinCap(day)
end
print(("находка: в среднем %.1f монеты за дело, %.1f%% от точной награды"):format(extra / 27, extra / sure * 100))
assert(extra / sure < 0.1)
print("OK quest_find")
