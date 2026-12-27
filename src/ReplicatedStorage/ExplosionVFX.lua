--!strict
-- ExplosionVFX — ModuleScript (ReplicatedStorage.ExplosionVFX)
-- Мультяшный взрыв из НЕСКОЛЬКИХ объектов. Всё стартует в один кадр:
--   1. burst   — центральная вспышка: ядро + кольцо шаров + лучи + линии скорости
--                (3 листа 4x4 = 48 кадров, 24 fps, 2 c)
--   2. puffs   — 10 отдельных огненных шаров: рождаются маленькими в центре,
--                раздуваются и разлетаются в 3D
--   4. debris  — тёмные обломки с гравитацией
--   5. shock   — кольцо ударной волны по земле
--   6. smoke   — мультяшный дым по земле
--   7. light   — вспышка света на окружение
--
-- Вызывать НА КЛИЕНТЕ (см. ExplosionClient): локальные эмиттеры дают точный
-- тайминг листов. Сервер только рассылает позицию через RemoteEvent.
--   ExplosionVFX.Play(Vector3.new(0, 10, 0), 16)   -- центр, размер в studs

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local TEX = {
	Burst = {
		"rbxassetid://85598554450004", -- burst2_sheet1.png
		"rbxassetid://83163882069317", -- burst2_sheet2.png
		"rbxassetid://96572174554163", -- burst2_sheet3.png
	},
	Puff = "rbxassetid://104681533808564", -- puff_sheet1.png
	Smoke = "rbxassetid://133945907826919", -- smoke_sheet1.png
	Spark = "rbxassetid://79937783749831", -- tex_weldspark.png
	Shock = "rbxassetid://115516733827524", -- tex_shockwave.png
	Debris = "rbxassetid://109595978221338", -- tex_debris.png
}

-- Звуки (sounds/boat_explosion в основном проекте, ElevenLabs SFX → OGG)
local SFX = {
	Explosion = "rbxassetid://107551259177972", -- Boat_Explosion.ogg
	BurnLoop = "rbxassetid://95116008961650", -- Boat_Burn_Loop.ogg  (треск горящего дерева)
	FireLoop = "rbxassetid://77220626357236", -- Fire_Loop.ogg       (гул пламени в очаге)
	SmokeLoop = "rbxassetid://132400119594506", -- Smoke_Loop.ogg      (шипение/шум дыма)
	Sink = "rbxassetid://113816276370766", -- Boat_Sink.ogg       (скрип, вода, бульканье)
}

-- Звук на attachment/части: 3D, слышно вблизи. looped-звуки плавно появляются.
local function sound(parent: Instance, id: string, volume: number, opts: { [string]: any }?): Sound
	local o = opts or {}
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = if o.looped then 0 else volume
	s.Looped = o.looped == true
	s.PlaybackSpeed = o.pitch or 1
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = o.minDist or 12
	s.RollOffMaxDistance = o.maxDist or 260
	s.Parent = parent
	s:Play()
	if o.looped then
		s.TimePosition = math.random() * 3 -- петли разных очагов не синхронны
		TweenService:Create(s, TweenInfo.new(o.fadeIn or 0.6), { Volume = volume }):Play()
	else
		game:GetService("Debris"):AddItem(s, (o.life or 10))
	end
	return s
end

local function fadeOut(s: Sound?, t: number)
	if not s then
		return
	end
	TweenService:Create(s, TweenInfo.new(t), { Volume = 0 }):Play()
	task.delay(t + 0.05, function()
		s:Destroy()
	end)
end

local FPS = 24
local SHEET_TIME = 16 / FPS -- 0.667 c на лист
-- лист живёт на ~1 кадр 60 fps дольше: следующий лист ложится поверх,
-- и на стыке никогда не бывает пустого кадра
local SHEET_OVERLAP = 1 / 60

-- Цвета в текстурах уже «нарисованы» (toon-полосы), поэтому свет сцены почти
-- не нужен, а LightEmission держим низким — иначе цвета выгорают в белое.
local TOON_EMISSION = 0.15

local ExplosionVFX = {}
ExplosionVFX.Textures = TEX
ExplosionVFX.Sounds = SFX

