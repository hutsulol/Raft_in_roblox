-- Состояние принадлежит конкретному острову. Все данные даёт серверный опрос.
local IslandReward = {}

function IslandReward.tryClear(island, live, hold, objectivesDone)
	if island.cleared or not island.armed then return false end
	if live > 0 then
		island.everHadLive = true
		return false
	end
	-- Пустой при спавне остров ещё не зачищен. Тяжёлый обход поля делаем последним.
	if not island.everHadLive or hold or not objectivesDone(island) then return false end
	island.cleared = true -- до начисления, хуков и катсцены
	return true
end

function IslandReward.amount(survivorLevel)
	return if survivorLevel >= 3 then 10 else 5
end

return IslandReward
