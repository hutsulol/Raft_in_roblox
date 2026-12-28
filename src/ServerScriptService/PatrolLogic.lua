-- Решения катера и постов. Мир передаёт координаты, видимость и длительности
-- клипов, применяет урон и рисует позы. В тесте те же методы работают без Workspace.
local Boat, Pirate = {}, {}
local Logic = { Boat = Boat, Pirate = Pirate }

local PASS_OFFSET  = 40     -- на сколько студов проходит мимо плота (но не ближе
                            -- радиуса плота + PASS_CLEAR, чтобы не задеть постройки)
local PASS_CLEAR   = 18     -- было 70/35 — катер «боялся» плота и висел в сотнях студов

local TURN_RATE  = math.rad(32)   -- радиан/с: катер не разворачивается на месте, но
                                  -- и не должен наматывать круги вокруг станции

-- ⚠️ ДАЛЬНОСТЬ ПОСТОВ УРЕЗАНА ВДВОЕ (владелец: «слишком далеко стреляют»).
-- range в таблицах постов — авторские числа в метрах модели, они умножаются на
-- масштаб катера и выходили в сотни студов. Одна ручка на все посты, а не
-- правка каждой строки: сектора и «подозрение» масштабируются вместе с ней.
local RANGE_MULT = 0.5
local AGGRO_FORGET     = 25  -- секунд без цели → отваливает и уходит
local ESCORT_MAX       = 240 -- дольше этого у борта не висит, даже если бой идёт

local WALK_SPEED     = 8    -- студов/с при переходе на огневую точку

local LOSE_TARGET    = 3.0  -- потерял цель на столько секунд → возвращается на пост
-- Темп подобран под БЛИЗКИЙ проход (70 студов вместо прежних 150): на такой
-- дистанции разброс почти не мажет, и прежние очереди по 6 патронов с паузой в
-- секунду снимали бы игроку сотню HP за пару секунд.
local BURST_MIN, BURST_MAX = 2, 4
local SHOT_PERIOD    = 0.13
local COOP_PAUSE = { Patrol = 0.73, RaiderL0 = 0.68 }
local BURST_PAUSE_MIN, BURST_PAUSE_MAX = 1.6, 3.2
local SHOT_DAMAGE    = 3

-- Попадание считаем НЕ по разбросу луча, а по шансу при чистой линии огня: луч с
-- разбросом на дистанции в сотню студов цеплялся за край плота, и урон не доходил
-- вообще. Луч остался только для трассы и вспышки.
local HIT_FALLOFF    = 300  -- студов, на которых шанс падает до минимума (было 500)
local HIT_MAX        = 0.75
local HIT_MIN        = 0.15

-- слежка: та же механика, что у островных пиратов в IslandClearSystem,
-- но шкала набирается ВДВОЕ быстрее (у них TRACK_FILL_TIME = 2.5)
local TRACK_TICK      = 0.2
local TRACK_FILL_TIME = 1.25
local TRACK_DECAY     = 0.05  -- за тик, если цель пропала из виду
local RESEAT_DELAY    = 3     -- сек, после которых кокпитный меняет борт на спокойной вахте

local SEAT_DROP_M    = 0.18

Logic.damage = SHOT_DAMAGE
Logic.seatDrop = SEAT_DROP_M
function Logic.chance(dist, speed)
	local base = math.clamp(1 - dist / HIT_FALLOFF, HIT_MIN, HIT_MAX)
	-- Снос плота сам по себе не считается бегом.
	return base * (1 - 0.28 * math.clamp((speed - 4) / 12, 0, 1))
end

-- ═══════════════════════ посты (crew.json / cargo.json, метры) ═══════════════════════
-- stand/fire/seat: {x, y, z} в осях BLENDER (нос +Y, верх +Z) — переводятся ниже.
-- face: {fx, fy} — горизонтальное направление взгляда в тех же осях.
local PATROL_POSTS = {
	{
		name = "Bow", ru = "бак",
		stand = { -0.50, 2.35, 0.98 }, face = { 0, 1 },
		patrol = { { -0.50, 1.85, 0.95 }, { -0.50, 3.05, 1.04 } },
		fire = { { -0.62, 2.75, 1.01 }, { 0.58, 2.60, 1.00 } },
		fireFace = { { 0.80, 0.60 }, { 0.86, 0.51 } },
		halfAngle = 105, range = 120, react = 0.55, suspect = 1.5,
		idle = "IdleLook", spotted = "Spotted1", shoot = "Shoot1", hold = "IdleAim",
		mSpawn = "Pt_Spawn_Bow", mPort = "Pt_Fire_Bow_Port", mStbd = "Pt_Fire_Bow_Stbd",
	},
	{
		name = "Cockpit", ru = "кокпит",
		stand = { -0.72, -2.95, 0.32 }, face = { -0.35, -0.94 },
		fire = { { -1.02, -2.10, 0.32 }, { 1.06, -2.05, 0.32 } },
		fireFace = { { -1.0, -0.12 }, { 1.0, -0.08 } },
		halfAngle = 95, range = 90, react = 1.35, suspect = 0.9,
		idle = "IdleSit", spotted = "Spotted3", shoot = "Shoot2", hold = "IdleCrouch",
		seat = { -0.68, -3.24, 0.96 }, seatFace = { -0.30, -0.95 },
		-- единственный пост, который зеркалится на другой борт: он подвахтенный и
		-- должен сидеть с той стороны, откуда идёт угроза
		canMirror = true,
		mSpawn = "Pt_Stand_Cockpit", mSeat = "Pt_Spawn_Cockpit",
		mPort = "Pt_Fire_Cockpit_Port", mStbd = "Pt_Fire_Cockpit_Stbd",
	},
	{
		name = "Roof", ru = "крыша рубки",
		stand = { 0.44, 0.14, 2.14 }, face = { 0.94, 0.34 },
		fire = { { 0.44, 0.14, 2.14 }, { 0.44, 0.14, 2.14 } },
		fireFace = { { 0.94, 0.34 }, { 0.94, 0.34 } },
		halfAngle = 100, range = 130, react = 0.0, suspect = 1.6,
		idle = "IdleLook", spotted = "Spotted2", shoot = "Shoot1", hold = "IdleAim",
		mSpawn = "Pt_Spawn_Roof", mPort = "Pt_Fire_Roof", mStbd = "Pt_Fire_Roof",
	},
}

