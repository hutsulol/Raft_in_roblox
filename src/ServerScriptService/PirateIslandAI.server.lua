--[[
	ПИРАТЫ ЛАГЕРЯ: поведение и анимации.

	Решения отряда — в PirateIslandBrain. Здесь собираем наблюдения, проверяем
	проходимость, ведём Humanoid и наносим урон после проверки линии удара.

	АНИМАЦИИ — СВОИ КЛИПЫ, БЕЗ ПУБЛИКАЦИИ. Сервер называет клип, поза считается
	У КАЖДОГО КЛИЕНТА (PirateIslandAnim.client): Motor6D.Transform с сервера не
	реплицируется. Ассеты по AnimationId в неопубликованном плейсе не грузятся, а
	этот путь работает всегда — им же анимирован экипаж катеров.

	Клетку открывает смерть гарнизона: пока жив хоть один пират, семья сидит.
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")
local Workspace         = game:GetService("Workspace")

local Garrison = require(script.Parent:WaitForChild("IslandGarrison"))
local Defs = require(ReplicatedStorage:WaitForChild("PirateIslandDefs"))
local CrewClips = require(ReplicatedStorage:WaitForChild("CrewClips"))
local C = Defs.COMBAT
local Brain = require(script.Parent:WaitForChild("PirateIslandBrain"))
local Tactics = require(script.Parent:WaitForChild("PirateTactics"))
local PirateBomb = require(script.Parent:WaitForChild("PirateBomb"))
-- «Пиратскую базу» ведёт свой отрядный ИИ: роли, связь, укрытия (BastionSquad)
local BastionCrew = require(script.Parent:WaitForChild("BastionCrew"))

-- ── анимация ──
-- ⚠️ СЕРВЕР ТОЛЬКО НАЗЫВАЕТ КЛИП, ПОЗУ СЧИТАЕТ КЛИЕНТ.
-- Motor6D.Transform, записанный на сервере, клиентам НЕ реплицируется — его шлёт
-- только Animator. Поэтому поза, посчитанная тут, была бы видна одному серверу, и
-- со стороны игрока пираты стояли бы столбами (что и происходило).
-- Здесь мы пишем в атрибуты имя клипа и момент старта, а PirateIslandAnim.client
-- у каждого игрока проигрывает его локально из той же таблицы.
local function setClip(model, name, once)
	if not name or not CrewClips.has(name) then return end
	if once then
		model:SetAttribute("ClipOnce", name)
		model:SetAttribute("ClipOnceT", workspace:GetServerTimeNow())
	elseif model:GetAttribute("Clip") ~= name then
		model:SetAttribute("Clip", name)
		model:SetAttribute("ClipT", workspace:GetServerTimeNow())
	end
end

-- Набор клипов по оружию: у сабли и револьвера разные простой, ходьба и удар.
local function clipSet(model)
	return Defs.ANIM[model:GetAttribute("WeaponKind") == "ranged" and "ranged" or "melee"]
end

-- ── ВАРИАНТЫ ПРОСТОЯ ──
-- Дежурный клип — <база>_Long (~15–20 с: база целиком + дыхание, перенос веса,
-- осмотр одной хореографией; собирается в хвосте PirateCrewClips). Он играет
-- РОВНО свой цикл, и на стыке циклов есть шанс на «действие» — один из коротких
-- вариантов (Look/Doze/Neck/Turn/Breathe/Sway), после которого пират
-- возвращается к дежурному. Все клипы семьи начинаются и заканчиваются одной
-- позой, а перекат происходит точно по длине клипа — стыки кадр-в-кадр.
local idleRoll = setmetatable({}, { __mode = "k" })
local chaseRoll = setmetatable({}, { __mode = "k" })   -- варианты бега погони

local ACTION_CHANCE = 0.45   -- шанс действия на стыке длинных циклов
local IDLE_ACTIONS = { "_Look", "_Doze", "_Neck", "_Turn", "_Breathe", "_Sway" }

-- длину клипа берём прямо из таблицы (CrewClips её не публикует)
local CLIP_TABLE = require(ReplicatedStorage:WaitForChild("PirateCrewClips")).clips
local function clipLen(name)
	local c = CLIP_TABLE[name]
	return c and c.length or 10
end

local function idleVariant(model, baseName)
	local now = os.clock()
	local r = idleRoll[model]
	if r and r.base == baseName and now < r.untilT then return r.name end

	local longName = baseName .. "_Long"
	local name = CrewClips.has(longName) and longName or baseName
	-- действие разыгрываем только НА СТЫКЕ дежурных циклов: после действия
	-- всегда возвращаемся к длинному, два действия подряд не идут
	if r and r.name == name and math.random() < ACTION_CHANCE then
		local suffix = IDLE_ACTIONS[math.random(#IDLE_ACTIONS)]
		if CrewClips.has(baseName .. suffix) then
			name = baseName .. suffix
		end
	end
	idleRoll[model] = { base = baseName, name = name, untilT = now + clipLen(name) }
	return name
end

local function loopAnim(model, key)
	-- ПЛЕННЫЙ. Руки связаны за спиной — это поза покоя, а не наложение поверх
	-- обычной, поэтому пиратский простой ему не годится: он бы двигался как
	-- охранник со связанными руками, и это видно сразу.
	if model:GetAttribute("Prisoner") then
		setClip(model, Defs.PRISONER_ANIM[key] or Defs.PRISONER_ANIM.idle)
		return
	end

	local set = clipSet(model)
	local name = set and set[key]
	-- на своём посту, пока никого не видит, у пирата своё занятие
	if key == "idle" then
		local post = model:GetAttribute("IslandPost")
		local busy = post and Defs.POST_IDLE[post]
		if busy and CrewClips.has(busy) then name = busy end
		-- разнообразие — только в мирное время: в бою «idle» — это стойка между
		-- выстрелами, и переминаться с ноги на ногу там не место
		if name and model:GetAttribute("Detected") ~= true then
			name = idleVariant(model, name)
		end
	end
	-- погоня тоже с вариантами: базовый бег и его пригнувшийся собрат чередуются
	if key == "run" and name then
		local now = os.clock()
		local r = chaseRoll[model]
		if not (r and r.base == name and now < r.untilT) then
			local pick = name
			if math.random() < 0.5 and CrewClips.has(name .. "_Lean") then
				pick = name .. "_Lean"
			end
			r = { base = name, name = pick, untilT = now + 4 + math.random() * 5 }
			chaseRoll[model] = r
		end
		name = r.name
	end
	setClip(model, name)
end

local function playOnce(model, key)
	if model:GetAttribute("Prisoner") then
		setClip(model, Defs.PRISONER_ANIM[key], true)
		return
	end
	local set = clipSet(model)
	setClip(model, (key == "attack") and set and set.attack or key, true)
end

local function lineOfSight(from, to, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	return Workspace:Raycast(from, to - from, params) == nil
end

-- ── бой ──
local function faceTo(model, hrp, targetPos, maxTurn)
	local flat = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z)
	if flat.Magnitude < 0.1 then return end
	-- ⚠️ ДОВОРОТ ПЛАВНЫЙ. Прямое CFrame.lookAt разворачивало пирата на цель
	-- МГНОВЕННО каждый тик — в выпаде это читалось как телепорт. Теперь крутим
	-- не больше maxTurn за тик (по умолчанию ≈160°/с); разовый полный доворот —
	-- передать math.pi (старт атаки).
	local lv = hrp.CFrame.LookVector
	local cur = math.atan2(-lv.X, -lv.Z)
	local want = math.atan2(-flat.X, -flat.Z)
	local dy = math.atan2(math.sin(want - cur), math.cos(want - cur))
	dy = math.clamp(dy, -(maxTurn or 0.55), maxTurn or 0.55)
	hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, cur + dy, 0)
end

-- Что кричат: по этим словам игрок читает замысел отряда.
local LINES = {
	spot = { "Вон он!", "Чужак на острове!", "Вижу его!" },
	flank = { "Обходи его!", "Заходи сбоку!", "За спину ему!" },
	push = { "Он без остроги! Вперёд!", "Дави его, ребята!", "Сейчас! Навались!" },
	bomb = { "Выкурим крысу!", "Лови подарочек!", "Бомба пошла!" },
	reload = { "Заряжаю! Прикрой!", "Пустой, прикройте!" },
	hurt = { "Я ранен! Прикройте!", "Зацепило меня!" },
	regroup = { "Все ко мне!", "Отходим, собрались!" },
}
local SIGNAL = { spot = "ShoutAlert", flank = "SignalFlank", push = "SignalAdvance", regroup = "SignalHold" }
local atkSt = setmetatable({}, { __mode = "k" })

-- Верх тела поверх ног: зарядить и махнуть рукой можно на бегу.
local function gesture(model, clip)
	if atkSt[model] or not CrewClips.has(clip) then return end
	model:SetAttribute("ClipOverlay", clip)
	model:SetAttribute("ClipOverlayT", workspace:GetServerTimeNow())
end

local function speak(model, word)
	local pool = LINES[word]
	if not pool then return end
	model:SetAttribute("Say", pool[math.random(#pool)])
	model:SetAttribute("SayAt", workspace:GetServerTimeNow())
	if SIGNAL[word] then gesture(model, SIGNAL[word]) end
end

local function kindOf(model)
	if model:GetAttribute("WeaponKind") ~= "ranged" then return "_Sabre" end
	return model:GetAttribute("WeaponName") == "Rifle" and "_Rifle" or "_Pistol"
end

-- Боевая поза. Нового клипа нет — остаётся прежний, из набора оружия.
local function battleAnim(s, moving, facing)
	local model, o, kind = s.model, s.order, kindOf(s.model)
	local name, old
	if moving then
		local speed = s.hum.WalkSpeed
		old = speed >= 14 and "run" or "walk"
		if o.wounded then name = "WoundedWalk"
		elseif facing then
			local look = s.root.CFrame.LookVector
			local dx, dz = o.move.x - s.x, o.move.z - s.z
			local d = math.max(.01, math.sqrt(dx * dx + dz * dz))
			local ahead, right = (dx * look.X + dz * look.Z) / d, (dz * look.X - dx * look.Z) / d
			if ahead < -.6 then name = "BackStep" .. kind
			elseif ahead < .6 then name = (right > 0 and "StrafeR" or "StrafeL") .. kind end
		elseif speed >= 17 then name = "SprintLow" .. kind
		elseif not s.target then name = "SearchWalk" .. kind
		elseif s.role == "flank" then name = "CrouchWalk" .. kind end
	else
		old = "idle"
		if s.cover and s.nextShot and s.nextShot - os.clock() > .45 then name = "CoverIdle" .. kind
		elseif not s.target then name = "SearchLook"
		elseif s.ranged then name = "Aim" .. kind
		else name = "SabreGuard" end
	end
	if s.windup then name = "Aim" .. kind end
	if name and CrewClips.has(name) then setClip(model, name) else loopAnim(model, old) end
end

-- Лицом к цели отдельно от ног: пятится и идёт боком, не показывая спину.
local function faceLock(s, at)
	local turn = s.turn
	if not turn or not turn.Parent then
		if not at then return end
		local pin = Instance.new("Attachment")
		pin.Name, pin.Parent = "TurnPin", s.root
		turn = Instance.new("AlignOrientation")
		turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
		turn.Attachment0 = pin
		turn.MaxTorque, turn.Responsiveness = 60000, 16
		turn.Enabled, turn.Parent = false, s.root
		s.turn = turn
	end
	local flat = at and (at - s.root.Position) * Vector3.new(1, 0, 1)
	local on = flat ~= nil and flat.Magnitude > .5
	if on then turn.CFrame = CFrame.lookAlong(Vector3.zero, flat.Unit) end
	turn.Enabled, s.hum.AutoRotate = on, not on
end

local function shotFx(origin, to, ricochet)
	pcall(function()
		require(ReplicatedStorage:WaitForChild("MuzzleFX", 2)).burst(origin, (to - origin).Unit, { scale = 0.3, smoke = false })
	end)
	pcall(function()
		local sounds = require(ReplicatedStorage:WaitForChild("CombatSounds", 2))
		sounds.play("pistolShot", origin)
		if ricochet then sounds.play("ricochet", to) end
	end)
end

-- Выстрел без урона туда, где игрок спрятался: не даёт высунуться.
local function suppress(s, spot)
	local origin = s.root.Position + Vector3.new(0, 1.5, 0)
	local to = Vector3.new(spot.x, spot.y, spot.z)
	local blind = "BlindFire" .. kindOf(s.model)
	playOnce(s.model, CrewClips.has(blind) and blind or "attack")
	task.defer(shotFx, origin, to, true)
end

local function shoot(model, hrp, target)
	local origin = hrp.Position + Vector3.new(0, 1.5, 0)
	local to = target.Position
	if (to - hrp.Position).Magnitude > C.rangedFire or not lineOfSight(origin, to, { model, target.Parent }) then return end
	playOnce(model, "attack")
	task.defer(shotFx, origin, to)
	local hum = target.Parent and target.Parent:FindFirstChildWhichIsA("Humanoid")
	-- По бегущему мажут: стоять под огнём хуже, чем двигаться.
	local v = target.AssemblyLinearVelocity
	local speed = math.sqrt(v.X * v.X + v.Z * v.Z)
	if speed > 8 and math.random() > math.max(.45, 1 - (speed - 8) * .05) then return end
	if hum and hum.Health > 0 then
		hum:TakeDamage(model:GetAttribute("ShotDamage") or 15)
	end
end

-- ── САБЕЛЬНЫЕ ПАТТЕРНЫ ──
-- Урон НЕ мгновенный: атака объявляет клип, а урон засчитывается В МОМЕНТ УДАРА
-- этого клипа (hitAt согласован с ключами клипов в хвосте PirateCrewClips) и
-- только если клинок реально достал: дистанция проверяется в сам момент удара —
-- успел отбежать за замах, значит промах. На старте атаки — свист замаха,
-- «слэш» звучит только при попадании.
-- moveSpeed — с какой скоростью пират ДОНОСИТ атаку ногами: выпад делается
-- шагом вперёд (7), прыжок — на полном ходу (16), рубящие — стоя (0)
local SABRE_ATTACKS = {
	{ clip = "SabreSwing",   hitFrac = 0.45,            reachBonus = 1,   w = 0.40 },
	{ clip = "Sabre_Lunge",  hitAt = 0.45, len = 1.15,  reachBonus = 2.5, w = 0.32, moveSpeed = 7 },
	{ clip = "Sabre_Slash2", hitAt = 0.40, len = 0.95,  reachBonus = 1,   w = 0.28 },
}
-- прыжок с саблей: стартует с подлёта (Humanoid дорулит сближение сам), бьёт
-- сильнее и заметно реже
local SABRE_LEAP = { clip = "Sabre_Leap", hitAt = 0.78, len = 1.35, reachBonus = 2,
	moveSpeed = 16, dmgMult = 1.25 }

local function pickSabre()
	local roll, acc = math.random(), 0
	for _, def in ipairs(SABRE_ATTACKS) do
		acc += def.w
		if roll < acc and CrewClips.has(def.clip) then return def end
	end
	return SABRE_ATTACKS[1]
end

local function sfx(name, pos)
	pcall(function()
		require(ReplicatedStorage:WaitForChild("CombatSounds", 2)).play(name, pos)
	end)
end

local function startSabre(model, hrp, def, now, targetPos)
	local len = def.len or clipLen(def.clip)
	local hitAt = def.hitAt or (len * (def.hitFrac or 0.45))
	-- доворот на цель ОДИН РАЗ на старте замаха (полный): писать CFrame каждый
	-- тик нельзя — это и дёргало пирата «телепортами» во время выпада
	if targetPos then faceTo(model, hrp, targetPos, math.pi) end
	-- ⚠️ УДАР — НАЛОЖЕНИЕМ НА РУКУ, А НЕ ПОДМЕНОЙ ВСЕЙ ПОЗЫ.
	-- Полный клип подменял и ноги, поэтому пират ради взмаха вставал столбом.
	-- Канал ClipOverlay кладёт клип только на руку (см. PirateIslandAnim), и бег
	-- под ним продолжается: догоняет и рубит на ходу.
	model:SetAttribute("ClipOverlay", def.clip)
	model:SetAttribute("ClipOverlayT", workspace:GetServerTimeNow())
	task.defer(sfx, "sabreWhoosh", hrp.Position)
	atkSt[model] = {
		hitAt = now + hitAt,
		endAt = now + len,
		reach = C.meleeReach + (def.reachBonus or 1),
		moveSpeed = def.moveSpeed,
		dmgMult = def.dmgMult or 1,
	}
end

-- ── Снимок острова и исполнение приказов ──
local states = setmetatable({}, { __mode = "k" })

local function vec(p)
	return Vector3.new(p.x, p.y, p.z)
end

local function position(v, id)
	return { x = v.X, y = v.Y, z = v.Z, id = id }
end

local function environment(skip)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	params.RespectCanCollide = true

	local function los(a, b)
		local eye = vec(a) + Vector3.new(0, 1.5, 0)
		return Workspace:Raycast(eye, vec(b) - eye, params) == nil
	end

	-- slim — отрезок готового пути: PathfindingService уже обошёл стены, но ведёт
	-- впритирку к бочкам и створкам ворот, и проверка габарита там запирала
	-- пирата навсегда. Сквозь стену он не пройдёт и так — его держит физика.
	-- Пол (вода, обрыв) проверяем всегда.
	local function safe(a, b, slim)
		local start = vec(a)
		local delta = vec(b) - start
		local count = math.ceil(delta.Magnitude / 1.6)
		local y = a.y - 3
		-- Смотрим под ноги на всём отрезке. Луч не должен достать дно
		-- под водой или принять крышу за пол у подножия стены.
		for i = 1, count do
			local p = start + delta * (i / count)
			local hit = Workspace:Raycast(Vector3.new(p.X, y + 2.4, p.Z), Vector3.new(0, -5.4, 0), params)
			if not hit or hit.Material == Enum.Material.Water or hit.Normal.Y < .68 then return false end
			y = hit.Position.Y
		end
		b.y = y + 3
		if slim then return true end
		return not Workspace:Blockcast(CFrame.new(start + Vector3.new(0, .35, 0)),
			Vector3.new(2.5, 3.4, 2.5), vec(b) - start, params)
	end
	return { los = los, safe = safe, random = math.random, tactics = Tactics }
end

local function routeTo(s, goal)
	if s.busy then return end
	s.busy = true
	local start = vec(s)
	task.spawn(function()
		local ok, route = pcall(function()
			local path = PathfindingService:CreatePath({
				AgentRadius = s.site and 1 or 1.6, AgentHeight = 5, AgentCanClimb = s.site, AgentCanJump = false, WaypointSpacing = 3,
			})
			path:ComputeAsync(start, vec(goal))
			if path.Status ~= Enum.PathStatus.Success then return end
			local points = { goal = goal, at = 2 }
			for _, wp in path:GetWaypoints() do
				local p = position(wp.Position)
				if s.site then
					p.y += 3
					p.climb = wp.Label == "Climb"
				end
				table.insert(points, p)
			end
			return points
		end)
		s.busy = false
		if ok and route and (vec(s) - start).Magnitude < 6 then s.route = route end
	end)
end

local function sample(model, crew, bodies)
	if not model:IsA("Model") or model:GetAttribute("Prisoner") then return end
	local hum = model:FindFirstChildWhichIsA("Humanoid", true)
	local root = (hum and hum.RootPart) or model:FindFirstChild("HumanoidRootPart", true)
		or model:FindFirstChild("Torso", true)
	if not hum or not root then return end
	if hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
		table.insert(bodies, position(root.Position, model))
		return
	end
	local s = states[model]
	if not s then
		if model:GetAttribute("WeaponKind") then Garrison.arm(model) end
		local function is(...)
			for _, key in { ... } do if model.Name:find(key, 1, true) then return true end end
			return false
		end
		s = { checked = setmetatable({}, { __mode = "k" }), name = model.Name,
			officer = is("Captain", "Quarter"), bomber = is("Powder"),
			skilled = is("Captain", "Quarter", "Cutthroat", "Bosun") }
		states[model] = s
	end
	local pos = root.Position
	s.x, s.y, s.z = pos.X, pos.Y, pos.Z
	s.model, s.root, s.hum = model, root, hum
	local hp = hum.Health / math.max(1, hum.MaxHealth)
	s.hurt = s.hp ~= nil and hp < s.hp - .01
	s.hp = hp
	s.site = model:GetAttribute("SiteGuard") == true
	s.lookout = model:GetAttribute("DenLookout") == true
	s.home = { x = model:GetAttribute("HomeX") or s.x, y = model:GetAttribute("HomeY") or s.y, z = model:GetAttribute("HomeZ") or s.z }
	s.radius = Defs.POST_WANDER[model:GetAttribute("IslandPost")]
	s.react = model:GetAttribute("ReactDelay")
	s.ranged = model:GetAttribute("WeaponKind") == "ranged"
	s.disabled = model:GetAttribute("OnFire") == true
	s.detected = model:GetAttribute("Detected") == true
	s.track = model:GetAttribute("Track") or 0
	local function marker(prefix)
		local x, z = model:GetAttribute(prefix .. "X"), model:GetAttribute(prefix .. "Z")
		if x and z then return { x = x, y = s.y, z = z, t = model:GetAttribute(prefix .. "T") or os.clock() } end
	end
	s.clue, s.noise = marker("Seen"), marker("Heard")
	if model:GetAttribute("DenSleeper") then
		local hour=game:GetService("Lighting").ClockTime
		local quiet=not s.detected and not s.disabled and not s.message and s.track==0
			and (not s.noise or os.clock()-s.noise.t>C.hearCheck)
		s.sleeping=quiet and (hour>=18 or hour<6) and (pos-vec(s.home)).Magnitude<3
		model:SetAttribute("DenAsleep",s.sleeping)
	end
	table.insert(crew, s)
end

local function obey(s, now, crew)
	local model, hum, hrp, o = s.model, s.hum, s.root, s.order
	if s.disabled then
		atkSt[model], s.windup = nil, nil
		if s.turn then faceLock(s, nil) end
		return
	end
	if s.detected ~= (model:GetAttribute("Detected") == true) then
		model:SetAttribute("Detected", s.detected)
		model:SetAttribute("AlertedBy", o.caller)
		if s.detected and s.target then o.say = o.say or "spot" end
		if not s.detected then
			model:SetAttribute("Track", 0)
			model:SetAttribute("SeenT", nil)
			model:SetAttribute("SeenX", nil)
			model:SetAttribute("SeenZ", nil)
		end
	end
	if s.seen and (s.target or o.caller) then
		model:SetAttribute("SeenX", s.seen.x)
		model:SetAttribute("SeenZ", s.seen.z)
		model:SetAttribute("SeenT", s.seen.t)
	end
	if s.sleeping and not s.detected then
		hum:MoveTo(hrp.Position)
		setClip(model,"Sleep")
		return
	end
	if o.path then routeTo(s, o.path) end
	if o.say then speak(model, o.say) end
	if o.dodge then playOnce(model, o.dodge > 0 and "DodgeR" or "DodgeL") end
	if o.feint then gesture(model, math.random() < .3 and "Taunt_Sabre" or "Feint_Sabre") end
	-- вздрогнул от удара; начатый замах не сбиваем, иначе его можно держать вечно
	if s.hurt and not atkSt[model] and not o.reload then
		local look = hrp.CFrame.LookVector
		local from = s.target and vec(s.target) - hrp.Position
		gesture(model, from and from:Dot(look) < 0 and "HitBack" or "HitFront")
	end
	if o.suppress then suppress(s, o.suppress) end
	if o.bomb then
		playOnce(model, "ThrowBomb")
		PirateBomb.throw(model, hum, hrp, vec(o.bomb), C)
	end
	local target = s.target and s.target.root
	if target and (not target.Parent or s.target.player.Character ~= target.Parent
		or target.Parent:GetAttribute("RescueState")) then target = nil end
	if o.fire and target then
		s.windup = { root = target, at = now + C.aimTime, reload = o.reload }
	end
	local w = s.windup
	if w and (target ~= w.root or s.rolling or o.wounded or o.hold) then
		s.windup, w = nil, nil
	end
	-- Сначала выстрел с открытой позиции, потом шаг за ящик.
	if w and now < w.at then
		model:SetAttribute("ClipOverlay", nil)
		if s.cover then o.move = nil end
	end
	local atk = atkSt[model]
	if atk and (not target or target ~= atk.target or now >= atk.endAt) then
		atkSt[model], atk = nil, nil
	end
	if o.move then
		hum.WalkSpeed = atk and (atk.moveSpeed or 12) or o.speed
		-- Бегом — лицом по ходу. Шагом в бою взгляд и оружие остаются на игроке.
		local facing = target ~= nil and not atk and hum.WalkSpeed < 16 and not o.wounded
		faceLock(s, facing and target.Position or nil)
		hum:MoveTo(vec(o.move))
		if s.detected then battleAnim(s, true, facing)
		else loopAnim(model, hum.WalkSpeed >= 14 and "run" or "walk") end
	else
		hum:MoveTo(hrp.Position)
		faceLock(s, target and not atk and target.Position or nil)
		if s.detected then battleAnim(s, false, target ~= nil) else loopAnim(model, "idle") end
	end
	if s.ranged then
		if w and now >= w.at then
			s.windup = nil
			if Brain.clear(s, s.target, crew) then shoot(model, hrp, target) end
			if w.reload then gesture(model, "Reload" .. kindOf(model)) end
		end
		return
	end
	if not target or not target.Parent then return end

	-- Замах привязан к конкретной жертве. Ещё раз проверяем расстояние
	-- и стену в момент контакта, в том числе после ухода игрока.
	local dist = (target.Position - hrp.Position).Magnitude
	if atk then
		if not atk.hitDone and now >= atk.hitAt then
			atk.hitDone = true
			local victim = target.Parent:FindFirstChildWhichIsA("Humanoid")
			if victim and victim.Health > 0 and dist <= atk.reach
				and lineOfSight(hrp.Position, target.Position, { model, target.Parent }) then
				task.defer(sfx, "sabre", hrp.Position)
				victim:TakeDamage((model:GetAttribute("MeleeDamage") or 10) * atk.dmgMult)
			end
		end
	elseif o.swing then
		local def = o.swing == "leap" and SABRE_LEAP or pickSabre()
		startSabre(model, hrp, def, now, target.Position)
		atkSt[model].target = target
		s.swingAt = math.max(s.swingAt, atkSt[model].endAt)
	end
end

local function step(enemies, now)
	local crew, bodies, players, skip = {}, {}, {}, { enemies }
	for _, npc in enemies:GetChildren() do sample(npc, crew, bodies) end
	if #crew == 0 then return end
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildWhichIsA("Humanoid")
		if root and hum and hum.Health > 0 and not char:GetAttribute("RescueState") and char:IsDescendantOf(Workspace) then
			table.insert(skip, char)
			local p = position(root.Position, plr.UserId)
			p.root, p.player = root, plr
			local look, v = root.CFrame.LookVector, root.AssemblyLinearVelocity
			p.lx, p.lz, p.vx, p.vz = look.X, look.Z, v.X, v.Z
			p.hp = hum.Health / math.max(1, hum.MaxHealth)
			p.aiming, p.busy = char:GetAttribute("HarpoonAim") == true, char:GetAttribute("HarpoonOut") == true
			table.insert(players, p)
		end
	end
	Brain.step(environment(skip), now, crew, players, bodies, C)
	for _, s in crew do
		local ok, err = pcall(obey, s, now, crew)
		s.model, s.root, s.hum, s.target, s.visible, s.order = nil, nil, nil, nil, nil, nil
		if not ok then warn("[ПиратОстров] приказ: " .. tostring(err)) end
	end
end

-- ── общий цикл ──
-- Один цикл на всех: остров один, врагов полтора десятка, отдельный поток на
-- каждого — это те же вычисления плюс полтора десятка корутин.
-- ── СЛУХ ──
-- Оружие игрока зовёт сюда с точкой выстрела (см. RevolverServer): пираты в
-- C.hearRadius, ещё НЕ обнаружившие игрока, запоминают её и идут проверять —
-- проверка в PirateIslandBrain. Радиус небольшой: один хлопок с краю не
-- должен поднимать весь остров. Часы те же, что у step (os.clock).
_G.PirateIslandShot = function(pos, radius)
	if typeof(pos) ~= "Vector3" then return end
	local range = math.min(radius or C.hearRadius, C.hearRadius)
	local now = os.clock()
	for _, island in ipairs(Workspace:GetChildren()) do
		if BastionCrew.owns(island) then
			BastionCrew.heard(island, pos, range)
		elseif Defs.isCrewIsland(island) then
			local enemies = island:FindFirstChild(Defs.ENEMIES_FOLDER)
			if enemies then
				for _, npc in ipairs(enemies:GetChildren()) do
					if npc:IsA("Model") and npc:GetAttribute("Detected") ~= true then
						local hum = npc:FindFirstChildWhichIsA("Humanoid", true)
						local hrp = (hum and hum.RootPart)
							or npc:FindFirstChild("HumanoidRootPart", true)
						if hum and hum.Health > 0 and hrp
							and (hrp.Position - pos).Magnitude <= range then
							npc:SetAttribute("HeardX", pos.X)
							npc:SetAttribute("HeardZ", pos.Z)
							npc:SetAttribute("HeardT", now)
						end
					end
				end
			end
		end
	end
end

task.spawn(function()
	while true do
		task.wait(C.tick)
		local now = os.clock()
		for _, island in ipairs(Workspace:GetChildren()) do
			if BastionCrew.owns(island) then
				BastionCrew.adopt(island)
			elseif Defs.isCrewIsland(island) then
				local enemies = island:FindFirstChild(Defs.ENEMIES_FOLDER)
				if enemies then
					local ok, err = pcall(step, enemies, now)
					if not ok then warn("[ПиратОстров] ИИ: " .. tostring(err)) end
				end
			end
		end
	end
end)

-- Наружу: этим же играет idle пленным и анимирует их выход из клетки.
_G.PirateIslandAnim = { loop = loopAnim, once = playOnce }
