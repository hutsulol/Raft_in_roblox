-- Shared world current, aligned to the original route of this voyage.
local current = {}
function current.at(_position)
	return (workspace:GetAttribute("OceanFlow") or -Vector3.zAxis) * 2.45
end
return current
