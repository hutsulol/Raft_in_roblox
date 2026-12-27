--!native
--[[
	МОЗГ ОТРЯДА «ПИРАТСКОЙ БАЗЫ» (BastionIsle_SCENE).

	ЗАЧЕМ. Раньше каждый пират сам бежал в последнюю точку игрока. Точка у всех
	была одна — отряд сбивался в кучу и ходил по одной тропе, как зомби. Здесь
	решает ОТРЯД: кто держит дом, кто прижимает огнём, кто обходит, кто режет путь
	к плоту и кто идёт по следу.

	ЧТО УМЕЕТ:
	  • ДЕЖУРСТВА — у каждого свой участок и свои дела (DUTIES), а не общий двор;
	  • СВЯЗЬ — видит только тот, кто видит. Остальные узнают криком: по радиусу, с
	    задержкой и дальше по цепочке. Снял дозорного тихо — остров не знает;
	  • РОЛИ — раздаются отряду целиком и пересматриваются (roleCounts/assign);
	  • ПОЗИЦИИ — место выбирается по укрытию, углу к игроку и расстоянию до своих,
	    двое в одну точку не идут;
	  • ПУТЬ — A* по сетке острова; обход прячется от взгляда игрока и не повторяет
	    тропу товарища;
	  • ОГОНЬ ПО ОЧЕРЕДИ — одновременно бьют не все, остальные двигаются;
	  • НЕСКОЛЬКО ИГРОКОВ — у каждого пирата своя цель (s.target), отряд делится между
	    всеми, кого видит. Сила растёт с числом игроков (POWER);
	  • ПОИСК — потеряли игрока: прочёсывают разные места, дом под охраной.

	⚠️ МОДУЛЬ НЕ ЗНАЕТ ПРО ROBLOX. Мир приходит через env, приказы уходят в
	soldier.order. Поэтому один и тот же код гоняется сотнями захватов вне Studio
	(tests/bastion_squad.luau) и работает в игре (BastionCrew.lua).
	Все координаты — ЛОКАЛЬНЫЕ, в системе острова: +Z — пляж, высадка.
]]

local Squad = {}
Squad.__index = Squad

local CELL = 3
local X0, Z0, W, H = -75, -66, 51, 47
local N = W * H
local STEP_UP, STEP_DOWN = 3.2, 5.5   -- круче пират не лезет / не спрыгивает
local SHORE = 1.2                     -- ниже — уже вода

local FIRE_RANGE  = 60
local SIGHT_RANGE = 78                -- поднятый по тревоге видит дальше, чем часовой
local SHOUT       = 58                -- радиус крика, дальше — только по цепочке
local LOST_AFTER  = 3                 -- сек без единого наблюдателя → поиск
local SEARCH_TIME = 26
local WARY_TIME   = 45
local BURST_TIME  = 0.75              -- очередь: стоит и стреляет

Squad.FIRE_RANGE = FIRE_RANGE

-- ── СИЛА ПО ЧИСЛУ ИГРОКОВ (1–4, больше четырёх — как четверо) ──
-- extra — сколько пиратов добавить к шести, hp — здоровье, reload — перезарядка,
-- gap — пауза между очередями ПО ОДНОМУ игроку, aim — прибавка к точности.
-- ⚠️ Числа подобраны симуляцией команд (tests/bastion_squad_team.luau): менять — с прогоном.
Squad.POWER = {
	{ extra = 0, hp = 100, reload = 2.5, gap = 1.05, aim = 0 },
	{ extra = 1, hp = 122, reload = 1.95, gap = .72, aim = .04 },
	{ extra = 3, hp = 145, reload = 1.75, gap = .6, aim = .06 },
	{ extra = 4, hp = 185, reload = 1.55, gap = .5, aim = .1 },
}
-- Кем пополняем: порядок = порядок выхода из дома.
Squad.RESERVE = { "Yard", "Ridge", "Cove", "Stores" }

-- Шанс попасть каждой пулей очереди. По бегущему и далёкому мажут: двигаться и
-- прятаться должно быть выгодно, а стоять столбом на виду — нет.
function Squad.hitChance(distance, speed, aim)
	return math.clamp((aim or 0) + .92 - distance / 115 - math.min(speed, 16) / 16 * .26, .16, .85)
end

-- ── ДЕЖУРСТВА ──
-- Остановка: x, z, куда смотреть, поза (Guard/Look/Hide), сколько стоять.
-- Участки не перекрываются: два хребта, двор, дом, тыл и берег.
Squad.DUTIES = {
	Captain = { speed = 5, stops = {
		{ 0, 6, 0, 40, "Guard", 9 },        -- на ступенях, принимает доклады
		{ 3, -9, 6, -17, "Look", 11 },      -- у верстака, над картой
		{ -15, -6, -40, 0, "Guard", 7 },    -- западное крыльцо
		{ 14, 4, 48, 6, "Guard", 7 },       -- проверяет восточный склад
	} },
	Gate = { speed = 6, stops = {
		{ -12, 18, 0, 60, "Guard", 9 },     -- вход во двор
		{ -30, 24, -23, 24, "Look", 8 },    -- пересчитывает груз
		{ -33, 36, -20, 70, "Guard", 8 },   -- край западной бухты
	} },
	Lookout = { speed = 6, stops = {
		{ 48, -6, 90, 30, "Guard", 12 },    -- восточный хребет, смотрит в море
		{ 54, 6, 60, 80, "Guard", 10 },
		{ 42, 12, 0, 40, "Look", 7 },       -- сверху присматривает за двором
	} },
	West = { speed = 6, stops = {
		{ -54, 6, -90, 40, "Guard", 11 },   -- западный хребет
		{ -48, 30, -40, 90, "Guard", 9 },
		{ -45, -3, 0, 6, "Look", 7 },
	} },
	East = { speed = 6.5, stops = {
		{ 24, -12, 40, -10, "Guard", 6 },   -- тыловой обход вокруг дома
		{ 9, -24, 0, -50, "Look", 8 },
		{ -24, -15, -40, -20, "Guard", 7 },
		{ -24, -3, -60, 10, "Guard", 5 },
		{ -24, -15, 0, -30, "Guard", 4 },
		{ 9, -24, 30, -30, "Guard", 4 },
	} },
	Beach = { speed = 6, stops = {
		{ 3, 30, 0, 90, "Guard", 8 },       -- кромка, ждёт лодку
		{ 27, 33, 40, 80, "Guard", 8 },
		{ 45, 42, 30, 90, "Look", 9 },      -- восточный мыс
		{ 27, 24, 24, 9, "Look", 6 },       -- бочки у склада
	} },
	-- резерв: выходит, только когда игроков двое и больше
	Yard = { speed = 6, stops = {
		{ 12, 15, 10, 60, "Guard", 8 },     -- восточная половина двора
		{ -6, 27, 0, 80, "Guard", 7 },
	} },
	Ridge = { speed = 6, stops = {
		{ 36, -9, 70, -20, "Guard", 9 },    -- склон между складом и хребтом
		{ 33, 9, 60, 40, "Look", 7 },
	} },
	Cove = { speed = 6, stops = {
		{ -39, 12, -70, 20, "Guard", 9 },   -- между бухтой и западным хребтом
		{ -33, -9, -60, -20, "Look", 7 },
	} },
	Stores = { speed = 6, stops = {
		{ 24, 12, 50, 40, "Look", 8 },      -- двери восточного склада
		{ 30, 0, 60, -10, "Guard", 7 },
	} },
}

