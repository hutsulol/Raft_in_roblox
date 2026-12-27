-- Общий луч для взаимодействий. Первая же деталь закрывает всё за ней.
local Aim = {}

-- GetMouseLocation и TouchTapInWorld дают координаты от края экрана.
-- Mouse.X/Y уже учитывают отступ GUI: с ViewportPointToRay луч уходил выше.
function Aim.point(camera, input, pad)
	if pad then return camera.ViewportSize / 2 end
	return input:GetMouseLocation()
end

function Aim.firstHit(world, camera, point, character)
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	if character then params.FilterDescendantsInstances = { character } end
	local hit = world:Raycast(ray.Origin, ray.Direction * 250, params)
	return hit and hit.Instance
end

function Aim.hitsTarget(hit, target, world)
	while hit and hit ~= world do
		if hit:GetAttribute("PlacementGhost") then return false end
		if hit == target then return true end
		hit = hit.Parent
	end
	return false
end

return Aim
