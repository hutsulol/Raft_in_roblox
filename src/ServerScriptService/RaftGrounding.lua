--[[
	ПЛОТ У БЕРЕГА: КОГДА СТОИТ, КОГДА И КУДА УХОДИТ.

	Плот всегда идёт носом вперёд, поэтому у острова прямо по курсу он вставал
	навсегда: тяга держала его на песке, а снять могли только десятки гребков.
	Здесь решается, что он сел, и как ему сойти. Модуль чистый (без сервисов
	Roblox): BoatMovement даёт замеры, получает курс и скорость. Тест —
	tests/raft_grounding.luau.

	sail    — обычный ход
	aground — стоим у берега: ждём, пока все вернутся на борт
	off     — отходим от берега, не разворачиваясь (сзади вода: оттуда пришли)
	turn    — стоим на чистой воде и доворачиваем нос мимо острова
]]
local G = {}
G.__index = G

G.DETECT      = 3    -- сек без хода у берега — значит, стоим
G.WAIT        = 40   -- все на борту столько секунд — уходим сами
G.WAIT_BUSY   = 120  -- то же, пока на острове враги или задание
G.STROKES     = 2    -- гребков подряд, чтобы уйти сразу
G.STROKE_GAP  = 8    -- сек, за которые эти гребки считаются подряд
G.OFF_SPEED   = 7
G.CLEAR       = 25   -- запас воды между плотом и островом
G.STUCK_CHECK = 4    -- раз в столько секунд проверяем, что отход идёт
G.OFF_LIMIT   = 60
G.TURN_LIMIT  = 10
G.TURN_DONE   = math.rad(15)
G.LEAN_OUT    = math.rad(20) -- насколько новый курс уводит в открытое море

-- Зажало под настилом у берега. Считаем смещение относительно плота:
-- волна двигает весь корпус вместе с застрявшим. Нырок и проход мимо
-- сбрасывают выдержку, как и пропущенные замеры.
function G.underHull(sample, now, offset, belowDeck, depth, masked, freeSwim)
	if not belowDeck or belowDeck < 1 or belowDeck > 5 or depth > 3.5 or masked or freeSwim then
		return nil, false
	end
	if not sample or now - sample.last > 0.5 or (sample.offset - offset).Magnitude > 1.5 then
		return { since = now, last = now, offset = offset }, false
	end
	sample.last = now
	return sample, now - sample.since >= 1.2
end

local function rotate(x, z, a)
	local c, s = math.cos(a), math.sin(a)
	return x * c - z * s, x * s + z * c
end
local function unit(x, z)
	local m = math.sqrt(x * x + z * z)
	if m < 1e-4 then return 0, 1 end
	return x / m, z / m
end

function G.new() return setmetatable({ mode = "sail", t = 0, wait = 0, strokes = 0, strokeAt = -1e9, clock = 0 }, G) end

-- гребок: копим подряд идущие
function G:stroke()
	if self.clock - self.strokeAt > G.STROKE_GAP then self.strokes = 0 end
	self.strokes += 1
	self.strokeAt = self.clock
end

function G:set(mode) self.mode, self.t, self.wait, self.strokes = mode, 0, 0, 0 end

local ANGLES = { 0, math.rad(35), math.rad(-35), math.rad(75), math.rad(-75) }
function G:heading(k)
	return rotate(self.backX, self.backZ, ANGLES[(k - 1) % #ANGLES + 1])
end

--[[ i: wants (есть ли тяга вперёд), speed, blocked (берег держит на отмели),
     x, z, radius (плот), fx, fz (нос), flowX, flowZ (течение), yawError,
     island = { x, z, r } | nil, ashore (кто-то на берегу), busy.
     Возвращает приказ { x, z, speed } либо { course = {x, z} } и событие. ]]
function G:step(dt, i)
	self.clock += dt
	local isle = i.island
	if not i.wants or not isle then
		if self.mode ~= "sail" then self:set("sail") end
		self.t = 0
		return nil
	end
	self.t += dt
	local ox, oz = unit(i.x - isle.x, i.z - isle.z)
	local gap = math.sqrt((i.x - isle.x) ^ 2 + (i.z - isle.z) ^ 2) - isle.r - i.radius

	if self.mode == "sail" then
		if gap > G.CLEAR + 40 or not (i.blocked or i.speed < 1) then self.t = 0 end
		if self.t >= G.DETECT then
			self:set("aground")
			return nil, "aground"
		end
		return nil
	end

	if self.mode == "aground" then
		if i.speed > 2.5 and not i.blocked then self:set("sail") return nil end
		self.wait = i.ashore and 0 or self.wait + dt
		local rowed = self.strokes >= G.STROKES and self.clock - self.strokeAt <= G.STROKE_GAP
		if not rowed and self.wait < (i.busy and G.WAIT_BUSY or G.WAIT) then return nil end
		-- назад по своему следу; если нос уже смотрит от острова — просто наружу
		self.backX, self.backZ = -i.fx, -i.fz
		if self.backX * ox + self.backZ * oz < .3 then self.backX, self.backZ = ox, oz end
		self:set("off")
		self.try, self.checkAt, self.checkX, self.checkZ = 1, G.STUCK_CHECK, i.x, i.z
		return { x = self.backX, z = self.backZ, speed = G.OFF_SPEED }, "leaving"
	end

	if self.mode == "off" then
		if gap >= G.CLEAR or self.t > G.OFF_LIMIT then
			self:set("turn")
			-- вдоль берега, в ту сторону, куда и так несёт, и чуть в море
			local tx, tz = -oz, ox
			if tx * i.flowX + tz * i.flowZ < 0 then tx, tz = -tx, -tz end
			local c, s = math.cos(G.LEAN_OUT), math.sin(G.LEAN_OUT)
			return { x = 0, z = 0, speed = 0, course = { x = tx * c + ox * s, z = tz * c + oz * s } }
		end
		if self.t >= self.checkAt then
			-- не сдвинулись — упёрлись кормой, пробуем под другим углом
			if (i.x - self.checkX) ^ 2 + (i.z - self.checkZ) ^ 2 < 9 then self.try += 1 end
			self.checkAt, self.checkX, self.checkZ = self.t + G.STUCK_CHECK, i.x, i.z
		end
		local hx, hz = self:heading(self.try)
		return { x = hx, z = hz, speed = G.OFF_SPEED }
	end

	-- turn
	if math.abs(i.yawError) < G.TURN_DONE and self.t > .5 or self.t > G.TURN_LIMIT then
		self:set("sail")
		return nil, "left"
	end
	return { x = 0, z = 0, speed = 0 }
end

-- Курс, который не ведёт на остров: сам dir либо ближайший к нему свободный.
function G.safeCourse(x, z, radius, dx, dz, islands, reach)
	local function clear(hx, hz)
		for _, isle in islands do
			local rx, rz = isle.x - x, isle.z - z
			local along = rx * hx + rz * hz
			if along > 0 and rx * rx + rz * rz < (reach + isle.r) ^ 2 then
				if math.abs(rx * hz - rz * hx) < isle.r + radius + 15 then return false end
			end
		end
		return true
	end
	for k = 0, 12 do
		for _, sign in (k == 0 and { 1 } or { 1, -1 }) do
			local hx, hz = rotate(dx, dz, math.rad(15 * k) * sign)
			if clear(hx, hz) then return hx, hz end
		end
	end
	return dx, dz
end

return G
