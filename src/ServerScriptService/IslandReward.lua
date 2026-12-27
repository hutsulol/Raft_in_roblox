-- Состояние принадлежит конкретному острову. Все данные даёт серверный опрос.
local IslandReward = {}

function IslandReward.objectives(parts)
	local drums, crops = 0, 0
	for _, d in ipairs(parts) do
		if d:IsA("BasePart") then
			if d.Name:sub(1, 10) == "Virus_drum" and not d:GetAttribute("Exploded") then
				drums += 1
			elseif (d.Name:sub(1, 13) == "Virus_crop_sm" or d.Name:sub(1, 12) == "GH_BurnCrop_")
				and not d:GetAttribute("Burnt") then
				crops += 1
			end
		end
	end
	return drums, crops
end

function IslandReward.stage(done, live, drums, crops)
	if done then return "done" end
	if live > 0 then return "pirates" end
	if drums > 0 then return "barrels" end
	if crops > 0 then return "crops" end
	return "wait"
end

function IslandReward.tryClear(island, live, hold, objectivesDone)
	if island.cleared or not island.armed then return false end
	if live > 0 then
		island.everHadLive = true
		return false
	end
	-- Пустой при спавне остров ещё не зачищен.
	if not island.everHadLive or not objectivesDone(island) or hold then return false end
	island.cleared = true -- до начисления, хуков и катсцены
	return true
end

function IslandReward.amount(survivorLevel)
	return if survivorLevel >= 3 then 10 else 5
end

return IslandReward
