-- Кого бьёт оружие игрока. Правила общие для топора и остроги.
local Players = game:GetService("Players")
local T = {}
local FRIENDLY_NAMES = { "diver", "engeneer", "engineer", "corsair", "cow" }
function T.isFriendly(model)
	local parent = model
	while parent and parent ~= workspace do
		if parent:IsA("Model") and (parent:GetAttribute("Friendly") or parent:GetAttribute("RaftFriendly")
			or Players:GetPlayerFromCharacter(parent)) then return true end
		parent = parent.Parent
	end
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

-- Проверяем путь до самой детали, а не до края области поиска вокруг оружия.
function T.visible(from, part, model, params)
	local hit = workspace:Raycast(from, part.Position - from, params)
	return not hit or hit.Instance:IsDescendantOf(model)
end

function T.meleeRay(char)
	local ray = RaycastParams.new()
	ray.FilterDescendantsInstances = { char }
	ray.IgnoreWater = true
	return ray
end
return T