-- Точки охраны дома: ближняя к угрозе и противоположная ей.
local ANCHORS = { { 0, 6 }, { -24, 0 }, { 24, -3 }, { 0, -24 } }

local LINES = {
	flankL    = { "Обхожу слева!", "Зайду слева!" },
	flankR    = { "Обхожу справа!", "Зайду справа!" },
	hunter    = { "Я за ним!", "Прижму его!" },
	intercept = { "Режу путь к плоту!", "Не уйдёт!" },
	support   = { "Прикрываю!", "Держу его!" },
	guard     = { "Дом на мне!", "Стерегу базу!" },
	wounded   = { "Я ранен!", "Прикройте!" },
	lost      = { "Куда он делся?", "Потерял его!" },
	search    = { "Проверю здесь!", "Осмотрю кусты!" },
	calm      = { "Ушёл. По местам!" },
	down      = { "Наших бьют!", "Минус один!" },
	two       = { "Их двое! Делимся!", "Двое! Берём каждого!" },
	three     = { "Их трое! Разбирай цели!", "Трое! Не кучковаться!" },
	many      = { "Целая команда! Все к бою!", "Их много! Каждому по цели!" },
	check     = { "Кто там?", "Показалось?" },
}

local sqrt, abs, floor, max, min = math.sqrt, math.abs, math.floor, math.max, math.min
local function dist2(ax, az, bx, bz)
	local dx, dz = ax - bx, az - bz
	return sqrt(dx * dx + dz * dz)
end
local function angleDiff(a, b)
	local d = (a - b) % (2 * math.pi)
	return if d > math.pi then d - 2 * math.pi else d
end

function Squad.new(env)
	return setmetatable({
		env = env, now = 0, y = table.create(N, -60), top = table.create(N, -60),
		walk = table.create(N, false), reach = table.create(N, false),
		cells = {}, bad = {}, searched = {},
		phase = "calm", contacts = {}, shouts = {}, soldiers = {},
		level = 1, power = Squad.POWER[1], views = {}, burstAt = {}, hot = {},
		nextAssign = 0, nextLine = 0, waryUntil = 0,
	}, Squad)
end