local RAIDER_L0_POSTS = {
 {name="Bow",ru="носовой стрелок",stand={0,2.6,1.23},face={0,1},
 fire={{-.65,2.5,1.23},{.65,2.5,1.23}},fireFace={{-1,0},{1,0}},
 halfAngle=150,range=100,react=.15,suspect=.6,idle="IdleLook",spotted="Spotted1",shoot="Shoot1",hold="IdleAim",
 mSpawn="Pt_Spawn_Bow",mPort="Pt_Fire_Bow_Port",mStbd="Pt_Fire_Bow_Stbd"},
 {name="Stern",ru="кормовой стрелок",stand={0,-1.7,1.05},face={0,-1},
 fire={{-.65,-1.7,1.05},{.65,-1.7,1.05}},fireFace={{-1,0},{1,0}},
 halfAngle=150,range=100,react=.45,suspect=.7,idle="IdleLook",spotted="Spotted2",shoot="Shoot1",hold="IdleAim",
 mSpawn="Pt_Spawn_Stern",mPort="Pt_Fire_Stern_Port",mStbd="Pt_Fire_Stern_Stbd"},
}

Logic.posts = { Patrol = PATROL_POSTS, RaiderL0 = RAIDER_L0_POSTS }

-- Метры в осях Blender (нос +Y, верх +Z) → студы в осях Roblox (нос −Z, верх +Y).
local function bl(v, s)
	return Vector3.new(v[1] * s, v[3] * s, -v[2] * s)
end

local function bdir(f)
	local d = Vector3.new(f[1], 0, -f[2])
	return (d.Magnitude > 1e-4) and d.Unit or Vector3.new(0, 0, -1)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function lerpDir(a, b, t)
	local v = a:Lerp(b, t)
	return (v.Magnitude > 1e-3) and v.Unit or b
end

local function rotateY(dir, angle)
	local c, s = math.cos(angle), math.sin(angle)
	return Vector3.new(dir.X * c + dir.Z * s, 0, -dir.X * s + dir.Z * c)
end

function Logic.post(srcPost, scale)
	local p = {}
	for k, v in pairs(srcPost) do p[k] = v end
	p.standV     = bl(srcPost.stand, scale)
	p.faceV      = bdir(srcPost.face)
	p.fireV      = { bl(srcPost.fire[1], scale), bl(srcPost.fire[2], scale) }
	p.fireFaceV  = { bdir(srcPost.fireFace[1]), bdir(srcPost.fireFace[2]) }
	p.rangeStuds = srcPost.range * scale * RANGE_MULT
	if srcPost.patrol then
		p.patrolV = { bl(srcPost.patrol[1], scale), bl(srcPost.patrol[2], scale) }
	end
	if srcPost.seat then
		p.seatV = bl(srcPost.seat, scale) - Vector3.new(0, SEAT_DROP_M * scale, 0)
		p.seatFaceV = bdir(srcPost.seatFace)
	end
	return p
end

function Pirate:startPost(post)
	-- стартуем на посту (кокпитный — сидя)
	self.mirror = false
	self.localPos  = post.seatV or post.standV
	self.localFace = post.seatFaceV or post.faceV
	self.state = "WATCH"
	self.timer = 0
	self.patrolT = math.random() * 4
	self.scanAt = math.random() * TRACK_TICK
	self.target = nil
	self.lostFor = 0
	self.stood = (post.seatV == nil)
	self.track = 0        -- шкала слежки 0..1
	self.hpMode = false   -- бар переключился в здоровье (обнаружил или ранен)
	self.slot = 1
	self:play(post.idle)
end

-- ЗЕРКАЛИМ ТОЛЬКО ВЗГЛЯД, НЕ ПОЗИЦИЮ.
-- Палуба катера несимметрична: по левому борту ящик, по правому бочка. Любая
-- «отзеркаленная» точка — это выдуманное место, которого в модели нет: точка
-- сидения уезжала в воздух над правым бортом, а точка «куда встать» — внутрь
-- бочки, где пират и застревал навсегда, считая, что дошёл. Безопасны только
-- авторские маркеры Pt_*, поэтому позиции берутся как есть, а на нужный борт
-- разворачивается корпус и вместе с ним сектор наблюдения. Огневые точки уже
-- заданы с обоих бортов отдельными маркерами — их зеркалить и не требуется.
function Pirate:mp(dir)
	if not self.mirror or not dir then return dir end
	return Vector3.new(-dir.X, dir.Y, dir.Z)
end
function Pirate:standAt()    return self.post.standV end
function Pirate:seatAt()     return self.post.seatV end
function Pirate:faceAt()     return self:mp(self.post.faceV) end
function Pirate:seatFaceAt() return self:mp(self.post.seatFaceV) end

-- Имя общего клипа для этого поста. У пистолетного набора свои Walk/Suspicious и
-- нет отдельного бега — post.clips подменяет их, всё остальное берётся как есть.
function Pirate:anim(key)
	local map = self.post.clips
	return (map and map[key]) or key
end

function Pirate:clipDone()
	return (not self.clip) or self.clip.loop or self.clipT >= self.clip.length
end

-- ── движение по палубе (всё в системе координат катера) ──
function Pirate:moveTo(dt, goalPos, goalFace)
	local step = WALK_SPEED * dt
	local d = goalPos - self.localPos
	local arrived = true
	if d.Magnitude > step then
		self.localPos += d.Unit * step
		arrived = false
	else
		self.localPos = goalPos
	end
	local f = self.localFace:Lerp(goalFace, math.min(1, dt * 6))
	self.localFace = (f.Magnitude > 1e-3) and f.Unit or goalFace
	return arrived
end

function Pirate:worldCF()
	local origin = self.boat.originCF
	-- localPos — место ног; HumanoidRootPart у R6 на 3 студа выше
	local pos = origin:PointToWorldSpace(self.localPos + Vector3.new(0, 3, 0))
	local look = origin:VectorToWorldSpace(self.localFace)
	if look.Magnitude < 1e-3 then look = origin.LookVector end
	return CFrame.lookAt(pos, pos + look)
end

