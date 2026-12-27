-- Попадание струи яда в воду: КРУГЛЫЙ ЗАЦИКЛЕННЫЙ ВСПЛЕСК.
--
-- Почему не плоские Beam'ы, как раньше: вода Roblox визуально качается
-- (Terrain.WaterWaveSize), а фазу волн скрипту не узнать. Плоские круги,
-- прибитые к одной высоте, то тонули под гребнем, то висели над впадиной —
-- эффект «хромал» и пропадал. Теперь всё на воде — частицы с ZOffset: ZOffset
-- сдвигает частицу к камере, и она рисуется ПОВЕРХ гребня волны, даже если
-- геометрически чуть ниже его. Высота сдвига берётся из размера волн.
--
-- Слои (все зациклены, пока струя достаёт до воды):
--   rings — плоские кольца ложатся на воду и расходятся от точки падения;
--   slick — плоское мягкое ядовитое пятно в центре, медленно крутится;
--   crown — анимированная корона брызг (флипбук Splash64) бьёт вверх;
--   foam  — светлые клочья пены разбегаются по кругу;
--   splash / spray — капли и мелкая пыль брызг (как и было).
local Assets = require(script.Parent.Assets)
local Impact = {}
Impact.__index = Impact
local UP = Vector3.yAxis
local GREEN = Color3.fromRGB(65, 205, 18)
local LIME = Color3.fromRGB(127, 239, 48)
local FOAM = Color3.fromRGB(176, 255, 113)
local RING_TEXTURE = "rbxassetid://115516733827524" -- белое кольцо (tex_shockwave), тонируется Color
local FOAM_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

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

-- плоская частица: лежит на воде (ось emission — вверх, скорость почти ноль)
local function flat(e)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(0, 0)
	e.Speed = NumberRange.new(0.001)
	e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	e.Squash = NumberSequence.new(0)
	e.Drag = 0
	e.Acceleration = Vector3.zero
end

local function billboard(e)
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	e.Squash = NumberSequence.new(0)
end

function Impact.new(host, side)
	local self = setmetatable({ host = host, strength = 0 }, Impact)
	local prefix = side .. "_WaterImpact_"
	self.origin = host:attachment(prefix .. "Origin")
	self.crownAt = host:attachment(prefix .. "CrownOrigin")

	self.rings = host:emitter(prefix .. "Rings", self.origin, 0.1)
	flat(self.rings)
	self.rings.Texture = RING_TEXTURE
	self.rings.Lifetime = NumberRange.new(1.15, 1.35)
	-- светлые кольца: на ярко-зелёном пятне загрязнения зелёные терялись
	self.rings.Color = ColorSequence.new(Color3.fromRGB(235, 255, 205), FOAM)
	self.rings.LightEmission = 0.25
	self.rings.Rotation = NumberRange.new(0, 360)
	self.rings:SetAttribute("VFXLayer", "WaterImpact")

	self.slick = host:emitter(prefix .. "Slick", self.origin, 0.1)
	flat(self.slick)
	self.slick.Texture = Assets.Aura
	self.slick.Lifetime = NumberRange.new(1.4, 1.9)
	self.slick.Color = ColorSequence.new(GREEN, LIME)
	self.slick.LightEmission = 0.2
	self.slick.Rotation = NumberRange.new(0, 360)
	self.slick.RotSpeed = NumberRange.new(-25, 25)
	self.slick:SetAttribute("VFXLayer", "WaterImpact")

	self.crown = host:emitter(prefix .. "Crown", self.crownAt, 0.1)
	billboard(self.crown)
	Assets.flipbook(self.crown, Assets.Splash64, false)
	self.crown.Speed = NumberRange.new(0)
	self.crown.Lifetime = NumberRange.new(0.5, 0.62)
	self.crown.Rotation = NumberRange.new(-12, 12)
	self.crown.Color = ColorSequence.new(FOAM, LIME)
	self.crown.LightEmission = 0.22
	self.crown:SetAttribute("VFXLayer", "WaterImpact")

	self.foam = host:emitter(prefix .. "Foam", self.origin, 0.1)
	billboard(self.foam)
	self.foam.Texture = FOAM_TEXTURE
	self.foam.EmissionDirection = Enum.NormalId.Top
	self.foam.SpreadAngle = Vector2.new(88, 88) -- почти по горизонтали во все стороны
	self.foam.Lifetime = NumberRange.new(0.7, 1.1)
	self.foam.Drag = 2.5
	self.foam.Color = ColorSequence.new(FOAM, LIME)
	self.foam.Rotation = NumberRange.new(0, 360)
	self.foam.RotSpeed = NumberRange.new(-40, 40)
	self.foam:SetAttribute("VFXLayer", "WaterImpact")

	self.splash = host:emitter(prefix .. "SplashDroplets", self.origin, 0.029)
	self.splash.EmissionDirection = Enum.NormalId.Top
	self.splash.SpreadAngle = Vector2.new(110, 110)
	self.splash.Lifetime = NumberRange.new(0.30, 0.62)
	self.splash:SetAttribute("VFXLayer", "WaterImpact")
	self.splash.Color = ColorSequence.new(Color3.fromRGB(172, 255, 105), Color3.fromRGB(123, 236, 43))
	self.spray = host:emitter(prefix .. "FineSpray", self.origin, 0.009)
	self.spray.EmissionDirection = Enum.NormalId.Top
	self.spray.SpreadAngle = Vector2.new(135, 135)
	self.spray.Lifetime = NumberRange.new(0.16, 0.32)
	self.spray:SetAttribute("VFXLayer", "WaterImpact")
	return self
