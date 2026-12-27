-- СЛЕДЫ ЗАРАЖЕНИЯ НА ОКЕАНЕ (только клиент).
-- ОСНОВНОЕ: мягкая сине-зелёная муть «в воде» (stain) — полупрозрачные
-- переливающиеся разводы ложатся внахлёст и сливаются с океаном; гуще всего у
-- острова, откуда бьют струи (места — PoisonOceanLayout, вес по расстоянию от
-- струи), реже к краю зоны. Яркие плёнки/шлейфы оставлены только редкими
-- (под бочками). Бочки и доски попадаются изредка.
-- Старое описание видов ниже — для редких следов.
-- Основа — анимированные flipbook-пятна яда (8x8, зациклены): яркий салатовый
-- ободок, зелёное тело с прожилками, «дыры», сквозь которые видна синяя вода;
-- форма пятна медленно переливается. Пятна лежат плоско на воде, рисуются поверх
-- гребней волн (ZOffset), дрейфуют по течению, живут 25–45 с и всплывают в
-- новом месте зоны (места — из PoisonOceanLayout: всегда вода, не остров).
--
-- Виды следов:
--   slick  — кластер из нескольких анимированных пятен;
--   streak — вытянутые полосы-шлейфы вдоль течения;
--   barrel — ржавая бочка с ядом качается на волнах, под ней растекается пятно,
--            из неё поднимаются пузыри;
--   plank  — обломок доски с пятнышком яда;
--   gas    — на воде лопаются пузыри: кольца + брызги.
local Layout = require(script.Parent.PoisonOceanLayout)

local Spots = {}
Spots.__index = Spots

local TEX_SLICK = "rbxassetid://84076635882644" -- toxic_slick.png (8x8 flipbook)
local TEX_STREAK = "rbxassetid://101918821651418" -- toxic_streak.png (8x8 flipbook)
local TEX_STAIN = "rbxassetid://98821222822207" -- toxic_stain.png (8x8 flipbook, мягкая муть)
local AURA = "rbxassetid://119120382032713" -- PoisonStationVFX.Assets.Aura
local RING = "rbxassetid://115516733827524" -- белое кольцо (tex_shockwave)
local UP = Vector3.yAxis

local KINDS = {
	{ name = "stain", weight = 0, size = { 45, 80 } }, -- выключено: пятна перекрывали волны
	{ name = "barrel", weight = 1, size = { 12, 16 } },
	{ name = "plank", weight = 1, size = { 6, 9 } },
}
local TOTAL_WEIGHT = 0
for _, k in KINDS do
	TOTAL_WEIGHT += k.weight
end

local MAX_SPOTS = 6
local LIFE = { 25, 45 }
local FADE = 4

local function ns(...)
	local a, k = { ... }, {}
	for i = 1, #a, 2 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return NumberSequence.new(k)
end

local function ns3(...)
	local a, k = { ... }, {}
	for i = 1, #a, 3 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1], a[i + 2]))
	end
	return NumberSequence.new(k)
end

local function emitter(part, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.LockedToPart = true -- частицы дрейфуют вместе со следом
	e.LightEmission = 0.05
	e.LightInfluence = 0.35
	e.Squash = NumberSequence.new(0)
	for k, v in props do
		e[k] = v
	end
	e:SetAttribute("VFXLayer", "OceanPollution")
	e.Parent = part
	return e
end

-- анимированное плоское пятно яда на воде
local function slickEmitter(part, tex, S, rate, squash, zBias)
	return {
		e = emitter(part, {
			Texture = tex,
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
			FlipbookMode = Enum.ParticleFlipbookMode.Loop,
			FlipbookFramerate = NumberRange.new(7, 10),
			FlipbookStartRandom = true,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.zero,
			Speed = NumberRange.new(0.001),
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			Lifetime = NumberRange.new(9, 13),
			Size = ns3(0, S * 0.7, S * 0.15, 0.25, S, S * 0.2, 1, S * 1.1, S * 0.2),
			Transparency = ns(0, 1, 0.15, 0.08, 0.8, 0.12, 1, 1),
			Squash = NumberSequence.new(squash),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-3, 3),
		}),
		rate = rate,
		zBias = zBias,
	}
end

