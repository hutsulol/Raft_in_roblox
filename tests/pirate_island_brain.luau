-- Снимки без Roblox. Имитируем только ноги, карту, выдачу готового пути и часы.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Brain = luau.load(fs.readFile("src/ServerScriptService/PirateIslandBrain.lua"))()
local C = luau.load(fs.readFile("src/ReplicatedStorage/PirateIslandDefs.lua"))().COMBAT
local function pos(x, z, id)
	return { x = x, y = 3, z = z, id = id }
end
local function pirate(x, z, ranged)
	local s = pos(x, z)
	s.home, s.checked, s.track = pos(x, z), {}, 0
	s.ranged, s.detected, s.name = ranged, true, "Часовой"
	return s
end
local function dist(a, b)
	return math.sqrt((a.x-b.x)^2 + (a.z-b.z)^2)
end
local function yes() return true end
local env = { los = yes, safe = yes, random = math.random }
local function move(s)
	local o = s.order
	if not o.move then return end
	assert(env.safe(s, o.move), "опасный приказ")
	local k = math.min(1, C.tick * o.speed / dist(s, o.move))
	s.x += (o.move.x - s.x) * k
	s.z += (o.move.z - s.z) * k
end

-- Свой на линии огня, в том числе неуправляемый (горит). После ухода
-- с линии выстрел сразу разрешён. Стена не выдаёт спрятанную цель.
local p, gun, friend = pos(0, 40, 1), pirate(0, 0, true), pirate(0, 16)
friend.disabled = true
Brain.step(env, 1, {gun, friend}, {p}, {}, C)
assert(not gun.order.fire and gun.order.move and not friend.order.move)
friend.x = 5
Brain.step(env, 1.2, {gun, friend}, {p}, {}, C)
assert(gun.order.fire == p)
env.los = function(_, b) return b.id ~= 1 end
local other = pos(10, 48, 2)
Brain.step(env, 3, {gun}, {p, other}, {}, C)
assert(gun.order.fire == other)
env.los = yes

-- За ящиком стрелок теряет прямую видимость. Должен снова выйти, а не
-- считать выстрелом сообщение товарища или навсегда застрять за ящиком.
gun = pirate(0, 0, true)
env.los = function(a) return math.abs(a.x) < 3 end
local shots, hidden = 0, 0
for i = 1, 60 do
	Brain.step(env, i * C.tick, {gun}, {p}, {}, C)
	if not env.los(gun) then hidden += 1 end
	if gun.order.fire then
		assert(env.los(gun))
		shots += 1
	end
	move(gun)
end
print(("укрытие: %d/60 тактов вне видимости, выстрелов %d"):format(hidden, shots))
assert(hidden > 10 and shots >= 5)
env.los = yes

local blade = pirate(0, 0)
local wide, swings = 0, 0
for i = 1, 30 do
	Brain.step(env, i * C.tick, {blade}, {p}, {}, C)
	if blade.order.swing then
		assert(dist(blade, p) <= C.meleeReach * 2.6)
		swings += 1
	end
	move(blade)
	wide = math.max(wide, math.abs(blade.x))
end
print(("сабля: отклонение %.1f, дистанция в конце %.1f"):format(wide, dist(blade, p)))
assert(swings > 0 and wide > 8 and dist(blade, p) < C.meleeReach)

-- Посланный доклад переживает уход игрока, но не следит за ним дальше.
local caller, near, far = pirate(0, 0), pirate(9, 0), pirate(60, 0)
near.detected, far.detected = false, false
Brain.step(env, 1, {caller, near, far}, {p}, {}, C)
assert(not near.detected and not far.detected)
p.z = 90
Brain.step(env, 1.2, {near, far}, {}, {}, C)
assert(not near.detected)
Brain.step(env, 1.8, {near, far}, {}, {}, C)
assert(near.detected and near.seen.z == 40 and not near.target and not far.detected)
for i = 10, 130 do
	Brain.step(env, i * C.tick, {near}, {}, {}, C)
	move(near)
end
assert(not near.detected and dist(near, near.home) < 2)

-- Один труп нельзя «находить» бесконечно. Шум не снимает скрытность.
for _, kind in {"noise", "body"} do
	local guard, clue = pirate(0, 0), pos(0, 16, 8)
	guard.detected = false
	clue.t = 0
	if kind == "noise" then guard.noise = clue end
	local bodies = kind == "body" and {clue} or {}
	for i = 1, 85 do
		Brain.step(env, i * C.tick, {guard}, {}, bodies, C)
		move(guard)
		if i == 20 then assert(dist(guard, clue) < 2) end
		assert(not guard.detected)
	end
	assert(dist(guard, guard.home) < 2)
end

-- Обрыв справа, стена поперёк пути к посту, обход только слева.
-- Первые 1.4 с ноги заблокированы. Даже с готовым путём не срезать угол.
local guard = pirate(0, 0)
guard.detected, guard.home = false, pos(0, 30)
env.safe = function(a, b)
	for i = 1, 10 do
		local x, z = a.x + (b.x-a.x)*i/10, a.z + (b.z-a.z)*i/10
		if x > 2 or (z >= 7 and z <= 12 and x > -6) then return false end
	end
	return true
end
local paths, escape = 0, false
for i = 1, 80 do
	Brain.step(env, i * C.tick, {guard}, {}, {}, C)
	local o = guard.order
	if o.path then
		paths += 1
		guard.route = {pos(-9, 4), pos(-9, 15), guard.home, goal = o.path, at = 1}
	end
	if o.move then
		assert(env.safe(guard, o.move))
		if i <= 8 and o.move.x < -1 then escape = true end
	end
	if i > 7 then move(guard) end
end
assert(escape and paths >= 1 and dist(guard, guard.home) < 2)
print("обход стены, обрыв, застревание, поиск, слух, тело, возврат, свои: OK")
