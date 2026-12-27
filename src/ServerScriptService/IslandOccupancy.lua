-- Остров неподвижен. Берём проекцию всей повёрнутой коробки на XZ,
-- включая причалы, и запас у кромки для прыжка или падения в воду.
local IslandOccupancy = {}

function IslandOccupancy.bounds(cf, size)
	local x, y, z = cf.RightVector, cf.UpVector, cf.LookVector
	local function half(axis)
		return (math.abs(x[axis]) * size.X + math.abs(y[axis]) * size.Y + math.abs(z[axis]) * size.Z) / 2 + 12
	end
	return { center = cf.Position, x = half("X"), z = half("Z") }
end

function IslandOccupancy.occupied(bounds, players)
	for _, player in ipairs(players) do
		local char = player.Character
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
		if root and math.abs(root.Position.X - bounds.center.X) <= bounds.x
			and math.abs(root.Position.Z - bounds.center.Z) <= bounds.z then
			return true
		end
	end
	return false
end

return IslandOccupancy
