-- ТАКТИКА ОТРЯДА ОСТРОВА. Кто давит, кто обходит, кто ждёт, кто бросает бомбу.
--[[
	Мозг (PirateIslandBrain) знает, как один пират видит, ходит и бьёт. Здесь
	отряд договаривается между собой:
	  • ЖЕТОНЫ АТАКИ — рубят и стреляют в одного игрока не все сразу. Остальные
	    обходят, держат круг и делают ложные замахи;
	  • ОКНО — острога улетела или игрок ранен: круг сжимается, все идут вперёд;
	  • ВЫКУРИВАНИЕ — засел на месте: пороховой кидает бомбу, стрелки прижимают;
	  • УКЛОНЕНИЕ — в опытного целятся острогой: отскочит. Рядовой просто мечется;
	  • ОТХОД — раненый один раз уходит к своим. Полегла половина отряда —
	    остальные собираются вместе и возвращаются разом, а не по одному;
	  • ПОИСК — потеряли: один на последнее место, другие режут путь, куда бежал.
	Отряд знает только то, что видел сам или услышал: игрока без прямой видимости
	здесь нет, есть лишь снимок s.seen.
	Модуль не знает про Roblox — см. tests/pirate_tactics.luau.
]]
local Tactics = {}

-- Доля решений, а не урона: числа боя остаются в PirateIslandDefs.COMBAT.
Tactics.T = {
	press = 2,          -- сабельников вплотную к одному игроку
	rush = 4,           -- столько же, когда острога улетела или игрок почти мёртв
	guns = 2,           -- стрелков, которые бьют одновременно
	ring = 11,          -- где ждут остальные
	campAfter = 4.5,    -- игрок стоит в пятачке столько секунд — выкуриваем
	campSpan = 6,
	bombCd = 14, bombMin = 10, bombMax = 42,
	aimedFor = .35,     -- столько в тебя целятся, прежде чем поймёшь
	dodgeCd = 9,
	hurt = .35,
	regroup = 6,
	mag = 6, reload = 1.9,
}
local T = Tactics.T

local function flat(a, b)
	return math.sqrt((a.x - b.x)^2 + (a.z - b.z)^2)
end

-- точка на расстоянии r от p; угол считаем от направления p → s
local function around(p, s, r, turn)
	local a = math.atan2(s.z - p.z, s.x - p.x) + turn
	return { x = p.x + math.cos(a) * r, y = s.y, z = p.z + math.sin(a) * r }
end

-- Точка нужна с проходимой землёй: пробуем обе стороны и ближе.
local function reachable(env, s, p, r, turn)
	for _, k in { 1, -1, .5, -.5 } do
		local at = around(p, s, r, turn * k)
		local d = flat(s, at)
		local step = d <= 4.5 and at or { x = s.x + (at.x - s.x) / d * 4.5, y = s.y, z = s.z + (at.z - s.z) / d * 4.5 }
		if d < 1 or env.safe(s, step) then return at end
	end
end

local function facing(p, s, limit)
	if not p.lx then return false end
	local d = flat(p, s)
	return d > .1 and ((s.x - p.x) * p.lx + (s.z - p.z) * p.lz) / d > limit
end

-- Не галдят хором. Предупреждение о бомбе и натиске важнее очереди.
local URGENT = { bomb = true, push = true, regroup = true }
local function say(s, now, word)
	local q = s.squad
	if now < (q.sayAt or 0) and not URGENT[word] then return end
	q.sayAt = now + 2.2
	s.order.say = word
end

local function squadOf(crew)
	local q
	for _, s in crew do q = q or s.squad end
	q = q or { marks = {}, full = 0 }
	for _, s in crew do s.squad = q end
	return q
end

-- Где игрока видели и давно ли он не двигался. Считаем только увиденное.
local function watch(q, crew, now)
	for id, mark in q.marks do
		if now - mark.last > 8 then q.marks[id] = nil end
	end
	for _, s in crew do
		for _, p in s.visible do
			local m = q.marks[p.id]
			if not m or flat(m, p) > T.campSpan then
				q.marks[p.id] = { x = p.x, z = p.z, since = now, last = now }
			else
				m.last = now
			end
		end
	end
end

local function regroup(q, group, now)
	if #group < 2 then return end
	local officer = group[1]
	for _, s in group do
		if s.officer then officer = s break end
		if s.seen and officer.seen and flat(s, s.seen) > flat(officer, officer.seen) then officer = s end
	end
	q.rally = { x = officer.x, y = officer.y, z = officer.z, untilT = now + T.regroup }
	say(officer, now, "regroup")
