--[[
	ПИРАТ И ПЛЕННЫЙ НА ПЕРВОМ ОСТРОВЕ: живая сцена и катсцена.

	Живая сцена идёт по общим серверным часам, поэтому у всех игроков одинакова.
	Катсцена запускается один раз за сессию, когда игрок сам посмотрел на остров:
	пират поднимает клинок, пленный отшатывается, затем следует один удар.
]]
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Scene = require(ReplicatedStorage:WaitForChild("StartCoveCaptiveScene"))
local Assets = ReplicatedStorage:WaitForChild("StartCoveCharacterAssets")
local PirateFace = require(Assets:WaitForChild("PirateFace"))
local PrisonerFace = require(Assets:WaitForChild("PrisonerFace"))
local CoveCrew = require(ReplicatedStorage:WaitForChild("CoveCrew"))
local RadioScene = require(ReplicatedStorage:WaitForChild("PoisonCoveRadioScene"))
local RaidWatch = require(ReplicatedStorage:WaitForChild("RaidWatch"))

local player = Players.LocalPlayer
local ISLAND_NAME = "StartIsle_SCENE"
local LIVE_RANGE = 420      -- дальше камеры живую сцену не считаем
local SEE_RANGE = 1150      -- дальше остров ещё не «замечен»
local SEE_HOLD = 0.45       -- сколько секунд взгляд должен задержаться
local NEAR_FORCE = 170      -- подплыл вплотную, но так и не посмотрел
local CUT_FADE = 0.4
-- sounds/poison_cove/Knee_Stomach.ogg
local KNEE_HIT_SOUND = "rbxassetid://118987207272246"

local island, scene, actors
local startedAt = 0
local cut, fadeFrom, fadeLeft = nil, nil, 0
local played = false
local kneeHit, lastSceneTime
local stationHum, tensionMusic
local cueSounds, stepSounds, lastStepHalf, stationModel = {}, {}, nil, nil
local SoundService = game:GetService("SoundService")
local soundId = require(ReplicatedStorage:WaitForChild("PoisonCoveSounds")).id
-- { время сцены, имя звука, кто издаёт, громкость, скорость }
local SOUND_CUES = {
	{ 11.07, "Gear_Rustle", "captive", 0.36, 1.12 },
	{ 11.66, "Step_Grass_2", "pirate", 0.42, 0.91 },
	{ 16.8, "Gear_Rustle", "captive", 0.52, 1.08 },
	{ Scene.ThroatTime - 0.24, "Sword_Swish", "pirate", 0.29, 1.23 },
	{ 20.63, "Gear_Rustle", "pirate", 0.26, 1.06 },
	{ Scene.KickTime - 0.19, "Kick_Whoosh", "pirate", 0.33, 1.12 },
	{ Scene.KickTime, "Impact_Boom", "screen", 0.68 },
	{ Scene.KickTime + 0.25, "Body_Fall", "captive", 0.52 },
	{ Scene.KickTime + 0.43, "Step_Grass_1", "pirate", 0.49, 0.94 },
}
local gearRustle
local flowLoops = {}

local V = Vector3.new
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function flat(v) return V(v.X, 0, v.Z) end

------------------------------------------------------------------------
-- ТОЧКИ КАДРА
------------------------------------------------------------------------
local envParams = RaycastParams.new()
envParams.FilterType = Enum.RaycastFilterType.Include

local function frameData()
	local strike = flat(scene.captive.root.Position - scene.pirate.root.Position)
	strike = strike.Magnitude > 0.01 and strike.Unit or scene.anchor.LookVector
	return {
		throat = scene.fit.throatPoint, impact = scene.fit.kickPoint,
		strike = strike,
		anchor = scene.anchor,
		wide = scene.pirate.skin, -- новая модель пирата шире, в треуголке
	}
end

-- Камера не должна уходить в скалу, землю или станцию.
local function safe(pos, look)
	local d = pos - look
	if d.Magnitude < 0.1 then return pos end
	local hit = workspace:Raycast(look, d, envParams)
	if hit then return hit.Position - d.Unit * 0.7 end
	return pos
end

------------------------------------------------------------------------
-- МОНТАЖ: { длительность, с какого времени сцены, скорость сцены, кадр }
------------------------------------------------------------------------
-- Положение камеры задано в системе координат пленного. Перевод взгляда
-- и рывок корпуса проходят внутри кадра, без поворота камеры вслед за головой.
local function approach(f, a)
	local e = smooth(a)
	local focus = f.anchor * V(-0.28, 2.35, -1.71)
	return f.anchor * V(-15.9 + e*2.7, 6.83 - e*1.74, -1.52 - e*0.93), focus, 46