local function ns(...: number): NumberSequence
	local a = { ... }
	local k = {}
	for i = 1, #a, 2 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return NumberSequence.new(k)
end

-- с разбросом: ns3(t0, v0, env0, t1, v1, env1, ...)
local function ns3(...: number): NumberSequence
	local a = { ... }
	local k = {}
	for i = 1, #a, 3 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1], a[i + 2]))
	end
	return NumberSequence.new(k)
end

local function emitter(parent: Instance, texture: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Enabled = false
	e.Rate = 0
	e.LightInfluence = 0
	e.LightEmission = TOON_EMISSION
	e.Speed = NumberRange.new(0)
	e.Parent = parent
	return e
end

local function flipbook(e: ParticleEmitter)
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.FlipbookStartRandom = false
end

------------------------------------------------------------------------------
-- ОБЛОМКИ ИЗ САМОГО ОБЪЕКТА
-- Смотрим на детали взорванной модели: цвет, материал, текстура, объём.
--   • «Настоящие» куски: клоны мелких деталей модели (ящики, бочки, поручни),
--     при необходимости уменьшенные — выглядят ровно как части этого объекта.
--   • Щепки/бруски/клинья в палитре модели (вес = объём детали). Если деталь —
--     текстурированный MeshPart, на щепку натягивается кусок её текстуры.
--   • Часть обломков обуглена и тянет за собой мультяшный дымный след.
-- Всё создаётся на клиенте, физика локальная, через ~3 c куски сжимаются и исчезают.
------------------------------------------------------------------------------

type Swatch = { color: Color3, material: Enum.Material, texture: string?, weight: number }

local CHAR = Color3.fromRGB(38, 24, 20)

local function isCharacterPart(p: Instance): boolean
	local m = p:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then
			return true
		end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function collectParts(model: Instance): { BasePart }
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 and not isCharacterPart(d) then
			table.insert(list, d)
		end
	end
	return list
end

local function buildPalette(parts: { BasePart }): ({ Swatch }, number)
	local swatches: { Swatch } = {}
	local total = 0
	for _, p in parts do
		local s = p.Size
		local w = math.clamp(s.X * s.Y * s.Z, 0.05, 5000) ^ 0.6 -- большие детали важнее, но не абсолютно
		local tex: string? = nil
		if p:IsA("MeshPart") and p.TextureID ~= "" then
			tex = p.TextureID
		end
		table.insert(swatches, { color = p.Color, material = p.Material, texture = tex, weight = w })
		total += w
	end
	return swatches, total
end

local function pickSwatch(sw: { Swatch }, total: number, rng: Random): Swatch?
	if #sw == 0 then
		return nil
	end
	local r = rng:NextNumber(0, total)
	for _, s in sw do
		r -= s.weight
		if r <= 0 then
			return s
		end
	end
	return sw[#sw]
end

local KEEP_IN_CLONE = {
	SurfaceAppearance = true,
	SpecialMesh = true,
	Decal = true,
	Texture = true,
}

local function stripClone(c: Instance)
	for _, d in c:GetChildren() do
		if not KEEP_IN_CLONE[d.ClassName] then
			d:Destroy()
		end
	end
end

local function smokeTrail(part: BasePart, S: number)
	local att = Instance.new("Attachment")
	att.Parent = part
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEX.Smoke
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Rate = 16
	e.Lifetime = NumberRange.new(0.45, 0.7)
	e.Speed = NumberRange.new(0)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, S * 0.04),
		NumberSequenceKeypoint.new(1, S * 0.13),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rotation = NumberRange.new(0, 360)
	e.LightInfluence = 0.3
	e.Parent = att
	task.delay(1.1, function()
		e.Enabled = false
	end)
end

local function launch(part: BasePart, origin: Vector3, S: number, rng: Random)
	local away = part.Position - origin
	if away.Magnitude < 0.01 then
		away = rng:NextUnitVector()
	end
	local dir = (away.Unit + Vector3.new(0, 0.9, 0) + rng:NextUnitVector() * 0.35).Unit
	part.AssemblyLinearVelocity = dir * S * rng:NextNumber(1.1, 2.4)
	part.AssemblyAngularVelocity = rng:NextUnitVector() * rng:NextNumber(6, 16)
end

local function fadeAndRemove(part: BasePart, after: number)
	task.delay(after, function()
		if not part.Parent then
			return
		end
		TweenService:Create(part, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Size = part.Size * 0.05,
		}):Play()
		task.delay(0.5, function()
			part:Destroy()
		end)
	end)
