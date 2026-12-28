-- Общие серверные правила налёта. Старые волны с десантом оставлены в WaveDirector.
local RaidRules = {}
RaidRules.BOARDING = false

RaidRules.warning = {
	tutorial = true, boats = 1, levels = {1}, crewHP = 20, hullScale = .5,
	rounds = 3, interval = .8, departDelay = 1, warningDistance = 95, timeout = 24,
}

-- Число катеров прежнее. Состав команды фиксируется на закате.
function RaidRules.profile(index, living)
	local extra = math.clamp(living - 1, 0, 3)
	if index == 1 then
		return { crewHP = 40 + 10*extra, hullScale = 1.25 + .25*extra,
			rounds = 4, pause = 3 - .3*extra, damage = 2 + .5*extra, firstOnRaft = true }
	end
	local scale = 1 + .2*extra
	return { crewHP = math.round((index == 2 and 72 or 60)*scale), hullScale = 1.25*scale,
		rounds = 5, pause = 1.6, damage = index == 2 and 5.5 or 4, firstOnRaft = index <= 3 }
end

return RaidRules
