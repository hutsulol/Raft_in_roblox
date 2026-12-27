-- Снимок BoarderBrain этапа A до изменения поведения. Только для tests/boarders.luau old.
local B = {}
B.SWIM_SPEED = 10
B.BOARD_TIME = 0.55
B.WALK_SPEED = 10

function B.approach(s, dt, delta, velocity, steer)
	local gap = delta.Magnitude - 1
	if gap <= 0 then return nil end
	s.near = gap < 4 and (s.near or 0) + dt or 0
	if s.near > 0.45 then return nil end
	local dir = delta.Unit
	if gap > 4 and steer then dir = steer(dir) end
	if gap < 15 then s.sprint = true
	elseif gap > 21 then s.sprint = false end
	local speed = s.sprint and 15 or math.clamp(B.SWIM_SPEED + velocity:Dot(dir), 3, 16)
	return dir * math.min(speed * dt, gap), speed
end

function B.landing(start, edge)
	local delta = (edge - start) * Vector3.new(1, 0, 1)
	return start + (delta.Magnitude > 0.01 and delta.Unit or Vector3.zAxis) * 5
end

function B.jump(start, land, t)
	local a = math.min(t / B.BOARD_TIME, 1)
	return start:Lerp(land, a) + Vector3.yAxis * (6 * math.sin(a * math.pi))
end

function B.choose(pos, candidates)
	local best, distance = nil, math.huge
	for _, c in candidates do
		local d = (c.pos - pos).Magnitude
		if c.hp > 0 and d < distance and (not c.sentry or d < 28) then
			best, distance = c, d
		end
	end
	return best
end

function B.fight(s, now, pos, target, obstacle, swing)
	if not target then return "idle" end
	local delta = target.pos - pos
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local kind, interval = "player", 1.3
	if flat.Magnitude > 5 then
		if not obstacle then return "walk", target.pos end
		kind, interval = "wall", swing
	end
	if now - (s.last or 0) > interval then
		s.last = now
		return "hit", kind
	end
	return "hold"
end

-- Директор на рассвете только очищает список волны.
function B.retreat(_dawn)
	return false
end

return B
