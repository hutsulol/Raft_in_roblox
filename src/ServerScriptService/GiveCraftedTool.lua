-- Событие success и сам Tool могут приехать в разном порядке. Временная метка
-- отличает результат от старой копии и не попадает в сохраняемые атрибуты тула.
local HttpService = game:GetService("HttpService")
local Debris = game:GetService("Debris")

return function(player, tool)
	local marker = Instance.new("StringValue")
	marker.Name = "CraftHintId"
	marker.Archivable = false -- не переносить с копией в StarterGear при смерти
	marker.Value = HttpService:GenerateGUID(false)
	marker.Parent = tool
	Debris:AddItem(marker, 15)

	local backpack = player:FindFirstChild("Backpack")
	if _G.GiveToolOrDrop then
		_G.GiveToolOrDrop(player, tool)
	elseif backpack then
		tool.Parent = backpack
	end

	-- При переполнении крафт тоже успешен, но предмет лежит на земле.
	if backpack and tool.Parent == backpack then return marker.Value end
	return nil
end
