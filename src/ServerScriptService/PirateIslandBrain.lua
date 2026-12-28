-- Решения гарнизона. Мир даёт снимки позиций, видимость и проверку короткого
-- шага. Ни запрос пути, ни доклад не дают права идти или стрелять сквозь стену.
local Brain = {}

local function flat(a, b)
	return math.sqrt((a.x - b.x)^2 + (a.z - b.z)^2)
end

local function distance(a, b)
	return math.sqrt((a.x - b.x)^2 + (a.z - b.z)^2 + (a.y - b.y)^2)
end

local function offset(a, b, forward, side)
	local d = flat(a, b)
	local dx, dz = 1, 0
	if d > .01 then dx, dz = (b.x - a.x) / d, (b.z - a.z) / d end
	return { x = a.x + dx * forward - dz * side, y = a.y, z = a.z + dz * forward + dx * side }
end

local function point(a, t)
	return { x = a.x, y = a.y, z = a.z, t = t, id = a.id, vx = a.vx, vz = a.vz }
end

-- Свои могут быть невидимы для Raycast (CanQuery). Проверяем ещё и коридор
-- от дула до цели, в том числе если свой горит и временно не получает приказов.
function Brain.clear(s, p, crew)
	local dx, dz = p.x - s.x, p.z - s.z
	for _, a in crew do
		if a == s then continue end
		local t = ((a.x - s.x) * dx + (a.z - s.z) * dz) / math.max(.01, dx*dx + dz*dz)
		if t > 0 and t < 1 and (a.x - s.x - t*dx)^2 + (a.z - s.z - t*dz)^2 < 2.2^2
			and math.abs(a.y - (s.y + 1.5 + t * (p.y - s.y - 1.5))) < 3 then
			return false
		end
	end
	return true
end

