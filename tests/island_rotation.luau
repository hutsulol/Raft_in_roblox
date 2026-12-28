local rotation = require("../src/ServerScriptService/IslandRotation")
assert(rotation.Enabled == false and rotation.forSpawn(17, 1, {}) == nil)
rotation.Enabled = true
assert(rotation.forSpawn(17, 1, {}).kind == "Д")
rotation.Enabled = false
for _, seed in {17, 403, 98237} do
	local history, counts, seen = {}, {}, {}
	local lastBig, used = -100, 0
	for day = 1, 40 do
		local result = rotation.pick(seed, day, history)
		local again = rotation.pick(seed, day, history)
		for k, value in result do assert(value == again[k]) end
		local kind = result.kind
		if day <= 3 then assert(kind == ({"Д", "Г", "Б"})[day]) end
		if day == 3 then assert(result.pirates == 2) end
		assert(#history == day - 1 and (day == 1 or history[day-1].kind ~= kind))
		if kind == "Е" then
			assert(day >= 8 and day - lastBig >= 8)
			lastBig = day
		end
		if result.business then
			assert(not seen[result.business])
			seen[result.business] = true
			used += 1
			if used == 5 then seen, used = {}, 0 end
		end
		counts[kind] = (counts[kind] or 0) + 1
		table.insert(history, result)
	end
	for i, kind in {"А", "Б", "В", "Г", "Д", "Е"} do
		assert(math.abs(counts[kind] * 2.5 - ({30, 20, 20, 10, 10, 10})[i]) <= 5, kind)
	end
	print(seed, counts)
end
print("IslandRotation OK")