-- Сектор принадлежит ПОСТУ, а не телу: пират может отвернуться на маршруте или
-- довернуться на цель, но зона наблюдения от этого не должна ездить.
function Pirate:postCF()
	local origin = self.boat.originCF
	local pos = self.post.eyeHeight and self.localPos or self:standAt()
	local at = origin:PointToWorldSpace(pos + Vector3.new(0, self.post.eyeHeight or 1.5, 0))
	local look = origin:VectorToWorldSpace(self:faceAt())
	return CFrame.lookAt(at, at + look)
end

-- ── поиск цели ──
-- Высота из проверки выброшена намеренно: плот всегда на воде, а пират может стоять
-- на крыше — честный 3D-угол давал бы ложные промахи вблизи.
local function inSector(fromCF, pos, halfDeg, range)
	local to = flat(pos - fromCF.Position)
	if to.Magnitude < 0.5 or to.Magnitude > range then return false end
	local fwd = flat(fromCF.LookVector)
	if fwd.Magnitude < 1e-3 then return false end
	local dot = math.clamp(fwd.Unit:Dot(to.Unit), -1, 1)
	return math.deg(math.acos(dot)) <= halfDeg
end

function Pirate:findTarget()
	local post = self.post
	local cf = self:postCF()
	local eye = cf.Position
	local best, bestD = nil, math.huge
	for _, hrp in ipairs(self:targets()) do
		if inSector(cf, hrp.Position, post.halfAngle, post.rangeStuds) then
			local d = (hrp.Position - cf.Position).Magnitude
			if d < bestD and self:hasLOS(eye, hrp) then
				best, bestD = hrp, d
			end
		end
	end
	return best
end

-- какая из двух огневых точек смотрит на цель: левый борт или правый.
-- Пират не должен стрелять сквозь рубку. Гистерезис в 6 студов обязателен: катер
-- ходит вокруг плота, цель постоянно пересекает диаметральную плоскость, и без него
-- пират бегал бы от борта к борту, ни разу не дойдя до состояния «стреляю».
function Pirate:fireSlot()
	if not self.target then return self.slot or 1 end
	local rel = self.boat.originCF:PointToObjectSpace(self.target.Position)
	if rel.X > 6 then
		self.slot = 2
	elseif rel.X < -6 then
		self.slot = 1
	end
	return self.slot or 1
end

-- Назначение держится до конца очереди. В первую очередь берём свободную
-- цель, затем ту, по которой дольше всего не целились. Скрытых не учитываем.
function Pirate:chooseTarget(cf)
	local boat, post = self.boat, self.post
	boat.aimedAt = boat.aimedAt or setmetatable({}, { __mode = "k" })
	local best, occupied, last, nearest
	local count = 0
	for _, target in ipairs(self:targets()) do
		if inSector(cf, target.Position, post.halfAngle + 25, post.rangeStuds * 1.2)
			and self:hasLOS(cf.Position, target) then
			count += 1
			local busy = 0
			for _, other in ipairs(boat.crew) do
				if other ~= self and not other.dead and not other.fall and other.target == target
					and (other.aiming or (other.burstLeft or 0) > 0) then busy += 1 end
			end
			local at = boat.aimedAt[target] or -1
			local d = (target.Position - cf.Position).Magnitude
			if not best or busy < occupied or (busy == occupied and
				(at < last or (at == last and d < nearest))) then
				best, occupied, last, nearest = target, busy, at, d
			end
		end
	end
	self.coop = count > 1 and boat.spec.hunts
	return best
end

function Pirate:cancelAim()
	self.aiming, self.burstLeft = false, 0
end

-- Последние 0,6 с перед каждой очередью видны игроку. При потере видимости
-- прицел сбрасывается, остаток перезарядки сохраняется.
local AIM_TIME = 0.6
function Pirate:stepFire(dt)
	self.shotClock -= dt
	if self.burstLeft == 0 then
		self:play(self.post.hold, 0.12)
		if self.shotClock > 0 then return end
		self.aiming = true
		self.boat.aimedAt[self.target] = self.boat.age
		self.burstLeft = math.random(BURST_MIN, BURST_MAX)
		self.shotClock = AIM_TIME
		return
	end
	if self.aiming and self.shotClock > 0 then return end
	self.aiming = false
	self:play(self.post.shoot, 0.05)
	if self.shotClock > 0 then return end
	self.burstLeft -= 1
	self:shoot()
	if self.burstLeft > 0 then
		self.shotClock = (self.clip and self.clip.loop and self.clipName == self.post.shoot)
			and self.clip.length or SHOT_PERIOD
	else
		local pause = BURST_PAUSE_MIN + math.random() * (BURST_PAUSE_MAX - BURST_PAUSE_MIN)
		local mult = self.coop and (COOP_PAUSE[self.boat.spec.id] or self.boat.spec.coopPause) or 1
		self.shotClock = pause * mult - AIM_TIME
	end
end

-- Направление НА ЦЕЛЬ в системе координат катера.
-- Раньше здесь стоял ограничитель «не выкручиваться дальше ±70° от авторского
-- направления огневой точки». Он был ошибкой: в crew.json ОБА направления огня
-- смотрят вперёд-вправо, поэтому для цели слева угол выходил ~143°, ограничитель
-- срабатывал — и пират стрелял, не оборачиваясь к игроку. Пираты якорные, корпус
-- ставим мы сами, разворачиваться им ничего не мешает.
function Pirate:faceTarget(fallback)
	local t = self.target
	if not t or not t.Parent then return fallback end
	local rel = flat(self.boat.originCF:PointToObjectSpace(t.Position) - self.localPos)
	return (rel.Magnitude > 1e-3) and rel.Unit or fallback
end

-- плавный доворот корпуса на месте (когда никуда не идём)
function Pirate:turnTo(dt, dir, rate)
	if not dir or dir.Magnitude < 1e-3 then return end
	local f = self.localFace:Lerp(dir.Unit, math.min(1, dt * (rate or 6)))
	self.localFace = (f.Magnitude > 1e-3) and f.Unit or dir.Unit
end

