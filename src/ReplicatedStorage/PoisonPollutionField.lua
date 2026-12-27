-- Заражение океана. Цвет даёт PoisonWaterTint (Terrain.WaterColor по близости к острову,
-- так волны остаются видны); плёнка-тайлы ниже отключены (FILM_DISABLED), редкие бочки/доски — PoisonOceanSpots.
local G = require(script.Parent.PoisonStationVFX.Geometry)
local Layout = require(script.Parent.PoisonOceanLayout)
local Clock = require(script.Parent.PoisonPollutionClock)
-- океан остаётся синим: плёнка бледная и пятнистая, а заражение видно по
-- отдельным дрейфующим следам (PoisonOceanSpots)
local Spots = require(script.Parent.PoisonOceanSpots)
local Tint = require(script.Parent.PoisonWaterTint)
local FILM_DISABLED = true
local Field = {}
Field.__index = Field
local UP = Vector3.yAxis
local WATER_FILM = "rbxassetid://85765200914932"
Field.Texture = WATER_FILM
local function number(model, name, default, low, high)
	local n = model:GetAttribute(name)
	return type(n) == "number" and n == n and math.clamp(n, low, high) or default
end
local function smooth(a)
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

function Field.radius(model, seconds)
	local speed = number(model, "PoisonPollutionSpeed", 0.95, 0.05, 10)
	local limit = number(model, "PoisonPollutionMaxRadius", 260, 30, Layout.MaxRadius)
	return math.min(limit, 18 + math.max(0, seconds - 0.6) * speed), smooth((seconds - 0.6) / 7)
end

function Field.opacity(distance, radius, strength, seed, t, maximum)
	-- Wide arrival band avoids visible tile-by-tile popping. Interior motion never moves the frontier.
	local arrived = smooth((radius - distance) / 28)
	local density = 0.90 + 0.05 * math.sin(seed * 17 + t * 0.24) + 0.05 * math.sin(seed * 37 - t * 0.17)
	-- пятнистость: примерно половина плиток почти гаснет, остальные медленно «дышат»,
	-- поэтому между зелёными разводами виден синий океан
	local patch = smooth((0.5 + 0.5 * math.sin(seed * 57.3 + t * 0.05) - 0.45) / 0.4)
	return arrived * strength * density * maximum * patch
end

function Field.new(model, refs)
	local folder = Instance.new("Folder")
	folder.Name = "PoisonOceanFilm"
	folder.Parent = workspace
	local anchor = Instance.new("Part")
	anchor.Name = "FilmAnchor";anchor.Size = Vector3.one
	anchor.Anchored = true;anchor.Transparency = 1
	anchor.CanCollide = false;anchor.CanTouch = false;anchor.CanQuery = false;anchor.CastShadow = false
	anchor.Parent = folder
	return setmetatable({ model = model, refs = refs, folder = folder, anchor = anchor, spots = Spots.new(folder),
		tiles = {}, allocated = 0, snapshot = Clock.read(model), rawClock = model:GetAttribute("PoisonPollutionClock") }, Field)
end

function Field:createTile(index)
	local data = Layout.Tiles[index]
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Name, b.Name = "TintStart", "TintEnd"
	a.Parent, b.Parent = self.anchor, self.anchor
	local beam = Instance.new("Beam")
	beam.Name = "WaterTint";beam.Attachment0 = a;beam.Attachment1 = b
	beam.FaceCamera = false;beam.Segments = 1
	beam.Texture = WATER_FILM;beam.TextureMode = Enum.TextureMode.Stretch;beam.TextureSpeed = 0
	beam.LightEmission = 0.05;beam.LightInfluence = 0.75
	beam.Color = ColorSequence.new(Color3.fromRGB(75, 174, 25), Color3.fromRGB(98, 184, 33))
	beam.Transparency = NumberSequence.new(1)
	beam.Enabled = false;beam.Parent = self.anchor
	beam:SetAttribute("VFXLayer", "OceanPollution")
	local tile = { data = data, a = a, b = b, beam = beam, fade = 0 }
	self.tiles[index] = tile;self.allocated += 1
	return tile
end

