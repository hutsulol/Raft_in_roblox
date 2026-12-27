-- Кого бьёт оружие игрока. Правила общие для топора и остроги.
local Players = game:GetService("Players")
local T = {}
local FRIENDLY_NAMES = { "diver", "engeneer", "engineer", "corsair", "cow" }
function T.isFriendly(model)
	if Players:GetPlayerFromCharacter(model) then return true end
	if model:GetAttribute("RaftFriendly") then return true end
	if model:GetAttribute("Huntable") then return false end   -- дичь на островах
	local n = model.Name:lower()
	for _, f in FRIENDLY_NAMES do
		if n:sub(1, #f) == f then return true end
	end
	return false
end
-- Humanoid только среди прямых детей предков: вглубь нашлась бы корова на острове
function T.humanoidOf(part)
	local inst = part
	while inst and inst ~= workspace do
		if inst:IsA("Model") then
			local hum = inst:FindFirstChildWhichIsA("Humanoid")
			if hum then return hum, inst end
		end
		inst = inst.Parent
	end
	return nil
end
function T.hostile(part)
	local hum, model = T.humanoidOf(part)
	if hum and hum.Health > 0 and not T.isFriendly(model) then return hum, model end
	return nil
end
return T
