-- PirateCurrency.server.lua
-- Валюта «Pirate» — монеты, выпадающие с уничтоженных кораблей (и для покупок,
-- напр. меню яйца). Хранится как АТРИБУТ игрока player:GetAttribute("Pirate") —
-- автоматически реплицируется на клиент. Глобальный API для других систем:
--   _G.GetPirate(player)      -> number
--   _G.AddPirate(player, n, refund?) -> новое значение; возврат не входит в доход за ночь
--   _G.SpendPirate(player, n) -> true, если хватило и списали; иначе false

local Players = game:GetService("Players")

local ATTR = "Pirate"
local START = 0

-- Сколько монет реально НАЧИСЛЕНО за эту сессию (только через AddPirate).
-- PirateProgression читает этот счётчик при загрузке базы, чтобы не потерять
-- монеты, заработанные до завершения GetAsync. Раньше он брал сам атрибут —
-- и если атрибут уже содержал баланс из базы (второй загрузчик/дубликат
-- скрипта), баланс УДВАИВАЛСЯ каждую сессию.
-- Счётчики нужны до конца PlayerRemoving в PirateProgression, в том числе
-- после ожидания предыдущей записи. Не удаляем их раньше самого игрока.
local sessionEarned = setmetatable({}, { __mode = "k" })
--[[ ⚠️ ТРАТЫ СЧИТАЕМ ТОЖЕ, И НЕ РАДИ СТАТИСТИКИ.
     Имея начисленное и потраченное, любой момент времени можно проверить
     арифметикой: баланс обязан быть равен «база из DataStore + заработано −
     потрачено». Всё, что не сходится, — это чужая запись в атрибут мимо этих
     ручек, и именно так ловится удвоение баланса (см. сторож в
     PirateProgression.server.lua). ]]
local sessionSpent = setmetatable({}, { __mode = "k" })

local function ensure(player)
	if player:GetAttribute(ATTR) == nil then
		player:SetAttribute(ATTR, START)
	end
end

Players.PlayerAdded:Connect(ensure)
for _, p in ipairs(Players:GetPlayers()) do
	ensure(p)
end

_G.GetPirate = function(player)
	return player:GetAttribute(ATTR) or 0
end

-- NaN / inf в балансе = бесконечные монеты (у NaN проверка `have < n` ложна).
local function finite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

_G.AddPirate = function(player, n, refund)
	if not player:GetAttribute("RaftSaveApplied") then return player:GetAttribute(ATTR) or 0 end
	n = n or 0
	if not finite(n) then
		warn(("[PirateCurrency] AddPirate(%s, %s) — не число, отказ"):format(player.Name, tostring(n)))
		return player:GetAttribute(ATTR) or 0
	end
	local v = (player:GetAttribute(ATTR) or 0) + n
	player:SetAttribute(ATTR, v)
	if n > 0 then
		sessionEarned[player] = (sessionEarned[player] or 0) + n
		if _G.NightSummary and not refund then _G.NightSummary:earn(player, n) end
		if _G.OceanAnalytics and not refund then pcall(_G.OceanAnalytics, player, "Income", n, v) end
	end
	return v
end

_G.GetSessionEarnedPirate = function(player)
	return sessionEarned[player] or 0
end

_G.GetSessionSpentPirate = function(player)
	return sessionSpent[player] or 0
end

--[[ Баланс выставили вручную (админская кнопка в настройках) — прежние счётчики
     к новому числу отношения не имеют, иначе сторож баланса примет установку за
     чужую запись и откатит её. ]]
_G.ResetPirateSessionCounters = function(player)
	sessionEarned[player] = 0
	sessionSpent[player] = 0
end

_G.SpendPirate = function(player, n)
	if not player:GetAttribute("RaftSaveApplied") then return false end
	n = n or 0
	-- отрицательная трата = начисление в обход учёта; NaN обнулил бы баланс в NaN
	if not finite(n) or n < 0 then
		warn(("[PirateCurrency] SpendPirate(%s, %s) — неверная сумма, отказ"):format(player.Name, tostring(n)))
		return false
	end
	local have = player:GetAttribute(ATTR) or 0
	if not finite(have) then return false end
	if have - (player:GetAttribute("ShopHold") or 0) < n then
		return false
	end
	player:SetAttribute(ATTR, have - n)
	if n > 0 then
		sessionSpent[player] = (sessionSpent[player] or 0) + n
		if _G.OceanAnalytics then pcall(_G.OceanAnalytics, player, "Spending", n, have - n) end
	end
	return true
end