end

function Impact:waveClearance()
	local override = self.host.model:GetAttribute("PoisonWaveClearance")
	if type(override) == "number" and override == override then return math.clamp(override, 0, 50) end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	-- Read settings only. Roblox does not expose the visual wave phase to scripts.
	return terrain and math.max(0, terrain.WaterWaveSize) * 2 or 0
end

function Impact:step(dt, t, center, reached, amount, pressure)
	local host, scale = self.host, self.host.scale
	local enabled = reached and host.model:GetAttribute("PoisonImpactEnabled") ~= false
	local target = enabled and amount or 0
	self.strength += (target - self.strength) * (1 - math.exp(-dt * 6))
	if not reached then self.strength = 0 end
	local strength = self.strength
	local configured = host.model:GetAttribute("PoisonImpactScale")
	local size = type(configured) == "number" and configured == configured and math.clamp(configured, 0.5, 2) or 1
	local s = scale * size
	local crest = self:waveClearance()
	self.crestClearance, self.radius = crest, 0.53 * s
	local on = strength > 0.025

	-- точка падения на воде; вся «плоская» часть рисуется поверх гребней (ZOffset)
	local origin = center + UP * 0.005 * scale
	self.origin.CFrame = host.frame:ToObjectSpace(CFrame.new(origin))
	self.crownAt.CFrame = host.frame:ToObjectSpace(CFrame.new(origin + UP * (0.05 * s + crest * 0.5)))
	local zOff = crest * 1.25 + 0.05 * s

	-- кольца: 2–3 в секунду, расходятся от центра до ~радиуса брызг
	-- до ~0.75 s: дальше кольца выползали за край воды на берег острова
	self.rings.Size = ns(0, 0.14 * s, 1, 0.75 * s)
	self.rings.Transparency = ns(0, 1, 0.08, 0.1, 0.6, 0.4, 1, 1)
	self.rings.Rate, self.rings.Enabled = 2.6 * strength * pressure, on
	self.rings.ZOffset = zOff

	-- пятно яда: постоянный мягкий диск, пульсирует размером
	self.slick.Size = ns3(0, 0.45 * s, 0.05 * s, 0.5, 0.62 * s, 0.06 * s, 1, 0.7 * s, 0.06 * s)
	self.slick.Transparency = ns(0, 1, 0.25, 0.45, 0.75, 0.5, 1, 1)
	self.slick.Rate, self.slick.Enabled = 2.4 * strength, on
	self.slick.ZOffset = zOff - 0.01 * s -- под кольцами

	-- корона брызг: флипбук всплеска, непрерывно
	self.crown.Size = ns3(0, 0.34 * s, 0.05 * s, 1, 0.44 * s, 0.05 * s)
	self.crown.Transparency = ns(0, 0.15, 0.7, 0.3, 1, 1)
	self.crown.Rate, self.crown.Enabled = 7 * strength * pressure, on
	self.crown.ZOffset = zOff + 0.02 * s

	-- пена: клочья разбегаются по кругу и гаснут
	self.foam.Size = ns3(0, 0.05 * s, 0.02 * s, 0.4, 0.09 * s, 0.03 * s, 1, 0)
	self.foam.Transparency = ns(0, 0.2, 0.6, 0.35, 1, 1)
	self.foam.Speed = NumberRange.new(0.25 * s, 0.6 * s)
	self.foam.Acceleration = -UP * 0.6 * s
	self.foam.Rate, self.foam.Enabled = 22 * strength * pressure, on
	self.foam.ZOffset = zOff + 0.01 * s

	-- капли и мелкая пыль брызг (как было)
	self.splash.Acceleration = -UP * 2.8 * scale
	self.splash.Speed = NumberRange.new(1.0 * scale, 1.65 * scale)
	self.splash.Rate, self.splash.Enabled = 95 * pressure * strength, on
	self.splash.ZOffset = zOff
	self.spray.Acceleration = -UP * 2.2 * scale
	self.spray.Speed = NumberRange.new(0.18 * scale, 0.44 * scale)
	self.spray.Rate, self.spray.Enabled = 60 * pressure * strength, on
	self.spray.ZOffset = zOff
end

return Impact