function Field:step(dt, now, camera)
	local model = self.model
	if not model:IsDescendantOf(workspace) then return false end
	for _, side in ipairs({"Left", "Right"}) do
		for _, part in ipairs(self.refs[side]) do if not part:IsDescendantOf(model) then return false end end
	end
	local frame, scale = G.frame(self.refs)
	if not frame then return false end
	local raw = model:GetAttribute("PoisonPollutionClock")
	if raw ~= self.rawClock then self.snapshot, self.rawClock = Clock.read(model), raw end
	local seconds = Clock.seconds(self.snapshot, now)
	local radius, strength = Field.radius(model, seconds)
	local visible = model:GetAttribute("PoisonPollutionEnabled") ~= false
		and (not camera or (camera.CFrame.Position - frame.Position).Magnitude < radius + 300)
	self.radius, self.strength = radius, strength
	-- заражение как часть воды: оттенок Terrain.WaterColor по близости к острову
	local enabled = model:GetAttribute("PoisonPollutionEnabled") ~= false
	Tint.set(model, frame.Position, radius, enabled and strength or 0)
	if not visible then
		for _, tile in pairs(self.tiles) do tile.beam.Enabled = false end
		self.spots:hide()
		return true
	end
	self.anchor.CFrame = frame
	local configuredY = model:GetAttribute("PoisonWaterY")
	local waterY = type(configuredY) == "number" and configuredY or workspace:GetAttribute("WaterY")
	if type(waterY) ~= "number" then
		for _, tile in pairs(self.tiles) do tile.beam.Enabled = false end
		return true
	end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	-- Terrain's visual wave phase is not exposed. Keep this transparent film in the crest
	-- envelope so waves remain visible beneath it, instead of claiming an exact phase match.
	local envelope = number(model, "PoisonWaveClearance", terrain and terrain.WaterWaveSize * 2 or 0, 0, 4)
	local y = waterY + 0.06 + envelope
	-- было 0.62: сплошная ярко-зелёная вода била в глаза
	local maxOpacity = number(model, "PoisonPollutionOpacity", 0.16, 0.02, 0.9)
	self.spots:step(dt, frame, scale, radius, strength, y, envelope * 1.25 + 0.5)
	-- плёнка поверх воды выключена: она перекрывала волны. Цвет даёт PoisonWaterTint.
	if FILM_DISABLED then
		for _, tile in pairs(self.tiles) do tile.beam.Enabled = false end
		return true
	end
	local created = 0
	for index, data in ipairs(Layout.Tiles) do
		local distance = data[3] * scale
		if distance > radius then break end
		local opacity = Field.opacity(distance, radius, strength, data[5], now, maxOpacity)
		local tile = self.tiles[index]
		if not tile and opacity > 0.004 and created < 16 then tile = self:createTile(index);created += 1 end
		if tile then
			tile.fade = math.min(1, tile.fade + math.max(0, dt) / 0.45)
			opacity *= smooth(tile.fade)
			local angle = data[5] * math.pi * 2 + math.sin(now * 0.08 + data[5] * 13) * 0.15
			local tangent = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local across = Vector3.new(-tangent.Z, 0, tangent.X)
			local center = frame:PointToWorldSpace(Vector3.new(data[1], 0, data[2]) * scale)
			center = Vector3.new(center.X, y + data[5] * 0.035, center.Z)
			local half = data[4] * scale * 0.5
			tile.a.CFrame = frame:ToObjectSpace(CFrame.fromMatrix(center - tangent * half, tangent, across))
			tile.b.CFrame = frame:ToObjectSpace(CFrame.fromMatrix(center + tangent * half, tangent, across))
			tile.beam.Width0, tile.beam.Width1 = half * 2, half * 2
			tile.beam.Transparency = NumberSequence.new(1 - opacity)
			tile.beam.Enabled = opacity > 0.002
		end
	end
	-- Handles an explicit server reset or a reduced configured radius without stale outer tiles.
	for _, tile in pairs(self.tiles) do if tile.data[3] * scale > radius then tile.beam.Enabled = false end end
	return true
end

function Field:Destroy()
	Tint.clear(self.model)
	self.folder:Destroy();table.clear(self.tiles)
end

return Field