end

local function debrisFolder(): Folder
	local f = workspace:FindFirstChild("ExplosionDebris")
	if not f then
		f = Instance.new("Folder")
		f.Name = "ExplosionDebris"
		f.Parent = workspace
	end
	return f :: Folder
end

-- Спрятать модель локально в момент вспышки (сервер удалит её чуть позже).
local function hideLocally(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
			(d :: any).LocalTransparencyModifier = 1
		end
	end
end

function ExplosionVFX.SpawnModelDebris(model: Instance, origin: Vector3, S: number)
	local rng = Random.new()
	local parts = collectParts(model)
	if #parts == 0 then
		return
	end
	local swatches, total = buildPalette(parts)
	local folder = debrisFolder()
	local physics = PhysicalProperties.new(0.35, 0.5, 0.35) -- лёгкие: не толкают игроков

	-- Всего разлетается 4–5 небольших предметов, всё остальное просто исчезает
	-- во вспышке. Почти все — настоящие мелкие детали модели, плюс 1 щепка.
	local TOTAL = rng:NextInteger(4, 5)

	-- 1) настоящие НЕБОЛЬШИЕ детали модели (ящики, бочки, фурнитура)
	local candidates = {}
	for _, p in parts do
		local m = math.max(p.Size.X, p.Size.Y, p.Size.Z)
		if m > 0.4 and m < S * 0.35 and (p.Position - origin).Magnitude < S * 1.5 then
			table.insert(candidates, p)
		end
	end
	local realCount = math.min(TOTAL - 1, #candidates)
	for _ = 1, realCount do
		local p = table.remove(candidates, rng:NextInteger(1, #candidates))
		local c = p:Clone()
		stripClone(c)
		local m = math.max(c.Size.X, c.Size.Y, c.Size.Z)
		local maxSize = S * rng:NextNumber(0.08, 0.14)
		if m > maxSize then
			c.Size = c.Size * (maxSize / m)
		end
		c.Anchored = false
		c.CanCollide = true
		c.CanQuery = false
		c.CanTouch = false
		c.CustomPhysicalProperties = physics
		c.CFrame = CFrame.new(origin:Lerp(p.Position, 0.5)) * p.CFrame.Rotation
		c.LocalTransparencyModifier = 0
		-- предмет сорвало с места: оригинал локально прячем, модель остаётся
		hideLocally(p)
		p.LocalTransparencyModifier = 1
		c.Parent = folder
		launch(c, origin, S, rng)
		if rng:NextNumber() < 0.5 then
			smokeTrail(c, S)
		end
		fadeAndRemove(c, rng:NextNumber(2.6, 3.6))
	end

	-- 2) щепки / бруски / клинья в палитре модели
	local shapes = { "Part", "WedgePart", "CornerWedgePart" }
	for i = 1, TOTAL - realCount do
		local sw = pickSwatch(swatches, total, rng)
		if not sw then
			break
		end
		local cls = shapes[rng:NextInteger(1, #shapes)]
		local c = Instance.new(cls) :: BasePart
		local a = S * rng:NextNumber(0.04, 0.09)
		local isWood = sw.material == Enum.Material.Wood or sw.material == Enum.Material.WoodPlanks
		local len = if isWood then a * rng:NextNumber(2.5, 4) else a * rng:NextNumber(1, 1.8)
		c.Size = Vector3.new(len, a * rng:NextNumber(0.5, 1), a * rng:NextNumber(0.8, 1.3))
		local col = sw.color
		if rng:NextNumber() < 0.4 then
			col = col:Lerp(CHAR, rng:NextNumber(0.4, 0.75)) -- обуглено
		end
		c.Color = col
		c.Material = sw.material
		c.TopSurface = Enum.SurfaceType.Smooth
		c.BottomSurface = Enum.SurfaceType.Smooth
		if sw.texture then
			-- кусочек текстуры детали: случайное окно атласа
			for _, face in { Enum.NormalId.Front, Enum.NormalId.Top, Enum.NormalId.Right, Enum.NormalId.Back } do
				local t = Instance.new("Texture")
				t.Texture = sw.texture
				t.Face = face
				t.StudsPerTileU = len * 3
				t.StudsPerTileV = len * 3
				t.OffsetStudsU = rng:NextNumber(0, len * 3)
				t.OffsetStudsV = rng:NextNumber(0, len * 3)
				t.Parent = c
			end
		end
		c.Anchored = false
		c.CanCollide = true
		c.CanQuery = false
		c.CanTouch = false
		c.CustomPhysicalProperties = physics
		c.CFrame = CFrame.new(origin + rng:NextUnitVector() * S * 0.18) * CFrame.Angles(
			rng:NextNumber(0, 6.28),
			rng:NextNumber(0, 6.28),
			rng:NextNumber(0, 6.28)
		)
		c.Parent = folder
		launch(c, origin, S, rng)
		if i % 3 == 0 then
			smokeTrail(c, S)
		end
		fadeAndRemove(c, rng:NextNumber(2.4, 3.4))
	end

	ExplosionVFX.Damage(model, origin, S)
end

------------------------------------------------------------------------------
-- ПОДБИТЫЙ ОБЪЕКТ: обугливание, горение, затопление (всё локально на клиенте)
------------------------------------------------------------------------------

-- Детали вокруг точки попадания темнеют (чем ближе, тем сильнее).
function ExplosionVFX.Damage(model: Instance, hitPos: Vector3, S: number)
	local radius = S * 0.9
	for _, p in collectParts(model) do
		local d = (p.Position - hitPos).Magnitude
		if d < radius then
			local k = (1 - d / radius) * 0.65
			p.Color = p.Color:Lerp(CHAR, k)
		end
	end
end

local function biggestPart(model: Instance): BasePart?
	if model:IsA("Model") and model.PrimaryPart then
		return model.PrimaryPart
	end
	local best, bestV = nil, -1
	for _, p in collectParts(model) do
		local v = p.Size.X * p.Size.Y * p.Size.Z
		if v > bestV then
			best, bestV = p, v
		end
	end
	return best
end

-- Один очаг: огонь + столб дыма + угольки + мерцающий свет.
local function fireSpot(host: BasePart, worldPos: Vector3, S: number, scale: number): { Instance }
	local made = {}
	local att = Instance.new("Attachment")
	att.Name = "BurnSpot"
	att.Parent = host
	att.WorldPosition = worldPos
	att.WorldAxis = Vector3.xAxis
	att.WorldSecondaryAxis = Vector3.yAxis -- «верх» очага = мировой верх
	table.insert(made, att)

	local f = scale * math.max(S, 14)

	-- огонь: огненные шары puff-флипбука, быстро поднимаются и гаснут
	local fire = emitter(att, TEX.Puff)
	flipbook(fire)
	fire.Rate = 16
	fire.EmissionDirection = Enum.NormalId.Top
	fire.SpreadAngle = Vector2.new(18, 18)
	fire.Speed = NumberRange.new(f * 0.45, f * 0.8)
	fire.Acceleration = Vector3.new(0, f * 0.5, 0)
	fire.Drag = 1.5
	fire.Lifetime = NumberRange.new(0.5, 0.8)
	fire.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, f * 0.2, f * 0.05),
		NumberSequenceKeypoint.new(0.35, f * 0.38, f * 0.08),
		NumberSequenceKeypoint.new(1, f * 0.1, f * 0.03),
	})
	fire.Rotation = NumberRange.new(0, 360)
	fire.RotSpeed = NumberRange.new(-60, 60)
	fire.LightEmission = 0.25
	fire.ZOffset = 0.4
	fire.Enabled = true

	-- столб тёмного мультяшного дыма, сносится ветром
	local smoke = emitter(att, TEX.Smoke)
	flipbook(smoke)
	smoke.Rate = 3.5
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.SpreadAngle = Vector2.new(10, 10)
	smoke.Speed = NumberRange.new(f * 0.45, f * 0.65)
	smoke.Acceleration = Vector3.new(f * 0.08, f * 0.1, f * 0.03)
	smoke.Lifetime = NumberRange.new(2.2, 3)
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, f * 0.14, f * 0.03),
		NumberSequenceKeypoint.new(1, f * 0.6, f * 0.1),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Color = ColorSequence.new(Color3.fromRGB(62, 56, 56), Color3.fromRGB(128, 122, 120))
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-15, 15)
	smoke.LightEmission = 0
	smoke.LightInfluence = 0.3
	smoke.ZOffset = -0.3
	smoke.Enabled = true

	-- угольки: крошечные огоньки улетают вверх и гаснут
	local embers = emitter(att, TEX.Puff)
	embers.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	embers.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	embers.Rate = 6
	embers.EmissionDirection = Enum.NormalId.Top
	embers.SpreadAngle = Vector2.new(35, 35)
	embers.Speed = NumberRange.new(f * 0.5, f * 1.1)
	embers.Acceleration = Vector3.new(f * 0.1, f * 0.2, 0)
	embers.Lifetime = NumberRange.new(0.6, 1.2)
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, f * 0.025),
		NumberSequenceKeypoint.new(1, 0),
	})
	embers.LightEmission = 0.6
	embers.ZOffset = 0.5
	embers.Enabled = true

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 60)
	light.Range = f * 1.2
	light.Brightness = 2.5
	light.Shadows = false
	light.Parent = att

	-- гул пламени в каждом очаге (в главном громче)
	sound(att, SFX.FireLoop, 0.55 * scale, { looped = true, pitch = 0.92 + math.random() * 0.16, minDist = 8, maxDist = 180 })

	return made
