-- Полёт остроги: одни и те же числа у прицела на клиенте и у попадания на сервере.
local F = {}
F.SPEED = 125
F.GRAVITY = 42
F.RANGE = 110        -- дальше верёвки не хватает
F.RADIUS = 0.9       -- толщина луча попадания
F.DRAW = 0.30        -- столько тянется замах
F.TAP = 0.20         -- отпустил раньше — это укол, а не бросок
F.RETURN = 0.75      -- за сколько верёвка возвращает острогу
F.STUCK = 0.35
F.TIP_LENGTH = 3.62
F.BUTT_LENGTH = 2.72
F.STAB_RANGE = 10
F.STAB_DAMAGE = 45
F.KILL_UNDER = 500   -- у кого здоровья не больше, тот гибнет с одного броска
F.HEAVY_DAMAGE = 150 -- остальным, например боссам

function F.origin(root)
	return root * Vector3.new(.78, 1.42, -1.18)
end
-- Начальная скорость, чтобы из from попасть в to; второе значение — время полёта
function F.launch(from, to)
	local d = to - from
	local flat = Vector3.new(d.X, 0, d.Z)
	local x = flat.Magnitude
	if x < 0.5 then return (d.Magnitude > 0.05 and d.Unit or Vector3.zAxis) * F.SPEED, d.Magnitude / F.SPEED end
	local v2, g = F.SPEED * F.SPEED, F.GRAVITY
	local root = v2 * v2 - g * (g * x * x + 2 * d.Y * v2)
	local tan = (v2 - math.sqrt(math.max(root, 0))) / (g * x)
	local c = 1 / math.sqrt(1 + tan * tan)
	return flat.Unit * (F.SPEED * c) + Vector3.new(0, F.SPEED * c * tan, 0), x / (F.SPEED * c)
end
function F.at(from, vel, t)
	return from + vel * t - Vector3.new(0, F.GRAVITY * t * t / 2, 0)
end

-- Положение кулака на древке. При попадании в цель входит 0,55 студа жала.
local lag = F.TIP_LENGTH - .55
function F.flying(from, vel, t)
	local at = F.at(from, vel, t)
	local aim = CFrame.lookAt(at, at + vel - Vector3.new(0, F.GRAVITY * t, 0))
	return aim * CFrame.new(0, 0, math.min(t / .08, 1) * lag) * CFrame.Angles(0, 0, t * 5)
end
function F.stuck(pose, t, roll)
	local shake = math.exp(-9 * t) * math.sin(t * 48) * .06
	return pose * CFrame.Angles(shake, 0, 0) * CFrame.new(0, 0, lag) * CFrame.Angles(0, 0, roll)
end
function F.returning(start, grip, u)
	local e = u * u * (3 - 2 * u)
	local at = start.Position:Lerp(grip.Position, e) + Vector3.new(0, math.sin(math.pi * e) * 2.2, 0)
	local away = at - grip.Position
	local dir = away.Magnitude > .3 and away.Unit or start.LookVector
	local pull = CFrame.lookAt(at, at + dir)
	local turn = start.Rotation:Lerp(pull.Rotation, math.min(u * 5, 1))
	return CFrame.new(at) * turn:Lerp(grip.Rotation, math.clamp((u - .65) / .3, 0, 1))
end
-- Точка встречи с идущей целью
function F.lead(from, pos, speed)
	local at = pos
	for _ = 1, 3 do
		local _, t = F.launch(from, at)
		at = pos + speed * t
	end
	return at
end
return F