-- ── слежка ──
-- Та же механика, что у островных пиратов (IslandClearSystem): шкала копится, пока
-- цель в секторе и на прямой видимости, ближе — быстрее; пропала — остывает. Время
-- полного заполнения ВДВОЕ меньше островного (1.25 с против 2.5).
function Pirate:tickTrack(dt)
	self.scanAt -= dt
	if self.scanAt > 0 then return end
	self.scanAt = TRACK_TICK

	local seen = self:findTarget()
	if seen then
		local d = (seen.Position - self:postCF().Position).Magnitude
		local prox = 1 - math.min(d / self.post.rangeStuds, 1) * 0.6
		self.track = math.clamp(self.track + TRACK_TICK / TRACK_FILL_TIME * prox, 0, 1)
		self.trackSeen = seen
		if self.target == nil then self.target = seen end
	else
		self.track = math.clamp(self.track - TRACK_DECAY, 0, 1)
		if self.track <= 0.02 then self.trackSeen = nil end
	end
	if self.showTrack then self:showTrack() end
end

-- на какой борт разворачивать пост: туда, где противник
function Pirate:mirrorTo(target)
	if not self.post.canMirror or not target then return end
	self.mirror = self.boat.originCF:PointToObjectSpace(target.Position).X >= 0
end

-- Спокойная вахта: если противник давно с другого борта, подвахтенный
-- разворачивается на ящике в ту сторону, а не сидит к нему спиной. Корпус доводит
-- обычный moveTo в WATCH, поэтому тут достаточно переставить флаг борта.
function Pirate:maybeReseat(dt)
	local post = self.post
	local want = self.boat.threatSide
	if not (post.canMirror and post.seatV and want) or (want >= 0) == self.mirror then
		self.reseatFor = 0
		return
	end
	self.reseatFor = (self.reseatFor or 0) + dt
	if self.reseatFor > RESEAT_DELAY then
		self.reseatFor = 0
		self.mirror = (want >= 0)
	end
end

-- ── автомат состояний ──

function Pirate:decide(dt, nowClk, stunned)
	local post = self.post
	self.timer += dt
	if stunned then
		self:cancelAim()
		return
	end
	if self.boat.retreating or self.boat.warning then
		self:cancelAim()
		self.target = nil
		self:play(post.hold)
		return
	end
	if self.state == "WATCH" then
		self:tickTrack(dt)
		if self.track > 0.02 and self.trackSeen then
			-- шкала пошла вверх → всматривается; сидящий сперва встанет
			self.target = self.trackSeen
			self:mirrorTo(self.target)
			self.selfSpotted = true
			self.state = "SUSPECT"
			self.timer = post.react     -- увидел сам, чужую задержку не ждёт
		elseif post.patrolV then
			-- Бак ходит вдоль борта туда-сюда. Шаг «идёт/стоит» берём из производной
			-- синуса, а не из расстояния до цели: цель уползает медленнее шага, и по
			-- расстоянию он бы всегда считался стоящим и ездил бы в позе покоя.
			self.patrolT += dt * 0.25
			local ph = self.patrolT * math.pi * 2
			local goal = post.patrolV[1]:Lerp(post.patrolV[2], (math.sin(ph) + 1) * 0.5)
			local vel = math.cos(ph)
			local moving = math.abs(vel) > 0.25
			local axis = post.patrolV[2] - post.patrolV[1]
			axis = (axis.Magnitude > 1e-3) and axis.Unit or post.faceV
			-- идёт лицом по ходу, на разворотах смотрит по сектору поста
			self:moveTo(dt, goal, moving and ((vel > 0) and axis or -axis) or post.faceV)
			self:play(moving and self:anim("Walk") or post.idle)
		else
			self:moveTo(dt, self:seatAt() or self:standAt(), self:seatFaceAt() or self:faceAt())
			self:play(post.idle)
			self:maybeReseat(dt)
		end

	elseif self.state == "SUSPECT" then
		-- Своя слежка продолжает набираться и здесь: всматривание длится ровно
		-- столько, сколько шкала идёт до конца, а не фиксированную паузу.
		if self.selfSpotted then self:tickTrack(dt) end
		if self.timer < post.react then
			-- поднят по тревоге чужим постом: отрабатывает свою задержку реакции,
			-- поэтому экипаж вскидывается вразнобой, а не синхронно
		elseif post.seatV and not self.stood then
			-- сидящий сперва встаёт, иначе всматривался бы сидя на ящике
			if self.clipName ~= self:anim("StandUp") then
				self.standFrom = self.localPos
				self:play(self:anim("StandUp"))
			elseif self:clipDone() then
				self.stood = true
				self.localPos = self:standAt()
				self.localFace = self:faceAt()
				self.timer = post.react
				self:play(self:anim("Suspicious"))
			else
				-- корпус переезжает с ящика на настил ЗА ВРЕМЯ клипа: иначе он вставал
				-- бы сидя на месте и телепортировался на палубу в последнем кадре
				local a = math.clamp(self.clipT / self.clip.length, 0, 1)
				self.localPos = self.standFrom:Lerp(self:standAt(), a)
				self.localFace = lerpDir(self.localFace, self:faceAt(), math.min(1, dt * 5))
			end
		else
			self:play(self:anim("Suspicious"))   -- ладонь козырьком, всматривается
			self:turnTo(dt, self:faceTarget(nil), 3)  -- всматривается ИМЕННО в цель
			local ready = self.selfSpotted and (self.track >= 1)
				or (not self.selfSpotted and self.timer >= post.react + post.suspect)
			if ready and self.target then
				-- Заметил: поднимает вахту, перед очередью каждый выберет свою цель.
				self:reveal()
				self.boat:alert(self.target, self)
				-- Шок-клип — РЕДКИЙ АКЦЕНТ: не чаще раза в 3 минуты на пирата.
				-- Каждое повторное «заметил» в той же стычке проигрывало его
				-- заново — 5-6 шоков подряд читались как припадок. Повтор — без
				-- спектакля, сразу к делу.

				if nowClk - (self.spottedShownAt or -1e9) >= 180 then
					self.spottedShownAt = nowClk
					self:play(post.spotted, 0.06)
					self.state = "REACT"
				else
					self.state = "MOVE"
				end
				self.timer = 0
			elseif self.selfSpotted and self.track <= 0.02 then
				self.target = nil       -- показалось: возвращается на пост
				self.selfSpotted = false
				self.state = "RETURN"
			end
		end

	elseif self.state == "REACT" then
		-- шок: клип сам разворачивает и вскидывает, корпус доводим на цель
		self:turnTo(dt, self:faceTarget(nil), 5)
		if self:clipDone() or self.timer > 1.4 then
			self.state = "MOVE"
			self.timer = 0
		end

	elseif self.state == "MOVE" or self.state == "FIRE" then
		self:updateCombat(dt)

	elseif self.state == "RETURN" then
		-- Возвращаемся всегда на «стоячую» точку поста; кокпитный уже с неё сядет.
		-- Признак «на ногах» ровно один — stood. Раньше их было два (stood и sitting),
		-- и рассогласование их значений заставляло RETURN пропустить посадку: пират
		-- оставался стоять, но считался сидящим, и больше уже не вставал.
		if not self:moveTo(dt, self:standAt(), self:faceAt()) then
			self:play(self:anim("Walk"))
		elseif post.seatV and self.stood then
			if self.clipName ~= self:anim("SitDown") then
				self.standFrom = self.localPos
				self:play(self:anim("SitDown"))
			elseif self:clipDone() then
				self.stood = false
				self.localPos = self:seatAt()
				self.localFace = self:seatFaceAt()
				self.state = "WATCH"
				self.timer = 0
				self:play(post.idle)
			else
				local a = math.clamp(self.clipT / self.clip.length, 0, 1)
				self.localPos = self.standFrom:Lerp(self:seatAt(), a)
				self.localFace = lerpDir(self.localFace, self:seatFaceAt(), math.min(1, dt * 5))
			end
		else
			self.state = "WATCH"
			self.timer = 0
		end
	end
