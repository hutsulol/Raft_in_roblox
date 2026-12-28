-- The collision triangles are also a complete, coloured fallback on low-memory devices.
-- The continuous Tideglass surface is local. Buildings and actors stay server-owned.
local assets = game:GetService("AssetService")
local encoding = game:GetService("EncodingService")
local rs = game:GetService("ReplicatedStorage")
local atlases = {
    StartIsle_SCENE = "CoveAtlas",
    BastionIsle_SCENE = "BastionAtlas",
    LightkeepIsle_SCENE = "LightkeepAtlas",
    SmugglerIsle_SCENE = "SmugglerAtlas",
    SistersIsle_SCENE = "SistersAtlas",
    BreachIsle_SCENE = "BreachAtlas",
    HighwaterIsle_SCENE = "HighwaterAtlas",
    FangsIsle_SCENE = "FangsAtlas",
    NeckIsle_SCENE = "NeckAtlas",
    JawsIsle_SCENE = "JawsAtlas",
    MangoBowlIsle_SCENE = "MangoBowlAtlas",
    EbbIsle_SCENE = "EbbAtlas",
    SailIsle_SCENE = "SailAtlas",
    PincerIsle_SCENE = "PincerAtlas",
    NeedleIsle_SCENE = "NeedleAtlas",
    RibbonIsle_SCENE = "RibbonAtlas",
    CrownIsle_SCENE = "CrownAtlas",
}

-- Foliage and tools can exhaust the editable budget before the first
-- island reaches the camera. Keep one re-usable terrain slot for this sea.
if require(rs:WaitForChild("BuildInfo")).isLobby() then return end
local spareMesh, spareImage
local function newImage()
	return assets:CreateEditableImage({Size = Vector2.new(1024, 1024)})
end
pcall(function()
	spareMesh = assets:CreateEditableMesh()
	if spareMesh then spareImage = newImage() end
end)

local function material(atlas, bands, image)
	local chunks = table.create(bands)
	for i = 1, bands do
		chunks[i] = require(atlas:WaitForChild(("Band%02d"):format(i), 15))
	end
	local packed = encoding:Base64Decode(buffer.fromstring(table.concat(chunks)))
	local rgba = encoding:DecompressBuffer(packed, Enum.CompressionAlgorithm.Zstd)
	assert(buffer.len(rgba) == 1024 * 1024 * 4)
	assert(image, "image budget")
	image:WritePixelsBuffer(Vector2.zero, image.Size, rgba)
	return image
end

local function surface(mesh, geo, painted)
	local positions, normals, coords, colors = {}, {}, {}, {}
	local center = Vector3.new(table.unpack(geo.center))
	for i, v in ipairs(geo.vertices) do
		positions[i] = mesh:AddVertex(Vector3.new(v[1], v[2], v[3]) - center)
		normals[i] = mesh:AddNormal(Vector3.new(v[4], v[5], v[6]).Unit)
		if painted then
			coords[i] = mesh:AddUV(Vector2.new(v[10], v[11]))
		else
			colors[i] = mesh:AddColor(Color3.fromRGB(v[7], v[8], v[9]), 1)
		end
	end
	for _, tri in ipairs(geo.faces) do
		local a, b, c = table.unpack(tri)
		local id = mesh:AddTriangle(positions[a], positions[b], positions[c])
		mesh:SetFaceNormals(id, {normals[a], normals[b], normals[c]})
		if painted then
			mesh:SetFaceUVs(id, {coords[a], coords[b], coords[c]})
		else
			mesh:SetFaceColors(id, {colors[a], colors[b], colors[c]})
		end
	end
	local part = assets:CreateMeshPartAsync(Content.fromObject(mesh), {CollisionFidelity = Enum.CollisionFidelity.Box})
	part.Name = "CoveTideglass"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.new(1, 1, 1)
	return part, CFrame.new(center)
end

