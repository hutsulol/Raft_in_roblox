-- Died и резервный респавн могут прийти в любом порядке для одного тела.
return function()
	local seen = setmetatable({}, { __mode = "k" })
	return function(character)
		if not character or seen[character] then return false end
		seen[character] = true
		return true
	end
end
