-- Решения абордажника. Мир, часы и физика остаются у вызывающего кода.
local B = {}
B.SWIM_SPEED = 10
B.BOARD_TIME = 0.55
B.WALK_SPEED = 10
B.WINDUP = 0.6
B.MAX_WAVE = 5 -- прежний пик ночной волны
B.GRACE = 4

function B.wave(count, hp, living, tutorial)
	if tutorial then return 1, 1 end
	local extra = math.clamp(living - 1, 0, 3)
	return math.min(B.MAX_WAVE, math.round(count * (1 + extra * 0.2))), hp * (1 + extra * 0.05)
end

function B.living(hp, rescue)
	return hp > 0 and not rescue
end

local function flat(d)
	return Vector3.new(d.X, 0, d.Z)
end

-- Одна проверка на подъём остроги, без повторного шанса каждый кадр.
local function sidestep(s, pos, ctx, reach)
	local threat
	for _, c in ctx.players do
		if c.aiming and B.living(c.hp, c.rescue) and not c.protected then
			local d = flat(pos - c.pos)
			if d.Magnitude > 3 and d.Magnitude < reach and (not c.look or c.look:Dot(d.Unit) > 0.45) then
				threat = c
				break
			end
		end
	end
	if threat and s.aim ~= threat.id and ctx.now >= (s.retry or 0) then
		s.retry = ctx.now + 2.4
		if ctx.roll < 0.4 then
			local dir = flat(pos - threat.pos).Unit
			s.side = Vector3.new(-dir.Z, 0, dir.X) * (ctx.signRoll < .5 and -1 or 1)
			s.untilSide = ctx.now + .42
		end
	end
	s.aim = threat and threat.id
	if ctx.now < (s.untilSide or 0) then return s.side end
end

local function separation(s, pos, ctx)
	local push = Vector3.zero
	for _, other in ctx.others do
		if other ~= s and other.phase == s.phase then
			local d = flat(pos - other.pos)
			if d.Magnitude < 4 then
				local dir = d.Magnitude > .01 and d.Unit or Vector3.xAxis * (s.id < other.id and -1 or 1)
				push += dir * (4 - d.Magnitude)
			end
		end
	end
	return push
end

function B.approach(s, dt, delta, velocity, steer, ctx)
	local gap = delta.Magnitude - 2
	if gap <= 0.1 then return nil end
	s.near = gap < 2 and (s.near or 0) + dt or 0
	if s.near > 0.45 then return nil end
	local dir = delta.Unit
	if gap > 4 then
		local side = sidestep(s, s.pos, ctx, 110)
		local push = separation(s, s.pos, ctx)
		local lateral = push - dir * push:Dot(dir)
		dir = (dir + lateral * .45 + (side or Vector3.zero) * .85).Unit
		if steer then dir = steer(dir) end
	end
	if gap < 15 then s.sprint = true
	elseif gap > 21 then s.sprint = false end
	local speed = s.sprint and 15 or math.clamp(B.SWIM_SPEED + velocity:Dot(dir), 3, 16)
	return dir * math.min(speed * dt, gap), speed
end

function B.landing(start, edge, center, topY)
	local dir = flat(edge - start)
	if dir.Magnitude < .05 then dir = flat(center - start) end
	return flat(edge) + (dir.Magnitude > .05 and dir.Unit or Vector3.zAxis) * 3 + Vector3.yAxis * topY
end

function B.occupied(s, land, others, frame)
	for _, other in others do
		if other == s then continue end
		local taken = other.phase == "jump" and other.landing and frame:PointToWorldSpace(other.landing)
			or other.phase == "deck" and other.pos
		if taken and (taken - land).Magnitude < 2.5 then return true end
	end
	return false
end

function B.alongEdge(delta, velocity, dt)
	local dir = delta.Magnitude > .01 and delta.Unit or Vector3.zAxis
	return (Vector3.new(-dir.Z,0,dir.X)*8 + velocity + dir*(delta.Magnitude-2)*5) * dt
end

-- Обе точки едут с настилом. Сначала поднимаемся над бортом, потом переносим ноги.
function B.jump(from, land, t)
	local a = math.min(t / B.BOARD_TIME, 1)
	local p = from:Lerp(land, math.clamp((a - .28) / .64, 0, 1))
	return Vector3.new(p.X, from.Y + (land.Y-from.Y)*a + 6*math.sin(math.pi*a), p.Z)
end

