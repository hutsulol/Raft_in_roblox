--------------------------------------------------------------------
-- DaysTop (общий для лобби и океана: оба файла должны совпадать)
-- Таблица лучших по дням выживания: за всё время и за неделю.
--
-- Личный рекорд живёт в PirateProgress_v1, но по нему нельзя отсортировать
-- всех игроков, поэтому рядом ведётся упорядоченная таблица.
--
-- ⚠️ ЧИСЛО В ТАБЛИЦЕ — НЕ ДНИ, А ДНИ И ВРЕМЯ В ОДНОМ ЦЕЛОМ.
-- При равных днях выше тот, кто дошёл раньше: старшие разряды это дни,
-- младшие — сколько минут осталось до конца шкалы. Читать только через days().
--
-- ⚠️ ИЗ STUDIO НЕ ПИШЕМ: у тестовых плейсов база общая с игрой.
--------------------------------------------------------------------
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local M = {}
local SCALE = 10000000          -- минут хватает на девятнадцать лет
local EPOCH = 1767225600        -- 2026-01-01 UTC
local WEEK, MONDAY = 604800, 345600

function M.days(score) return math.floor((tonumber(score) or 0) / SCALE) end
function M.week(now) return math.floor(((now or os.time()) - MONDAY) / WEEK) end

local function pack(days)
	local minute = math.clamp(math.floor((os.time() - EPOCH) / 60), 0, SCALE - 1)
	return math.clamp(math.floor(days), 0, 100000) * SCALE + (SCALE - 1 - minute)
end

local function store(kind)
	local name = kind == "Week" and ("DaysTopWeek_v1_" .. M.week()) or "DaysTopAll_v1"
	local ok, s = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, name)
	return ok and s or nil
end

-- только вверх; при равных днях остаётся старая запись
function M.submit(kind, userId, days)
	days = math.floor(tonumber(days) or 0)
	if days < 1 or userId <= 0 or RunService:IsStudio() then return end
	task.spawn(function()
		local s = store(kind)
		if not s then return end
		for attempt = 1, 3 do
			local ok, err = pcall(function()
				s:UpdateAsync(tostring(userId), function(old)
					if old and M.days(old) >= days then return nil end
					return pack(days)
				end)
			end)
			if ok then return end
			if attempt == 3 then warn("[Топ] не записан " .. kind .. ": " .. tostring(err)) end
			task.wait(attempt * 3)
		end
	end)
end

function M.remove(userId)
	if RunService:IsStudio() then return end
	for _, kind in { "All", "Week" } do
		local s = store(kind)
		if s then pcall(function() s:RemoveAsync(tostring(userId)) end) end
	end
end

-- { {u = id, d = дни}, ... } по убыванию, не больше ста; nil при сбое базы
function M.read(kind)
	local s = store(kind)
	if not s then return nil end
	local ok, page = pcall(function() return s:GetSortedAsync(false, 100):GetCurrentPage() end)
	if not ok then return nil end
	local out = {}
	for _, row in page do
		local id = tonumber(row.key)
		if id then table.insert(out, { u = id, d = M.days(row.value) }) end
	end
	return out
end

return M
