-- Одно право на снятие построек с плота, независимо от инструмента.
local Permission = {}

function Permission.isCaptain(player)
	return (typeof(_G.IsRaftOwner) == "function" and _G.IsRaftOwner(player))
		or player:GetAttribute("DevLogs") == true
end

function Permission.mayDemolish(player)
	return workspace:GetAttribute("GuestsCanDemolish") ~= false or Permission.isCaptain(player)
end

return Permission
