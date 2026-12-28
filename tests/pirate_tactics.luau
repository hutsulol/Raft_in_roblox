-- Отряд против игрока на площадке с камнями. Мир условный: круглые камни
-- закрывают взгляд и дорогу. Проверяем замысел, а не координаты.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local function load(path) return luau.load(fs.readFile(path))() end
local Brain = load("src/ServerScriptService/PirateIslandBrain.lua")
local Tactics = load("src/ServerScriptService/PirateTactics.lua")
local C = load("src/ReplicatedStorage/PirateIslandDefs.lua").COMBAT
math.randomseed(7)

local rocks = { {0, 14, 3}, {-14, 4, 3}, {15, 2, 3.5}, {8, 26, 3}, {-10, 26, 3}, {-26, 16, 4}, {26, 18, 4} }
local function dist(a, b) return math.sqrt((a.x - b.x)^2 + (a.z - b.z)^2) end
local function crosses(a, b, grow)
	local dx, dz = b.x - a.x, b.z - a.z
	for _, r in rocks do
		local t = math.clamp(((r[1] - a.x) * dx + (r[2] - a.z) * dz) / math.max(.001, dx * dx + dz * dz), 0, 1)
		if (a.x + t * dx - r[1])^2 + (a.z + t * dz - r[2])^2 < (r[3] + grow)^2 then return true end
	end
	return false
end
local function world(tactics)
	return {
		los = function(a, b) return not crosses(a, b, 0) end,
		safe = function(a, b) return math.abs(b.x) < 60 and math.abs(b.z) < 60 and not crosses(a, b, .8) end,
		random = math.random, tactics = tactics,
	}
end
local function pirate(name, x, z, ranged)
	return { x = x, y = 3, z = z, home = { x = x, y = 3, z = z }, checked = {}, track = 0, hp = 1,
		ranged = ranged, detected = true, name = name,
		officer = name == "Captain", bomber = name == "Powder", skilled = name == "Captain" or name == "Cutthroat" }
end
local function squad()
	return { pirate("Captain", 0, 40), pirate("Cutthroat", 6, 38), pirate("Deckhand", -6, 38), pirate("Powder", 12, 42),
		pirate("Cutthroat", -12, 42), pirate("Gunner", 4, 46, true), pirate("Swab", -4, 46, true), pirate("Bosun", 18, 46, true) }
end
local function player(x, z)
	return { x = x, y = 3, z = z, id = 1, hp = 1, lx = 0, lz = 1, vx = 0, vz = 0 }
end
local function move(s)
	local o = s.order
	if not o.move then return end
	local d = dist(s, o.move)
	local k = math.min(1, C.tick * o.speed / math.max(.01, d))
	s.x += (o.move.x - s.x) * k
	s.z += (o.move.z - s.z) * k
end
local clock = 100
-- Ведёт бой, собирает, что отряд делал. each — действия игрока по тактам.
local function fight(tactics, crew, p, ticks, each)
	local env, r = world(tactics), { close = 0, guns = 0, bombs = {}, dodge = 0, say = {}, feint = 0, suppress = 0, wide = 0, swings = 0, fires = 0 }
	r.from = clock
	for i = 1, ticks do
		clock += C.tick
		local now = clock
		local seen = p
		if each then seen = each(i, now, crew) end
		Brain.step(env, now, crew, seen and { seen } or {}, {}, C)
		local close, guns, angles = 0, 0, {}
		for _, s in crew do
			local o = s.order
			if o.say then r.say[o.say] = (r.say[o.say] or 0) + 1 end
			if o.bomb then table.insert(r.bombs, now) end
			if o.dodge then r.dodge += 1 end
			if o.feint then r.feint += 1 end
			if o.suppress then r.suppress += 1 end
			if o.swing then r.swings += 1 end
			if o.fire then guns += 1 r.fires += 1 end
			if o.move then assert(env.safe(s, o.move), "приказ сквозь камень") end
			move(s)
			if dist(s, p) < 6 then close += 1 end
			if dist(s, p) < 45 then table.insert(angles, math.atan2(s.z - p.z, s.x - p.x)) end
		end
		table.sort(angles)
		local gap = #angles > 1 and angles[1] + 2 * math.pi - angles[#angles] or 2 * math.pi
		for k = 2, #angles do gap = math.max(gap, angles[k] - angles[k - 1]) end
		if i > ticks / 2 then r.wide = math.max(r.wide, 360 - math.deg(gap)) end
		r.close = math.max(r.close, close)
		r.guns = math.max(r.guns, guns)
	end
	return r