end

function Pirate:updateCombat(dt)
	local post = self.post
	if not self:targetAlive() then self.target = nil end

	if self.state == "MOVE" then
		if not self.target then
			self.state = "RETURN"
			return
		end
		local slot = self:fireSlot()
		local goal = post.fireV[slot]
		local step = goal - self.localPos
		-- на бегу смотрит по ходу (клип Run — бег вперёд), придя — на цель
		local face = (step.Magnitude > 0.4) and step.Unit or self:faceTarget(post.fireFaceV[slot])
		local arrived = self:moveTo(dt, goal, face)
		self:play(arrived and post.hold or self:anim("Run"))
		if arrived and self.timer > 0.35 then
			self.state = "FIRE"
			self.timer = 0
			self.burstLeft = 0
			self.shotClock = 0.25
			self.recheck = 0
		end
		return
	end

	-- FIRE: расширенный сектор, чтобы не «моргать» между FIRE и RETURN на краю
	local hrp = self.target
	local cf = self:postCF()
	local live = hrp and inSector(cf, hrp.Position, post.halfAngle + 25, post.rangeStuds * 1.2)
		and self:hasLOS(cf.Position, hrp)
	self.recheck = (self.recheck or 0) - dt
	if not live then self:cancelAim() end
	if self.burstLeft == 0 and ((live and self.shotClock <= dt) or (not live and self.recheck <= 0)) then
		self.recheck = TRACK_TICK
		self.target = self:chooseTarget(cf)
		live = self.target ~= nil
	end
	if live then
		self.lostFor = 0
		local slot = self:fireSlot()
		self:moveTo(dt, post.fireV[slot], self:faceTarget(post.fireFaceV[slot]))
		self:stepFire(dt)   -- клипом стрельбы/паузы управляет он сам, иначе бы спорили
	else
		self.lostFor += dt
		self:play(post.hold)
		if self.lostFor > LOSE_TARGET then
			self.target = nil
			self.state = "RETURN"
			self.timer = 0
		end
	end
end

function Boat:engage(why)
	if self.phase == "WRECK" or self.phase == "DERELICT" or self.retreating then return end
	if self.raidOver then return end -- отпущенный на рассвете налёт к плоту не возвращается
	self.aggroAt = self.age
	if self.aggro then return end
	self.aggro = true
	-- Грузовой не гоняется: он торговец, а не боевая единица. Охранник стреляет, но
	-- сам катер курс не меняет — иначе с него нельзя было бы снять груз.
	if self.spec.hunts then self.phase = "ESCORT" end
	-- Встаём на орбиту с той точки, где уже находимся, и обходим плот в ту сторону,
	-- куда уже идём: иначе первым же манёвром катер разворачивался бы на 180°.
	local center = self:center()
	if center then
		local rel = flat(self.originCF.Position) - flat(center)
		if rel.Magnitude > 1 then
			self.orbit = math.atan2(rel.Z, rel.X)
			local tang = Vector3.new(-math.sin(self.orbit), 0, math.cos(self.orbit))
			self.side = (self.heading:Dot(tang) >= 0) and 1 or -1
		end
	end
	self:log("катер пошёл на сближение: " .. why)
end

-- кто-то увидел цель → поднимаем всех, но каждый со своей задержкой
function Boat:alert(target, from)
	local raised = false
	for _, p in ipairs(self.crew) do
		if not p.dead and p.state == "WATCH" then
			p.target = target
			p.timer = 0
			p.lostFor = 0
			p.selfSpotted = false   -- поднят по тревоге: идёт по своей задержке реакции
			p:mirrorTo(target)
			-- reveal() тут НЕ вызываем: свою шкалу слежки он ещё не набрал, и бар над
			-- ним должен оставаться шкалой, пока он не разглядит игрока сам
			p.state = "SUSPECT"
			raised = true
		end
	end
	self:engage(from and ("цель заметил пост " .. from.post.name) or "цель обнаружена")
	if raised and from then self:log(("цель заметил пост %s"):format(from.post.name)) end
end

-- ═══ ОБХОД ОСТРОВОВ ═══
-- Катер рулит только желаемым курсом, самих островов он не «видит» — и заплывал
-- прямо в сушу, как только остров вставал между ним и плотом. След островов
-- (центр + радиус по суше) публикует WorldEventSpawner в _G.IslandPositions —
-- тот же, по которому ResourceSpawner не роняет ресурсы на сушу.
local AVOID_CLEAR = 28    -- запас до берега: корпус, волна, погрешность следа
local AVOID_AHEAD = 220   -- насколько вперёд смотрим по курсу

