-- Идёт ли ночной налёт. Сцены с перехватом камеры его пережидают: иначе игроки
-- десятки секунд смотрят кино, а пираты в это время ломают плот.
local RaidWatch = {}
function RaidWatch.active()
	for _, child in workspace:GetChildren() do
		if child:GetAttribute("NightRaid") then return true end
	end
	return false
end
return RaidWatch
