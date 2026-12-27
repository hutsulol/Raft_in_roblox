-- Client-only poison: Beams + ParticleEmitters. The only Part is an invisible anchor.
-- The imported station and pipe meshes contain no liquid geometry.
local G = require(script.Geometry)
local WaterImpact = require(script.WaterImpact)
local Assets = require(script.Assets)
local VFX = {}
VFX.__index = VFX
VFX.Geometry = G

local GREEN = Color3.fromRGB(69, 207, 22)
local LIME = Color3.fromRGB(127, 239, 48)
local FOAM = Color3.fromRGB(176, 255, 113)
local DROP_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local UP = Vector3.yAxis

-- Cross sections are measured in the source model's units. All four layers
-- remain inside its 0.048-radius bore, including the curved sections.
local PIPE_LAYERS = {
	{ width = 0.090, lift = 0, opacity = 0.82, color = GREEN, tile = 0.25, speed = 1, solid = true },
	{ width = 0.086, lift = 0.002, opacity = 0.90, color = LIME, tile = 0.25, speed = 1 },
	{ width = 0.060, lift = 0.009, opacity = 0.62, color = LIME, tile = 0.18, speed = 1.17 },
	{ width = 0.032, lift = 0.020, opacity = 0.56, color = FOAM, tile = 0.22, speed = 1.30 },
}

local function make(class, properties, parent)
	local instance = Instance.new(class)
	for key, value in pairs(properties) do instance[key] = value end
	instance.Parent = parent
	return instance
end

local function numeric(model, key, default, minimum, maximum)
	local value = model:GetAttribute(key)
	if type(value) ~= "number" or value ~= value then return default end
	return math.clamp(value, minimum, maximum)
end

function VFX:attachment(name)
	return make("Attachment", { Name = name }, self.anchor)
end

function VFX:beam(name, a, b, width, color, opacity)
	local beam = make("Beam", {
		Name = name, Attachment0 = a, Attachment1 = b, Width0 = width * self.scale,
		Width1 = width * self.scale, FaceCamera = true, Segments = 1,
		Color = ColorSequence.new(color), Transparency = NumberSequence.new(1),
		LightEmission = 0.16, LightInfluence = 0.25, Enabled = false,
	}, self.anchor)
	local entry = { beam = beam, opacity = opacity, kind = "flow" }
	table.insert(self.beams, entry)
	return entry
end

function VFX:line(name, width, color, opacity)
	local a, b = self:attachment(name .. "_A"), self:attachment(name .. "_B")
	local entry = self:beam(name, a, b, width, color, opacity)
	entry.a, entry.b = a, b
	return entry
end

function VFX:ring(name, count, width, color, opacity)
	local ring = { points = {}, beams = {} }
	for i = 1, count do ring.points[i] = self:attachment(name .. i) end
	for i = 1, count do
		ring.beams[i] = self:beam(name, ring.points[i], ring.points[i % count + 1], width, color, opacity)
	end
	return ring
end

function VFX:setRing(ring, center, x, y, radius, opacity)
	for i, a in ipairs(ring.points) do
		local angle = 2 * math.pi * (i - 1) / #ring.points
		a.Position = (center + (x * math.cos(angle) + y * math.sin(angle)) * radius) * self.scale
		ring.beams[i].opacity = opacity
	end
end

function VFX:emitter(name, parent, size)
	local emitter = make("ParticleEmitter", {
		Name = name, Texture = DROP_TEXTURE, Enabled = false, Rate = 0,
		Color = ColorSequence.new(LIME, FOAM), LightEmission = 0.12, LightInfluence = 0.25,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * self.scale),
			NumberSequenceKeypoint.new(0.75, size * self.scale * 0.7), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.25, 0.6), Speed = NumberRange.new(0),
		SpreadAngle = Vector2.new(8, 8), EmissionDirection = Enum.NormalId.Front,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-0.3), LockedToPart = false, Drag = 0,
	}, parent)
	table.insert(self.emitters, emitter)
	return emitter
end