end
local function struggle(f, a)
	local e = smooth(a)
	local focus = f.anchor * V(-0.06, 1.77 + e*0.28, -1.64)
	-- Прежняя точка попадает внутрь новой модели пирата: снимаем сбоку.
	if f.wide then return f.anchor * V(-5.4 + e*0.5, 3.4 - e*0.3, -1.0 - e*0.5), focus + V(0, 0.7, 0), 44 end
	return f.anchor * V(-1.28 - e*0.44, 5.85 - e*0.42, -3.48 + e*0.32), focus, 48
end
local function bladeRise(f, a)
	local e = smooth(a)
	local target = f.anchor * V(0.65, 3.27, -1.7)
	return target + f.anchor:VectorToWorldSpace(V(-9.42 + e * 1.18, 0.34 - e * 0.8, -2.45 - e * 0.86)), target, 46
end
local function edge(f, a)
	local focus = f.throat + V(0, 0.68, 0)
	return focus + f.anchor:VectorToWorldSpace(V(-4.13 + a * 0.75, 0.12 - a * 0.26, -3.76)), focus, 36
end
local function strike(f, a)
	local focus = f.impact - f.strike * 0.94 + V(0, 1.59, 0)
	-- На стороне клинка, немного за плечом пленного. Сапог не скрыт за его руками.
	local e = smooth(a)
	local offset = f.anchor:VectorToWorldSpace(V(-4.84 + 2.75 * e, -0.23 - 0.66 * e, -8.65 + 0.43 * e))
	return focus + offset, focus, 51
end
local function reaction(f, a)
	local e = smooth(a)
	local focus = f.anchor * V(-0.22, 2.43 + e*0.38, -0.57)
	return f.anchor * V(-1.84 + e*0.5, 2.47 + e*0.29, -6.68 + e*0.42), focus, 42
end
-- Подход, попытка освободиться, клинок и отвод. Склейка пропускает
-- переступание вокруг пленного, замах и ответная реакция идут непрерывно.
local SHOTS = {
	{ 1.80, 14.80, 1, approach },
	{ 1.28, 16.60, 1, struggle },
	{ 1.90, 17.88, 1, bladeRise },
	{ 1.58, Scene.ThroatTime + 0.38, 1, edge },
	{ 1.58, Scene.KickTime - 0.88, 1, strike, impact = true },
	{ 1.30, Scene.KickTime + 0.70, 1, reaction },
}
local TOTAL = 0
for _, s in ipairs(SHOTS) do TOTAL += s[1] end

-- Зарезервировано под чистовую озвучку. Время от начала монтажа, звук, актёр, громкость, скорость.
local VOICE_LINES = {}
local voiceSounds = {}
-- Рот двигается только пока актёр действительно говорит.
local function isSpeaking(actorIndex)
	for i, line in ipairs(VOICE_LINES) do
		local sound = voiceSounds[i]
		if sound and sound.IsPlaying and (actorIndex == nil or line[3] == actorIndex) then return true end
	end
	return false
end

