--[[
	DECK SEAL: глухая подложка под досками пола.

	Столкновения у raft_floor собраны из отдельных кусков, и между ними есть сквозная
	щель шириной 0.05–0.1 студа: посередине доски и на стыке клеток. Игрок, вставший
	точно над ней, проваливался сквозь плот в воду (в Roblox: примерно 1 раз из 6).
	Под каждую доску кладём невидимую плиту чуть ниже настила: ходят по-прежнему по
	доскам, а щель закрыта.
]]
local GAP = 0.12     -- плита ниже настила: лучи сверху должны попадать в доску
local THICK = 0.6
local OVERLAP = 0.2  -- заходит под соседнюю клетку, иначе стык остался бы открыт

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Include
ray.RespectCanCollide = true

-- высота настила над центром доски: медиана лучей, чтобы не попасть в канат или в щель
local function topOf(floor)
	ray.FilterDescendantsInstances = { floor }
	local up, hits = floor.CFrame.UpVector, {}
	for x = -3, 3, 2 do
		for z = -3, 3, 2 do
			local from = floor.CFrame:PointToWorldSpace(Vector3.new(x, floor.Size.Y / 2 + 1, z))
			local hit = workspace:Raycast(from, -up * (floor.Size.Y + 2), ray)
			if hit then table.insert(hits, floor.CFrame:PointToObjectSpace(hit.Position).Y) end
		end
	end
	table.sort(hits)
	return hits[math.ceil(#hits / 2)]
end

local function seal(floor)
	if floor:FindFirstChild("DeckSeal") or math.abs(floor.CFrame.UpVector.Y) < 0.9 then return end
	local top = topOf(floor)
	if not top then return end
	local p = Instance.new("Part")
	p.Name = "DeckSeal"
	p.Size = Vector3.new(floor.Size.X + OVERLAP, THICK, floor.Size.Z + OVERLAP)
	p.CFrame = floor.CFrame * CFrame.new(0, top - GAP - THICK / 2, 0)
	p.Transparency = 1
	p.CastShadow = false
	p.Massless = true
	p.CanTouch = false
	p.EnableFluidForces = false
	p.CanCollide = floor.CanCollide
	p.CollisionGroup = floor.CollisionGroup
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1, w.Parent = floor, p, p
	p.Parent = floor
	for _, name in { "CanCollide", "CollisionGroup" } do
		floor:GetPropertyChangedSignal(name):Connect(function() p[name] = floor[name] end)
	end
end

local function tile(child)
	if child.Name ~= "Raft_part" then return end
	task.defer(function()
		if not child:IsDescendantOf(workspace) then return end
		local floor = child:IsA("BasePart") and child or child:FindFirstChild("raft_floor", true)
		if floor and floor:IsA("BasePart") then seal(floor) end
	end)
end

local function raft(model)
	if model.Name ~= "Raft" or not model:IsA("Model") then return end
	model.ChildAdded:Connect(tile)
	for _, child in model:GetChildren() do tile(child) end
end
workspace.ChildAdded:Connect(raft)
for _, child in workspace:GetChildren() do raft(child) end
print("[DeckSeal] подложка пола готова")