function VFX:configureGlass(part)
	if not part then return end
	local saved = { part = part, properties = {}, appearances = {} }
	for _, key in ipairs({ "Material", "MaterialVariant", "Color", "Transparency", "Reflectance", "CastShadow" }) do
		saved.properties[key] = part[key]
	end
	if part:IsA("MeshPart") then
		saved.properties.TextureID = part.TextureID
		saved.properties.DoubleSided = part.DoubleSided
		part.TextureID = ""
		part.DoubleSided = true
	end
	-- Keep the original instances for an exact restore when the client effect is removed.
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceAppearance") or child:IsA("Texture") or child:IsA("Decal") then
			table.insert(saved.appearances, child)
			child.Parent = self.appearanceStore
		end
	end
	part.Material, part.MaterialVariant = Enum.Material.SmoothPlastic, ""
	part.Color, part.Transparency = Color3.fromRGB(230, 244, 242), 0.82
	part.Reflectance, part.CastShadow = 0.03, false
	table.insert(self.glass, saved)
end

function VFX.new(model, refs)
	local frame, scale = G.frame(refs)
	assert(frame, "Invalid station frame")
	local self = setmetatable({ model = model, refs = refs, scale = scale, frame = frame,
		beams = {}, emitters = {}, glass = {}, branches = {}, alpha = 0, shown = false,
		flowDistance = 0, flowClock = 0,
		level = numeric(model, "PoisonTankLevel", 0.80, 0, 0.93), contentsAlpha = 1, surfaceClock = 1, destroyed = false }, VFX)
	self.folder = make("Folder", { Name = "PoisonVFX_Client" }, model)
	self.appearanceStore = make("Folder", { Name = "OriginalGlassAppearances" }, self.folder)
	self.anchor = make("Part", { Name = "VFXAnchor", Size = Vector3.new(0.05, 0.05, 0.05),
		CFrame = frame, Transparency = 1, Anchored = true, CanCollide = false, CanTouch = false,
		CanQuery = false, CastShadow = false }, self.folder)
	self:configureGlass(refs.Tank)
	for _, side in ipairs({ "Left", "Right" }) do
		self:configureGlass(G.findPart(model, side .. "_GlassShell_CONTINUOUS"))
		local path = G.branch(side)
		local branch = { path = path, ribbons = {}, pulses = {}, bubbles = {}, outlet = {} }
		for layer, profile in ipairs(PIPE_LAYERS) do
			local attachments = {}
			for i, cut in ipairs(G.Cuts) do
				local sign = side == "Left" and -1 or 1
				local point = G.Inlets[side] + Vector3.new(sign * cut.X, profile.lift, cut.Z)
				local axis = G.CutAxes[i]
				axis = Vector3.new(axis.X * sign, 0, axis.Z)
				local a = self:attachment(side .. "_Flow_" .. layer .. "_" .. i)
				a.CFrame = CFrame.fromMatrix(point * scale, axis, UP, axis:Cross(UP))
				attachments[i] = a
			end
			for i = 1, #attachments - 1 do
				local entry = self:beam(side .. "_PipeLiquid_" .. layer, attachments[i], attachments[i + 1], profile.width, profile.color, profile.opacity)
				entry.distance = path.lengths[G.CutRings[i]]
				entry.textureSpan = path.lengths[G.CutRings[i + 1]] - entry.distance
				entry.profile = profile
				entry.beam.CurveSize0, entry.beam.CurveSize1 = G.CurveHandles[i] * scale, G.CurveHandles[i] * scale
				entry.beam.Segments = G.CurveHandles[i] > 0 and 20 or 2
				entry.beam.Texture, entry.beam.TextureMode = profile.solid and "" or Assets.Jet, Enum.TextureMode.Wrap
				entry.beam.TextureLength, entry.beam.TextureSpeed = profile.tile * scale, 0
				entry.beam.LightInfluence = 0.15
				entry.beam:SetAttribute("VFXLayer", "PipeInterior")
				table.insert(branch.ribbons, entry)
			end
		end
		for i = 1, 12 do
			local entry = self:line(side .. "_MovingFoam", 0.006, FOAM, 0.55)
			entry.beam.Texture, entry.beam.TextureMode = Assets.Jet, Enum.TextureMode.Stretch
			entry.beam.TextureLength, entry.beam.TextureSpeed = 1, 0
			entry.beam:SetAttribute("VFXLayer", "PipeInterior")
			branch.pulses[i] = entry
		end
		for i = 1, 3 do
			local ring = self:ring(side .. "_PipeBubble", 8, 0.001, FOAM, 0.65)
			for _, entry in ipairs(ring.beams) do entry.beam:SetAttribute("VFXLayer", "PipeInterior") end
			branch.bubbles[i] = ring
		end
		local outlet = branch.outlet
		outlet.position = path.points[#path.points] - UP * 0.013
		outlet.ribbons = {}
		for i = 1, 5 do
			local entry = self:line(side .. "_SpillingSheet_" .. i, 0.034, i % 2 == 0 and LIME or GREEN, 0.8)
			entry.beam.Segments = 28
			entry.beam.Texture = Assets.Jet
			entry.beam.TextureMode = Enum.TextureMode.Wrap
			entry.beam.TextureLength, entry.beam.TextureSpeed = 0.50 * scale, 2.4 + i * 0.26
			entry.beam:SetAttribute("VFXLayer", "PressureJet")
			entry.broken = true
			outlet.ribbons[i] = entry
		end
		outlet.mouth = self:attachment(side .. "_Droplets")
		outlet.drops = self:emitter(side .. "_FreeDroplets", outlet.mouth, 0.026)
		outlet.drops.SpreadAngle = Vector2.new(20, 20)
		outlet.drops:SetAttribute("VFXLayer", "JetDroplets")
		outlet.spray = self:emitter(side .. "_PressureSpray", outlet.mouth, 0.013)
		outlet.spray.SpreadAngle = Vector2.new(32, 32)
		outlet.spray:SetAttribute("VFXLayer", "JetMist")
		outlet.impactFx = WaterImpact.new(self, side)
		self.branches[side] = branch
	end
	-- Liquid is visible only in the glass. Do not draw guessed routes through the
	-- opaque barrel, pump or upper elbow: camera-facing ribbons can protrude outside them.
	-- A filled reservoir, not a vertical jet: overlapping untextured chords form
	-- the liquid body, with a separate horizontal surface and local boiling drops.
	self.tank = {}
	for i = 1, 5 do
		local entry = self:line("Tank_LiquidBody_" .. i, 0.09, GREEN, 0.40)
		entry.kind = "tank"
		entry.beam.Texture = ""
		entry.beam.LightInfluence = 0.15
		entry.beam:SetAttribute("VFXLayer", "TankInterior")
		self.tank[i] = entry
	end
	self.tankSurface = {}
	for i = 1, 40 do
		local entry = self:line("Tank_SurfaceChord_" .. i, 0.003, LIME, 1)
		entry.kind = "tank"
		entry.beam.FaceCamera = false
		entry.beam:SetAttribute("VFXLayer", "TankInterior")
		self.tankSurface[i] = entry
	end
	self.meniscus = self:ring("Tank_MovingSurface", 24, 0.0009, LIME, 0.30)
	for _, entry in ipairs(self.meniscus.beams) do entry.kind = "tank"; entry.beam:SetAttribute("VFXLayer", "TankInterior") end
	self.tankRipples = {}
	for i = 1, 9 do
		self.tankRipples[i] = self:ring("Tank_SurfaceRipple", 12, 0.0020, FOAM, 0.75)
		for _, entry in ipairs(self.tankRipples[i].beams) do entry.beam:SetAttribute("VFXLayer", "TankInterior") end
	end
	self.tankSplashes = {}
	for i = 1, 6 do
		local a = self:attachment("Tank_BoilingSource_" .. i)
		local drops = self:emitter("Tank_BoilingDroplets_" .. i, a, i % 2 == 0 and 0.008 or 0.012)
		drops.EmissionDirection = Enum.NormalId.Top
		drops.SpreadAngle = Vector2.new(14, 14)
		drops.Orientation = Enum.ParticleOrientation.FacingCamera
		drops.Squash = NumberSequence.new(0)
		drops.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(0.7, 0.18), NumberSequenceKeypoint.new(1, 1) })
		drops.LockedToPart = true
		drops:SetAttribute("VFXLayer", "TankBoiling")
		self.tankSplashes[i] = { attachment = a, emitter = drops }
	end
	self.boilArcs = {}
	for i = 1, 10 do
		local entry = self:line("Tank_BoilArc_" .. i, 0.0025, FOAM, 0)
		entry.beam.Segments = 8
		entry.beam:SetAttribute("VFXLayer", "TankBoiling")
		self.boilArcs[i] = entry
	end
	self.bubbles = {}
	for i = 1, 30 do
		self.bubbles[i] = self:ring("Tank_Bubble", 8, 0.0016, FOAM, 0.95)
		for _, entry in ipairs(self.bubbles[i].beams) do entry.beam:SetAttribute("VFXLayer", "TankInterior") end
	end
	self.raycast = RaycastParams.new()
	self.raycast.FilterType = Enum.RaycastFilterType.Exclude
	self.raycast.FilterDescendantsInstances = { model }
	self.raycast.IgnoreWater = false
	return self
