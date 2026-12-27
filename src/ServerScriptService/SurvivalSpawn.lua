-- На первом входе шкала полная (потом может прийти сейв). Спасение на
-- кровати не меняет персонажа, поэтому здесь учитываем только новый спавн.
local SurvivalSpawn = {}

function SurvivalSpawn.bind(player, maximum, update, setHealth)
	local previous = player.Character
	update(maximum)
	player.CharacterAdded:Connect(function(char)
		if previous == char then return end
		local respawn = previous ~= nil
		previous = char
		update(if respawn then maximum * 0.25 else maximum)
		if respawn and setHealth then
			char:SetAttribute("Respawned", true)
			local hum = char:WaitForChild("Humanoid", 10)
			if hum and player.Character == char and hum.Health > 0 then
				hum.Health = math.min(hum.Health, hum.MaxHealth * 0.25)
			end
		end
	end)
end

-- Остатки UserId могут совпасть. Занятое место не меняется при выходе соседа.
local slots = {}
function SurvivalSpawn.slot(player)
	local first = player.UserId % 4
	for i, occupant in pairs(slots) do
		if occupant == player then return i end
	end
	for offset = 0, 3 do
		local i = (first + offset) % 4
		if not slots[i] then slots[i] = player return i end
	end
	return first
end

function SurvivalSpawn.release(player)
	for i, occupant in pairs(slots) do
		if occupant == player then slots[i] = nil end
	end
end

function SurvivalSpawn.position(player, primary)
	local angle = SurvivalSpawn.slot(player) * math.pi / 2
	return primary.Position + Vector3.new(math.cos(angle) * 2.5, 4, math.sin(angle) * 2.5)
end

return SurvivalSpawn