local function makePart(folder, name, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Size = size
	p.Parent = folder
	return p
end

-- мультяшная ржавая бочка: жёлтый корпус + тёмные ободы
local function makeBarrel(folder)
	local m = Instance.new("Model")
	m.Name = "PoisonBarrel"
	local body = makePart(m, "Body", Vector3.new(4.2, 3, 3))
	body.Shape = Enum.PartType.Cylinder
	body.Material = Enum.Material.SmoothPlastic
	body.Color = Color3.fromRGB(232, 188, 40)
	local parts = { { part = body, off = CFrame.new() } }
	for _, x in { -1.45, 0, 1.45 } do
		local ring = makePart(m, "Rim", Vector3.new(0.35, 3.15, 3.15))
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.SmoothPlastic
		ring.Color = if x == 0 then Color3.fromRGB(40, 32, 24) else Color3.fromRGB(150, 74, 30)
		table.insert(parts, { part = ring, off = CFrame.new(x, 0, 0) })
	end
	local cap = makePart(m, "Cap", Vector3.new(0.3, 2.6, 2.6))
	cap.Shape = Enum.PartType.Cylinder
	cap.Material = Enum.Material.SmoothPlastic
	cap.Color = Color3.fromRGB(200, 150, 30)
	table.insert(parts, { part = cap, off = CFrame.new(2.15, 0, 0) })
	m.Parent = folder
	return m, parts
end

local function makePlank(folder, rng)
	local m = Instance.new("Model")
	m.Name = "PoisonPlank"
	local parts = {}
	for i = 1, rng:NextInteger(1, 2) do
		local p = makePart(m, "Board", Vector3.new(rng:NextNumber(5, 7), 0.45, 1.3))
		p.Material = Enum.Material.WoodPlanks
		p.Color = Color3.fromRGB(122, 78, 44)
		table.insert(parts, { part = p, off = CFrame.new(0, 0.6, (i - 1) * 1.35) * CFrame.Angles(0, rng:NextNumber(-0.15, 0.15), 0) })
	end
	m.Parent = folder
	return m, parts
end

local function build(kind, part, S, folder, rng)
	local list, props = {}, nil
	if kind == "stain" then
		-- мягкая муть: медленно, полупрозрачно, освещается сценой как вода
		local entry = slickEmitter(part, TEX_STAIN, S, 0.12, 0, 0)
		entry.e.FlipbookFramerate = NumberRange.new(3, 5)
		entry.e.Lifetime = NumberRange.new(16, 22)
		entry.e.Transparency = ns(0, 1, 0.25, 0.42, 0.75, 0.45, 1, 1)
		entry.e.LightEmission = 0
		entry.e.LightInfluence = 0.9
		entry.e.RotSpeed = NumberRange.new(-1.5, 1.5)
		entry.zBias = -0.05 -- под бочками и досками
		table.insert(list, entry)
	elseif kind == "slick" then
		table.insert(list, slickEmitter(part, TEX_SLICK, S, 0.42, 0, 0))
		table.insert(list, slickEmitter(part, TEX_SLICK, S * 0.55, 0.35, 0, 0.02))
	elseif kind == "streak" then
		table.insert(list, slickEmitter(part, TEX_STREAK, S, 0.4, 0.9, 0))
		table.insert(list, slickEmitter(part, TEX_STREAK, S * 0.6, 0.3, 0.7, 0.02))
	elseif kind == "barrel" then
		table.insert(list, slickEmitter(part, TEX_SLICK, S, 0.35, 0, 0))
		table.insert(list, { e = emitter(part, {
			Texture = AURA,
			Orientation = Enum.ParticleOrientation.FacingCamera,
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(0.6, 1.4),
			Acceleration = UP * 1.2,
			Lifetime = NumberRange.new(0.8, 1.3),
			Size = ns3(0, 0.35, 0.15, 0.7, 0.7, 0.2, 1, 0),
			Transparency = ns(0, 0.1, 0.8, 0.3, 1, 1),
			Color = ColorSequence.new(Color3.fromRGB(180, 255, 90)),
			LightEmission = 0.3,
		}), rate = 4, zBias = 0.05 })
		props = { makeBarrel(folder) }
	elseif kind == "plank" then
		table.insert(list, slickEmitter(part, TEX_SLICK, S, 0.3, 0, 0))
		props = { makePlank(folder, rng) }
	else -- gas
		table.insert(list, { e = emitter(part, {
			Texture = RING,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.zero,
			Speed = NumberRange.new(0.001),
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			Lifetime = NumberRange.new(0.8, 1.1),
			Size = ns(0, 0.6, 1, S * 1.1),
			Transparency = ns(0, 0.05, 0.6, 0.45, 1, 1),
			Color = ColorSequence.new(Color3.fromRGB(205, 255, 160)),
			LightEmission = 0.2,
		}), rate = 2.6, zBias = 0.03 })
		table.insert(list, { e = emitter(part, {
			Texture = AURA,
			Orientation = Enum.ParticleOrientation.FacingCamera,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(35, 35),
			Speed = NumberRange.new(2.5, 5),
			Acceleration = -UP * 8,
			Lifetime = NumberRange.new(0.35, 0.6),
			Size = ns(0, 0.75, 1, 0),
			Transparency = ns(0, 0.2, 1, 1),
			Color = ColorSequence.new(Color3.fromRGB(175, 250, 100)),
			LightEmission = 0.25,
		}), rate = 10, zBias = 0.04 })
		table.insert(list, slickEmitter(part, TEX_SLICK, S * 1.4, 0.25, 0, -0.01))
	end
	return list, props
end

function Spots.new(folder)
	local self = setmetatable({ folder = folder, list = {}, rng = Random.new(), t = 0 }, Spots)
	local a = self.rng:NextNumber(0, math.pi * 2)
	self.current = Vector3.new(math.cos(a), 0, math.sin(a)) -- общее течение
	return self
end

function Spots:pickKind()
	local r = self.rng:NextNumber(0, TOTAL_WEIGHT)
	for _, k in KINDS do
		r -= k.weight
		if r <= 0 then
			return k
		end
	end
	return KINDS[1]
end

-- случайная точка воды внутри радиуса (центр плитки + разброс)
function Spots:pickPlace(frame, scale, radius)
	for _ = 1, 40 do
		local data = Layout.Tiles[self.rng:NextInteger(1, #Layout.Tiles)]
		local d = data[3] * scale
		if d <= radius and self.rng:NextNumber() < math.exp(-d / math.max(30, radius * 0.45)) then
			local jitter = data[4] * scale * 0.35
			local p = frame:PointToWorldSpace(Vector3.new(data[1], 0, data[2]) * scale)
			return p + Vector3.new(self.rng:NextNumber(-jitter, jitter), 0, self.rng:NextNumber(-jitter, jitter))
		end
	end
	return nil
end

function Spots:spawn(frame, scale, radius)
	local pos = self:pickPlace(frame, scale, radius)
	if not pos then
		return
	end
	local kind = self:pickKind()
	local S = self.rng:NextNumber(kind.size[1], kind.size[2])
	local part = makePart(self.folder, "PoisonSpot_" .. kind.name, Vector3.new(S * 0.45, 0.2, S * 0.45))
	part.Transparency = 1
	local emitters, prop = build(kind.name, part, S, self.folder, self.rng)
	local drift = (self.current + Vector3.new(self.rng:NextNumber(-0.5, 0.5), 0, self.rng:NextNumber(-0.5, 0.5))).Unit
	-- шлейф вытянут вдоль течения
	if kind.name == "streak" then
		for _, entry in emitters do
			local yaw = math.deg(math.atan2(drift.X, drift.Z))
			entry.e.Rotation = NumberRange.new(yaw - 12, yaw + 12)
		end
	end
	table.insert(self.list, {
		part = part,
		pos = pos,
		drift = drift * self.rng:NextNumber(0.4, 1.1),
		age = 0,
		life = self.rng:NextNumber(LIFE[1], LIFE[2]),
		emitters = emitters,
		prop = prop and prop[1],
		propParts = prop and prop[2],
		phase = self.rng:NextNumber(0, 6.28),
		yaw = self.rng:NextNumber(0, 6.28),
		spin = self.rng:NextNumber(-0.08, 0.08),
	})
end

-- y — уровень воды (+чуть выше); zOff — сдвиг к камере (поверх гребней)
function Spots:step(dt, frame, scale, radius, strength, y, zOff)
	self.t += dt
	local want = math.floor(math.clamp(radius / 40, 1, MAX_SPOTS) * math.clamp(strength, 0, 1) + 0.5)
	if #self.list < want and self.rng:NextNumber() < dt * 3 then
		self:spawn(frame, scale, radius)
	end
	local center = Vector3.new(frame.Position.X, 0, frame.Position.Z)
	for i = #self.list, 1, -1 do
		local s = self.list[i]
		s.age += dt
		s.pos += s.drift * dt
		local fade = math.min(1, s.age / FADE, math.max(0, (s.life - s.age) / FADE))
		s.part.CFrame = CFrame.new(s.pos.X, y, s.pos.Z)
		if not s.seeded and s.age > 0.3 then
			s.seeded = true
			for _, entry in s.emitters do
				if entry.e.FlipbookLayout == Enum.ParticleFlipbookLayout.Grid8x8 then
					entry.e:Emit(1)
				end
			end
		end
		for _, entry in s.emitters do
			entry.e.Rate = entry.rate * fade * strength
			entry.e.Enabled = fade > 0.02
			entry.e.ZOffset = zOff + (entry.zBias or 0)
		end
		-- предмет качается на волнах; появляется/тонет вместе со следом
		if s.prop then
			s.yaw += s.spin * dt
			local bob = math.sin(self.t * 1.3 + s.phase) * 0.35
			local sinkIn = (1 - fade) * 3
			local roll = math.sin(self.t * 0.9 + s.phase) * 0.12
			local base = CFrame.new(s.pos.X, y - 0.75 + bob - sinkIn, s.pos.Z) * CFrame.Angles(0, s.yaw, roll)
			for _, pp in s.propParts do
				pp.part.CFrame = base * pp.off
			end
		end
		local outside = (Vector3.new(s.pos.X, 0, s.pos.Z) - center).Magnitude > radius + 30
		if s.age > s.life + 12 or (outside and s.age > FADE) then
			s.part:Destroy()
			if s.prop then
				s.prop:Destroy()
			end
			table.remove(self.list, i)
		end
	end
end

function Spots:hide()
	for _, s in self.list do
		for _, entry in s.emitters do
			entry.e.Enabled = false
		end
	end
end

return Spots