end

function Tactics.plan(env, now, crew)
	if #crew == 0 then return end
	local q = squadOf(crew)
	watch(q, crew, now)

	local groups, fighting = {}, {}
	for _, s in crew do
		s.role, s.post = nil, nil
		if s.disabled or s.returning or not s.detected or not s.seen then continue end
		table.insert(fighting, s)
		local id = s.seen.id or 0
		groups[id] = groups[id] or {}
		table.insert(groups[id], s)
	end
	if q.clear and (now > q.clear.untilT or not groups[q.clear.id]) then q.clear = nil end
	if #fighting == 0 then
		q.full, q.broken, q.rally = 0, nil, nil
		return
	end
	-- crew — только живые, поэтому потери видны по убыли
	q.full = math.max(q.full, #crew)
	if q.full >= 4 and #crew <= q.full / 2 and not q.broken then
		q.broken = true
		regroup(q, fighting, now)
	end
	if q.rally and now > q.rally.untilT then q.rally = nil end

	for id, group in groups do
		local p
		for _, s in group do if s.target then p = s.target break end end
		local spot = p or group[1].seen
		for _, s in group do if s.seen.t > (spot.t or now) then spot = s.seen end end
		table.sort(group, function(a, b) return flat(a, spot) < flat(b, spot) end)

		local open = p and (p.busy or (p.hp or 1) < .35)
		if open and now >= (q.pushAt or 0) then
			q.pushAt = now + 8
			say(group[1], now, "push")
		end
		local mark = q.marks[id]
		local camped = mark and now - mark.last < 5 and now - mark.since > T.campAfter

		-- Жетоны. Кто уже рубится, сохраняет место, иначе двое меняются на бегу.
		local swords, guns = {}, {}
		for _, s in group do table.insert(s.ranged and guns or swords, s) end
		table.sort(swords, function(a, b)
			if (a.target == nil) ~= (b.target == nil) then return a.target ~= nil end
			return flat(a, spot) - (a.pressing and 6 or 0) < flat(b, spot) - (b.pressing and 6 or 0)
		end)
		-- перед броском свои отходят из круга и ждут взрыва
		if open and q.clear and q.clear.id == id and not q.clear.thrown then q.clear = nil end
		local clear = q.clear and q.clear.id == id
		for i, s in swords do
			s.pressing = not clear and i <= (open and T.rush or T.press)
			s.role = s.pressing and "press" or (i == T.press + 1 and not clear and "flank" or "hold")
			s.slot = clear and i or i - T.press
		end
		-- Стрелки меняются: первым бьёт тот, кто дольше молчал.
		table.sort(guns, function(a, b)
			if a.canFire ~= b.canFire then return a.canFire end
			if (a.target == nil) ~= (b.target == nil) then return a.target ~= nil end
			return (a.lastShot or 0) < (b.lastShot or 0)
		end)
		for i, s in guns do
			s.role = i <= T.guns and "gun" or "angle"
			s.slot = i - T.guns
		end

		if p and #group > 1 then
			local other = swords[T.press + 1] or guns[T.guns + 1]
			if other and now >= (q.flankAt or 0) then
				q.flankAt = now + 11
				say(group[1], now, "flank")
			end
		end
		if camped and not open and (not q.clear or clear) and now >= (q.bombAt or 0) then
			local thrower, near
			for _, s in group do
				local d = flat(s, spot)
				if s.bomber and d < T.bombMax then thrower = s break end
			end
			if thrower then
				if not clear then
					q.clear = { id = id, untilT = now + 4 }
					say(thrower, now, "bomb")
				end
				for _, a in crew do near = near or flat(a, spot) < T.bombMin - 1 end
				if not near then
					q.bombAt = now + T.bombCd
					q.clear = { id = id, untilT = now + 3.4, thrown = true }
					thrower.order.bomb = { x = spot.x, y = spot.y, z = spot.z }
					thrower.throwing = now + 1.4
				elseif clear and q.clear.untilT - now < .3 then
					q.bombAt = now + 5      -- кто-то застрял рядом: бьёмся дальше, попробуем позже
				end
			end
		end

		-- Поиск: первый идёт на последнее место, другие — веером туда, куда бежал.
		if not p then
			for i, s in group do
				s.search = i - 1
			end
		end
	end
end

-- Цель движения сверх обычного боя. nil — решает мозг.
function Tactics.goal(env, s, now)
	local q, p, o = s.squad, s.target, s.order
	if not q then return end
	if s.throwing then
		if now < s.throwing then return s, 0 end
		s.throwing = nil
	end
	local spot = p or s.seen
	if not spot then return end

	-- В меня целятся острогой. Опытный ждёт и отскакивает, рядовой виляет.
	if p and p.aiming and flat(s, p) < 60 and facing(p, s, .985) then
		s.aimed = s.aimed or now
		if now - s.aimed > T.aimedFor and now >= (s.dodgeAt or 0) then
			s.dodgeAt = now + T.dodgeCd
			for _, side in { s.side, -s.side } do
				local d = math.max(.1, flat(s, p))
				local to = { x = s.x - (p.z - s.z) / d * 4.5 * side, y = s.y, z = s.z + (p.x - s.x) / d * 4.5 * side }
				if env.safe(s, to) then
					s.side = -side
					if s.skilled then
						o.dodge = side
						s.rolling = { goal = to, untilT = now + .5 }
						return to, 20
					end
					s.rolling = { goal = to, untilT = now + .7 }
					return to, 13
				end
			end
		end
	else
		s.aimed = nil
	end
	if s.rolling then
		if now < s.rolling.untilT then return s.rolling.goal, s.skilled and 20 or 13 end
		s.rolling = nil
	end

	-- Раненый отходит один раз: спиной к своим, а не через игрока.
	if (s.hp or 1) < T.hurt and not s.fled and not s.officer then
		s.fled = now + 7
		say(s, now, "hurt")
	end
	if s.fled and now < s.fled then
		o.wounded = true
		local d = flat(s, s.home)
		if d > 5 and flat(s.home, spot) > flat(s, spot) then return s.home, 11 end
		return reachable(env, s, spot, flat(s, spot) + 8, .5), 11
	end
	if q.rally then
		if flat(s, spot) < 7 and s.role == "press" then return end      -- из клинча не убегают
		o.hold = true
		if flat(s, q.rally) > 6 then return q.rally, 15 end
		return s, 0
	end

	if not p then return end
	local d = flat(s, p)
	if s.role == "flank" then
		-- за спину по дуге; за спиной ждать уже нечего
		if facing(p, s, -.2) or not p.lx then
			if d > 32 then return end
			return reachable(env, s, p, math.max(T.ring, d * .8), .9 * s.side), 14
		end
		s.role = "press"
	elseif s.role == "hold" and d < 26 and (d > 6 or q.clear) then      -- подошёл сам — рубим
		o.guard = true
		if d < T.ring + 3 and now >= (s.feintAt or 0) then
			s.feintAt = now + 4 + env.random() * 4
			o.feint = true
		end
		return reachable(env, s, p, T.ring + (s.slot or 0) % 2 * 3, .45 * s.side), 9
	elseif s.role == "angle" then
		o.guard = true
		return reachable(env, s, p, math.clamp(d, 24, 40), .7 * s.side), 12
	end
end

-- Веер поиска: снимок хранит направление бега, и часть отряда режет путь.
function Tactics.search(s, now, lost)
	local i, seen = s.search or 0, s.seen
	if i == 0 then return nil end
	local vx, vz = seen.vx or 0, seen.vz or 0
	local v = math.sqrt(vx * vx + vz * vz)
	local base = v > 3 and math.atan2(vz, vx) or math.atan2(s.z - seen.z, s.x - seen.x)
	local a = base + math.ceil(i / 2) * .75 * (i % 2 == 0 and 1 or -1)
	local r = math.min(26, 10 + lost * (v > 3 and 2.2 or 1.2))
	return { x = seen.x + math.cos(a) * r, y = seen.y, z = seen.z + math.sin(a) * r }
end

-- Патроны. true — стрелять нельзя, идёт перезарядка (окно для игрока).
function Tactics.reloading(s, now)
	if s.reloadTill then
		if now < s.reloadTill then return true end
		s.reloadTill, s.shots = nil, 0
	end
	return false
end

function Tactics.shot(s, now)
	s.lastShot = now
	s.shots = (s.shots or 0) + 1
	if s.shots >= T.mag then
		s.reloadTill = now + T.reload
		s.order.reload = true
		if s.squad then say(s, now, "reload") end
	end
end

return Tactics
