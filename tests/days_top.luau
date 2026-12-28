-- Доска лучших: порядок, ничьи, «только вверх», недели, запрет записи из Studio
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local a = fs.readFile("src/ReplicatedStorage/DaysTop.lua")
assert(a == fs.readFile("lobby/src/Shared/DaysTop.lua"), "копии лобби и океана разошлись")
local now, studio, data = 1798460000, false, {}
local service = {}
function service.GetOrderedDataStore(_, name)
	data[name] = data[name] or {}
	local t = data[name]
	return {
		UpdateAsync = function(_, k, f) local v = f(t[k]) if v ~= nil then assert(v % 1 == 0 and v < 2 ^ 53) t[k] = v end end,
		RemoveAsync = function(_, k) t[k] = nil end,
		GetSortedAsync = function() return { GetCurrentPage = function()
			local l = {} for k, v in t do table.insert(l, { key = k, value = v }) end
			table.sort(l, function(x, y) return x.value > y.value end) return l end } end,
	}
end
local env = { game = { GetService = function(_, n) return n == "RunService" and { IsStudio = function() return studio end } or service end },
	os = { time = function() return now end }, task = { spawn = function(f, ...) f(...) end, wait = function() end } }
local M = luau.load(luau.compile(a), { environment = env })()
M.submit("All", 1, 12) now += 600 M.submit("All", 2, 12) M.submit("All", 3, 30) M.submit("All", 1, 5) M.submit("All", 1, 12) M.submit("All", 4, 0) M.submit("All", -5, 9)
local r = M.read("All")
assert(#r == 3 and r[1].u == 3 and r[1].d == 30 and r[2].u == 1 and r[2].d == 12 and r[3].u == 2, "порядок")
M.submit("Week", 1, 4) assert(M.read("Week")[1].d == 4) now += 604800 assert(#M.read("Week") == 0, "новая неделя пустая")
assert(M.week(1798416000) == M.week(1798416000 + 604799) and M.week(1798416000 - 1) == M.week(1798416000) - 1, "неделя с понедельника")
M.remove(3) assert(M.read("All")[1].u == 1) studio = true M.submit("All", 9, 99) assert(#M.read("All") == 2, "Studio не пишет")
print("days_top OK")