-- Recycle the nearest island's mesh and discard additional distant ones.
-- Failed allocations leave the native ground visible and retry with backoff.
local states = {}
local function mount(island, state)
	local mesh, image, part, offset
	local function dispose()
		if part then part:Destroy() end
		if mesh and not spareMesh then
			for _, face in mesh:GetFaces() do mesh:RemoveFace(face) end
			mesh:RemoveUnused()
			spareMesh = mesh
		elseif mesh then
			mesh:Destroy()
		end
		if image and not spareImage then spareImage = image
		elseif image then image:Destroy() end
	end
	local ok, err = pcall(function()
		local atlas = rs:WaitForChild(atlases[island.Name], 20)
		local geo = require(atlas:WaitForChild("Geometry", 20))
		mesh, spareMesh = assert(spareMesh or assets:CreateEditableMesh(), "mesh budget"), nil
		image, spareImage = spareImage, nil
		local loaded, err = pcall(function()
			image = image or newImage()
			material(atlas, geo.bands, image)
		end)
		if not loaded then warn("[CoveSurface] Vertex colours:", err) end
		part, offset = surface(mesh, geo, loaded)
		if loaded then part.TextureContent = Content.fromObject(image) end
	end)
	if not ok or states[island] ~= state or not state.datum:IsDescendantOf(workspace) then
		dispose()
		if not ok and state.delay == 0 then warn("[CoveSurface] Using native ground:", err) end
		state.delay = math.min(60, math.max(6, state.delay*3))
		state.nextTry = time()+state.delay
		return
	end
	part.CFrame = state.datum.CFrame * offset
	part.Parent = state.datum.Parent
	local function toggle(face, hidden)
		if face:IsA("WedgePart") and face.Name:sub(1,8) == "CoveFace" then
			face.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
	local onAdded = island.DescendantAdded:Connect(function(face) toggle(face,true) end)
	for _, face in island:GetDescendants() do toggle(face,true) end
	state.release = function()
		onAdded:Disconnect()
		if island.Parent == workspace then
			for _, face in island:GetDescendants() do toggle(face,false) end
		end
		dispose()
		state.release = nil
	end
	state.delay = 0
end

local function register(island)
	if not atlases[island.Name] or not island:IsA("Model") then return end
	local surfaces = island:WaitForChild("Surfaces",30)
	local datum = surfaces and surfaces:WaitForChild("Datum",10)
	if not datum or island.Parent ~= workspace or states[island] then return end
	local state = {datum=datum, delay=0, nextTry=0}
	states[island] = state
	island.AncestryChanged:Once(function()
		states[island] = nil
		if state.release then state.release() end
	end)
end
workspace.ChildAdded:Connect(register)
for _, island in workspace:GetChildren() do
	if atlases[island.Name] then task.spawn(register, island) end
end

-- Give the reserved slot to the closest bay. A 40 stud margin avoids
-- repeatedly rebuilding both meshes at the midpoint between two islands.
local current
while task.wait(.5) do
	local camera = workspace.CurrentCamera
	if not camera then continue end
	local nearest, best = nil, math.huge
	for island, state in states do
		local dist = (state.datum.Position-camera.CFrame.Position).Magnitude
		state.distance = dist
		local score = dist - (if current == island then 40 else 0)
		if score < best then nearest, best = island, score end
	end
	local first = nearest and states[nearest]
	if not first then current = nil continue end
	if nearest ~= current then
		current = nearest
		first.nextTry = 0
	end
	for island, state in states do
		local swap = state ~= first and not first.release and first.distance < 700 and not spareMesh
		if state.release and (state.distance > 850 or swap) then state.release() end
	end
	for island, state in states do
		if state ~= first and (not first.release or state.distance > 340) then continue end
		if state.distance < 700 and not state.release and not state.busy and time() >= state.nextTry then
			state.busy = true
			task.spawn(function()
				mount(island, state)
				state.busy = false
			end)
		end
	end
end