end

-- points: мировые точки очагов (первая — точка попадания, огонь там сильнее).
function ExplosionVFX.Burn(model: Instance, points: { Vector3 }, duration: number, S: number)
	local host = biggestPart(model)
	if not host then
		return
	end
	local spots: { Instance } = {}
	-- общий фон пожара на корпусе: треск дерева + шум дыма (один на катер)
	local bed = Instance.new("Attachment")
	bed.Name = "BurnSound"
	bed.Parent = host
	bed.WorldPosition = points[1] or host.Position
	local burnS = sound(bed, SFX.BurnLoop, 0.6, { looped = true, fadeIn = 1.2, minDist = 14, maxDist = 220 })
	local smokeS = sound(bed, SFX.SmokeLoop, 0.3, { looped = true, fadeIn = 2.0, minDist = 14, maxDist = 200 })
	task.delay(duration - 1.5, function()
		fadeOut(burnS, 1.5)
		fadeOut(smokeS, 2.5)
	end)
	for i, pt in points do
		local scale = if i == 1 then 1 else 0.7
		-- очаги разгораются не одновременно
		task.delay((i - 1) * 0.35, function()
			if host.Parent then
				for _, inst in fireSpot(host, pt, S, scale) do
					table.insert(spots, inst)
				end
			end
		end)
	end
	-- мерцание света, пока горит
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < duration and host.Parent do
			for _, att in spots do
				local l = att:FindFirstChildOfClass("PointLight")
				if l then
					l.Brightness = 1.8 + math.random() * 1.6
				end
			end
			task.wait(0.08)
		end
		for _, att in spots do
			for _, e in att:GetChildren() do
				if e:IsA("ParticleEmitter") then
					e.Enabled = false
				elseif e:IsA("PointLight") then
					e.Enabled = false
				elseif e:IsA("Sound") then
					fadeOut(e, 1.2)
				end
			end
		end
	end)