-- Сколько игроков пришло. Только растёт: гибель товарища не делает пиратов слабее.
function Squad:setLevel(count)
	local level = math.clamp(count, 1, #Squad.POWER)
	if level <= self.level then return false end
	self.level, self.power = level, Squad.POWER[level]
	return true
end

-- ════════ СЕТКА ════════
local function cellAt(x, z)
	local ix = math.clamp(floor((x - X0) / CELL + .5), 0, W - 1)
	local iz = math.clamp(floor((z - Z0) / CELL + .5), 0, H - 1)
	return iz * W + ix + 1
end
local function pos(i)
	local ix = (i - 1) % W
	return X0 + ix * CELL, Z0 + (i - 1 - ix) / W * CELL
end
Squad.cellAt, Squad.pos = cellAt, pos

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

function Squad:canStep(a, b)
	local dy = self.y[b] - self.y[a]
	return self.walk[b] and dy <= STEP_UP and dy >= -STEP_DOWN
end

local function neighbour(i, d)
	local ix = (i - 1) % W + d[1]
	local iz = floor((i - 1) / W) + d[2]
	if ix < 0 or iz < 0 or ix >= W or iz >= H then return nil end
	return iz * W + ix + 1
end

function Squad:build()
	local env = self.env
	for i = 1, N do
		local x, z = pos(i)
		local y = env.ground(x, z)
		if y then
			local block = y > SHORE and env.obstacle(x, y, z) or nil
			self.y[i], self.top[i] = y, max(y, block or y)
			self.walk[i] = y > SHORE and not block
		end
		if env.pause and i % 60 == 0 then env.pause() end
	end
	-- достижимое от двора: на отрезанную скалу никого не посылаем
	local start = self:nearestWalk(0, 9)
	if not start then return false end
	local queue, head = { start }, 1
	self.reach[start] = true
	while queue[head] do
		local i = queue[head]
		head += 1
		table.insert(self.cells, i)
		for k = 1, 4 do
			local j = neighbour(i, DIRS[k])
			if j and not self.reach[j] and self:canStep(i, j) and self:canStep(j, i) then
				self.reach[j] = true
				table.insert(queue, j)
			end
		end
	end
	self.ready = #self.cells > 200
	return self.ready
end

function Squad:nearestWalk(x, z, reachOnly, y)
	local best, bestD
	local c = cellAt(x, z)
	local cx, cz = (c - 1) % W, floor((c - 1) / W)
	for r = 0, 8 do
		for iz = max(0, cz - r), min(H - 1, cz + r) do
			for ix = max(0, cx - r), min(W - 1, cx + r) do
				if max(abs(ix - cx), abs(iz - cz)) == r then
					local i = iz * W + ix + 1
					if self.walk[i] and (not reachOnly or self.reach[i]) then
						local px, pz = pos(i)
						local d = dist2(x, z, px, pz) + (y and abs(self.y[i] - y) * 1.5 or 0)
						if not bestD or d < bestD then best, bestD = i, d end
					end
				end
			end
		end
		if best and r * CELL > bestD then break end
	end
	return best
end

-- Грубая видимость по сетке: дёшево, для выбора мест. Перед выстрелом решает луч.
function Squad:sees(ax, ay, az, bx, by, bz)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	local n = math.ceil(sqrt(dx * dx + dz * dz) / 2.4)
	local first, last = cellAt(ax, az), cellAt(bx, bz)
	local top = self.top
	for i = 1, n - 1 do
		local t = i / n
		local c = cellAt(ax + dx * t, az + dz * t)
		if c ~= first and c ~= last and top[c] > ay + dy * t then return false end
	end
	return true
end

-- ════════ ПУТЬ ════════
local gCost, fromCell, mark = table.create(N, 0), table.create(N, 0), table.create(N, 0)
local shut = table.create(N, 0)
local stamp = 0
local heap, heapF, size = {}, {}, 0
local function push(i, f)
	size += 1
	local k = size
	while k > 1 do
		local p = k // 2
		if heapF[p] <= f then break end
		heap[k], heapF[k] = heap[p], heapF[p]
		k = p
	end
	heap[k], heapF[k] = i, f
end
local function pop()
	local out = heap[1]
	local i, f = heap[size], heapF[size]
	size -= 1
	local k = 1
	while true do
		local c = k * 2
		if c > size then break end
		if c < size and heapF[c + 1] < heapF[c] then c += 1 end
		if heapF[c] >= f then break end
		heap[k], heapF[k] = heap[c], heapF[c]
		k = c
	end
	heap[k], heapF[k] = i, f
	return out
end

-- Что видно угрозе: общий кэш на весь отряд, пока она не отошла на пару клеток.
function Squad:viewFrom(threat)
	local v = self.views[threat.id]
	if not v or dist2(v.x, v.z, threat.x, threat.z) > 5 or abs(v.y - threat.y) > 4 then
		v = { x = threat.x, y = threat.y, z = threat.z, seen = {} }
		self.views[threat.id] = v
	end
	return v.seen
end

-- opt.threat + opt.hide: клетки на виду у игрока дороже — это и есть «обход».
-- opt.avoid: радиус вокруг угрозы, куда не суёмся. Тропы товарищей тоже дороже.
function Squad:path(a, b, soldier, opt)
	opt = opt or {}
	local crowd = {}
	for _, ally in self.soldiers do
		if ally ~= soldier and ally.path then
			for k = ally.at, #ally.path do
				local c = ally.path[k]
				crowd[c] = 5
				for d = 1, 4 do
					local j = neighbour(c, DIRS[d])
					if j then crowd[j] = max(crowd[j] or 0, 3) end
				end
			end
		end
	end
	local threat, hide = opt.threat, opt.hide or 0
	local seen = threat and hide > 0 and self:viewFrom(threat)
	local gx, gz = pos(b)
	stamp += 1
	size = 0
	gCost[a], fromCell[a], mark[a] = 0, 0, stamp
	push(a, 0)
	local expanded = 0
	while size > 0 do
		local i = pop()
		if shut[i] == stamp then continue end
		shut[i] = stamp
		if i == b then
			local back = {}
			while i ~= 0 do table.insert(back, i) i = fromCell[i] end
			local out = {}
			for k = #back, 1, -1 do table.insert(out, back[k]) end
			return out, gCost[b]
		end
		expanded += 1
		if expanded > 1800 then return nil end
		for k = 1, 8 do
			local d = DIRS[k]
			local j = neighbour(i, d)
			if j and shut[j] ~= stamp and self:canStep(i, j) then
				if k > 4 then
					-- наискосок — только если оба угла свободны: иначе плечом в стену
					local p, q = neighbour(i, { d[1], 0 }), neighbour(i, { 0, d[2] })
					if not (p and q and self:canStep(i, p) and self:canStep(i, q)) then continue end
				end
				local cost = (k > 4 and 4.24 or 3) + abs(self.y[j] - self.y[i]) * .8
				cost += (crowd[j] or 0) + (self.bad[j] and self.bad[j] > self.now and 14 or 0)
				if threat then
					local x, z = pos(j)
					if hide > 0 then
						if seen[j] == nil then
							seen[j] = self:sees(threat.x, threat.y + 1.5, threat.z, x, self.y[j] + 3, z)
						end
						if seen[j] then cost += hide end
					end
					if opt.avoid then
						local near = opt.avoid - dist2(x, z, threat.x, threat.z)
						if near > 0 then cost += near * 1.2 end
					end
				end
				local g = gCost[i] + cost
				if mark[j] ~= stamp or g < gCost[j] then
					mark[j], gCost[j], fromCell[j] = stamp, g, i
					local x, z = pos(j)
					push(j, g + dist2(x, z, gx, gz))
				end
			end
		end
	end
	return nil
end

function Squad:straight(ax, az, b)
	local bx, bz = pos(b)
	local d = dist2(ax, az, bx, bz)
	local n = math.ceil(d / 1.2)
	local ox, oz = (bz - az) / max(d, .01), -(bx - ax) / max(d, .01)
	local last = cellAt(ax, az)
	for i = 1, n do
		local t = i / n
		local x, z = ax + (bx - ax) * t, az + (bz - az) * t
		local c = cellAt(x, z)
		if c ~= last and not self:canStep(last, c) then return false end
		if not self.walk[cellAt(x + ox, z + oz)] or not self.walk[cellAt(x - ox, z - oz)] then return false end
		last = c
	end
	return true
end

function Squad:go(s, cell, opt)
	if not cell then return false end
	if s.goal == cell and s.path then return true end
	local from = self:nearestWalk(s.x, s.z, true, s.y - 3)
	if not from then return false end
	local path = self:path(from, cell, s, opt)
	if not path then
		self.bad[cell] = self.now + 12
		return false
	end
	s.path, s.at, s.goal, s.goOpt = path, 1, cell, opt
	s.stuckT, s.stuckX, s.stuckZ = self.now, s.x, s.z
	return true
end

function Squad:halt(s)
	s.path, s.goal = nil, nil
end

-- Ведёт по пути; true — дошёл (или идти некуда).
function Squad:follow(s, speed)
	local path = s.path
	if not path then return true end
	local last = #path
	while s.at < last do
		local x, z = pos(path[s.at])
		local d = dist2(s.x, s.z, x, z)
		-- раньше времени точку засчитываем, только если следующая видна напрямую:
		-- иначе на бегу срезал угол и упирался в пальму
		if d < .9 or d < max(1.7, speed * .19) and self:straight(s.x, s.z, path[s.at + 1]) then s.at += 1 else break end
	end
	-- срезаем угол: дальняя клетка пути, до которой можно пройти прямо
	local ahead = s.at
	for k = min(last, s.at + 5), s.at + 1, -1 do
		if self:straight(s.x, s.z, path[k]) then ahead = k break end
	end
	s.at = ahead
	local x, z = pos(path[ahead])
	if ahead == last and dist2(s.x, s.z, x, z) < 1.3 then
		self:halt(s)
		return true
	end
	s.order.x, s.order.z, s.order.speed = x, z, speed
	-- застрял: клетка перед ним помечается плохой, путь ищется заново
	if dist2(s.x, s.z, s.stuckX, s.stuckZ) > 1.6 then
		s.stuckT, s.stuckX, s.stuckZ = self.now, s.x, s.z
	elseif self.now - s.stuckT > 1.3 then
		s.stucks = (s.stucks or 0) + 1
		s.order.jump = true
		self.bad[path[ahead]] = self.now + 15
		local goal, opt = s.goal, s.goOpt
		self:halt(s)
		if goal ~= path[ahead] then self:go(s, goal, opt) end
	end
	return false
end

-- ════════ СВЯЗЬ ════════
function Squad:say(s, key, force)
	if not force and self.now < self.nextLine then return end
	local pool = LINES[key]
	if not pool then return end
	self.nextLine = self.now + 1.7
	s.order.say = pool[self.env.random(#pool)]
end

function Squad:shout(s)
	s.shoutT = self.now
	table.insert(self.shouts, { x = s.x, z = s.z, t = self.now, by = s })
end

function Squad:alarm(s, heard)
	if s.aware then return end
	s.aware = true
	s.duty = nil
	s.hold = nil
	self:halt(s)
	s.aimAfter = self.now + (heard and .5 or .95) + (s.react or 0) * .6
	s.order.cry = heard and "hear" or "call"
	s.cryUntil = self.now + .82             -- крикнул / обернулся на крик, потом бежит
	self:shout(s)          -- услышал — передал дальше: так тревога идёт цепочкой
	self.nextAssign = min(self.nextAssign, self.now + .3)
end

function Squad:report(p, s, x, z, vx, vz)
	local c = self.contacts[p.id]
	if not c then
		c = { id = p.id }
		self.contacts[p.id] = c
	end
	c.x, c.y, c.z, c.vx, c.vz, c.t, c.by = x, p.y, z, vx, vz, self.now, s
	if not c.campX or dist2(x, z, c.campX, c.campZ) > 9 then c.campX, c.campZ, c.campT = x, z, self.now end
end

function Squad:sense(players)
	local now, env = self.now, self.env
	local fresh = false
	local here = {}
	for _, p in players do here[p.id] = true end
	for _, s in self.soldiers do
		s.sees = nil
		if s.disabled then continue end
		local bestD, mine
		for _, p in players do
			local d = dist2(s.x, s.z, p.x, p.z)
			if d > SIGHT_RANGE or not (s.aware or s.detected) then continue end
			local front = ((p.x - s.x) * s.lx + (p.z - s.z) * s.lz) / max(d, .1)
			if front < -.2 and d > 14 then continue end
			-- докладывает обо ВСЕХ, кого видит, а не только о ближнем
			if env.los(s.x, s.y + 1.5, s.z, p.x, p.y, p.z) then
				self:report(p, s, p.x, p.z, p.vx, p.vz)
				fresh = true
				if not bestD or d < bestD then s.sees, bestD = p, d end
				if s.target and s.target.id == p.id then mine = p end
			end
		end
		-- стреляет в СВОЮ цель; в чужую — только если та уже вплотную
		if mine and bestD > 15 then s.sees = mine end
		if s.detected and not s.aware then self:alarm(s, false) end
		if s.sees then
			s.lastSaw = now
		elseif s.hurtFrom and not s.sees then
			-- ранен из-за угла: знает направление, а не точное место
			local h = s.hurtFrom
			local c = self.contacts[h.id]
			if not c or now - c.t > 1.5 then
				self:report(h, s, h.x + env.random(-6, 6), h.z + env.random(-6, 6), 0, 0)
			end
			fresh = true
		end
		s.hurtFrom = nil
	end
	-- убит или уплыл: пока есть другие, на него сил не тратим
	for id in self.contacts do
		if not here[id] and #players > 0 then self.contacts[id] = nil end
	end
	-- крики доходят не сразу и не до всех
	for k = #self.shouts, 1, -1 do
		local cry = self.shouts[k]
		local age = now - cry.t
		for _, s in self.soldiers do
			if not s.aware and not s.disabled and s ~= cry.by then
				local d = dist2(s.x, s.z, cry.x, cry.z)
				if d < SHOUT and age > .35 + d / 110 + (s.react or 0) * .25 then self:alarm(s, true) end
			end
		end
		if age > 2.5 then table.remove(self.shouts, k) end
	end
	return fresh
end

-- Главная угроза: ближний к дому из тех, кого видят. Заодно — списки «видим» и «потеряли».
function Squad:threatNow()
	local hot, cold, score = {}, {}, {}
	for id, c in self.contacts do
		local age = self.now - c.t
		if age > SEARCH_TIME + LOST_AFTER then
			self.contacts[id] = nil
		else
			-- поправка держит выбор: двое на равном расстоянии не должны дёргать охрану
			score[c] = dist2(c.x, c.z, 0, 0) + age * 8 - (self.primary == c and 9 or 0)
			table.insert(age <= LOST_AFTER and hot or cold, c)
		end
	end
	local function order(a, b) return score[a] < score[b] end
	table.sort(hot, order)
	table.sort(cold, order)
	if #hot ~= #self.hot and max(#hot, #self.hot) > 1 then
		self.nextAssign = min(self.nextAssign, self.now + .4)
		if #hot > #self.hot and #hot > 1 and #hot > (self.counted or 1) then
			self.counted = #hot
			local by = hot[#hot].by
			if by and by.order then self:say(by, #hot == 2 and "two" or #hot == 3 and "three" or "many", true) end
		end
	end
	self.hot, self.cold = hot, cold
	self.primary = hot[1] or cold[1]
	return self.primary
end

-- ════════ РОЛИ ════════
-- Дом без охраны не остаётся, пока в строю хотя бы трое. Остальные делятся поровну
-- между игроками; роли считаются ОТДЕЛЬНО для каждой цели: и против двоих у каждого
-- игрока есть тот, кто прижимает, и тот, кто заходит сбоку.
local ATTACK = {
	[1] = { "support" },
	[2] = { "support", "flankL" },
	[3] = { "support", "flankL", "hunter" },
	[4] = { "support", "flankL", "intercept", "hunter" },
}

function Squad:orders(count)
	local targets = #self.hot > 0 and self.hot or self.cold
	local k = #targets
	local want = {}
	if count >= 3 then table.insert(want, { "guard", targets[1] }) end
	if count >= 5 + k then table.insert(want, { "guard2", targets[2] or targets[1] }) end
	local left = count - #want
	-- один из команды спрятался, пока шумят остальные: за ним идёт свой охотник
	local lost = targets == self.hot and self.cold[1]
	if lost and left > k + 1 then
		table.insert(want, { "hunter", lost })
		left -= 1
	end
	local share = {}
	for i = 1, left do
		local t = (i - 1) % k + 1
		share[t] = (share[t] or 0) + 1
	end
	for place = 1, left do
		for t = 1, k do
			if place <= (share[t] or 0) then
				table.insert(want, { (ATTACK[min(share[t], 4)])[place] or "support", targets[t] })
			end
		end
	end
	return want
end

function Squad:assign()
	self.nextAssign = self.now + 4
	local crew = {}
	for _, s in self.soldiers do
		if s.aware and not s.disabled then table.insert(crew, s) end
	end
	if #crew == 0 then return end
	local free = table.clone(crew)
	for _, w in self:orders(#crew) do
		local role, threat = w[1], w[2]
		-- сторона обхода — та, где уже есть кому идти; у каждой цели своя
		local ax, az = 0 - threat.x, 4 - threat.z
		if role == "flankL" then
			if not threat.flankSide or self.now - threat.flankT > 20 then
				local side = 0
				for _, s in free do side += (ax * (s.z - threat.z) - az * (s.x - threat.x)) end
				threat.flankSide, threat.flankT = side >= 0 and "flankL" or "flankR", self.now
			end
			role = threat.flankSide
		end
		local pick, bestC
		for k, s in free do
			local dT = dist2(s.x, s.z, threat.x, threat.z)
			local c
			if role == "guard" then
				c = dist2(s.x, s.z, 0, 0) - (s.boss and 45 or 0)
			elseif role == "guard2" then
				c = dist2(s.x, s.z, 0, -6)
			elseif role == "support" then
				c = abs(dT - 34) - (s.sees and s.sees.id == threat.id and 14 or 0)
			elseif role == "hunter" then
				c = dT - s.hp * .15
			elseif role == "intercept" then
				local ix, iz = self:cutoff(threat)
				c = dist2(s.x, s.z, ix, iz)
			else
				local cross = ax * (s.z - threat.z) - az * (s.x - threat.x)
				local good = (role == "flankL") == (cross >= 0)
				c = dT * .5 + (good and 0 or 25)
			end
			-- не перетасовывать без нужды: ни роли, ни цели
			local guard = role == "guard" or role == "guard2"
			if s.role == role and (guard or s.target == threat) then c -= 34
			elseif s.target == threat and not guard then c -= 14 end
			if s.hp < 40 and role ~= "support" and not guard then c += 40 end
			if not bestC or c < bestC then pick, bestC = k, c end
		end
		local s = table.remove(free, pick)
		if s.role ~= role then
			s.swaps = (s.swaps or -1) + 1
			s.roleT = self.now
			self:say(s, role == "guard2" and "guard" or role)
		end
		if s.role ~= role or s.target ~= threat then
			s.role, s.target, s.slot, s.nextSlot = role, threat, nil, 0
		end
	end
end

-- Где отрезать: бежит — упреждение, стоит — между ним и открытой водой.
function Squad:cutoff(t)
	local speed = sqrt(t.vx * t.vx + t.vz * t.vz)
	if speed > 5 then
		local lead = 2.6
		return t.x + t.vx * lead, t.z + t.vz * lead
	end
	local d = max(1, dist2(t.x, t.z, 0, 0))
	return t.x + t.x / d * 20, t.z + t.z / d * 20
end

-- ════════ ПОЗИЦИИ ════════
local SPEC = {
	support   = { near = 24, far = 46, angle = 0,   spread = 1.0, cover = 13, range = 1 },
	hunter    = { near = 11, far = 22, angle = .45, spread = 1.0, cover = 7,  range = 1.6 },
	flankL    = { near = 15, far = 32, angle = 1.75, spread = .55, cover = 8, range = 1.1 },
	flankR    = { near = 15, far = 32, angle = -1.75, spread = .55, cover = 8, range = 1.1 },
	intercept = { near = 13, far = 36, cover = 7, range = 1 },
	guard     = { cover = 9 },
	guard2    = { cover = 7 },
	wounded   = { near = 38, far = 75, cover = 26, range = .7 },
}

function Squad:anchor(role, threat)
	local near, far, nearD, farD
	for _, a in ANCHORS do
		local d = dist2(a[1], a[2], threat.x, threat.z)
		if not nearD or d < nearD then near, nearD = a, d end
		if not farD or d > farD then far, farD = a, d end
	end
	-- второй охранник: против одного — тыл, против двоих — сторона второго игрока
	return if role == "guard" or threat ~= self.primary then near else far
end

local ranked = {}
function Squad:choose(s, threat)
	local role = s.wounded and "wounded" or s.role
	local spec = SPEC[role]
	local baseAng = math.atan2(4 - threat.z, 0 - threat.x)
	local anchor = (role == "guard" or role == "guard2") and self:anchor(role, threat) or nil
	-- засел и не выходит: кольцо сжимается, охотник и фланг выкуривают
	local squeeze = math.clamp((self.now - (threat.campT or self.now) - 7) / 14, 0, 1)
	local press = role == "hunter" and 1 - .6 * squeeze or (role == "flankL" or role == "flankR") and 1 - .35 * squeeze or 1
	local cutX, cutZ
	if role == "intercept" then cutX, cutZ = self:cutoff(threat) end
	table.clear(ranked)
	local parity = self.env.random(2)
	for _, i in self.cells do
		if (i % 2) + 1 ~= parity then continue end        -- половины хватает, вдвое дешевле
		if self.bad[i] and self.bad[i] > self.now then continue end
		local x, z = pos(i)
		local d = dist2(x, z, threat.x, threat.z)
		local travel = dist2(x, z, s.x, s.z)
		local score = -travel * (role == "support" and .5 or .22)
		if anchor then
			local off = dist2(x, z, anchor[1], anchor[2])
			if off > 15 then continue end
			score -= off * .9
		else
			if d > 74 then continue end
			local near, far = spec.near * press, spec.far * press
			local off = if d < near then near - d elseif d > far then d - far else 0
			score -= off * spec.range
			if spec.angle then
				local a = angleDiff(math.atan2(z - threat.z, x - threat.x), baseAng)
				score -= max(0, abs(angleDiff(a, spec.angle)) - spec.spread * .5) * 15
			elseif cutX then
				score -= dist2(x, z, cutX, cutZ) * .55
			end
		end
		score += math.clamp(self.y[i] - threat.y, -6, 8) * .45
		for _, ally in self.soldiers do
			if ally == s or ally.disabled then continue end
			local ax, az = ally.x, ally.z
			if ally.slot then ax, az = pos(ally.slot.hide) end
			local gap = dist2(x, z, ax, az)
			if gap < 13 then score -= (13 - gap) * 3 end
			-- разные углы: игрок не должен накрывать двоих одним поворотом
			if gap < 30 and ally.aware then
				local a = angleDiff(math.atan2(z - threat.z, x - threat.x), math.atan2(az - threat.z, ax - threat.x))
				if abs(a) < .4 then score -= (.4 - abs(a)) * 22 end
			end
		end
		table.insert(ranked, { i, score, x, z, d })
	end
	table.sort(ranked, function(a, b) return a[2] > b[2] end)
	local best, bestS
	local eye = threat.y + 1.5
	for k = 1, min(#ranked, 56) do
		local c = ranked[k]
		if best and c[2] + spec.cover + 6 < bestS then break end
		local i, x, z = c[1], c[3], c[4]
		local hidden = not self:sees(threat.x, eye, threat.z, x, self.y[i] + 3, z)
		local peek
		if role ~= "wounded" then
			if not hidden and self:sees(threat.x, eye, threat.z, x, self.y[i] + 4.4, z) then
				peek = i
			elseif hidden then
				for q = 1, 8 do
					local j = neighbour(i, DIRS[q])
					if j and self.reach[j] and self:canStep(i, j) and self:canStep(j, i)
						and not (self.bad[j] and self.bad[j] > self.now) then
						local px, pz = pos(j)
						if self:sees(threat.x, eye, threat.z, px, self.y[j] + 4.4, pz) then peek = j break end
					end
				end
			end
		end
		local score = c[2] + (hidden and spec.cover or 0)
		-- укрытие от одного не должно подставлять под остальных
		for _, o in self.hot do
			if o ~= threat then
				local gap = dist2(x, z, o.x, o.z)
				if gap < 13 then score -= (13 - gap) * 1.5 end
				if gap < FIRE_RANGE and self:sees(o.x, o.y + 1.5, o.z, x, self.y[i] + 3, z) then score -= 5 end
			end
		end
		if peek and c[5] < FIRE_RANGE then score += 9
		elseif role == "guard2" then score += 3 end
		if hidden and not peek and role ~= "wounded" and not anchor then score -= 5 end
		if not bestS or score > bestS then
			best, bestS = { hide = i, peek = peek, covered = hidden }, score
		end
	end
	if best then
		best.tx, best.tz, best.t = threat.x, threat.z, self.now
	end
	return best
end

-- ════════ БОЙ ════════
function Squad:mayFire(s, p)
	if not p or self.now < (self.burstAt[p.id] or 0) or self.now < (s.nextShot or 0) or self.now < (s.aimAfter or 0) then return false end
	if dist2(s.x, s.z, p.x, p.z) > FIRE_RANGE then return false end
	-- очередь за тем, кто ждёт дольше: огонь переходит от стрелка к стрелку
	for _, o in self.soldiers do
		if o ~= s and o.sees and o.sees.id == p.id and not o.disabled and not o.path and o.slot and self.now >= (o.nextShot or 0) and self.now >= (o.aimAfter or 0)
			and (o.lastShot or 0) < (s.lastShot or 0) - .1 and dist2(o.x, o.z, p.x, p.z) < FIRE_RANGE then return false end
	end
	return true
end

function Squad:fire(s, p)
	s.order.fire = p
	s.lastShot = self.now
	s.burstUntil = self.now + BURST_TIME
	s.nextShot = self.now + self.power.reload + self.env.random() * .7
	self.burstAt[p.id] = self.now + self.power.gap      -- очередь у каждого игрока своя
	self.shotsFired = (self.shotsFired or 0) + 1
end

local ROUTE = {
	flankL = { hide = 7, avoid = 17 }, flankR = { hide = 7, avoid = 17 },
	intercept = { hide = 4, avoid = 13 }, support = { hide = 2.5, avoid = 18 },
	guard = { hide = 2, avoid = 14 }, guard2 = { hide = 3, avoid = 16 },
	hunter = { hide = 1.5 }, wounded = { hide = 9, avoid = 24 },
}

function Squad:combat(s, threat)
	local now, order = self.now, s.order
	order.fx, order.fz = threat.x, threat.z
	if s.sees then order.fx, order.fz = s.sees.x, s.sees.z end

	if now < (s.cryUntil or 0) then order.pose = "Look" return end

	local hurt = s.hp < 35
	if hurt and not s.woundT then
		s.woundT, s.wounded = now, true
		s.slot, s.nextSlot = nil, 0
		self:say(s, "wounded", true)
	elseif s.wounded and now - s.woundT > 7 then
		s.wounded = false                  -- перевязался — снова в деле, но издали
		s.slot, s.nextSlot = nil, 0
	end

	if s.burstUntil and now < s.burstUntil then order.pose = "Move" return end   -- бьёт с места

	-- игрок влез вплотную: сперва огонь, потом тактика
	local close = s.sees and dist2(s.x, s.z, s.sees.x, s.sees.z) < 15
	-- Одиночку некому прикрывать во время смены позиции.
	local alone = #self.soldiers == 1 and s.sees
	if (close or alone) and self:mayFire(s, s.sees) then
		self:fire(s, s.sees)
		order.pose = "Move"
		return
	end

	-- место пора менять: угроза ушла, укрытие простреливается или засиделся
	local slot = s.slot
	if slot and now >= (s.nextSlot or 0) then
		local moved = dist2(slot.tx, slot.tz, threat.x, threat.z)
		local stale = now - slot.t
		local anchorRole = s.role == "guard" or s.role == "guard2"
		if moved > (anchorRole and 16 or s.role == "hunter" and 6 or 10)
			or (slot.blind or 0) >= 2
			or (s.role == "hunter" and stale > 4.5) or stale > (anchorRole and 13 or 8) then
			slot = nil
		end
	end
	if not slot and now >= (s.nextSlot or 0) and self.budget > 0 then
		self.budget -= 1
		s.slot = self:choose(s, threat)
		s.nextSlot = now + 1.3 + self.env.random() * .9
		slot = s.slot
		if slot then
			local base = ROUTE[s.wounded and "wounded" or s.role]
			s.stance, s.stanceT = "hide", now
			if not self:go(s, slot.hide, { hide = base.hide, avoid = base.avoid, threat = { id = threat.id, x = threat.x, y = threat.y, z = threat.z } }) then
				s.slot, slot = nil, nil
			end
		end
	end
	slot = slot or s.slot

	local gap = dist2(s.x, s.z, threat.x, threat.z)
	if s.path then
		-- перебежка: далеко — бегом лицом вперёд, на виду вблизи — пятясь стволом к игроку
		local run = s.role == "hunter" and 14.5 or 15.5
		local arrived = self:follow(s, s.stance == "peek" and 9 or run)
		if not arrived then
			s.exposedAt = nil
			local exposed = s.sees and gap < 30
			order.pose = "Move"
			if not exposed then order.fx, order.fz = nil, nil end
			-- на ходу стреляет только преследователь, и только коротко
			if exposed and s.role == "hunter" and self:mayFire(s, s.sees) then self:fire(s, s.sees) end
			return
		end
		s.stanceT = now
	end
	-- В открытом поле даже при стрельбе не ждём бесконечно следующего выбора
	-- той же клетки (например, игрок дальше дальности револьвера).
	if #self.soldiers == 1 and (s.sees or not (slot and slot.covered)) then
		s.exposedAt = s.exposedAt or now
		if now - s.exposedAt > 3.5 then
			if slot then self.bad[slot.hide] = now + 8 end
			s.slot, s.nextSlot, s.exposedAt = nil, now + 1.5, nil
			self:alone(s, threat)
			return
		end
	else
		s.exposedAt = nil
	end
	if not slot then order.pose = "Low" return end

	if s.stance == "hide" then
		order.pose = slot.covered and "Hidden" or "Low"
		local wait = if slot.peek == slot.hide then .1 else .55 + (s.react or 0) * .3
		if slot.peek and now - s.stanceT > wait and now >= (s.nextShot or 0) - .35 and not s.wounded then
			s.stance, s.stanceT = "peek", now
			if slot.peek ~= slot.hide then self:go(s, slot.peek) end
		end
	else
		order.pose = "Peek"
		if s.sees then
			slot.blind = 0
			order.pose = "Move"
			if self:mayFire(s, s.sees) then
				self:fire(s, s.sees)
				s.stance, s.stanceT = "hide", now + BURST_TIME
				if slot.peek ~= slot.hide then self:go(s, slot.hide) end
				return
			end
		end
		if now - s.stanceT > 2.4 then
			if not s.sees then slot.blind = (slot.blind or 0) + 1 end
			s.stance, s.stanceT = "hide", now
			if slot.peek ~= slot.hide then self:go(s, slot.hide) end
		end
	end
end

-- ════════ ПОИСК ════════
-- Прикрывать уже некого. Сначала проверяет последнюю точку, затем обходит её.
-- Если тревога пришла вовсе без координат, идёт к дому за подмогой.
function Squad:alone(s, c)
	local now = self.now
	local x, z = c and c.x or 0, c and c.z or 9
	if not s.path and now >= (s.scanAt or 0) then
		local k = s.round or 0
		local best, cost
		local r = k == 0 and 0 or 12 + k % 3 * 4
		local tx, tz = x + math.cos(k * 2.4) * r, z + math.sin(k * 2.4) * r
		for _, i in self.cells do
			local px, pz = pos(i)
			local d = dist2(px, pz, tx, tz)
			if (not cost or d < cost) and dist2(px, pz, s.x, s.z) > 6
				and (self.bad[i] or 0) <= now then
				best, cost = i, d
			end
		end
		s.round, s.scanAt = k + 1, nil
		self:go(s, best)
	end
	if s.path and not self:follow(s, 11) then
		s.order.pose = "Move"
	else
		s.scanAt = s.scanAt or now + 1.2
		s.order.pose, s.order.fx, s.order.fz = "Look", x, z
	end
end

function Squad:searchSpot(s, c)
	local age = self.now - c.t
	local grow = min(9 + age * 2.2, 46)
	local cx, cz = c.x + c.vx * min(age, 2), c.z + c.vz * min(age, 2)
	local best, bestS
	for _ = 1, 46 do
		local i = self.cells[self.env.random(#self.cells)]
		local x, z = pos(i)
		local d = dist2(x, z, cx, cz)
		if d > grow + 8 then continue end
		local score = -abs(d - grow * .6) * .5 - dist2(x, z, s.x, s.z) * .25
		if not self:sees(s.x, s.y + 1.5, s.z, x, self.y[i] + 2, z) then score += 12 end   -- туда, где не видно
		local last = self.searched[i]
		if last and self.now - last < 18 then score -= 26 end
		for _, o in self.soldiers do
			if o ~= s and o.goal then
				local ox, oz = pos(o.goal)
				local gap = dist2(x, z, ox, oz)
				if gap < 20 then score -= (20 - gap) * 1.6 end
			end
		end
		if not bestS or score > bestS then best, bestS = i, score end
	end
	return best
end

function Squad:search(s, c)
	local now, order = self.now, s.order
	if #self.soldiers == 1 then
		self:alone(s, c)
		return
	end
	-- осмотренное помечаем: второй туда не пойдёт
	if now >= (s.nextMark or 0) then
		s.nextMark = now + .8
		for _, i in self.cells do
			local x, z = pos(i)
			if dist2(x, z, s.x, s.z) < 11 then self.searched[i] = now end
		end
	end
	local role = s.role
	if role == "guard" or role == "guard2" or role == "support" then
		-- дом и прикрытие на местах: следят за последней точкой
		order.fx, order.fz = c.x, c.z
		if s.path then
			if not self:follow(s, 11) then order.fx, order.fz = nil, nil end
		else
			order.pose = "Look"
		end
		order.pose = order.pose or "Move"
		return
	end
	if not s.path then
		if not s.lookUntil then
			s.lookUntil = now + 1.1 + self.env.random() * 1.3
			s.scan = self.env.random() * 6.28
		end
		if now < s.lookUntil then
			local a = s.scan + math.sin((s.lookUntil - now) * 2.4) * 1.1
			order.fx, order.fz = s.x + math.cos(a) * 10, s.z + math.sin(a) * 10
			order.pose = "Look"
			return
		end
		s.lookUntil = nil
		local spot = self.budget > 0 and self:searchSpot(s, c)
		if spot then
			self.budget -= 1
			self:go(s, spot)
			if self.env.random() < .35 then self:say(s, "search") end
		end
	end
	order.pose = "Move"
	self:follow(s, 11)
end

-- ════════ ДЕЖУРСТВО ════════
function Squad:calm(s)
	local now, order = self.now, s.order
	local plan = Squad.DUTIES[s.post]
	order.pose = "Patrol"
	-- шорох или выстрел: проверяет ОДИН ближайший, остальные поворачиваются
	if s.check then
		local c = s.check
		if c.go then
			if not s.path and dist2(s.x, s.z, c.x, c.z) > 6 and not c.sent then
				c.sent = true
				self:go(s, self:nearestWalk(c.x, c.z, true))
				self:say(s, "check")
			end
			if s.path then
				self:follow(s, 9)
				order.pose = "Move"
				if not s.path then c.untilT = now + 4 end
			else
				order.pose = "Look"
				order.fx, order.fz = c.x, c.z
			end
		else
			self:halt(s)
			order.fx, order.fz, order.pose = c.x, c.z, "Look"
		end
		if now > c.untilT then s.check = nil self:halt(s) end
		return
	end
	if not plan then return end
	local wary = now < self.waryUntil
	local duty = s.duty
	if not duty then
		-- после тревоги возвращается к ближнему делу, а не к началу круга
		local best, bestD = 1, nil
		for k, st in plan.stops do
			local d = dist2(s.x, s.z, st[1], st[2])
			if not bestD or d < bestD then best, bestD = k, d end
		end
		duty = { k = best }
		s.duty = duty
		self:halt(s)
	end
	local stop = plan.stops[duty.k]
	if not duty.untilT then
		if not s.path and not duty.sent then
			duty.sent = true
			if not self:go(s, self:nearestWalk(stop[1], stop[2], true)) then duty.untilT = now end
		end
		if self:follow(s, plan.speed * (wary and 1.45 or 1)) and not s.path then
			duty.untilT = now + stop[6] * (.75 + self.env.random() * .5) * (wary and .55 or 1)
		end
		return
	end
	order.pose = stop[5] == "Look" and "Look" or "Guard"
	order.fx, order.fz = stop[3], stop[4]
	-- двое сошлись — перебросятся парой слов, а не смотрят сквозь друг друга
	for _, o in self.soldiers do
		if o ~= s and not o.disabled and o.duty and o.duty.untilT and dist2(o.x, o.z, s.x, s.z) < 9 then
			order.fx, order.fz = o.x, o.z
		end
	end
	if now >= duty.untilT then s.duty = { k = duty.k % #plan.stops + 1 } end
end

-- Подозрение и слух: посылаем одного, а не всех сразу.
-- who — кто заметил сам: он и идёт. Иначе (выстрел) — ближайший.
function Squad:suspicion(x, z, radius, who)
	if self.phase ~= "calm" or self.now < (self.nextSuspicion or 0) then return end
	self.nextSuspicion = self.now + 1.5
	local best, bestD
	for _, s in self.soldiers do
		local d = dist2(s.x, s.z, x, z)
		if s.disabled or d > radius then continue end
		s.check = { x = x, z = z, untilT = self.now + 5 }
		if not s.boss and (not bestD or d < bestD) then best, bestD = s, d end
	end
	best = who or best
	if best then
		best.check = { x = x, z = z, go = true, untilT = self.now + 14 }
		self:halt(best)
	end
end

-- ════════ ТАКТ ════════
-- soldiers: id, post, x, y, z, lx, lz (взгляд), hp, react, boss, detected, track, hurtFrom, disabled.
-- players:  id, x, y, z, vx, vz.
function Squad:step(now, soldiers, players)
	self.now = now
	self.budget = 1                        -- один тяжёлый выбор места за такт: без рывков сервера
	if #soldiers < #self.soldiers then
		self.nextAssign = 0                -- потеря: роли раздаём заново сразу
		for _, s in soldiers do
			if s.aware then self:say(s, "down", true) break end
		end
	end
	self.soldiers = soldiers
	for _, s in soldiers do s.order = {} end

	self:sense(players)
	local threat = self:threatNow()
	local anyone = false
	for _, s in soldiers do anyone = anyone or s.aware end

	local phase = "calm"
	if anyone and threat then
		phase = if now - threat.t <= LOST_AFTER then "fight" else "search"
	end
	if phase ~= self.phase then
		if phase == "search" then
			for _, s in soldiers do
				self:halt(s)
				s.lookUntil, s.slot = nil, nil
			end
			if threat.by and threat.by.order then self:say(threat.by, "lost", true) end
			self.nextAssign = 0
		elseif phase == "fight" then
			for _, s in soldiers do s.slot, s.nextSlot = nil, 0 end
			self.nextAssign = 0
			table.clear(self.searched)
		else
			self.waryUntil = now + WARY_TIME
			for _, s in soldiers do
				if s.aware then
					s.aware, s.role, s.slot, s.wounded, s.duty, s.check = false, nil, nil, false, nil, nil
					s.target, s.mode = nil, nil
					s.order.standDown = true
					self:halt(s)
				end
			end
			table.clear(self.contacts)
			self.primary, self.counted, self.hot, self.cold = nil, nil, {}, {}
			if soldiers[1] then self:say(soldiers[1], "calm", true) end
		end
		self.phase = phase
	end
	if threat and anyone and (now >= self.nextAssign or (#soldiers == 1 and not soldiers[1].role)) then self:assign() end

	for _, s in soldiers do
		if threat or not s.aware then s.noContact = nil end
		if phase ~= "search" and threat then s.round, s.scanAt = nil, nil end
		if s.disabled then
			self:halt(s)
		elseif s.aware and not threat then
			-- Даже из calm возможна тревога без доклада: перехода обратно
			-- в calm тогда не будет, снять тревогу надо явно.
			s.noContact = s.noContact or now
			if now - s.noContact > 12 then
				s.aware, s.role, s.target, s.mode, s.check = false, nil, nil, nil, nil
				s.order.standDown = true
				self:halt(s)
			elseif #soldiers == 1 then
				self:alone(s)
			else
				s.order.pose = "Look"
			end
		elseif s.aware and s.role and threat then
			-- своя цель важнее общей: товарищи ещё дерутся, а этот уже ищет сбежавшего
			local t = s.target
			if not t or self.contacts[t.id] ~= t then t = threat s.target = t s.slot = nil end
			local mode = now - t.t <= LOST_AFTER and "fight" or "search"
			if s.mode ~= mode then
				if s.mode and phase == "fight" then
					self:halt(s)
					s.lookUntil, s.slot, s.nextSlot = nil, nil, 0
				end
				s.mode = mode
			end
			if mode == "fight" then self:combat(s, t) else self:search(s, t) end
		elseif s.aware then
			s.order.pose = "Look"          -- доля секунды между криком и приказом
			if threat then s.order.fx, s.order.fz = threat.x, threat.z end
		else
			self:calm(s)
		end
	end
	return phase
end

return Squad
