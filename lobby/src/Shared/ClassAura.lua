--------------------------------------------------------------------
-- ClassAura (лобби): ауры донатных классов. Всё за спиной персонажа.
-- Каждая собрана слоями, у каждого слоя свои часы: тёмная масса даёт силуэт
-- на светлом небе, внутри яркая форма, поверх мелкие частицы.
--   storm  — туча, дождь и ветвистые молнии
--   magma  — огненные крылья, угли, раскалённые камни
--   ghost  — бирюзовое пламя и призрачные рыбы со шлейфом
--   kraken — щупальца из песка, чернила и пузыри
-- Только встроенные текстуры и обычные детали: загружать нечего.
-- VelocityParallel кладёт текстуру набок: вдоль полёта тянет отрицательный Squash.
-- Координаты: персонаж в нуле, лицом в −Z, зад — +Z.
--------------------------------------------------------------------
local M = {}

local TEX = "rbxasset://textures/particles/"
-- у fire_main и explosion01_* свой тёмный цвет: красить их нельзя, огонь годится только со свечением 1
local CLOUD, FIRE = TEX .. "smoke_main.dds", TEX .. "fire_main.dds"
local DOT, STAR = TEX .. "explosion01_implosion_main.dds", TEX .. "sparkles_main.dds"
local RING, BUBBLE = TEX .. "explosion01_shockwave_main.dds", TEX .. "forcefield_vortex_main.dds"
local rgb, V, CF = Color3.fromRGB, Vector3.new, CFrame.new
local NEON, SMOOTH = Enum.Material.Neon, Enum.Material.SmoothPlastic

local function seq(...)
	local keys = {}
	for i, k in ipairs({ ... }) do keys[i] = NumberSequenceKeypoint.new(k[1], k[2]) end
	return NumberSequence.new(keys)