end

-- Звук затопления: скрип корпуса, вода, бульканье — висит на корпусе и тонет с ним.
-- Отдельно от Sink: в игре катер топит сервер, а звук всё равно нужен клиенту.
function ExplosionVFX.SinkSound(model: Instance, delay: number, time: number)
	task.delay(delay, function()
		local host = model.Parent and biggestPart(model)
		if host then
			sound(host, SFX.Sink, 0.8, { minDist = 16, maxDist = 280, life = time + 3 })
		end
	end)
end

-- Затопление: крен + уход вниз с ускорением. Плавно, локально на клиенте
-- (для теста без сервера; в игре катер топит PiratePatrolBoat).
function ExplosionVFX.Sink(model: Model, delay: number, time: number)
	local RunService = game:GetService("RunService")
	task.delay(delay, function()
		if not model.Parent then
			return
		end
		local start = model:GetPivot()
		local bb, size = model:GetBoundingBox()
		ExplosionVFX.SinkSound(model, 0, time)
		local depth = size.Y * 1.4 + 4
		local rng = Random.new()
		local pitch = math.rad(rng:NextNumber(12, 20)) * (if rng:NextNumber() < 0.5 then -1 else 1) -- нос/корма вверх
		local roll = math.rad(rng:NextNumber(6, 14)) * (if rng:NextNumber() < 0.5 then -1 else 1)
		local center = bb.Position
		local axes = bb.Rotation
		local t0 = os.clock()
		local conn
		conn = RunService.RenderStepped:Connect(function()
			if not model.Parent then
				conn:Disconnect()
				return
			end
			local a = math.clamp((os.clock() - t0) / time, 0, 1)
			local tilt = 1 - (1 - a) ^ 2 -- крен набирается быстро
			local sink = a ^ 1.7 -- погружение ускоряется
			local bob = math.sin(os.clock() * 2.2) * 0.25 * (1 - a)
			local rot = axes * CFrame.Angles(pitch * tilt, 0, roll * tilt) * axes:Inverse()
			local around = CFrame.new(center) * rot * CFrame.new(-center)
			model:PivotTo(CFrame.new(0, -depth * sink + bob, 0) * around * start)
			if a >= 1 then
				conn:Disconnect()
			end
		end)
	end)