-- Сначала всем собираем видимые цели. Тот, у кого выбор меньше, выбирает первым.
local function assign(env, now, crew, players, C)
	local ready, load = {}, {}
	for i, s in crew do
		s.order, s.visible, s.target, s.canFire = {}, {}, nil, false
		if s.disabled then continue end
		s.side = s.side or (i % 2 == 0 and 1 or -1)
		local homeD = flat(s, s.home)
		s.returning = homeD > C.leash or (s.returning and homeD > C.leashBack)
		local msg = s.message
		if msg and now >= msg.at then
			s.message = nil
			if now - msg.spot.t < C.giveUp and (not s.seen or msg.spot.t > s.seen.t) then
				s.detected, s.seen, s.order.caller = true, msg.spot, msg.by
			end
		end
		if s.returning or not s.detected then continue end
		for _, p in players do
			if distance(s, p) < C.aggro * 1.4 and env.los(s, p) then table.insert(s.visible, p) end
		end
		if #s.visible > 0 then table.insert(ready, s) end
	end
	table.sort(ready, function(a, b) return #a.visible < #b.visible end)
	for _, s in ready do
		local best, cost
		for _, p in s.visible do
			local score = (load[p.id] or 0) * 200 + distance(s, p) - (s.focus == p.id and 12 or 0)
			if not cost or score < cost then best, cost = p, score end
		end
		load[best.id] = (load[best.id] or 0) + 1
		if s.focus ~= best.id then s.cover, s.flank, s.closed = nil, nil, nil end
		s.target, s.focus, s.seen = best, best.id, point(best, now)
		if s.ranged then s.canFire = distance(s, best) <= C.rangedFire and Brain.clear(s, best, crew) end
		if now < (s.shoutAt or 0) then continue end
		s.shoutAt = now + C.shoutEvery
		for _, a in crew do
			local d = distance(s, a)
			if a ~= s and not a.disabled and not a.message and #a.visible == 0 and d <= (s.lookout and 90 or C.shoutRadius) then
				-- Передаём снимок, а не ссылку на движущегося игрока.
				a.message = { at = now + .35 + d / 110 + (a.react or 0) * .25, spot = s.seen, by = s.name }
			end
		end
	end
end

local function gun(env, s, p, now, C)
	local d = distance(s, p)
	if d > C.rangedFire then return p end
	local clear = s.canFire
	if clear and now >= (s.nextShot or 0) and s.role ~= "angle" then
		s.order.fire = p
		s.nextShot = now + C.shotCd
		if env.tactics then
			env.tactics.shot(s, now)
			s.nextShot, s.pinned = math.max(s.nextShot, s.reloadTill or 0), 0
		end
	end
	if d < C.rangedKeep then return offset(s, p, -8, s.side * 3) end
	if not clear then return offset(s, p, 0, s.side * 5) end
	-- Запоминаем пару «за ящиком / откуда стреляли». Пока заряжается,
	-- можно прятаться, даже если на следующем такте цель уже не видна.
	if now >= (s.coverAt or 0) then
		s.coverAt = now + 1.5
		for _, side in { s.side, -s.side } do
			for _, length in { 4, 7 } do
				local hide = offset(s, p, 0, side * length)
				if not env.los(hide, p) and env.safe(s, hide) then
					s.cover = { hide = hide, peek = point(s), enemy = point(p) }
					break
				end
			end
			if s.cover then break end
		end
	end
	if s.cover and (s.nextShot or 0) - now > .45 then return s.cover.hide end
end

local function duty(env, s, bodies, now, C)
	if s.track >= C.investigateAt and s.clue then return s.clue, 10 end
	if s.noise and now - s.noise.t <= C.hearCheck then return s.noise, 9 end
	for _, b in bodies do
		if not s.checked[b.id] and distance(s, b) < 32 and env.los(s, b) then
			s.checked[b.id] = true
			s.body = point(b, now)
			break
		end
	end
	if s.body and now - s.body.t < C.hearCheck then return s.body, 9 end
	s.body = nil
	if s.radius then
		if s.walk and (flat(s, s.walk) < 2 or now > s.untilT) then
			s.walk, s.wait = nil, now + 6 + env.random() * 9
		end
		if s.walk then return s.walk, 5 end
		if flat(s, s.home) > 3 then return s.home, 8 end
		s.wait = s.wait or now + env.random() * 4
		if now >= s.wait then
			local a, d = env.random() * 6.28, (.35 + env.random() * .65) * s.radius
			s.walk = { x = s.home.x + d * math.cos(a), y = s.y, z = s.home.z + d * math.sin(a) }
			s.untilT = now + 20
			return s.walk, 5
		end
	end
	return s.home, 8
end

local function decide(env, s, crew, bodies, now, C)
	if s.sleeping and not s.detected then return end
	if s.returning then return s.home, 8 end
	if not s.detected then return duty(env, s, bodies, now, C) end
	s.walk, s.body, s.wait = nil, nil, nil
	local p = s.target
	s.seen = s.seen or s.clue or point(s, now)
	local lost = now - s.seen.t
	if lost > C.giveUp then
		s.detected, s.seen, s.focus, s.cover = false, nil, nil, nil
		return s.home, 8
	end
	local tactics = env.tactics
	if tactics then
		tactics.reloading(s, now)
		local goal, speed = tactics.goal(env, s, now)
		if goal then return goal, speed end
	end
	if s.cover then
		local c = s.cover
		if lost > C.shotCd + .8 or flat(s.seen, c.enemy) > 6 or flat(s, c.peek) > 9 then
			s.cover = nil
		elseif not p or now < (s.nextShot or 0) then
			return ((s.nextShot or 0) - now > .45 and c.hide or c.peek), 14
		else
			s.cover = nil
			s.coverAt = 0
		end
	end
	if not p then
		-- Прижимаем: пара выстрелов туда, где он спрятался, пока другие обходят.
		if tactics and s.role == "gun" and lost > .6 and lost < 5 and (s.pinned or 0) < 3 and env.los(s, s.seen) then
			if now >= (s.nextShot or 0) and Brain.clear(s, s.seen, crew) then
				s.order.suppress, s.pinned = s.seen, (s.pinned or 0) + 1
				s.nextShot = now + .9
			end
			return
		end
		if flat(s, s.seen) <= 2 then s.checkedAt = s.seen.t end
		local fan = tactics and tactics.search(s, now, lost)
		if fan then return fan, 12 end
		if lost < C.forgetAfter and s.checkedAt ~= s.seen.t then return s.seen, 12 end
		local a = math.floor(lost / 2.5) * 2.4 * s.side
		return { x = s.seen.x + math.cos(a) * 8, y = s.seen.y, z = s.seen.z + math.sin(a) * 8 }, 10
	end
	if s.ranged then return gun(env, s, p, now, C), 14 end
	local d = flat(s, p)
	-- Одна промежуточная точка, затем сближение. Если пересчитывать
	-- перпендикуляр ежетактно, сабельник так и будет кружить вокруг цели.
	if d < 14 then s.closed = true end
	if d > 24 and s.closed then s.flank, s.closed = nil, nil end
	if not s.closed then
		if not s.flank then
			s.flank = offset(s, p, d * .62, math.min(13, d * .35) * s.side)
			s.closeAt = now + math.min(4, d / 16 + .6)
		end
		if flat(s, s.flank) > 2 and now < s.closeAt then return s.flank, 16 end
		s.closed = true
	end
	if now >= (s.swingAt or 0) then
		local reach = distance(s, p)
		if reach <= C.meleeReach * 1.6 then
			s.order.swing = "swing"
		elseif reach <= C.meleeReach * 2.6 and now >= (s.leapAt or 0) then
			s.order.swing, s.leapAt = "leap", now + 7
		end
		if s.order.swing then s.swingAt = now + C.swingCd end
	end
	if d > 2.5 or s.site and math.abs(p.y-s.y)>4 then return p, 16 end
end

-- Любой приказ, включая выпад и возврат, проходит через один фильтр.
-- Путь строится снаружи асинхронно. Каждый его отрезок проверяем заново.
local function navigate(env, s, goal, speed, now)
	local o = s.order
	local vertical = s.site and goal and math.abs(goal.y-s.y)>3
	if not goal or not vertical and flat(s, goal) < 1 then
		s.progress, s.route = nil, nil
		return
	end
	local function try(to, slim)
		local nextPos = offset(s, to, math.min(flat(s, to), 4.5), 0)
		if flat(s, nextPos) < .5 or not env.safe(s, nextPos, slim) then return false end
		o.move, o.speed = nextPos, speed
		return true
	end
	if not s.progress or flat(s, s.progress) > 1 or s.site and math.abs(s.y-s.progress.y)>1 then
		s.progress = point(s, now)
	elseif now - s.progress.t > 1 then
		s.progress, s.route, s.cover, s.flank = point(s, now), nil, nil, nil
		s.side, s.dodge = -s.side, now + .65
	end
	local route = s.route
	if route and (flat(route.goal, goal) > 6 or s.site and math.abs(route.goal.y-goal.y)>4) then route, s.route = nil, nil end
	if route then
		while route[route.at] and flat(s, route[route.at]) < 1.4
			and (not s.site or math.abs(s.y-route[route.at].y)<2.5) do route.at += 1 end
		-- На вертикальном участке луч вниз не видит пола. Доверяем только
		-- точке лазания, полученной от PathfindingService для TrussPart.
		local wp=route[route.at]
		if s.site and wp and (wp.climb or route[route.at-1] and route[route.at-1].climb) then
			o.move,o.speed=wp,speed
			return
		end
		if route[route.at] and try(route[route.at], true) then return end
		s.route = nil
	end
	if not vertical and now >= (s.dodge or 0) and try(goal) then return end
	if now >= (s.pathAt or 0) then
		o.path, s.pathAt = point(goal), now + 1.2
	end
	if vertical then return end
	for _, side in { s.side, -s.side } do
		if try(offset(s, goal, 0, 4 * side)) then return end
	end
	try(offset(s, goal, -3, 0))
end

function Brain.step(env, now, crew, players, bodies, C)
	assign(env, now, crew, players, C)
	if env.tactics then env.tactics.plan(env, now, crew) end
	for _, s in crew do
		if s.disabled then continue end
		local goal, speed = decide(env, s, crew, bodies, now, C)
		navigate(env, s, goal, speed, now)
	end
end

return Brain