local function avoidIslands(pos, wantDir, list)
	if not list or #list == 0 then return wantDir end

	for _, isl in ipairs(list) do
		local margin = (isl.radius or 0) + AVOID_CLEAR
		local toC = flat(isl.center - pos)
		local d = toC.Magnitude
		if d < margin then
			-- УЖЕ В ЗАПРЕТНОМ КРУГЕ (заплыл) — строго наружу, никаких компромиссов
			return (d > 1e-3) and (-toC.Unit) or wantDir
		end
		-- курс режет круг впереди? (проекция центра на курс в пределах взгляда,
		-- боковое отклонение меньше запретного радиуса)
		local forward = toC:Dot(wantDir)
		if forward > 0 and forward < AVOID_AHEAD + margin then
			local lateral = (toC - wantDir * forward).Magnitude
			if lateral < margin then
				-- уводим на касательную к кругу с той стороны, куда уже смещены:
				-- cross.Y >= 0 — центр слева по курсу, значит обходим справа
				local side = (wantDir:Cross(toC).Y >= 0) and -1 or 1
				local tangent = math.asin(math.clamp(margin / d, 0, 1))
				return rotateY(toC.Unit, side * tangent).Unit
			end
		end
	end
	return wantDir
end

-- доворот к нужному курсу с ограничением по скорости поворота
function Boat:steer(wantDir, dt)
	if not wantDir or wantDir.Magnitude < 1e-3 then return end
	wantDir = flat(wantDir)
	if wantDir.Magnitude < 1e-3 then return end
	wantDir = wantDir.Unit
	for _, other in ipairs(self.neighbours or {}) do
		local delta = flat(other.originCF.Position - self.originCF.Position)
		local ahead = delta:Dot(wantDir)
		local gap = self.halfHull + other.halfHull + 3
		if ahead > 0 and ahead < gap + 18 and (delta-wantDir*ahead).Magnitude < gap then
			local side = wantDir:Cross(delta).Y >= 0 and -1 or 1
			wantDir = rotateY(delta.Unit, side * math.asin(math.min(1, gap/delta.Magnitude)))
			self.driftDir = nil
		end
	end
	-- обход островов применяется К ЛЮБОМУ курсу: и погоне, и эскорту, и уходу
	if self.hullPos then
		wantDir = avoidIslands(self.hullPos, wantDir, self.islands)
	end
	local cur = self.heading
	local ang = math.acos(math.clamp(cur:Dot(wantDir), -1, 1))
	local maxTurn = TURN_RATE * dt
	if ang <= maxTurn then
		self.heading = wantDir
	else
		-- ЗНАК ВАЖЕН: rotateY(v, a) — это поворот на +a вокруг Y, а cross.Y > 0
		-- означает, что цель левее. Со знаком наоборот катер доворачивал длинной
		-- дорогой через 270° и на полном ходу уносился на сотни студов от плота.
		local sign = (cur:Cross(wantDir).Y >= 0) and 1 or -1
		self.heading = rotateY(cur, sign * maxTurn).Unit
	end
end

-- проходим близко, но не впритирку: у большого плота свой габарит
function Boat:passOffset()
	local raftRad = self.raftRad
	local distance = self.warning and self.warning.warningDistance or self.spec.distance
	return math.max(distance or PASS_OFFSET, raftRad + math.max(PASS_CLEAR, (self.halfHull or 16) + 7))
end

function Boat:aliveCrew()
	local n = 0
	for _, p in ipairs(self.crew) do
		if not p.dead and not p.fall then n += 1 end
	end
	return n
end

-- У RaiderL0 штурвал совмещён с кормовым постом, у Patrol он в кокпите.
-- Стрелок на баке сменяется физически: сменщик идёт на его маркер.
local function aboard(p)
	return p and not p.dead and not p.fall and not p.overboard
end

function Boat:watch()
	if not self.spec.hunts then return end
	if not self.rolesSet then
		self.rolesSet = true
		for _, p in ipairs(self.crew) do
			if p.post.name == "Bow" then self.gunner = p
			elseif p.post.name == "Stern" or p.post.name == "Cockpit" then self.helm = p end
		end
	end
	if self.turret and self.gunner and not aboard(self.gunner) then
		self.replaceAt = self.replaceAt or self.age + 6
	end
	if self.gunner and not aboard(self.gunner)
		and (not self.turret or (not self.replaced and not self.retreating and self.age >= self.replaceAt)) then
		local replacement
		for _, p in ipairs(self.crew) do
			if aboard(p) and (not replacement or p ~= self.helm) then replacement = p end
		end
		if replacement then
			if self.turret then
				self.replaced = true
				replacement.target, replacement.changingPost = nil, true
			end
			replacement.post = self.gunner.post
			replacement:cancelAim()
			replacement.mirror, replacement.stood = false, true
			replacement.timer, replacement.lostFor = 0, 0
			replacement.state = replacement.target and "MOVE" or "RETURN"
			self.gunner = replacement
		end
	end
	if self.helm and not aboard(self.helm) then
		self.driftUntil = self.driftUntil or self.age + 3
		if self.age >= self.driftUntil then
			self.helm = self.gunner
			for _, p in ipairs(self.crew) do
				if aboard(p) and p ~= self.gunner then self.helm = p break end
			end
			self.driftUntil = nil
		end
	end
end

function Boat:badlyDamaged()
	if self.hullHP and self.hullMax then return self.hullHP <= self.hullMax * .25 end
	local d = self.damage
	return d and (d.flood >= .4 or d.lostArea >= math.max(1, d.totalArea) * .3)
end

