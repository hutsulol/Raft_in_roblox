-- Оружие, которым можно драться с пиратом пешком. Постройки и крюк не подходят.
local melee = {
	Harpoon = true, Wood_Knife = true, Wooden_Spear = true, Cutlass = true, ClassicSword = true,
}

return function(player, axeTools, firearmPrefixes)
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		for _, tool in container:GetChildren() do
			if not tool:IsA("Tool") then continue end
			local name = tool.Name
			if melee[name] or axeTools.isAxeName(name) or name == "Flamethrower" then return true end
			-- Счётчик патронов дописывается прямо в имя тула.
			for _, prefix in ipairs(firearmPrefixes) do
				if name:sub(1, #prefix) == prefix then return true end
			end
		end
	end
	return false
end
