-- Расписание обычных островов. История содержит только успешные выдачи pick.
local Rotation = {
	Enabled = false,
	FirstDays = { "Д", "Г", "Б" },
	BigDay = 8,
	BigGap = 7,
	Types = {
		{ kind = "А", share = 30, pirates = {4, 6}, keys = {"Fangs", "Neck", "MangoBowl"} },
		{ kind = "Б", share = 20, pirates = {3, 5}, keys = {"Sail", "Pincer"} },
		{ kind = "В", share = 20, pirates = {2, 4}, keys = {"Jaws", "Ebb"} },
		{ kind = "Г", share = 10, pirates = {2, 3}, keys = {"Needle", "Ribbon"} },
		{ kind = "Д", share = 10, pirates = {0, 0}, keys = {"Sisters", "Breach", "Highwater"} },
		{ kind = "Е", share = 10, pirates = {8, 10}, keys = {"Crown"} },
	},
}

local businesses = {"Fangs", "Neck", "MangoBowl", "Jaws", "Ebb"}

function Rotation.pick(seed, day, history)
	local counts, seen, used, lastBig = {}, {}, 0, -math.huge
	for i, entry in ipairs(history) do
		counts[entry.kind] = (counts[entry.kind] or 0) + 1
		if entry.kind == "Е" then lastBig = i end
		if entry.business and not seen[entry.business] then
			seen[entry.business] = true
			used += 1
			if used == #businesses then seen, used = {}, 0 end
		end
	end
	local n = #history + 1
	local last = history[n - 1]
	local state = (seed % 2147483647 + day * 7919 + n * 104729) % 2147483647
	local function roll()
		state = state * 48271 % 2147483647
		return state / 2147483647
	end
	local function available(keys)
		local pool = {}
		for _, key in ipairs(keys) do
			if not seen[key] then table.insert(pool, key) end
		end
		return pool
	end
	local choice, keys, best = nil, nil, -math.huge
	for _, t in ipairs(Rotation.Types) do
		local kind = t.kind
		if last and last.kind == kind then continue end
		if kind == "Е" and (day < Rotation.BigDay or n - lastBig <= Rotation.BigGap) then continue end
		local pool = available(t.keys)
		if #pool == 0 then continue end
		-- Чем сильнее отставание от доли, тем выше приоритет. Seed разрешает близкие случаи.
		local score = n * t.share / 100 - (counts[kind] or 0) + roll() * .7
		if Rotation.FirstDays[day] == kind and (not last or last.day ~= day) then score = math.huge end
		if score > best then best, choice, keys = score, t, pool end
	end
	local key = keys[1 + math.floor(roll() * #keys)]
	local business
	if choice.kind == "А" or choice.kind == "В" then
		business = key
	elseif choice.kind == "Е" then
		local pool = available(businesses)
		business = pool[1 + math.floor(roll() * #pool)]
	end
	local lo, hi = table.unpack(choice.pirates)
	local pirates = lo + math.floor(roll() * (hi - lo + 1))
	if day == 3 and choice.kind == "Б" then pirates = 2 end
	return {day = day, kind = choice.kind, name = key .. "Isle_SCENE", business = business, pirates = pirates}
end

-- Точка входа спавнера. Чистый pick доступен для предварительной проверки расписания.
function Rotation.forSpawn(seed, day, history)
	if not Rotation.Enabled then return nil end
	return Rotation.pick(seed, day, history)
end

return Rotation