end

function ExplosionVFX.Play(position: Vector3, size: number?, sourceModel: Instance?, blownPart: BasePart?)
	-- взорвавшаяся деталь (бочка/канистра) исчезает в момент вспышки
	if blownPart and blownPart.Parent then
		hideLocally(blownPart)
		blownPart.LocalTransparencyModifier = 1
	end
	local S = size or 16
	local rng = Random.new()

	local anchor = Instance.new("Part")
	anchor.Name = "ExplosionVFX"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(S * 0.6, 0.2, S * 0.6)
	anchor.CFrame = CFrame.new(position - Vector3.new(0, S * 0.4, 0)) -- «земля» под взрывом

	local center = Instance.new("Attachment")
	center.Position = Vector3.new(0, S * 0.4, 0)
	-- случайный наклон: шары и искры каждый раз разлетаются чуть по-разному
	center.Orientation = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(0, 360), rng:NextNumber(-12, 12))
	center.Parent = anchor

	local ground = Instance.new("Attachment")
	ground.Position = Vector3.new(0, 0.15, 0)
	ground.Parent = anchor

	------------------------------------------------------------ 1. burst (центр)
	local burst: { ParticleEmitter } = {}
	for i, tex in TEX.Burst do
		local e = emitter(center, tex)
		flipbook(e)
		e.Lifetime = NumberRange.new(SHEET_TIME + SHEET_OVERLAP)
		e.Size = NumberSequence.new(S)
		e.Rotation = NumberRange.new(0)
		e.LockedToPart = true
		e.ZOffset = 1 + i * 0.01 -- следующий лист поверх предыдущего на стыке
		burst[i] = e
	end

	------------------------------------------------------------ 2. отдельные шары в 3D
	-- Рождаются маленькими в центре вспышки и раздуваются, пока летят:
	-- ничего не «появляется из ниоткуда».
	local puffs = emitter(center, TEX.Puff)
	flipbook(puffs)
	puffs.EmissionDirection = Enum.NormalId.Top
	puffs.SpreadAngle = Vector2.new(110, 110)
	puffs.Speed = NumberRange.new(S * 0.9, S * 1.6)
	puffs.Drag = 5
	puffs.Acceleration = Vector3.new(0, S * 0.25, 0)
	puffs.Lifetime = NumberRange.new(0.9, 1.3)
	puffs.Size = ns3(0, S * 0.06, 0, 0.2, S * 0.3, S * 0.06, 1, S * 0.38, S * 0.08)
	puffs.Rotation = NumberRange.new(0, 360)
	puffs.RotSpeed = NumberRange.new(-40, 40)
	puffs.ZOffset = 0.5

	------------------------------------------------------------ 4. обломки
	local chunks = emitter(center, TEX.Debris)
	chunks.EmissionDirection = Enum.NormalId.Top
	chunks.SpreadAngle = Vector2.new(80, 80)
	chunks.Speed = NumberRange.new(S * 1.4, S * 2.4)
	chunks.Acceleration = Vector3.new(0, -S * 4.5, 0)
	chunks.Drag = 0.6
	chunks.Lifetime = NumberRange.new(0.8, 1.3)
	chunks.Size = ns3(0, S * 0.03, 0, 0.12, S * 0.11, S * 0.04, 0.85, S * 0.09, S * 0.03, 1, 0, 0)
	chunks.Rotation = NumberRange.new(0, 360)
	chunks.RotSpeed = NumberRange.new(-400, 400)
	chunks.LightEmission = 0
	chunks.ZOffset = 1.5

	------------------------------------------------------------ 5. ударная волна
	local shock = emitter(ground, TEX.Shock)
	shock.EmissionDirection = Enum.NormalId.Top
	shock.Speed = NumberRange.new(0.01) -- нужна для VelocityPerpendicular
	shock.Orientation = Enum.ParticleOrientation.VelocityPerpendicular -- лежит на земле
	shock.Lifetime = NumberRange.new(0.45)
	shock.Size = ns(0, S * 0.3, 0.35, S * 1.8, 1, S * 2.4)
	shock.Transparency = ns(0, 0, 0.6, 0.3, 1, 1)
	shock.Color = ColorSequence.new(Color3.fromRGB(255, 236, 190))
	shock.LightEmission = 0.3

	------------------------------------------------------------ 6. дым по земле
	local smoke = emitter(anchor, TEX.Smoke)
	flipbook(smoke)
	smoke.Shape = Enum.ParticleEmitterShape.Disc
	smoke.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	smoke.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	smoke.Speed = NumberRange.new(S * 0.5, S * 0.9)
	smoke.Drag = 2.2
	smoke.Acceleration = Vector3.new(0, S * 0.15, 0)
	smoke.Lifetime = NumberRange.new(1.4, 2.0)
	smoke.Size = ns3(0, S * 0.15, S * 0.05, 0.25, S * 0.42, S * 0.08, 1, S * 0.6, S * 0.1)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-12, 12)
	smoke.LightEmission = 0
	smoke.LightInfluence = 0.25
	smoke.ZOffset = -1

	------------------------------------------------------------ 7. свет
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 70)
	light.Range = S * 2.5
	light.Brightness = 0
	light.Shadows = false
	light.Parent = center

	-- звук взрыва (громкость по размеру, крупнее взрыв — ниже тон)
	sound(center, SFX.Explosion, 1, {
		pitch = math.clamp(1.15 - S / 80, 0.85, 1.1),
		minDist = 20,
		maxDist = 450,
		life = 5,
	})

	------------------------------------------------------------ старт: всё в один кадр
	anchor.Parent = workspace
	Debris:AddItem(anchor, 3 * SHEET_TIME + 3)

	burst[1]:Emit(1)
	puffs:Emit(10)
	if sourceModel and sourceModel.Parent then
		-- обломки из самого объекта + немного мелких горящих кусков
		local ok, err = pcall(ExplosionVFX.SpawnModelDebris, sourceModel, position, S)
		if not ok then
			warn("[ExplosionVFX] model debris failed:", err)
		end
		-- плоские куски-частицы не нужны: обломки уже из самой модели
	else
		chunks:Emit(14)
	end
	shock:Emit(1)
	smoke:Emit(8)
	TweenService:Create(light, TweenInfo.new(0.05), { Brightness = 8 }):Play()

	task.delay(0.05, function()
		TweenService:Create(light, TweenInfo.new(1.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	end)
	for i = 2, #burst do
		task.delay((i - 1) * SHEET_TIME, function()
			burst[i]:Emit(1)
		end)
	end
end

return ExplosionVFX