end
local function hues(...)
	local keys, list = {}, { ... }
	for i, c in ipairs(list) do keys[i] = ColorSequenceKeypoint.new((i - 1) / (#list - 1), c) end
	return ColorSequence.new(keys)
end
local function part(self, size, color, material, transparency, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.Color, p.Material, p.Transparency = size * self.scale, color or rgb(255, 255, 255), material or SMOOTH, transparency or 0
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = self.folder
	return p
end
-- невидимый источник частиц на постоянном месте
local function source(self, size, offset)
	local p = part(self, size, nil, nil, 1)
	self.fixed[p] = offset.Rotation + offset.Position * self.scale
	return p
end
local function emit(p, props, warm)
	local e = Instance.new("ParticleEmitter")
	e.LightInfluence, e.Rotation = 0, NumberRange.new(0, 360)
	for k, v in pairs(props) do e[k] = v end
	local s = p.Parent:GetAttribute("Scale")
	if s ~= 1 then
		local keys = {}
		for i, k in ipairs(e.Size.Keypoints) do keys[i] = NumberSequenceKeypoint.new(k.Time, k.Value * s, k.Envelope * s) end
		e.Size, e.Acceleration = NumberSequence.new(keys), e.Acceleration * s
		e.Speed = NumberRange.new(e.Speed.Min * s, e.Speed.Max * s)
	end
	e.Parent = p
	if warm then e:Emit(warm) end
	return e
end
-- подвижная деталь: место каждый кадр пишет step
local function move(self, p, cf)
	local n = self.count + 1
	self.count, self.parts[n], self.cfs[n] = n, p, self.at * (cf.Rotation + cf.Position * self.scale)
end

---------------------------------------------------------------- шторм

local BUILD = {}
function BUILD.storm(self)
	-- туча: плотные тёмные клубы и поверх рваная светлая дымка
	local mass = {
		Texture = DOT, Color = hues(rgb(44, 56, 98), rgb(26, 33, 66), rgb(20, 25, 54)),
		Size = seq({ 0, 1.6 }, { 0.4, 3.2 }, { 1, 3.4 }), Transparency = seq({ 0, 1 }, { 0.2, 0 }, { 0.75, 0 }, { 1, 1 }),
		Lifetime = NumberRange.new(2, 3), Speed = NumberRange.new(0.1, 0.4), SpreadAngle = Vector2.new(180, 180), LightEmission = 0, Rate = 24,
	}
	local mist = {
		Texture = CLOUD, Color = hues(rgb(108, 132, 190), rgb(58, 72, 122)), Size = seq({ 0, 1.4 }, { 1, 3.2 }),
		Transparency = seq({ 0, 1 }, { 0.2, 0 }, { 0.7, 0.2 }, { 1, 1 }), Lifetime = NumberRange.new(1.4, 2.4), Speed = NumberRange.new(0.2, 0.7),
		SpreadAngle = Vector2.new(180, 180), RotSpeed = NumberRange.new(-40, 40), LightEmission = 0, Rate = 14, ZOffset = 0.3,
	}
	local top = source(self, V(6.6, 0.7, 0.8), CF(0, 6.3, 2.7))
	emit(top, mass, 30)
	emit(top, mist, 20)
	mass.Rate, mist.Rate = 12, 5
	for side = -1, 1, 2 do
		local low = source(self, V(1.6, 2.6, 0.8), CF(side * 2.9, 4.4, 2.9))
		emit(low, mass, 16)
		emit(low, mist, 6)
	end
	emit(source(self, V(7, 0.2, 1.4), CF(0, 5.8, 2.6)), {
		Texture = DOT, Color = ColorSequence.new(rgb(176, 220, 255)), Size = seq({ 0, 0.3 }, { 1, 0.3 }), Squash = seq({ 0, -2.4 }, { 1, -2.4 }),
		Transparency = seq({ 0, 0.5 }, { 0.8, 0.35 }, { 1, 1 }), Lifetime = NumberRange.new(0.3, 0.42), Speed = NumberRange.new(14, 18),
		EmissionDirection = Enum.NormalId.Bottom, Orientation = Enum.ParticleOrientation.VelocityParallel,
		Rotation = NumberRange.new(0), Rate = 70, LightEmission = 0.3,
	})
	local lamp = Instance.new("PointLight")
	lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows = rgb(150, 200, 255), 14, 0, false
	lamp.Parent = top

	local TRUNK, TWIG, LIFE = 8, 3, 0.42
	local bolts = {}
	for i = 1, 3 do
		local b = { core = {}, glow = {}, side = ({ -1, 1, -1 })[i], born = -9, next = i * 0.3 }
		for k = 1, TRUNK + TWIG * 2 do
			local thick = k <= TRUNK and 1 or 0.6
			b.core[k] = part(self, V(0.1 * thick, 0.1 * thick, 1), rgb(236, 247, 255), NEON, 1)
			b.glow[k] = part(self, V(0.28 * thick, 0.28 * thick, 1), rgb(74, 146, 255), NEON, 1)
		end
		b.hit = part(self, V(0.2, 0.2, 0.2), nil, nil, 1)
		b.sparks = emit(b.hit, {
			Texture = STAR, Color = ColorSequence.new(rgb(170, 220, 255)), Size = seq({ 0, 0.34 }, { 1, 0 }), Lifetime = NumberRange.new(0.25, 0.5),
			Speed = NumberRange.new(3, 7), SpreadAngle = Vector2.new(70, 70), Acceleration = V(0, -14, 0), Rate = 0, LightEmission = 0.8,
		})
		bolts[i] = b
	end
	local rng = Random.new()
	local function segment(b, k, from, to)
		from, to = from * self.scale, to * self.scale
		local mid, len = (from + to) / 2, (to - from).Magnitude
		local cf = CFrame.lookAt(mid, to)
		for _, p in ipairs({ b.core[k], b.glow[k] }) do
			p.Size = V(p.Size.X, p.Size.Y, len + 0.05)
			p.CFrame = self.at * cf
		end
	end
	local function strike(b)
		local x = b.side * rng:NextNumber(1.6, 2.4)
		local to = V(b.side * rng:NextNumber(2, 3), 0.2, rng:NextNumber(1.7, 2.6))
		local from = V(x, 6.1, 2.3)
		local at = from
		local twig = TRUNK
		for k = 1, TRUNK do
			local goal = from:Lerp(to, k / TRUNK)
			if k < TRUNK then goal += V(rng:NextNumber(-0.55, 0.55), rng:NextNumber(-0.15, 0.15), rng:NextNumber(-0.2, 0.2)) end
			segment(b, k, at, goal)
			if (k == 2 or k == 5) then
				-- ветка уходит в сторону и вниз
				local tip, out = goal, rng:NextInteger(0, 1) * 2 - 1
				for _ = 1, TWIG do
					local n = tip + V(out * rng:NextNumber(0.2, 0.55), -rng:NextNumber(0.25, 0.5), 0)
					twig += 1
					segment(b, twig, tip, n)
					tip = n
				end
			end
			at = goal
		end
		b.hit.CFrame = self.at * CF(to * self.scale)
		b.sparks:Emit(7)
	end
	return function(now, age)
		local light = 0
		for _, b in ipairs(bolts) do
			if age > b.next then
				b.born, b.next = age, age + rng:NextNumber(0.7, 1.4)
				b.side = -b.side
				strike(b)
			end
			local u = (age - b.born) / LIFE
			-- вспыхнула, просела, вспыхнула слабее и растаяла
			local a = u >= 1 and 0 or u < 0.2 and 1 or u < 0.34 and 0.45 or (1 - u) / 0.66
			if a ~= b.shown then
				b.shown = a
				for k, p in ipairs(b.core) do
					p.Transparency = 1 - a
					b.glow[k].Transparency = 1 - a * 0.5
				end
			end
			light = math.max(light, a)
		end
		lamp.Brightness = light * 2.2
	end
end

---------------------------------------------------------------- магма

function BUILD.magma(self)
	for side = -1, 1, 2 do
		-- крыло: три языка веером, верхний самый длинный
		for i, w in ipairs({ { 44, 7.2, 34 }, { 70, 5.6, 26 }, { 98, 3.8, 18 } }) do
			local src = source(self, V(0.5, 0.3, 0.5), CF(side * 0.9, 4.6 - i * 0.45, 1.7) * CFrame.Angles(0, 0, -side * math.rad(w[1])))
			emit(src, {
				Texture = DOT, Color = hues(rgb(255, 122, 20), rgb(226, 48, 12), rgb(120, 14, 16)),
				Size = seq({ 0, 1.5 }, { 0.3, 1.9 }, { 1, 0.1 }), Transparency = seq({ 0, 0.1 }, { 0.6, 0.15 }, { 1, 0.8 }),
				Squash = seq({ 0, -0.4 }, { 1, -1.6 }), Orientation = Enum.ParticleOrientation.VelocityParallel, Rotation = NumberRange.new(0),
				Lifetime = NumberRange.new(0.5, 0.8), Speed = NumberRange.new(w[2] * 0.7, w[2] * 1.15), Drag = 1, SpreadAngle = Vector2.new(10, 10),
				Rate = w[3] * 1.4, LightEmission = 0.1,
			}, 14)
			emit(src, {
				Texture = DOT, Color = hues(rgb(255, 250, 200), rgb(255, 206, 60), rgb(255, 120, 20)),
				Size = seq({ 0, 0.9 }, { 0.4, 0.9 }, { 1, 0 }), Transparency = seq({ 0, 0 }, { 0.7, 0.1 }, { 1, 0.8 }),
				Squash = seq({ 0, -0.4 }, { 1, -1.8 }), Orientation = Enum.ParticleOrientation.VelocityParallel, Rotation = NumberRange.new(0),
				Lifetime = NumberRange.new(0.35, 0.6), Speed = NumberRange.new(w[2] * 0.6, w[2]), Drag = 1, SpreadAngle = Vector2.new(6, 6),
				Rate = w[3], LightEmission = 0.4, ZOffset = 0.2,
			}, 10)
			emit(src, {
				Texture = FIRE, Color = ColorSequence.new(rgb(255, 190, 90)), Size = seq({ 0, 1.2 }, { 0.4, 2.2 }, { 1, 0.6 }),
				Transparency = seq({ 0, 0.3 }, { 0.5, 0 }, { 1, 1 }), Lifetime = NumberRange.new(0.5, 0.8), Speed = NumberRange.new(w[2] * 0.6, w[2]),
				Drag = 1, SpreadAngle = Vector2.new(12, 12), RotSpeed = NumberRange.new(-120, 120), Rate = w[3] * 0.6, LightEmission = 1, ZOffset = 0.3,
			}, 6)
		end
	end
	emit(source(self, V(6.4, 0.3, 1.6), CF(0, 0.6, 2)), {
		Texture = DOT, Color = hues(rgb(255, 236, 140), rgb(255, 120, 20), rgb(190, 30, 10)), Size = seq({ 0, 0.36 }, { 0.6, 0.26 }, { 1, 0 }),
		Lifetime = NumberRange.new(1.2, 2.2), Speed = NumberRange.new(2.4, 4.4), SpreadAngle = Vector2.new(20, 20),
		Acceleration = V(0, 0.8, 0), Rate = 30, LightEmission = 1, ZOffset = 0.4,
	}, 14)
	local lamp = Instance.new("PointLight")
	lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows = rgb(255, 120, 40), 11, 1.5, false
	lamp.Parent = source(self, V(1, 1, 1), CF(0, 4, 2.4))

	local rocks = {}
	for i = 1, 7 do
		local s = 0.42 + (i * 37 % 10) / 28
		rocks[i] = {
			shell = part(self, V(s, s * 0.8, s * 0.9), rgb(52, 36, 40)), s = s,
			vein = part(self, V(s * 1.04, s * 0.2, s * 0.94), rgb(255, 122, 24), NEON),
			chip = part(self, V(s * 0.6, s * 0.6, s * 0.6), rgb(76, 48, 48)),
		}
	end
	return function(now, age)
		for i, r in ipairs(rocks) do
			local a = age * 0.55 + i * 0.9
			local grow = math.clamp(age * 2 - i * 0.12, 0, 1)
			local cf = CF(math.cos(a) * 3.1, (3.4 + math.sin(a * 1.7 + i) * 1.7) * grow, 1.9 + math.sin(a) * 0.8)
				* CFrame.Angles(age * 0.7 + i, age * 0.5, i * 2)
			move(self, r.shell, cf)
			move(self, r.vein, cf)
			move(self, r.chip, cf * CF(r.s * 0.2, r.s * 0.32, 0) * CFrame.Angles(0.6, 0.4, 0))
		end
		lamp.Brightness = 1.4 + math.noise(now * 5) * 0.8
	end
end

---------------------------------------------------------------- призрак

function BUILD.ghost(self)
	local base = source(self, V(5, 0.4, 1), CF(0, 1, 2.1))
	emit(base, {
		Texture = DOT, Color = hues(rgb(12, 92, 112), rgb(8, 52, 88)), Size = seq({ 0, 2.4 }, { 0.4, 3 }, { 1, 0.4 }),
		Transparency = seq({ 0, 1 }, { 0.2, 0 }, { 0.8, 0.1 }, { 1, 1 }), Squash = seq({ 0, -0.3 }, { 1, -1.8 }), Rotation = NumberRange.new(0),
		Orientation = Enum.ParticleOrientation.VelocityParallel, Lifetime = NumberRange.new(1.3, 1.9), Speed = NumberRange.new(2.4, 4.2),
		SpreadAngle = Vector2.new(6, 6), Rate = 34, LightEmission = 0,
	}, 40)
	emit(base, {
		Texture = DOT, Color = hues(rgb(190, 255, 238), rgb(60, 240, 204), rgb(20, 170, 190)), Size = seq({ 0, 1.1 }, { 0.35, 1.2 }, { 1, 0 }),
		Transparency = seq({ 0, 0.6 }, { 0.2, 0 }, { 0.8, 0.05 }, { 1, 1 }), Squash = seq({ 0, -0.5 }, { 1, -2.6 }), Rotation = NumberRange.new(0),
		Orientation = Enum.ParticleOrientation.VelocityParallel, Lifetime = NumberRange.new(0.9, 1.5), Speed = NumberRange.new(3, 5),
		SpreadAngle = Vector2.new(6, 6), Rate = 34, LightEmission = 0.1, ZOffset = 0.2,
	}, 26)
	emit(base, {
		Texture = CLOUD, Color = ColorSequence.new(rgb(190, 255, 240)), Size = seq({ 0, 1.6 }, { 1, 3.2 }), Transparency = seq({ 0, 1 }, { 0.3, 0.1 }, { 1, 1 }),
		Lifetime = NumberRange.new(1.4, 2.2), Speed = NumberRange.new(1.6, 3), RotSpeed = NumberRange.new(-50, 50), Rate = 4, LightEmission = 0.2, ZOffset = 0.3,
	}, 4)
	emit(source(self, V(0.2, 0.2, 0.2), CF(0, 4.4, 2.8)), {
		Texture = RING, Color = ColorSequence.new(rgb(160, 255, 236)), Size = seq({ 0, 4 }, { 1, 14 }), Transparency = seq({ 0, 1 }, { 0.2, 0.35 }, { 1, 1 }),
		Lifetime = NumberRange.new(2.4), Speed = NumberRange.new(0), Rate = 0.7, LightEmission = 0.5,
	}, 1)
	emit(source(self, V(6.4, 3.6, 1), CF(0, 3.6, 2)), {
		Texture = STAR, Color = ColorSequence.new(rgb(214, 255, 246)), Size = seq({ 0, 0 }, { 0.3, 0.36 }, { 1, 0 }), Lifetime = NumberRange.new(0.8, 1.6),
		Speed = NumberRange.new(0.2, 0.7), Rate = 9, LightEmission = 0.8, ZOffset = 0.4,
	}, 5)

	local fish = {}
	for i = 1, 4 do
		local s = ({ 1.25, 0.9, 1.05, 0.75 })[i]
		local f = { s = s, phase = i * 1.7, speed = 0.75 + i * 0.07 }
		local color = i % 2 == 1 and rgb(150, 255, 232) or rgb(94, 224, 255)
		f.body = part(self, V(0.3, 0.52, 1.25) * s, color, NEON, 0.2)
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = f.body
		f.tail, f.fin, f.eye = {}, part(self, V(0.07, 0.42, 0.5) * s, color, NEON, 0.35), {}
		for k = 1, 2 do
			local w = Instance.new("WedgePart")
			w.Anchored, w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = true, false, false, false, false
			w.Size, w.Color, w.Material, w.Transparency = V(0.07, 0.42, 0.5) * s * self.scale, color, NEON, 0.3
			w.Parent = self.folder
			f.tail[k] = w
			f.eye[k] = part(self, V(0.12, 0.12, 0.12) * s, rgb(16, 60, 76), SMOOTH, 0, Enum.PartType.Ball)
		end
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position, b.Position = V(0, 0.2, 0.5) * s * self.scale, V(0, -0.2, 0.5) * s * self.scale
		a.Parent, b.Parent = f.body, f.body
		local t = Instance.new("Trail")
		t.Attachment0, t.Attachment1, t.Lifetime, t.MinLength = a, b, 0.9, 0.05
		t.Color, t.Transparency = hues(color, rgb(20, 120, 160)), seq({ 0, 0.35 }, { 1, 1 })
		t.WidthScale, t.LightEmission, t.LightInfluence = seq({ 0, 1 }, { 1, 0.1 }), 0.4, 0
		t.Parent = f.body
		fish[i] = f
	end
	local function path(f, a)
		return V(math.cos(a) * 3, 3.9 + math.sin(a * 2 + f.phase) * 1.35, 2 + math.sin(a) * 0.85)
	end
	return function(_, age)
		for _, f in ipairs(fish) do
			local a, s = age * f.speed + f.phase, f.s
			local at = path(f, a)
			local wag = math.sin(age * 9 + f.phase) * 0.3
			local cf = CFrame.lookAt(at, path(f, a + 0.05)) * CFrame.Angles(0, wag * 0.35, 0)
			move(self, f.body, cf)
			move(self, f.fin, cf * CF(0, 0.32 * s, 0.1 * s) * CFrame.Angles(-0.5, 0, 0))
			local tail = cf * CF(0, 0, 0.5 * s) * CFrame.Angles(0, wag, 0)
			-- хвост: два клина раскрываются назад
			move(self, f.tail[1], tail * CF(0, 0.2 * s, 0.24 * s))
			move(self, f.tail[2], tail * CF(0, -0.2 * s, 0.24 * s) * CFrame.Angles(0, 0, math.pi))
			for k = 1, 2 do move(self, f.eye[k], cf * CF((k * 2 - 3) * 0.13 * s, 0.06 * s, -0.4 * s)) end
		end
	end
end

---------------------------------------------------------------- кракен

function BUILD.kraken(self)
	local JOINTS = 15
	local ROUND = CFrame.Angles(0, 0, math.pi / 2)
	local arms = {}
	-- x, z у песка, длина, куда клонится, как закручен кончик
	for i, a in ipairs({
		{ -2.2, 1.9, 8, -0.02, 2.5 }, { 2.2, 1.9, 7.8, 0.02, -2.6 }, { -3.3, 2.5, 7.4, -0.1, -2.4 }, { 3.3, 2.5, 7.6, 0.1, 2.5 },
		{ -3.7, 1.5, 5.4, -0.08, -3 }, { 3.7, 1.5, 5.2, 0.08, 3 }, { 0.5, 3, 9.2, 0, 2.2 },
	}) do
		local arm = { x = a[1], z = a[2], len = a[3], lean = a[4], curl = a[5], phase = i * 1.3, skin = {}, bone = {}, cups = {}, girth = {} }
		local step = a[3] / (JOINTS - 1)
		for k = 1, JOINTS do
			local s = (k - 1) / (JOINTS - 1)
			local d = (1.15 - 0.93 * s) * (a[3] / 8) ^ 0.5
			local color = rgb(84, 32, 124):Lerp(rgb(190, 58, 156), s ^ 1.5)
			arm.girth[k] = d
			arm.skin[k] = part(self, V(d, d, d), color, SMOOTH, 0, Enum.PartType.Ball)
			if k < JOINTS then arm.bone[k] = part(self, V(step * 1.02, d * 0.97, d * 0.97), color, SMOOTH, 0, Enum.PartType.Cylinder) end
			if k > 2 and k % 2 == 1 and k < JOINTS then
				arm.cups[k] = part(self, V(d * 0.3, d * 0.52, d * 0.52), rgb(240, 160, 206), SMOOTH, 0, Enum.PartType.Cylinder)
			end
		end
		arms[i] = arm
	end
	emit(source(self, V(7, 0.4, 1.8), CF(0, 0.4, 2.2)), {
		Texture = DOT, Color = hues(rgb(96, 36, 132), rgb(44, 18, 72)), Size = seq({ 0, 1.4 }, { 0.5, 2.6 }, { 1, 3 }),
		Transparency = seq({ 0, 1 }, { 0.25, 0.25 }, { 1, 1 }), Lifetime = NumberRange.new(1.8, 2.8), Speed = NumberRange.new(0.7, 1.6),
		RotSpeed = NumberRange.new(-24, 24), Rate = 14, LightEmission = 0,
	}, 14)
	emit(source(self, V(6.6, 0.4, 1.4), CF(0, 1, 1.9)), {
		Texture = BUBBLE, Color = hues(rgb(190, 255, 246), rgb(236, 170, 255)), Size = seq({ 0, 0.1 }, { 0.2, 0.42 }, { 0.95, 0.55 }, { 1, 0 }),
		Transparency = seq({ 0, 0 }, { 1, 0.1 }), Lifetime = NumberRange.new(1.6, 2.8), Speed = NumberRange.new(1.4, 2.6),
		SpreadAngle = Vector2.new(14, 14), Rate = 11, LightEmission = 0.6, ZOffset = 0.5,
	}, 8)
	local lamp = Instance.new("PointLight")
	lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows = rgb(226, 110, 255), 9, 0.5, false
	lamp.Parent = source(self, V(1, 1, 1), CF(0, 4, 2.8))
	return function(_, age)
		for i, arm in ipairs(arms) do
			-- вырастает из песка: сначала быстро, потом мягко
			local u = math.clamp(age * 1.5 - i * 0.07, 0, 1)
			u = 1 - (1 - u) ^ 3
			local step = arm.len / (JOINTS - 1)
			local x, y, z = arm.x, -0.4 - (1 - u) * arm.len, arm.z
			for k = 1, JOINTS do
				local s = (k - 1) / (JOINTS - 1)
				local bend = arm.lean + arm.curl * s ^ 2.4 + math.sin(age * 1.5 + arm.phase - s * 3.2) * 0.42 * s
				move(self, arm.skin[k], CF(x, y, z))
				local cup = arm.cups[k]
				if cup then move(self, cup, CF(x, y, z - arm.girth[k] * 0.4) * CFrame.Angles(0, math.pi / 2, 0)) end
				local bone = arm.bone[k]
				if bone then move(self, bone, CF(x + math.sin(bend) * step / 2, y + math.cos(bend) * step / 2, z) * CFrame.Angles(0, 0, -bend) * ROUND) end
				x += math.sin(bend) * step
				y += math.cos(bend) * step
			end
		end
	end
end

---------------------------------------------------------------- снаружи

M.ids = { storm = true, magma = true, ghost = true, kraken = true }

-- at: точка под подошвами, персонаж смотрит в −Z
function M.new(id, parent, at, scale)
	local build = BUILD[id]
	if not build then return nil end
	local folder = Instance.new("Folder")
	folder.Name = "Aura_" .. id
	folder:SetAttribute("Scale", scale or 1)
	local self = { scale = scale or 1, folder = folder, at = at, fixed = {}, parts = {}, cfs = {}, count = 0 }
	folder.Parent = parent
	local step = build(self)
	local born = os.clock()
	function self.place(cf)
		self.at = cf
		for p, offset in pairs(self.fixed) do p.CFrame = cf * offset end
	end
	function self.step(now)
		self.count = 0
		step(now, now - born)
		if self.count > 0 then workspace:BulkMoveTo(self.parts, self.cfs, Enum.BulkMoveMode.FireCFrameChanged) end
	end
	function self.destroy() folder:Destroy() end
	self.place(at)
	self.step(born)
	return self
end

return M