end

-- 1. Игрок стоит: отряд не наваливается кучей, а охватывает и выкуривает.
local p = player(0, 0)
local old = fight(nil, squad(), p, 100)
local new = fight(Tactics, squad(), p, 100)
print(("вплотную: было %d, стало %d; стрелков за такт %d; охват %d° (было %d°); бомб %d, ложных замахов %d")
	:format(old.close, new.close, new.guns, new.wide, old.wide, #new.bombs, new.feint))
assert(new.close < old.close and new.close <= 4 and new.guns <= Tactics.T.guns)
assert(new.wide >= 150 and new.feint > 0 and new.swings > 0 and new.fires > 0)
assert(#new.bombs >= 1 and new.bombs[1] - new.from >= 4 and new.say.bomb)
for i = 2, #new.bombs do assert(new.bombs[i] - new.bombs[i - 1] >= Tactics.T.bombCd - .01) end

-- 2. Кто всё время бегает, бомбы не получает.
p = player(-30, 0)
local running = fight(Tactics, squad(), p, 100, function(i)
	p.x, p.z = -30 + (i * 1.6) % 60, 6 * math.sin(i / 5)
	p.vx = 8
	return p
end)
assert(#running.bombs == 0, "бомба по бегущему")

-- 3. Острога улетела — круг сжимается сразу всеми саблями.
p = player(0, 0)
local crew = squad()
fight(Tactics, crew, p, 15)
p.busy = true
local rush = fight(Tactics, crew, p, 15)
local pressing = 0
for _, s in crew do if s.role == "press" then pressing += 1 end end
print(("без остроги наступают %d сабель"):format(pressing))
assert(pressing == Tactics.T.rush and rush.say.push)

-- 4. Прицел: опытный отскакивает после паузы и не чаще кулдауна, рядовой не умеет.
for _, name in { "Cutthroat", "Deckhand" } do
	p = player(-30, -30)
	local s = pirate(name, -30, -8)
	p.aiming = true
	local first
	local r = fight(Tactics, { s }, p, 25, function(i)
		local d = dist(p, s)
		p.lx, p.lz = (s.x - p.x) / d, (s.z - p.z) / d
		if s.dodgeAt and not first then first = i * C.tick end
		return p
	end)
	assert(r.dodge == (name == "Cutthroat" and 1 or 0) and first and first > Tactics.T.aimedFor)
end

-- 5. Раненый рядовой отходит от игрока один раз, командир остаётся.
p = player(-30, -30)
local weak = pirate("Deckhand", -30, -20)
weak.home = { x = -30, y = 3, z = 10 }
weak.hp = .2
local r = fight(Tactics, { weak }, p, 25)
assert(r.say.hurt == 1 and dist(weak, p) > 20)
r = fight(Tactics, { weak }, p, 40)
assert(not r.say.hurt and dist(weak, p) < 12, "раненый должен вернуться в бой")

-- 6. Половина отряда легла: собрались к командиру и вернулись вместе.
p = player(0, 0)
crew = squad()
fight(Tactics, crew, p, 20)
for _ = 1, 4 do table.remove(crew) end
r = fight(Tactics, crew, p, 22)
assert(r.say.regroup == 1)
local together = 0
for _, s in crew do if dist(s, crew[1]) < 12 then together += 1 end end
print(("перегруппировка: рядом с командиром %d из %d"):format(together, #crew))
assert(together >= 3)
r = fight(Tactics, crew, p, 40)
assert(r.swings > 0 and not r.say.regroup, "после сбора — снова в бой, второй раз не собираются")

-- 7. Игрок скрылся: ищут в разных местах, никто не знает, где он на самом деле.
p = player(0, 0)
crew = squad()
r = fight(Tactics, crew, p, 60, function(i)
	if i < 30 then p.vx = 12 return p end
	return nil
end)
local spread = 0
for _, a in crew do
	assert(not a.target)
	for _, b in crew do spread = math.max(spread, dist(a, b)) end
end
print(("поиск: разошлись на %.0f студов"):format(spread))
assert(spread > 25)

-- 8. Магазин: шесть выстрелов, потом пауза.
local gun, last, pause, shots = pirate("Gunner", -30, 0, true), nil, 0, 0
p = player(-30, -40)
for i = 1, 100 do
	local now = 100 + i * C.tick
	Brain.step(world(Tactics), now, { gun }, { p }, {}, C)
	if gun.order.fire then
		if last then pause = math.max(pause, now - last) end
		last, shots = now, shots + 1
	end
end
assert(shots > 6 and pause >= Tactics.T.reload - .01)

-- Двое за стеной помнят цель, но не должны запирать выстрел третьего.
local openField = { tactics = Tactics, random = math.random,
	los = function(a) return not a.blind end, safe = function() return true end }
local errors = {}
for _, ranged in {true, false} do
	local squad3 = {pirate("A", -6, 12, ranged), pirate("B", 6, 12, ranged), pirate("C", 0, 30, ranged)}
	local enemy = player(0, 0)
	for i = 1, 2 do
		local a = squad3[i]
		a.blind, a.seen, a.pressing = true, {x=0, y=3, z=0, t=1, id=1}, true
	end
	squad3[3].lastShot = 1
	Brain.step(openField, 2, squad3, {enemy}, {}, C)
	if ranged and not squad3[3].order.fire then table.insert(errors, "заняты места стрелков") end
	if not ranged and not squad3[3].pressing then table.insert(errors, "заняты места сабель") end
end

-- Стрелки вне дальности и со своим на линии не должны занимать оба места.
local far = {pirate("A", -40, 80, true), pirate("B", 40, 80, true), pirate("C", 0, 30, true)}
far[3].lastShot = 1
Brain.step(openField, 2, far, {player(0, 0)}, {}, C)
if not far[3].order.fire then table.insert(errors, "места заняты стрелками вне дальности") end
for _, sign in {-1, 1} do
	local ally = pirate("Свой", sign * 10, 10)
	ally.disabled = true
	table.insert(far, ally)
end
far[1].x, far[1].z, far[2].x, far[2].z = -30, 30, 30, 30
Brain.step(openField, 4, far, {player(0, 0)}, {}, C)
if not far[3].order.fire then table.insert(errors, "места заняты стрелками за спинами своих") end

-- Два лагеря в одном отряде: приказ освободить круг не должен меняться каждый такт.
local pair = {player(-30, 0), player(30, 0)}
pair[2].id = 2
local squad4 = {pirate("Powder", -30, 4), pirate("Powder", 30, 4)}
local calls = 0
for i = 1, 75 do
	Brain.step(openField, i * C.tick, squad4, pair, {}, C)
	for _, s in squad4 do if s.order.say == "bomb" then calls += 1 end end
end
if calls > 2 then table.insert(errors, "крики о бомбе без броска: " .. calls) end
Brain.step(openField, 40, squad4, {}, {}, C)
if next(squad4[1].squad.marks) then table.insert(errors, "остались метки ушедших игроков") end
assert(#errors == 0, table.concat(errors, ", "))
print("тактика отряда: OK")