-- Где сейчас монтаж: номер кадра, доля кадра и время сцены.
local function timeline(t)
	local at = 0
	for i, s in ipairs(SHOTS) do
		if t < at + s[1] then
			local into = t - at
			return i, into / s[1], s[2] + into * s[3]
		end
		at += s[1]
	end
	local last = SHOTS[#SHOTS]
	return #SHOTS, 1, last[2] + last[1] * last[3]
end

------------------------------------------------------------------------
-- ЖИВАЯ СЦЕНА
------------------------------------------------------------------------
local function snapshot()
	local out = {}
	for i, rig in ipairs({ scene.pirate, scene.captive }) do
		local q = {}
		for part, j in pairs(rig.j) do q[part] = j.piv:Inverse() * j.m.C0 * j.basis:Inverse() end
		out[i] = { root = rig.root.CFrame, pose = q }
	end
	return out
end

local function startFade()
	fadeFrom, fadeLeft = snapshot(), CUT_FADE
end

-- Звук ровно в момент удара: ловим переход времени сцены через точку удара.
-- Большой прыжок времени (монтажная склейка, начало цикла) ударом не считается.
local function playKneeHit(sceneTime)
	local last = lastSceneTime
	lastSceneTime = sceneTime
	if not last or sceneTime <= last or (not cut and sceneTime - last >= 0.5) then return end
	if kneeHit and last < Scene.KickTime and sceneTime >= Scene.KickTime and not (cut and cut.fired.knee) then
		if cut then cut.fired.knee = true end
		kneeHit.TimePosition = 0
		kneeHit:Play()
	end
	for i, cue in ipairs(SOUND_CUES) do
		-- Экранные звуки только для катсцены.
		if last < cue[1] and sceneTime >= cue[1] and not (cut and cut.fired[i]) and (cue[3] ~= "screen" or cut) then
			if cut then cut.fired[i] = true end
			local sound = cueSounds[i]
			if sound then
				sound.TimePosition = 0
				sound:Play()
			end
		end
	end
end

local function playStep(pirate)
	if not pirate.gait or pirate.gait < 0.4 then
		lastStepHalf = nil
		return
	end
	local half = math.floor(pirate.stride * 2)
	if lastStepHalf and half ~= lastStepHalf and #stepSounds > 0 then
		local sound = stepSounds[math.random(#stepSounds)]
		sound.PlaybackSpeed = 0.92 + math.random() * 0.16
		sound.Volume = 0.5 * pirate.gait
		sound.TimePosition = 0
		sound:Play()
		if gearRustle and math.random() < 0.35 then
			gearRustle.TimePosition = 0
			gearRustle:Play()
		end
	end
	lastStepHalf = half
end

local function applyFrame(sceneTime, dt)
	playKneeHit(sceneTime)
	local p, c = scene:evaluate(sceneTime, os.clock())
	playStep(p)
	local running = stationModel and stationModel:GetAttribute("PoisonFlowEnabled") ~= false
	if stationHum then
		stationHum.Volume += ((running and 0.55 or 0) - stationHum.Volume) * (1 - math.exp(-dt / 0.6))
	end
	for _, loop in ipairs(flowLoops) do
		loop.sound.Volume += ((running and loop.volume or 0) - loop.sound.Volume) * (1 - math.exp(-dt / 0.6))
	end
	if cut and tensionMusic then
		local duck = (sceneTime >= Scene.KickTime - 0.35 and sceneTime < Scene.KickTime + 0.09)
			or (sceneTime >= Scene.ThroatTime - 0.28 and sceneTime < Scene.ThroatTime + 0.32)
		local level = duck and 0.03 or (isSpeaking() and 0.16 or 0.3)
		tensionMusic.Volume += (level - tensionMusic.Volume) * (1 - math.exp(-dt / (duck and 0.065 or 0.16)))
	end
	local results = { p, c }
	local s = 1
	if fadeLeft > 0 and fadeFrom then
		fadeLeft = math.max(0, fadeLeft - dt)
		s = smooth(1 - fadeLeft / CUT_FADE)
	end
	local now = workspace:GetServerTimeNow()
	for i, actor in ipairs(actors) do
		local r = results[i]
		local root, q = r.root, r.pose
		if s < 1 then
			local a, mixed = fadeFrom[i], {}
			for part, cf in pairs(q) do mixed[part] = a.pose[part]:Lerp(cf, s) end
			root, q = a.root:Lerp(root, s), mixed
		end
		scene.apply(actor.rig, root, q)
		actor.face.Expression(actor.gui, r.emotion, now, cut ~= nil and isSpeaking(i))
	end
end

-- ВНЕ СЦЕНЫ: тревога, бой и смерть пирата, освобождение пленного.
-- Пирата двигает физика сервера; клиент берёт его настоящий корень и ставит позу из
-- пака анимаций (PirateAnimPack, собран в Blender): шаг и бег по скорости, удары и
-- вздрагивание поверх бега, тревога, смерть, выход из воды, поиск.
local CP = Scene.CaptivePoses
local PP = Scene.PiratePoses
local Anim = require(ReplicatedStorage:WaitForChild("PirateAnimator"))
local free = { speed = 0, phase = 0 }
local ATTACK_CLIPS = { "attack_overhead", "attack_slash", "attack_thrust" }
local STATE_CLIP = { Radio = "alarm", Dead = "death", Recover = "climb" }
local function envelope(t, len, fadeIn, fadeOut)
	return smooth(t / fadeIn) * (1 - smooth((t - (len - fadeOut)) / fadeOut))
end
local function pirateFaceFor(state, since)
	if state == "Dead" then return "Dead", false end
	if state == "Radio" then
		if since < 0.6 then return "Surprised", false end
		return "Fear", since > 2.0 and since < 3.8
	elseif state == "Flee" then
		return "Fear", since > 0.3 and since < 3.8
	end
	return "Effort", false
end
local function captiveTargetPose(cm, now)
	if cm:GetAttribute("Freed") then return CP.freeStand end
	local at = cm:GetAttribute("FreeAt")
	if at then
		local t = now - at
		if t < 1.7 then return CP.freeCut elseif t < 2.4 then return CP.freeHands
		elseif t < 3.0 then return CP.freeReach elseif t < 4.3 then return CP.freeRise end
		return CP.freeStand
	end
	return CP.cower
end
-- Ходьба и бег по скорости: шаг от 1 ст/с, бег от 8.5 (пират ходит 7, бегает 15).
-- Фаза цикла идёт от пройденного пути, поэтому стопы не скользят.
local function locomotion(state, moved, scale, clock)
	local speed = free.speed
	local walkW = math.clamp((speed - 0.8) / 3, 0, 1)
	local runW = math.clamp((speed - 8.5) / 4.5, 0, 1)
	local runClip = state == "Flee" and "run_radio" or "run"
	local cycle = (Anim.cycle("walk") + (Anim.cycle(runClip) - Anim.cycle("walk")) * runW) * scale
	free.phase = (free.phase + moved / cycle) % 1
	local base = Anim.sample("idle", clock, scale)
	base = Anim.mix(base, Anim.sample("walk", free.phase, scale), walkW)
	local run = Anim.sample(runClip, free.phase, scale)
	base = Anim.mix(base, run, runW)
	if state == "Flee" then
		-- рация у уха, даже если на миг остановился
		base = Anim.mix(base, run, 1, { ["Left Arm"] = true, Head = true })
	end
	return base, walkW
end
local function applyFree(dt)
	local pm, cm = scene.pirate.model, scene.captive.model
	local rig = actors[1].rig
	local now = workspace:GetServerTimeNow()
	local clock = os.clock()
	local state = pm:GetAttribute("PirateState") or "Scene"
	local since = now - (pm:GetAttribute("PirateStateAt") or now)
	local scale = free.scale or Anim.scaleOf(rig)
	free.scale = scale
	local rootCF = rig.root.CFrame
	local moved = free.lastPos and flat(rootCF.Position - free.lastPos).Magnitude or 0
	free.lastPos = rootCF.Position
	if moved > 6 then moved = 0 end -- скачок корня (смена якоря), а не шаг
	free.speed += (moved / math.max(dt, 1e-3) - free.speed) * (1 - math.exp(-dt * 10))

	local target, gait
	local clipName = STATE_CLIP[state]
	if clipName then
		target, gait = Anim.sample(clipName, since, scale), 0
		if state == "Dead" then
			-- Клип рассчитан на стандартный R6: лёжа туловище кладём ровно на землю под
			-- пиратом, как бы высоко или низко ни застыл его корень.
			if not free.deadGround then
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Include
				local list = {}
				local isl = pm.Parent and pm.Parent.Parent
				for _, n in ipairs({ "Ground", "Shore", "Interior" }) do
					local g = isl and isl:FindFirstChild(n)
					if g then table.insert(list, g) end
				end
				params.FilterDescendantsInstances = list
				local hit = workspace:Raycast(rootCF.Position + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), params)
				local last = Anim.sample("death", Anim.length("death"), scale)
				local torsoDepth = (rig.j.Torso and rig.j.Torso.size.Z or 1) * 0.5
				free.deadGround = hit and (hit.Position.Y + torsoDepth + 0.05 - (rootCF.Position.Y + last.Torso.off.Y)) or 0
			end
			local k = math.clamp(since / 1.0, 0, 1)
			target.Torso = { rot = target.Torso.rot, off = target.Torso.off + Vector3.new(0, free.deadGround * k * k, 0) }
		end
	else
		target, gait = locomotion(state, state == "Dead" and 0 or moved, scale, clock)
		if state == "Search" then
			-- осматривается: стоя — весь клип, на ходу — только голова
			local look = Anim.sample("search", clock, scale)
			target = free.speed < 1.2 and Anim.mix(target, look, 1) or Anim.mix(target, look, 1, { Head = true })
		end
	end
	-- Удар поверх бега: руки, голова и поворот корпуса из клипа, ноги бегут дальше.
	local attackAt = pm:GetAttribute("AttackAt")
	if state == "Combat" and attackAt then
		local name = ATTACK_CLIPS[pm:GetAttribute("AttackKind") or 1] or ATTACK_CLIPS[1]
		local t = now - attackAt
		local len = Anim.length(name)
		if t >= 0 and t < len then
			target = Anim.layerUpper(target, name, t, scale, envelope(t, len, 0.08, 0.15))
		end
	end
	local hurt = now - (pm:GetAttribute("HurtAt") or -9)
	if state ~= "Dead" and hurt >= 0 and hurt < Anim.length("hurt") then
		target = Anim.layerUpper(target, "hurt", hurt, scale, envelope(hurt, Anim.length("hurt"), 0.05, 0.12))
	end
	-- Смена состояния: короткий переход из прежней позы.
	if free.state ~= state then
		free.state, free.fromAt, free.from = state, clock, free.pose
	end
	local pose = target
	if free.from then
		local k = smooth((clock - free.fromAt) / (state == "Radio" and 0.12 or 0.25))
		if k < 1 then pose = Anim.mix(free.from, target, k) else free.from = nil end
	end
	free.pose = pose
	Anim.apply(rig, pose)

	-- Пленный — как раньше, позами сцены.
	free.c = Scene.blend(free.c or CP.watch, captiveTargetPose(cm, now), 1 - math.exp(-dt * 5))
	local _, cpose = scene:evaluateFree(PP.guard, rootCF, free.c, clock, 0, 0, 0, nil)
	playStep({ gait = gait, stride = free.phase })
	local pirateFace, pirateTalk = pirateFaceFor(state, since)
	local freeAt = cm:GetAttribute("FreeAt")
	local ft = freeAt and now - freeAt or -1
	local captiveFace = cm:GetAttribute("Freed") and "Happy" or (ft >= 2.4 and "Relieved" or (ft >= 0 and "Surprised" or "Fear"))
	local captiveTalk = ft >= 4.4 and ft < 7.3
	scene.apply(actors[2].rig, cpose.root, cpose.pose)
	actors[1].face.Expression(actors[1].gui, pirateFace, now, pirateTalk)
	actors[2].face.Expression(actors[2].gui, captiveFace, now, captiveTalk)
end

local function bindIsland(model)
	local folder = model:WaitForChild("StartCoveActors", 60)
	if not folder then return end
	local pm, cm = folder:WaitForChild("Pirate_StationKeeper", 60), folder:WaitForChild("Captive_Prisoner", 60)
	if not (pm and cm) then return end
	for _, m in ipairs({ pm, cm }) do
		for _, name in ipairs({ "HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }) do
			m:WaitForChild(name, 60)
		end
		-- у прежних моделей лицо на FaceCarrier, у новых — накладка FacePlate
		for _ = 1, 600 do
			if m:FindFirstChild("FaceCarrier") or (m:FindFirstChild("FacePlate") and m:FindFirstChild("Skin_Head")) then break end
			task.wait(0.1)
		end
		for _ = 1, 600 do
			local n = 0
			for _, d in ipairs(m:GetDescendants()) do if d:IsA("Motor6D") and d.Part0 and d.Part1 then n += 1 end end
			if n >= 6 then break end
			task.wait(0.1)
		end
	end
	while not pm:FindFirstChild("RightGrip", true) do task.wait(0.1) end
	while model:GetAttribute("CaptiveSceneStartedAt") == nil do task.wait(0.1) end
	if not model.Parent then return end

	local list = {}
	for _, name in ipairs({ "Ground", "Interior", "Rocks", "Shore", "PoisonStation_Connected" }) do
		local f = model:FindFirstChild(name)
		if f then table.insert(list, f) end
	end
	envParams.FilterDescendantsInstances = list

	startedAt = model:GetAttribute("CaptiveSceneStartedAt")
	scene = Scene.new(pm, cm, model)
	local function actor(rig, m, role, old, emotion)
		if CoveCrew.isNew(m) then return { rig = rig, face = CoveCrew.face(m, role) } end
		return { rig = rig, face = old, gui = old.Face(m.Head, { Adornee = m.FaceCarrier, Emotion = emotion }) }
	end
	actors = {
		actor(scene.pirate, pm, "Pirate", PirateFace, "Focused"),
		actor(scene.captive, cm, "Captive", PrisonerFace, "Sad"),
	}
	if kneeHit then kneeHit:Destroy() end
	kneeHit = Instance.new("Sound")
	kneeHit.Name = "KneeHit"
	kneeHit.SoundId = KNEE_HIT_SOUND
	kneeHit.Volume = 0.9
	kneeHit.RollOffMode = Enum.RollOffMode.InverseTapered
	kneeHit.RollOffMinDistance = 14
	kneeHit.RollOffMaxDistance = 110
	kneeHit.Parent = cm.Torso
	local function oneShot(name, parent, volume, minDist, maxDist)
		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = soundId(name)
		sound.Volume = volume
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = minDist
		sound.RollOffMaxDistance = maxDist
		sound.Parent = parent
		return sound
	end
	local function flatSound(name, volume)
		local sound = Instance.new("Sound")
		sound.Name = "PoisonCove_" .. name
		sound.SoundId = soundId(name)
		sound.Volume = volume
		sound.Parent = SoundService
		return sound
	end
	for _, old in ipairs(SoundService:GetChildren()) do
		if old:IsA("Sound") and old.Name:sub(1, 11) == "PoisonCove_" then old:Destroy() end
	end
	local cueParents = { pirate = pm["Right Arm"], captive = cm.Torso, pirateVoice = pm.Head, captiveVoice = cm.Head }
	cueSounds = {}
	for i, cue in ipairs(SOUND_CUES) do
		cueSounds[i] = cue[3] == "screen" and flatSound(cue[2], cue[4]) or oneShot(cue[2], cueParents[cue[3]], cue[4], 12, 90)
		cueSounds[i].PlaybackSpeed = cue[5] or 1
	end
	gearRustle = oneShot("Gear_Rustle", pm.HumanoidRootPart, 0.3, 8, 50)
	stepSounds = {}
	for i = 1, 3 do stepSounds[i] = oneShot("Step_Grass_" .. i, pm.HumanoidRootPart, 0.5, 8, 60) end
	local station = model:FindFirstChild("PoisonStation_Connected")
	local body = station and (station:FindFirstChild("MainBarrel", true) or station:FindFirstChildWhichIsA("BasePart", true))
	if body and body:IsA("BasePart") then
		stationHum = oneShot("Station_Hum", body, 0, 18, 170)
		stationHum.Looped = true
		stationModel = station
		stationHum:Play()
	end
	voiceSounds = {}
	for i, line in ipairs(VOICE_LINES) do
		voiceSounds[i] = flatSound(line[2], line[4])
		voiceSounds[i].PlaybackSpeed = line[5] or 1
	end
	tensionMusic = flatSound("Tension_Music", 0)
	tensionMusic.Looped = true
	local preload = { kneeHit, tensionMusic }
	for _, list in ipairs({ cueSounds, voiceSounds }) do
		for _, sound in ipairs(list) do table.insert(preload, sound) end
	end
	task.spawn(function()
		pcall(function() game:GetService("ContentProvider"):PreloadAsync(preload) end)
	end)
	local function worldLoop(name, parent, volume, minDist, maxDist)
		local sound = oneShot(name, parent, volume, minDist, maxDist)
		sound.Looped = true
		sound:Play()
		return sound
	end
	flowLoops = {}
	local function coupling(name)
		local item = station and station:FindFirstChild(name, true)
		return item and (item:IsA("BasePart") and item or item:FindFirstChildWhichIsA("BasePart", true))
	end
	for _, spec in ipairs({
		{ "Pipe_Flow", "Left_MetalCoupling_03", 0.4, 10, 70 }, { "Pipe_Flow", "Right_MetalCoupling_03", 0.4, 10, 70 },
		{ "Poison_Splash", "Left_MetalCoupling_07", 0.55, 16, 130 }, { "Poison_Splash", "Right_MetalCoupling_07", 0.55, 16, 130 },
		{ "Acid_Water", "Left_MetalCoupling_07", 0.35, 25, 170 }, { "Acid_Water", "Right_MetalCoupling_07", 0.35, 25, 170 },
	}) do
		local part = coupling(spec[2])
		if part then
			table.insert(flowLoops, { sound = worldLoop(spec[1], part, 0, spec[4], spec[5]), volume = spec[3] })
		end
	end
	local markers = model:FindFirstChild("Markers")
	local beach, center = markers and markers:FindFirstChild("BeachLanding"), markers and markers:FindFirstChild("CutsceneTarget")
	if beach then worldLoop("Ocean_Surf", beach, 0.45, 30, 220) end
	if center then
		worldLoop("Wind_Palms", center, 0.3, 35, 170)
		worldLoop("Gulls", center, 0.22, 45, 240)
	end
	island = model
end

------------------------------------------------------------------------
-- КАТСЦЕНА
------------------------------------------------------------------------
local ui

local function buildUi(onSkip)
	local playerGui = player:WaitForChild("PlayerGui")
	local stale = playerGui:FindFirstChild("PoisonCoveCutsceneGui")
	if stale then stale:Destroy() end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PoisonCoveCutsceneGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 500
	local function bar(anchorY)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, anchorY)
		f.Position = UDim2.fromScale(0, anchorY)
		f.Size = UDim2.fromScale(1, 0)
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		f.Parent = gui
		return f
	end
	local bars = { bar(0), bar(1) }
	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -24, 1, -18)
	skip.Size = UDim2.fromOffset(150, 38)
	skip.BackgroundTransparency = 1
	skip.Font = Enum.Font.GothamBold
	skip.Text = "Пропустить ›"
	skip.TextSize = 18
	skip.TextColor3 = Color3.fromRGB(235, 235, 235)
	skip.TextStrokeTransparency = 0.5
	skip.Visible = false
	skip.ZIndex = 2
	skip.Parent = gui
	local skipConnection = skip.Activated:Connect(onSkip)
	gui.Parent = playerGui
	for _, b in ipairs(bars) do
		TweenService:Create(b, TweenInfo.new(0.35), { Size = UDim2.fromScale(1, 0.105) }):Play()
	end
	return { gui = gui, bars = bars, skip = skip, skipConnection = skipConnection }
end

local CAMERA_BIND = "PoisonCoveCamera"
local BLOCK_ACTION = "PoisonCoveBlockMove"

local function setHud(hidden, state)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then return end
	if hidden then
		for _, g in ipairs(pg:GetChildren()) do
			if g:IsA("ScreenGui") and g.Enabled and g.Name ~= "PoisonCoveCutsceneGui" then
				g.Enabled = false
				state[g] = true
			end
		end
	else
		for g in pairs(state) do
			if g.Parent then g.Enabled = true end
		end
	end
end

-- Часть HUD включает себя сама, поэтому держим его скрытым всю катсцену.
local function keepHudHidden(c)
	if os.clock() < (c.hudCheck or 0) then return end
	c.hudCheck = os.clock() + 0.2
	setHud(true, c.hud)
end

local function finish()
	if not cut then return end
	local c = cut
	cut = nil
	RunService:UnbindFromRenderStep(CAMERA_BIND)
	ContextActionService:UnbindAction(BLOCK_ACTION)
	lastSceneTime = nil
	if scene then startFade() end
	for _, sound in ipairs(voiceSounds) do sound:Stop() end
	if (c.poseTime or 0) < TOTAL then
		for _, sound in ipairs(cueSounds) do sound:Stop() end
		if kneeHit then kneeHit:Stop() end
	end
	local missionIsland = island
	if tensionMusic then
		local music = tensionMusic
		TweenService:Create(music, TweenInfo.new(0.8), { Volume = 0 }):Play()
		task.delay(0.9, function() if not cut then music:Stop() end end)
	end
	-- Сохраняем полосы, выключенный HUD и исходный ракурс до конца звонка.
	local callUi = ui
	callUi.skipConnection:Disconnect()
	ui = nil
	if missionIsland and missionIsland.Parent then
		RadioScene.play({
			setHud = setHud, hud = c.hud, ui = callUi, fov = c.fov, home = c.rel, soundId = soundId,
			islandPos = function()
				return missionIsland.Parent and missionIsland:GetPivot().Position or nil
			end,
			onDone = function()
				if not missionIsland.Parent or island ~= missionIsland then return end
				local remote = ReplicatedStorage:FindFirstChild("PoisonCoveMissionStart")
				if remote then remote:FireServer() end
				RadioScene.startMission(soundId, function() return missionIsland.Parent ~= nil end)
			end,
		})
	else
		_G.CutsceneScreenGui = nil
		setHud(false, c.hud)
		local cam = workspace.CurrentCamera
		cam.CFrame = c.hrp.Parent and c.hrp.CFrame * c.rel or c.origin
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = c.fov
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then cam.CameraSubject = hum end
		if callUi then callUi.gui:Destroy() end
		workspace:SetAttribute("PoisonCoveCutscenePlaying", false)
	end
end

local function shotFrame(c, index, alpha, f)
	local shot = SHOTS[index]
	local pos, look, fov = shot[4](f, alpha)
	do
		-- Препятствие укорачивает дистанцию сглаженно: луч, задевающий край скалы,
		-- не должен дёргать камеру туда-обратно от кадра к кадру.
		local offset = pos - look
		local wanted = (safe(pos, look) - look).Magnitude
		local now = os.clock()
		if c.reachShot ~= index then
			c.reachShot, c.reach = index, wanted
		else
			local tau = wanted < c.reach and 0.06 or 0.4
			c.reach += (wanted - c.reach) * (1 - math.exp(-math.max(0, now - c.reachAt) / tau))
		end
		c.reachAt = now
		if offset.Magnitude > 0.01 then pos = look + offset.Unit * math.min(c.reach, offset.Magnitude) end
	end
	if shot.impact then
		-- Один короткий толчок вдоль удара с плавным возвратом.
		local since = shot[2] + alpha * shot[1] * shot[3] - Scene.KickTime
		local impulse = smooth(since / 0.045) * (1 - smooth((since - 0.045) / 0.19))
		look += (f.strike * 0.15 + V(0, 0.075, 0)) * impulse
		fov -= 2.4 * impulse
	end
	return CFrame.lookAt(pos, look), fov
end

local function play()
	if cut or played or not scene then return end
	local cam = workspace.CurrentCamera
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (cam and hrp) then return end
	played = true
	lastSceneTime = nil
	fadeLeft, fadeFrom = 0, nil
	cut = {
		fov = cam.FieldOfView, hud = {}, fired = {},
		rel = hrp.CFrame:ToObjectSpace(cam.CFrame), hrp = hrp, origin = cam.CFrame,
	}
	-- У дальних актёров ещё может быть исходная поза. Сначала выставляем
	-- суставы, затем на следующем шаге симуляции открываем первый план.
	applyFrame(SHOTS[1][2], 0)
	workspace:SetAttribute("PoisonCoveCutscenePlaying", true)
	ui = buildUi(finish)
	_G.CutsceneScreenGui = ui.gui -- кнопки HUD сами прячутся, пока этот экран включён
	setHud(true, cut.hud)
	task.delay(0.65, function() if ui and cut then ui.skip.Visible = true end end)
	cam.CameraType = Enum.CameraType.Scriptable
	if tensionMusic then
		tensionMusic.Volume = 0
		tensionMusic.TimePosition = 0
		tensionMusic:Play()
	end
	ContextActionService:BindActionAtPriority(BLOCK_ACTION, function() return Enum.ContextActionResult.Sink end, false,
		Enum.ContextActionPriority.High.Value, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump)

	RunService:BindToRenderStep(CAMERA_BIND, Enum.RenderPriority.Camera.Value + 1, function()
		local c = cut
		if not c then return end
		-- Берём время уже выставленной позы, в том числе на склейке перед ударом.
		local t = c.poseTime
		if t == nil then return end -- ждём первый PreSimulation перед сменой плана
		if t >= TOTAL then finish() return end
		if not island or not island.Parent then finish() return end
		keepHudHidden(c)
		local index, alpha = timeline(t)
		local f = frameData()
		cam.CFrame, cam.FieldOfView = shotFrame(c, index, alpha, f)
	end)
end

-- Игрок посмотрел на остров: точка в кадре, близко к центру и ничем не закрыта.
local function looksAtIsland(cam)
	local markers = island:FindFirstChild("Markers")
	local mark = markers and markers:FindFirstChild("CutsceneTarget")
	local target = mark and mark.Position or island:GetPivot().Position
	local origin = cam.CFrame.Position
	local dist = (target - origin).Magnitude
	if dist > SEE_RANGE then return false, dist end
	local p, onScreen = cam:WorldToViewportPoint(target)
	if not onScreen or p.Z <= 0 then return false, dist end
	local size = cam.ViewportSize
	if math.abs(p.X / size.X - 0.5) > 0.33 or math.abs(p.Y / size.Y - 0.5) > 0.38 then return false, dist end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { island, player.Character }
	params.IgnoreWater = true
	return workspace:Raycast(origin, target - origin, params) == nil, dist
end

local seen, watchClock = 0, 0
local function watch(dt)
	watchClock += dt
	if watchClock < 0.1 then return end
	local step = watchClock
	watchClock = 0
	local cam = workspace.CurrentCamera
	if played or not cam or cam.CameraType ~= Enum.CameraType.Custom then return end
	-- Never take the camera away from the deck readiness check.
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if gui and gui:FindFirstChild("DestinationLoadingScreen") then
		seen = 0
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	if RaidWatch.active() then seen = 0 return end
	local looking, dist = looksAtIsland(cam)
	seen = looking and seen + step or 0
	if seen >= SEE_HOLD or dist < NEAR_FORCE then play() end
end

RunService.PreSimulation:Connect(function(dt)
	if not (scene and island and island.Parent) then
		if scene and island and not island.Parent then
			scene, island, actors = nil, nil, nil
			finish()
		end
		return
	end
	if cut then
		local now = os.clock()
		cut.t0 = cut.t0 or now
		local t = workspace:GetAttribute("PoisonCoveCutsceneTime") or (now - cut.t0)
		cut.poseTime = t
		local _, _, sceneTime = timeline(math.min(t, TOTAL - 0.001))
		for i, line in ipairs(VOICE_LINES) do
			local key = "voice" .. i
			if t >= line[1] and not cut.fired[key] then
				cut.fired[key] = true
				if voiceSounds[i] then voiceSounds[i]:Play() end
			end
		end
		applyFrame(sceneTime, dt)
		return
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - scene.anchor.Position).Magnitude < LIVE_RANGE then
		local state = scene.pirate.model:GetAttribute("PirateState")
		if state and state ~= "Scene" then
			applyFree(dt)
			free.wasFree = true
		else
			if free.wasFree then
				free.wasFree = false
				startFade()
			end
			free.c, free.lastPos, free.pose, free.from, free.state, free.deadGround = nil, nil, nil, nil, nil, nil
			applyFrame((workspace:GetServerTimeNow() - startedAt) % Scene.Length, dt)
		end
	end
	watch(dt)
end)

local function consider(child)
	if child.Name == ISLAND_NAME and child:IsA("Model") and child ~= island then
		task.spawn(bindIsland, child)
	end
end
workspace.ChildAdded:Connect(consider)
for _, child in ipairs(workspace:GetChildren()) do consider(child) end

workspace:GetAttributeChangedSignal("PoisonCoveCutsceneForce"):Connect(function()
	if RunService:IsStudio() and workspace:GetAttribute("PoisonCoveCutsceneForce") then
		played = false
		play()
	end
end)