end

function VFX:setShown(shown)
	if self.shown == shown then return end
	self.shown = shown
	for _, entry in ipairs(self.beams) do entry.beam.Enabled = shown end
	if not shown then
		for _, emitter in ipairs(self.emitters) do emitter.Enabled = false; emitter:Clear() end
	end
end

local function tangentFrame(position, direction)
	local x = direction.Unit
	local z = x:Cross(UP)
	if z.Magnitude < 0.01 then z = x:Cross(Vector3.xAxis) end
	z = z.Unit
	return CFrame.fromMatrix(position, x, z:Cross(x).Unit, z)
end

function VFX:surface(outlet)
	local mouth = self.frame:PointToWorldSpace(outlet.position * self.scale)
	local forward = self.frame.ZVector
	local explicit = self.model:GetAttribute("PoisonWaterY")
	local ocean = workspace:GetAttribute("WaterY")
	local level = type(explicit) == "number" and explicit or type(ocean) == "number" and ocean or mouth.Y - 0.55 * self.scale
	local pressure = numeric(self.model, "PoisonPressure", 1.25, 0.4, 2)
	local verticalSpeed = (forward.Y * 0.62 * pressure - 0.02) * self.scale
	local flight = G.fallTime(math.max(0, mouth.Y - level), verticalSpeed, 2.8 * self.scale)
	local guessed = mouth + forward * 0.62 * pressure * flight * self.scale
	local hit = workspace:Raycast(guessed + UP * 0.08 * self.scale, -UP * math.max(20, self.scale * 3), self.raycast)
	if type(explicit) == "number" then
		outlet.surfaceY, outlet.hit = explicit, explicit < mouth.Y
	elseif hit and hit.Material == Enum.Material.Water and hit.Position.Y < mouth.Y then
		outlet.surfaceY, outlet.hit = hit.Position.Y, true
	elseif type(ocean) == "number" and ocean < mouth.Y then
		outlet.surfaceY, outlet.hit = ocean, true
	else
		-- No invented splash surface in an empty import scene.
		outlet.surfaceY, outlet.hit = mouth.Y - 0.65 * self.scale, false
	end