function Boat:course(dt, center, front, raftRad, islands, hullPos)
	self.raftRad, self.islands, self.hullPos = raftRad, islands, hullPos
	local flatPos = flat(self.originCF.Position)
	local flatCtr = flat(center)
	local toRaft = flatCtr - flatPos
	local dist = toRaft.Magnitude

	-- Курс и скорость плота меряем сами: он то идёт под парусом, то стоит на якоре,
	-- и «висеть у борта» — это держать ЕГО скорость, а не свою.
	if self.lastCtr then
		local v = (flatCtr - self.lastCtr) / math.max(dt, 1e-3)
		self.raftVel = self.raftVel and self.raftVel:Lerp(v, math.min(1, dt * 2)) or v
	end
	self.lastCtr = flatCtr
	-- скорость плота ограничиваем своей: удержать более быстрый плот всё равно нельзя
	local raftVel = self.raftVel or Vector3.zero
	local topSpeed = self.spec.speed
	if raftVel.Magnitude > topSpeed then raftVel = raftVel.Unit * topSpeed end

	-- ── сторона, с которой сейчас противник: по ней кокпитный выбирает борт ──
	self.sideScan = (self.sideScan or 0) - dt
	if self.sideScan <= 0 then
		self.sideScan = 0.35
		local ref = nil
		for _, p in ipairs(self.crew) do
			if not p.dead and p.target and p.target.Parent then
				ref = p.target.Position
				break
			end
		end
		ref = ref or center       -- цели нет — ориентируемся на сам плот
		local relX = self.originCF:PointToObjectSpace(ref).X
		if math.abs(relX) > 8 then self.threatSide = relX end -- мёртвая зона от дрожания
	end

	-- ── экипаж выбит: катер брошен ──
	if self.phase ~= "DERELICT" and self.phase ~= "WRECK" and (self.hadCrew or #self.crew > 0) and self:aliveCrew() == 0 then
		self.phase = "DERELICT"
		self.derelictAt = self.age
		self.aggro = false
		self.driftSpeed = self.turret and self.currentSpeed or topSpeed
		self:abandoned()
	end
	if self.phase ~= "DERELICT" and self.phase ~= "WRECK" and self.spec.hunts then
		self:watch()
		if not self.retreating and self:badlyDamaged() then
			self.retreating, self.aggro, self.phase = true, false, "LEAVE"
			self.leaveDir = dist > 1 and -toRaft.Unit or self.heading
			self:retreat()
		end
		if self.driftUntil then
			return math.max(0, (self.currentSpeed or topSpeed) - 5 * dt)
		end
	end

	-- ── стоит ли ещё держаться за плот ──
	if self.aggro then
		local seeing = false
		for _, p in ipairs(self.crew) do
			if not p.dead and p.target then
				seeing = true
				break
			end
		end
		if seeing then self.aggroAt = self.age end
		local why = nil
		if self.raid then
			why = nil -- налёт держится у плота до рассвета (DismissRaidBoats)
		elseif self.age - self.aggroAt > AGGRO_FORGET then
			why = "цель потеряна"
		elseif self.escortFor > ESCORT_MAX then
			why = "отвязался по времени"
		end
		if why then
			self.aggro = false
			if self.spec.hunts then self.phase = "LEAVE" end
			self:log("катер уходит: " .. why)
		end
	end
	-- ЗДЕСЬ БЫЛА тревога «игрок ближе 90 студов — замечаем без секторов». Она
	-- обходила и слежку, и проверку видимости: катер курсирует в ~70 студах, то есть
	-- срабатывала сразу и всегда. Игрока замечают ТОЛЬКО через сектор поста, прямую
	-- видимость и заполнение шкалы слежки (либо когда по экипажу открыли огонь).

	local speed = topSpeed
	if self.phase == "WRECK" then
		-- подбит: мотор взорван, ход быстро гаснет, курс не меняется
		self.driftSpeed = math.max(0, (self.driftSpeed or self.currentSpeed or 0) - 8 * dt)
		speed = self.driftSpeed

	elseif self.phase == "DERELICT" then
		-- Гасит ход и стоит: по нему можно полазить и забрать припасы. Корпус остаётся
		-- твёрдым, руля никто не держит — курс не меняется.
		self.driftSpeed = math.max(0, (self.driftSpeed or topSpeed) - 3 * dt)
		speed = self.driftSpeed

	elseif self.phase == "MOORED" then
		-- ГРУЗОВОЙ ПОДОШЁЛ И ЗАГЛУШИЛ МОТОР.
		-- ⚠️ ДВА РАЗНЫХ ПОВЕДЕНИЯ, И ГРАНИЦА МЕЖДУ НИМИ — ЖИВОЙ ЭКИПАЖ.
		-- Пока охрана жива, катер держится рядом с плотом: плот дрейфует, и
		-- «встал намертво» означало, что через полминуты он оставался за кормой,
		-- а его пират переставал доставать до игрока. Экипаж выбит — катер
		-- замирает по-настоящему: только тогда по палубе можно ходить, движущаяся
		-- заякоренная палуба игрока просто стряхнёт за борт.
		if self:aliveCrew() > 0 then
			local off = self.moorOffset
			if not off then
				off = flatPos - flatCtr          -- запомнили место относительно плота
				self.moorOffset = off
			end
			local d = (flatCtr + off) - flatPos
			if d.Magnitude > 2 then
				self:steer(d, dt)
				speed = math.min(topSpeed, d.Magnitude * 0.9)
			else
				speed = 0
			end
			self.driftSpeed = speed
		else
			self.driftSpeed = math.max(0, (self.driftSpeed or topSpeed) - 4 * dt)
			speed = self.driftSpeed
		end
		if self.age - (self.mooredAt or self.age) > (self.spec.linger or 240) then
			self.phase = "LEAVE"
			self:log("грузовой снялся и уходит")
		end

	elseif self.phase == "ESCORT" then
		-- КУРСИРУЕТ ВОКРУГ ПЛОТА: станция ползёт по окружности радиуса passOffset,
		-- а сама окружность едет вместе с плотом. Катер всё время держит плот на
		-- траверзе — то есть бортом, как раз под секторы экипажа. Направление обхода
		-- выбрано при сближении, чтобы не разворачиваться на 180° сразу по приходе.
		self.escortFor += dt
		local off = self:passOffset()
		local orbitSpeed = self.spec.orbit
		if self.turret and dist > 1 then
			-- После высадки или обхода не догоняем ушедшую за плот точку.
			self.orbit = math.atan2(-toRaft.Z, -toRaft.X)
		end
		self.orbit += (orbitSpeed / math.max(off, 1)) * self.side * dt
		local radial  = Vector3.new(math.cos(self.orbit), 0, math.sin(self.orbit))
		local tangent = Vector3.new(-math.sin(self.orbit), 0, math.cos(self.orbit)) * self.side
		local station = flatCtr + radial * off
		local d = station - flatPos
		local gap = d.Magnitude
		-- курс станции = обход по кругу + снос вместе с плотом
		local cruise = tangent * orbitSpeed + raftVel
		local base = (cruise.Magnitude > 0.5) and cruise.Unit or tangent
		-- Чем ближе к станции, тем больше курс задаёт обход, а не «лечу в точку».
		-- Без этого катер влетал в станцию поперёк и уходил в перелёт на сотню студов.
		local w = math.clamp(gap / 60, 0, 1)
		local wantDir = (gap > 1) and (d.Unit * w + base * (1 - w)) or base
		if wantDir.Magnitude < 0.05 then wantDir = base end
		-- На траверзе ось турели впереди центра корпуса. При необходимости
		-- доворачиваем нос, оставляя запас для движения цели по палубе.
		self.driftDir = nil
		if self.turret and self.turret.bearing then
			local bearing = self.turret.bearing
			if wantDir.Unit:Dot(bearing) < .14 then
				self.driftDir = wantDir.Unit
				local sign = bearing:Cross(wantDir).Y >= 0 and 1 or -1
				wantDir = rotateY(bearing, sign * math.rad(81))
			end
		end
		self:steer(wantDir, dt)
		speed = math.clamp(cruise.Magnitude + gap * 0.4, 2, self.spec.chase)
		if self.turret then
			speed = math.min(speed, math.max(orbitSpeed, (dist-off)*.55 + orbitSpeed))
			-- Разминувшись с соседом, катер смотрит в открытое море. Полный ход даём,
			-- только когда нос уже повёрнут к плоту, иначе его уносит на сотню студов.
			if dist > off + 8 then
				speed = math.max(6, speed * math.clamp(.5 + self.heading:Dot(toRaft.Unit), 0, 1))
			end
		end
		if self.boardingUntil and self.age < self.boardingUntil then speed = math.min(speed, 4) end

	elseif self.phase == "APPROACH" then
		-- Цель одна: дойти до плота. Курс пересчитывается каждый кадр, поэтому плот
		-- не «убежит» — катер ведёт на упреждение, пока не окажется рядом.
		local off = self:passOffset()
		local across = rotateY(front, math.pi / 2)
		self:steer((flatCtr + across * (off * self.side)) - flatPos, dt)
		-- Приход засчитываем ВПЛОТНУЮ. Прежняя проверка «dist < off*3 и нос уже в
		-- сторону» глушила мотор за пару сотен студов — со стороны катер «боялся»
		-- плота. Теперь грузовой встаёт бортом у самого плота, а патруль
		-- засчитывает проход только реально рядом.

		if dist < raftRad + (self.halfHull or 16) + 6
			or (dist < off * 1.3 and toRaft.Unit:Dot(self.heading) < -0.2) then
			if self.spec.hunts then
				self.phase = "LEAVE"
			else
				self.phase = "MOORED"   -- грузовой глушит мотор и встаёт под обыск
				self.mooredAt = self.age
				self.driftSpeed = speed
				self:log("грузовой подошёл и заглушил мотор")
			end
		end

	else -- LEAVE: идёт прямо и уходит за горизонт
		-- Если уход начался носом в плот, сначала отворачиваем от борта.
		if dist < self:passOffset() + 8 and dist > .01 and self.heading:Dot(toRaft) > 0 then
			self:steer(-toRaft, dt)
		else
			self:steer(self.leaveDir or self.heading, dt)
		end
	end
	return speed
end

-- Ограничитель после доворота и затопления. Сохраняем касательную часть
-- шага, даже когда нос ещё смотрит в препятствие. Плот тоже движется.
local function outside(pos, center, radius, fallback)
	local delta = pos - center
	if delta.Magnitude >= radius then return pos end
	return center + (delta.Magnitude > .001 and delta.Unit or fallback) * radius
end

function Boat:advance(speed, dt)
	local from = flat(self.originCF.Position)
	local dir = self.heading
	-- Небольшой снос на циркуляции, пока нос доворачивает под огонь.
	if self.phase == "ESCORT" and self.driftDir and dir:Dot(self.driftDir) > .94 then dir = self.driftDir end
	local pos = from + dir * (speed * dt)
	local push = self.folder and self.folder:GetAttribute("GunPush")
	if push then pos += push * dt end
	local half = self.halfHull or 16
	local limit = self.raftRad + half + 1
	if self.warning then limit = math.max(limit, self:passOffset() - 5) end
	pos = outside(pos, self.lastCtr, limit, -self.heading)
	for _, island in ipairs(self.islands or {}) do
		local center = flat(island.center)
		local radius = (island.radius or 0) + half + 2
		if (pos - center).Magnitude < radius then
			pos = outside(pos, center, radius, -self.heading)
			-- В узком проходе между берегом и плотом выходим к ближайшей
			-- точке пересечения двух границ, а не вдавливаемся обратно в плот.
			local axis = center - self.lastCtr
			local d = axis.Magnitude
			if (pos-self.lastCtr).Magnitude < limit and d > .001 and d > math.abs(limit-radius) then
				local x = (d*d + limit*limit - radius*radius) / (2*d)
				local y = math.sqrt(math.max(0, limit*limit - x*x))
				local tangent = rotateY(axis.Unit, math.pi / 2)
				pos = self.lastCtr + axis.Unit*x + tangent*(tangent:Dot(pos-self.lastCtr) < 0 and -y or y)
			end
		end
	end
	for _, other in ipairs(self.neighbours or {}) do
		local center = flat(other.originCF.Position)
		local separation = half + other.halfHull + 2
		if (pos-center).Magnitude < separation then
			local away = outside(pos, center, separation, -self.heading)
			if (away-self.lastCtr).Magnitude < limit then
				away = outside(away, self.lastCtr, limit, -self.heading)
			end
			local clear = (away-center).Magnitude >= separation - .001
			for _, isl in ipairs(self.islands or {}) do
				if (away-flat(isl.center)).Magnitude < (isl.radius or 0)+half+2 then clear = false end
			end
			if clear then pos = away elseif (from-self.lastCtr).Magnitude >= limit then pos = from end
		end
	end
	self.currentSpeed = (pos-from).Magnitude / dt
	return pos
end

return Logic
