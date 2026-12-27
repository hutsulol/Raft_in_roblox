-- One shape for the carried item, placement preview and save restoration.
local check = require(script.Parent:WaitForChild("PlaceCheck"))
local Bricks = {dryTime = 10, reach = 14}
local V, C = Vector3.new, CFrame.new
local size = V(2.48, .82, 1.28)
local wet, dry = Color3.fromHex("8B402B"), Color3.fromHex("E8A666")

function Bricks.isBrick(kind)
	return kind == "Wet_Brick" or kind == "Dry_Brick"
end

function Bricks.finish(_, progress)
	return wet:Lerp(dry, progress)
end

function Bricks.model(ready)
	local m = Instance.new("Model")
	m.Name = if ready then "Dry_Brick" else "Wet_Brick"
	local core=Instance.new("Part")
	core.Name="Core"
	core.Size=size
	core.Material=if ready then Enum.Material.Sandstone else Enum.Material.SmoothPlastic
	core.Color=Bricks.finish(core, if ready then 1 else 0)
	core.CanCollide,core.CanTouch,core.Massless,core.Anchored=false,false,true,true
	core.TopSurface,core.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
	core.Parent=m
	m.PrimaryPart=core
	m:SetAttribute("IsDry",ready)
	m:AddTag("CraftBrick")
	return m
end

-- Only accept a real floor. Reproject onto the live deck, including its pitch
-- and roll. The client supplies a point and a quarter turn, never a world pose.
function Bricks.pose(raft, point, turn, root)
	local deck = raft:FindFirstChild("OceanDeck")
	if not deck or not root or not ((point-root.Position).Magnitude <= Bricks.reach) then return end
	local normal = deck.CFrame.UpVector
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {raft}
	params.IgnoreWater = true
	-- A brick bridges the narrow seams between deck boards. Only accept
	-- support near its centre, and keep the original cursor X/Z.
	local top = point + normal*.48
	local hit = workspace:Blockcast(C(top)*deck.CFrame.Rotation, V(.46,.06,.46), -normal*.96, params)
	if not hit or not check.isFloorPart(hit.Instance, raft) or hit.Normal:Dot(normal) < .75 then return end
	local tile = hit.Instance
	while tile.Parent ~= raft do tile = tile.Parent end
	if tile.Name == "Net_Part" then return end
	return C(point + normal*((hit.Position-point):Dot(normal)+size.Y/2)) * deck.CFrame.Rotation * CFrame.Angles(0,turn*math.pi/2,0)
end

return Bricks