function B.choose(pos, candidates, s, ctx)
	local best, score, sentry, range = nil, math.huge, nil, 28
	for _, c in candidates do
		if not B.living(c.hp, c.rescue) or c.protected or not c.deck then continue end
		local d = (c.pos - pos).Magnitude
		if math.abs(c.pos.Y - pos.Y) > 5 or d > 85 then continue end
		if s.unreachable == c.id and ctx.now < s.retryPath then continue end
		if s.pending and s.pending.id == c.id then return c end
		if c.sentry then
			if d < range then sentry, range = c, d end
		else
			local cost = d - (s.target == c.id and 3 or 0)
			for _, other in ctx.others do
				if other ~= s and other.phase == "deck" and other.target == c.id then cost += 24 end
			end
			if cost < score then best, score = c, cost end
		end
	end
	if sentry and (not best or range < (best.pos-pos).Magnitude) then return sentry end
	return best
end

-- Проверяем прогресс в координатах плота: течение само по себе не считается шагом.
local function stalled(s, pos, target, ctx)
	if not target then s.probe = nil return false end
	local here = ctx.frame:PointToObjectSpace(pos)
	local probe = s.probe
	if not probe or probe.id ~= target.id or (probe.pos-here).Magnitude > .75 then
		s.probe = { id=target.id, pos=here, at=ctx.now }
	elseif ctx.now - probe.at > 1 then
		s.probe = nil
		return true
	end
	return false
end

-- Удар привязан и к жертве, и к месту замаха на движущейся палубе.
-- В момент контакта заново проверяем дистанцию, преграду и состояние цели.
function B.fight(s, now, pos, target, obstacle, swing, ctx)
	local push = separation(s, pos, ctx)
	local d = target and (target.pos - pos).Magnitude
	local kind, id, interval
	local pending = s.pending
	if obstacle then
		kind, id, interval = "wall", obstacle, math.max(1, swing)
	elseif pending and pending.kind == "raft" and ctx.deck and ctx.floor then
		kind, id = "raft", ctx.floor
	elseif target and not ctx.blocked then
		kind, id, interval = "player", target.id, 1.3
	elseif ctx.deck and ctx.floor then
		kind, id, interval = "raft", ctx.floor, 2.5
	end
	if pending then
		if pending.id ~= id or pending.kind ~= kind or not ctx.deck then
			s.pending = nil
			return "miss"
		end
		if now < pending.at then return "hold" end
		s.pending = nil
		if kind == "player" and (d > 5 or (target.pos - ctx.frame:PointToWorldSpace(pending.point)).Magnitude > 2.6) then
			return "miss"
		end
		return "hit", kind
	end

	local stuck = stalled(s, pos, kind == "player" and d > 5 and target, ctx)
	local side = sidestep(s, pos, ctx, 42)
	if side then
		local step = pos + side * 3
		if ctx.safe(step) then return "dodge", step end
	end
	if not stuck and push.Magnitude > 1.65 and ctx.safe(pos + push) then return "walk", pos + push end
	if kind == "player" and d > 5 then
		local dir = flat(target.pos - pos)
		if not stuck and dir.Magnitude > .01 then
			local step = pos + dir.Unit * 3 + push
			if ctx.safe(step) then return "walk", step end
			local sideStep = Vector3.new(-dir.Unit.Z, 0, dir.Unit.X) * 2
			for _, sign in {1, -1} do
				step = pos + dir.Unit * 2 + sideStep * sign
				if ctx.safe(step) then return "walk", step end
			end
		end
		s.unreachable, s.retryPath = target.id, ctx.now + 3
		if ctx.deck and ctx.floor then kind, id, interval = "raft", ctx.floor, 2.5
		else kind = nil end
	end
	if not kind then return "walk", ctx.edge or ctx.frame.Position end
	if now < (s.ready or 0) then return "hold" end
	s.ready = now + interval
	s.pending = {id=id, kind=kind, at=now+B.WINDUP,
		point=kind=="player" and ctx.frame:PointToObjectSpace(target.pos)}
	return "warn", kind
end

function B.retreat(dawn, s)
	if not dawn then return false end
	s.target, s.pending, s.phase = nil, nil, "retreat"
	return true
end

-- С палубы бежит с обычными столкновениями, в море постепенно уходит под воду.
function B.withdraw(pos, center, swimY, elapsed, dt, aboard)
	if elapsed >= 6 then return "remove" end
	local away = flat(pos - center)
	away = away.Magnitude > .1 and away.Unit or Vector3.zAxis
	if aboard then return "run", away end
	local y = swimY - math.max(0, elapsed - 4) * 3
	return "swim", away, pos + away * (16 * dt) + Vector3.yAxis * math.clamp(y-pos.Y, -12*dt, 12*dt)
end

return B