end

function VFX:updateOutlet(outlet, dt, t, amount, refreshSurface)
	local s, frame = self.scale, self.frame
	if refreshSurface then self:surface(outlet) end
	local mouth = frame:PointToWorldSpace(outlet.position * s)
	local forward, right = frame.ZVector, frame.RightVector
	local gravity = 2.8 * s
	local height = math.max(0.005 * s, mouth.Y - outlet.surfaceY)
	local pressure = numeric(self.model, "PoisonPressure", 1.25, 0.4, 2)
	local velocity = forward * 0.62 * pressure * s - UP * 0.02 * s
	local flight = math.min(1.8, G.fallTime(height, velocity.Y, gravity))
	local impact = mouth + velocity * flight - UP * (0.5 * gravity * flight * flight)
	local reached = outlet.hit and math.abs(impact.Y - outlet.surfaceY) < 0.015 * s
	for i, entry in ipairs(outlet.ribbons) do
		local wave = math.sin(t * (3.1 + i * 0.7) + i * 2.7)
		local start = mouth + right * ((i - 3) * 0.010 + wave * 0.0015) * s
		local v = velocity + forward * (0.025 * math.sin(t * 4.1 + i)) * s
			+ right * ((i - 3) * 0.065 + math.sin(t * 2.7 + i) * 0.032) * s
		-- Broad overlapping sheets carry the mass almost to the water, with irregular torn ends.
		local duration = flight * (0.91 + 0.012 * i + 0.018 * wave)
		local endpoint = start + v * duration - UP * 0.5 * gravity * duration * duration
		local startLocal = frame:PointToObjectSpace(start)
		local endLocal = frame:PointToObjectSpace(endpoint)
		local tangent0 = frame:VectorToObjectSpace(v * duration / 3)
		local tangent1 = frame:VectorToObjectSpace((v - UP * gravity * duration) * duration / 3)
		entry.a.CFrame = tangentFrame(startLocal, tangent0)
		entry.b.CFrame = tangentFrame(endLocal, tangent1)
		entry.beam.CurveSize0, entry.beam.CurveSize1 = tangent0.Magnitude, tangent1.Magnitude
		entry.beam.Width0 = (0.043 + wave * 0.002) * s
		entry.beam.Width1 = (0.17 + (wave + 1) * 0.022) * s
		entry.opacity = 0.91 + wave * 0.04
		if i == 3 then
			entry.beam.Width0, entry.beam.Width1 = 0.074 * s, (0.21 + wave * 0.015) * s
			entry.opacity = 0.96
		end
	end
	outlet.mouth.CFrame = frame:ToObjectSpace(CFrame.lookAt(mouth, mouth + forward))
	outlet.drops.Speed = NumberRange.new(0.54 * pressure * s, 0.72 * pressure * s)
	outlet.drops.Acceleration = -UP * gravity
	outlet.drops.Lifetime = NumberRange.new(math.max(0.02, flight * 0.88), math.max(0.03, flight * 1.02))
	outlet.drops.Rate, outlet.drops.Enabled = 85 * pressure * amount, amount > 0.025
	outlet.spray.Speed = NumberRange.new(0.46 * pressure * s, 0.79 * pressure * s)
	outlet.spray.Acceleration = -UP * gravity
	outlet.spray.Lifetime = NumberRange.new(math.max(0.03, flight * 0.8), math.max(0.04, flight))
	outlet.spray.Rate, outlet.spray.Enabled = 65 * pressure * amount, amount > 0.025
	outlet.impactPoint = impact
	-- Impact starts only after the liquid has had time to travel from the mouth.
	-- This also lets the last splash finish naturally after the valve is closed.
	outlet.flowClock = (outlet.flowClock or 0) + dt
	outlet.history = outlet.history or {}
	table.insert(outlet.history, { time = outlet.flowClock, amount = amount })
	local arrival = outlet.flowClock - flight
	while #outlet.history > 2 and outlet.history[2].time <= arrival do table.remove(outlet.history, 1) end
	local first, second = outlet.history[1], outlet.history[2]
	local delivered = 0
	if first.time <= arrival then
		delivered = first.amount
		if second then
			local a = math.clamp((arrival - first.time) / (second.time - first.time), 0, 1)
			delivered += (second.amount - first.amount) * a
		end
	end
	outlet.impactFx:step(dt, t, impact, reached, delivered, pressure)
