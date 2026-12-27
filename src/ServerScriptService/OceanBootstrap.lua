-- Run once before movement, welds and the save system capture their references.
-- An authored raft is part of the place, outside the Rojo-managed tree.
local storage = game:GetService("ServerStorage")
-- These complete authoring packs include thousands of animation poses.
-- Only CrabIsland consumes the templates, and it prefers ServerStorage.
-- Do this before the first yield so clients receive just the spawned clones.
local shared = game:GetService("ReplicatedStorage")
for _, name in ipairs({"CrabIsland_Transfer", "SandyShoal_Transfer", "R15 Roblox Animations"}) do
	local pack = shared:FindFirstChild(name)
	if pack and pack:IsA("Folder") and not storage:FindFirstChild(name) then
		pack.Parent = storage
	end
	-- CrabClient reads the Clip_* modules through CrabAnimator. Do not copy
	-- the editor's KeyframeSequences (7,257 instances) into every live crab.
	local serverPack = storage:FindFirstChild(name)
	local units = serverPack and serverPack:FindFirstChild("Units")
	if units then
		for _, rig in units:GetChildren() do
			local anim = rig:FindFirstChild("CrabAnimationPack")
			local preview = anim and anim:FindFirstChild("CrabClips")
			if preview and preview:IsA("Folder") and anim:FindFirstChild("CrabClipsData") and anim:FindFirstChild("CrabAnimator") then
				local archive = serverPack:FindFirstChild("EditorClips") or Instance.new("Folder")
				archive.Name = "EditorClips"
				archive.Parent = serverPack
				preview.Name = rig.Name
				preview.Parent = archive
			end
		end
	end
end

-- Older authored places may still have the sleeping NPC next to the starter raft.
local mechanic = workspace:FindFirstChild("Engeneer")
if mechanic then mechanic.Parent = storage.MechanicArchive end
-- Studio cannot persist the client EditableMeshes. Retire its static water
-- and press as a single unit before the live deck or any physics start.
local preview = workspace:FindFirstChild("OceanEditorPreview")
if preview and preview:GetAttribute("EditOnly") and game:GetService("RunService"):IsRunning() then
	preview:Destroy()
end
local raft = workspace:FindFirstChild("Raft")
if raft and raft:GetAttribute("OceanDeckVersion") == 1 then return raft end
local template = storage:WaitForChild("OceanRaft"):Clone()
assert(template.PrimaryPart and #template:GetChildren() == 9, "Incomplete OceanRaft")
local oldFloors = {}
local root
if raft then
	assert(raft:IsA("Model") and raft.PrimaryPart, "Raft requires a PrimaryPart")
	root = raft.PrimaryPart
	for _, child in raft:GetChildren() do
		if child.Name == "Raft_part" then table.insert(oldFloors, child) end
	end
	-- Do not remove anything until a complete restorable copy exists.
	if not storage:FindFirstChild("RaftBackup") then
		local omitted = {}
		local function include(inst)
			if not inst.Archivable then
				table.insert(omitted, inst)
				inst.Archivable = true
			end
		end
		include(raft)
		for _, d in raft:GetDescendants() do include(d) end
		local backup = raft:Clone()
		for _, inst in omitted do inst.Archivable = false end
		assert(backup and backup.PrimaryPart and #backup:GetDescendants() == #raft:GetDescendants())
		backup.Name = "RaftBackup"
		backup.Parent = storage
	end
	-- Older maps ship the two starter buildings on the stern. Keep the
	-- separate tutorial backpack and any player-built objects intact.
	for _, name in { "Raft_repair_station", "OilBarrel_SCENE" } do
		local building = raft:FindFirstChild(name)
		if building then building:Destroy() end
	end
else
	raft = Instance.new("Model")
	raft.Name = "Raft"
	root = template.PrimaryPart
	workspace:SetAttribute("OceanEmptyMap", true)
end

-- Keep the same grid origin, yaw and attachment targets for saved structures.
-- Some campaign maps use a sideways log as the physics root. The tiles
-- and mill use the horizontal grid, never the pitch/roll of that log.
local _, yaw = root.CFrame:ToEulerAnglesYXZ()
local heading = CFrame.Angles(0,yaw,0)
local origin = CFrame.new(root.Position) * heading
if root:IsDescendantOf(template) then
	origin = CFrame.new(0, .5, 0)
else
	local closest = math.huge
	for _, tile in oldFloors do
		local floor = tile:IsA("Model") and (tile.PrimaryPart or tile:FindFirstChildWhichIsA("BasePart",true)) or tile
		if floor and floor:IsA("BasePart") then
			local dist = (floor.Position - root.Position).Magnitude
			if dist < closest then
				closest = dist
				origin = CFrame.new(floor.Position) * heading
			end
		end
	end
end
-- Use the builder's test here too. A legacy log raft has Raft_part children
-- but cannot supply the planked floor used by OceanRaft.
local AssetFind = require(shared:WaitForChild("AssetFind"))
if not AssetFind.find("Raft_part") then
	local tile = template.PrimaryPart.Parent:Clone()
	tile:PivotTo(CFrame.identity)
	tile:SetAttribute("GridSize",10)
	tile.Parent = shared
end
template:PivotTo(origin * template.PrimaryPart.PivotOffset)
local function secure(part)
	part.EnableFluidForces = false
	if part == root then return end
	local link = Instance.new("WeldConstraint")
	link.Name = "DeckJoint"
	link.Part0, link.Part1 = root, part
	link.Parent = part
	part.Anchored = false
end

for _, tile in oldFloors do
	if root == tile or root:IsDescendantOf(tile) then
		root.Parent = raft
		root.Name = "RaftRoot"
		root.Transparency = 1
		root.CanCollide, root.CanTouch, root.CanQuery = false, false, false
	end
	if tile ~= root then tile:Destroy() end
end
for _, tile in template:GetChildren() do
	tile.Parent = raft
	for _, part in tile:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = true
			part.CanQuery = true
			secure(part)
		end
	end
end
template:Destroy()
raft.PrimaryPart = root
local deck = Instance.new("Part")
deck.Name = "OceanDeck"
deck.Size = Vector3.new(29.8, 1.8, 29.8)
deck.CFrame = origin * CFrame.new(0, .19, 0)
deck.Transparency, deck.Massless = 1, true
deck.CanCollide, deck.CanTouch, deck.CanQuery = false, false, false
secure(deck)
deck.Parent = raft
-- Map journeys and oil income use the shared OilStored balance. A Folder
-- keeps that balance without a building, collisions or a saved grid cell.
if not raft:FindFirstChild("OilTank") then
	local tank = Instance.new("Folder")
	tank.Name = "OilTank"
	tank.Parent = raft
end
-- The root itself may not be streamed to the joining player yet.
workspace:SetAttribute("RaftEntryPosition", root.Position)
raft:SetAttribute("OceanDeckVersion", 1)
raft.Parent = workspace
return raft
