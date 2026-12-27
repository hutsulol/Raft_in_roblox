-- Полные сутки от текущего часа. Промежуточные часы видит только экономика:
-- ни Lighting, ни DayCount внутри цикла не меняются.
local SkipDays = { MAX = 50 }

function SkipDays.target(day, count)
	if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > SkipDays.MAX then
		return nil, ("Введите целое число от 1 до %d"):format(SkipDays.MAX)
	end
	if day < 1 or day % 1 ~= 0 or day + count > 999 then
		return nil, "Можно перейти максимум на день 999"
	end
	return day + count
end

function SkipDays.hours(day, hour, count, step)
	hour = math.floor(hour)
	for _ = 1, count * 24 do
		hour = (hour + 1) % 24
		if hour == 6 then day += 1 end -- смена дня на рассвете
		step(day, hour)
	end
end

return SkipDays
