--[[ SafeNumber — проверка чисел, пришедших от клиента (или из сейва).

     ⚠️ ЗАЧЕМ ЭТО НУЖНО: NaN ПРОХОДИТ ВСЕ ОБЫЧНЫЕ ПРОВЕРКИ.
     По RemoteEvent клиент может прислать 0/0 (NaN) или 1/0 (inf). У NaN любое
     сравнение ложно, а math.clamp / math.floor / math.min пропускают его как есть.
     Поэтому `if have < count then return end` с count = NaN НЕ отказывает, списание
     `have - NaN` превращает счётчик в NaN — и дальше уже у NaN-счётчика любая
     проверка «хватает ли» проходит: бесконечный ресурс (аудит 2026-11-22, п.1).
     Любое число от клиента — только через эти функции.
]]

local SafeNumber = {}

-- конечное число (не NaN, не ±inf)
function SafeNumber.isFinite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

--[[ Целое количество в [lo, hi] или nil.
     Строки не принимаем: количество от клиента всегда приходит числом.
     Дробное — округляем вниз (полбревна не бывает). Выход за границы — nil,
     а не прижатие: пусть вызывающий сам решает, клампить ли (clamp = true). ]]
function SafeNumber.count(x, lo, hi, clamp)
	if not SafeNumber.isFinite(x) then return nil end
	x = math.floor(x)
	if clamp then
		if lo and x < lo then x = lo end
		if hi and x > hi then x = hi end
		return x
	end
	if lo and x < lo then return nil end
	if hi and x > hi then return nil end
	return x
end

-- Целый индекс слота 1..max или nil (принимает и строку-число, как шлёт UI).
function SafeNumber.slot(x, max)
	if type(x) == "string" then x = tonumber(x) end
	if not SafeNumber.isFinite(x) or x % 1 ~= 0 then return nil end
	if x < 1 or (max and x > max) then return nil end
	return x
end

return SafeNumber