end

function VFX:step(dt, t, camera)
	if self.destroyed then return false end
	if not self.model:IsDescendantOf(workspace) then return false end
	for _, side in ipairs({ "Left", "Right" }) do
		for _, part in ipairs(self.refs[side]) do if not part:IsDescendantOf(self.model) then return false end end
	end
	if not self.refs.Tank:IsDescendantOf(self.model) then return false end
	local frame, scale = G.frame(self.refs)
	if not frame or math.abs(scale / self.scale - 1) > 0.002 then return false end -- rebuild after ScaleTo
	self.frame, self.anchor.CFrame = frame, frame
	local far = camera and (camera.CFrame.Position - frame.Position).Magnitude > numeric(self.model, "PoisonVFXDistance", 240, 20, 1500)
	self:setShown(not far)
	if far then return true end
	local level = numeric(self.model, "PoisonTankLevel", 0.80, 0, 0.93)
	local hasContents = self.model:GetAttribute("PoisonHasSubstance") ~= false and level > 0.01
	local enabled = self.model:GetAttribute("PoisonFlowEnabled") ~= false and hasContents
	local target = enabled and 1 or 0
	self.alpha += (target - self.alpha) * (1 - math.exp(-dt * 3.5))
	self.contentsAlpha += ((hasContents and 1 or 0) - self.contentsAlpha) * (1 - math.exp(-dt * 3.5))
	local amount = self.alpha
	self.surfaceClock += dt
	local refreshSurface = self.surfaceClock >= 0.5
	if refreshSurface then self.surfaceClock = 0 end
	local speed = numeric(self.model, "PoisonFlowSpeed", 0.5, 0.05, 2)
	self.flowDistance += dt * speed * amount
	self.flowClock += dt * amount
	local cameraX = camera and frame:VectorToObjectSpace(camera.CFrame.RightVector) or Vector3.xAxis
	local cameraY = camera and frame:VectorToObjectSpace(camera.CFrame.UpVector) or UP
	for _, branch in pairs(self.branches) do
		for _, entry in ipairs(branch.ribbons) do
			local profile = entry.profile
			local wave = math.sin(entry.distance * 18 - self.flowDistance * 18)
			entry.opacity = profile.opacity * (0.97 + wave * 0.03)
			entry.beam.Width0 = (profile.width + 0.001 * wave) * scale
			entry.beam.Width1 = entry.beam.Width0
			-- One continuous phase across the whole path, including the elbows.
			entry.textureOffset = (entry.distance - self.flowDistance * profile.speed) / profile.tile
			entry.beam:SetTextureOffset(entry.textureOffset % 1)
		end
		for i, entry in ipairs(branch.pulses) do
			local distance = (self.flowDistance * 1.15 + (i - 1) * branch.path.length / #branch.pulses) % branch.path.length
			local offset = Vector3.new(0, 0.018 + 0.002 * math.sin(self.flowClock * 2 + i), 0)
			entry.a.Position = (G.sample(branch.path, distance) + offset) * scale
			entry.b.Position = (G.sample(branch.path, math.min(branch.path.length, distance + 0.046)) + offset) * scale
		end
		for i, ring in ipairs(branch.bubbles) do
			local distance = (self.flowDistance * 1.07 + i * branch.path.length / 3) % branch.path.length
			local center = G.sample(branch.path, distance) + UP * (0.012 + 0.004 * math.sin(self.flowClock * 3 + i))
			self:setRing(ring, center, cameraX, cameraY, 0.0025 + i * 0.0004, 0.7)
		end
		self:updateOutlet(branch.outlet, dt, t, amount, refreshSurface)
	end
	self.level += (level - self.level) * (1 - math.exp(-dt * 2))
	local height = math.max(0.0001, G.TankHeight * self.level + amount * (0.0032 * math.sin(self.flowClock * 10)
		+ 0.0011 * math.sin(self.flowClock * 17.3)))
	self.tankHeight = height
	local view = camera and frame:VectorToObjectSpace(camera.CFrame.LookVector) or Vector3.zAxis
	local depthAxis = Vector3.new(view.X, 0, view.Z)
	depthAxis = depthAxis.Magnitude > 0.001 and depthAxis.Unit or Vector3.zAxis
	local horizontal = UP:Cross(depthAxis).Unit
	local function ellipseRadius(axis)
		return 1 / math.sqrt((axis.X / G.TankRadiusX)^2 + (axis.Z / G.TankRadius)^2)
	end
	for i, entry in ipairs(self.tank) do
		local fraction = (i - 3) * 0.36
		local shift = depthAxis * (fraction * ellipseRadius(depthAxis))
		local a = (horizontal.X / G.TankRadiusX)^2 + (horizontal.Z / G.TankRadius)^2
		local b = 2 * (shift.X * horizontal.X / G.TankRadiusX^2 + shift.Z * horizontal.Z / G.TankRadius^2)
		local c = (shift.X / G.TankRadiusX)^2 + (shift.Z / G.TankRadius)^2 - 1
		local halfWidth = math.sqrt(math.max(0, b*b - 4*a*c)) / (2*a)
		shift += horizontal * (-b / (2*a))
		entry.a.Position = (G.TankBottom + shift - UP * 0.001) * scale
		entry.b.Position = (G.TankBottom + shift + UP * height) * scale
		entry.beam.Width0 = halfWidth * 2 * scale
		entry.beam.Width1 = entry.beam.Width0
	end
	for i, entry in ipairs(self.tankSurface) do
		local z = ((i - 0.5) / #self.tankSurface * 2 - 1) * G.TankRadius
		local halfWidth = G.TankRadiusX * math.sqrt(1 - (z / G.TankRadius)^2)
		local center = G.TankBottom + Vector3.new(0, height, z)
		entry.a.CFrame = CFrame.fromMatrix((center - Vector3.xAxis * halfWidth) * scale, Vector3.xAxis, Vector3.zAxis, -UP)
		entry.b.CFrame = CFrame.fromMatrix((center + Vector3.xAxis * halfWidth) * scale, Vector3.xAxis, Vector3.zAxis, -UP)
		entry.beam.Width0 = (2 * G.TankRadius / #self.tankSurface + 0.0001) * scale
		entry.beam.Width1 = entry.beam.Width0
	end
	self:setRing(self.meniscus, G.TankBottom + UP * height, Vector3.xAxis * G.TankRadiusX / G.TankRadius, Vector3.zAxis,
		G.TankRadius - 0.001, 0.30)
	for i, ring in ipairs(self.tankRipples) do
		local age = (self.flowClock * (3.5 + i * 0.17) + i * 0.23) % 1
		local center = G.TankBottom + Vector3.new(math.sin(i * 2.7 + self.flowClock * 0.6) * 0.023,
			height + 0.0015 + math.sin(age * math.pi) * 0.003,
			math.cos(i * 2.7 + self.flowClock * 0.6) * 0.021)
		self:setRing(ring, center, Vector3.xAxis, Vector3.zAxis,
			0.003 + age * 0.010, math.sin(age * math.pi) * 0.88)
	end
	local headroom = math.max(0.001, G.TankHeight - height - 0.008)
	local splashGravity = 2.6
	local splashSpeed = math.min(0.40, math.sqrt(2 * splashGravity * headroom))
	for i, source in ipairs(self.tankSplashes) do
		local center = G.TankBottom + Vector3.new(math.sin(i * 2.4) * 0.012, height, math.cos(i * 2.4) * 0.012)
		source.attachment.CFrame = CFrame.new(center * scale)
		source.emitter.Speed = NumberRange.new(splashSpeed * 0.78 * scale, splashSpeed * scale)
		source.emitter.Acceleration = -frame.UpVector * splashGravity * scale
		source.emitter.Lifetime = NumberRange.new(splashSpeed / splashGravity * 1.3, splashSpeed / splashGravity * 1.88)
		source.emitter.Rate = (50 + 28 * math.sin(self.flowClock * 11 + i)^2) * amount
		source.emitter.Enabled = amount > 0.025
	end
	for i, entry in ipairs(self.boilArcs) do
		local age = (self.flowClock * (3.5 + i * 0.21) + i * 0.17) % 1
		local burst = math.sin(age * math.pi)
		local angle = i * 2.4 + math.sin(self.flowClock * 2.7 + i) * 0.7
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local center = G.TankBottom + UP * (height + 0.0005) + direction * (0.016 + 0.004 * math.sin(i + self.flowClock * 2))
		local heightOfArc = math.min(headroom * 0.86, 0.040) * burst
		local startTangent = (direction * 0.004 + UP * heightOfArc) * scale
		local endTangent = (direction * 0.004 - UP * heightOfArc) * scale
		entry.a.CFrame = tangentFrame(center * scale, startTangent)
		entry.b.CFrame = tangentFrame((center + direction * 0.016) * scale, endTangent)
		entry.beam.CurveSize0, entry.beam.CurveSize1 = startTangent.Magnitude, endTangent.Magnitude
		entry.opacity = burst^1.5 * 0.96
		entry.beam.Width0 = (0.002 + 0.003 * burst) * scale
		entry.beam.Width1 = entry.beam.Width0 * 0.55
	end
	for i, ring in ipairs(self.bubbles) do
		local age = (self.flowClock * (0.90 + (i % 7) * 0.14) + i * 0.137) % 1
		local radius = math.min((0.0035 + (i % 5) * 0.0012) * (0.7 + 0.3 * age), height * 0.16)
		local center = G.TankBottom + Vector3.new(math.sin(i * 3 + age * 6) * 0.026,
			radius + 0.0005 + age * math.max(0, height - 2 * radius - 0.001), math.cos(i * 4 + age * 2) * 0.022)
		self:setRing(ring, center, cameraX, cameraY, radius, math.sin(age * math.pi)^0.45 * 0.98)
	end
	for _, entry in ipairs(self.beams) do
		local opacity = entry.opacity * ((entry.kind == "tank" or entry.kind == "impact") and 1 or amount)
		if entry.kind == "tank" then opacity *= self.contentsAlpha end
		if entry.broken then
			entry.beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1 - opacity), NumberSequenceKeypoint.new(0.36, 1 - opacity * 0.95),
				NumberSequenceKeypoint.new(0.58, 1 - opacity * 0.8), NumberSequenceKeypoint.new(0.84, 1 - opacity * 0.9),
				NumberSequenceKeypoint.new(1, 1) })
		else entry.beam.Transparency = NumberSequence.new(1 - opacity) end
	end
	return true
end

function VFX:Destroy()
	if self.destroyed then return end
	self.destroyed = true
	for _, saved in ipairs(self.glass) do
		if saved.part.Parent then
			for key, value in pairs(saved.properties) do saved.part[key] = value end
			for _, child in ipairs(saved.appearances) do child.Parent = saved.part end
		end
	end
	self.folder:Destroy()
end

return VFX
