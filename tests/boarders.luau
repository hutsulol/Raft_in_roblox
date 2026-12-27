-- Одинаковые бои до и после правок. Запуск из корня: lune run tests/boarders [old]
-- Мир заменяет Heartbeat, движение Humanoid и лучи по прямоугольной палубе.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, C = r.Vector3, r.CFrame
local old = table.find(require("@lune/process").args, "old")
local path = old and "tests/boarder_before.luau" or "src/ServerScriptService/BoarderBrain.lua"
local B = luau.load(fs.readFile(path), {environment = {Vector3 = V}, debugName = path})()
local dt = 0.1
local function flat(p) return V.new(p.X, 0, p.Z) end
local function edge(cf, p, inset)
	local q = cf:PointToObjectSpace(p)
	return cf:PointToWorldSpace(V.new(math.clamp(q.X, -18+inset, 18-inset), 0, math.clamp(q.Z, -14+inset, 14-inset)))
end
local function onDeck(cf, p) return (edge(cf, p, 0) - flat(p)).Magnitude < 0.01 end
local function count(m, key) m[key] = (m[key] or 0) + 1 end
local function run(m, n, seed)
	math.randomseed(seed * 101 + n)
	local speed, turn = seed % 9, (seed % 7 - 3) * .042
	local velocity = V.new(speed * math.cos(seed), 0, speed * math.sin(seed))
	local pirates = {}
	for i = 1, 3 do
		local angle = (math.random() - .5) * .6
		local dir = V.new(math.cos(angle), 0, math.sin(angle))
		local dist = 20 + math.clamp((10 + velocity:Dot(dir)) * 14, 60, 280)
		pirates[i] = {id=i, phase="swim", pos=dir*dist+V.yAxis,
			delay=(i-1)*1.3, roll=math.random(), signRoll=math.random()}
	end
	local prev = C.new()
	local dodging, offset, close = {}, {}, {}
	for tick = 1, 360 do
		local t = tick * dt
		local cf = C.new(velocity*t) * C.Angles(0, turn*t, 0)
		local players, eligible = {}, 0
		for i = 1, n do
			local status = "live"
			if t >= 18 and t < 24 then
				status = ({"water","dead","land","carried","left","spawn"})[(seed+i)%6+1]
			elseif t >= 28 and t < 31 then
				status = ({"water","dead","land","carried","left","spawn"})[seed%6+1]
			end
			if status == "left" then continue end
			local goal = (dodging[i] or 0) > t and -7 or 3
			offset[i] = (offset[i] or 3) + math.clamp(goal-(offset[i] or 3), -16*dt, 16*dt)
			local x = offset[i]
			local p = cf * V.new(x, 3.5, (i-1)*5-5)
			if status == "water" then p = cf * V.new(19, 0, 0) end
			local valid = status == "live"
			if valid then eligible += 1 end
			table.insert(players, {id=i, pos=p, hp=status=="dead" and 0 or 100,
				rescue=(status=="land" or status=="carried") and status, protected=status=="spawn",
				deck=onDeck(cf,p), valid=valid, aiming=valid and tick%34 < 10})
		end
		for _, s in pirates do
			if s.phase == "deck" then s.pos = cf * prev:PointToObjectSpace(s.pos) end
		end
		local targets, deckCount = {}, 0
		for _, s in pirates do
			if t <= s.delay then continue end
			local pos = s.pos
			local ctx = {others=pirates, players=players, now=t, dt=dt, roll=s.roll, signRoll=s.signRoll,
				deck=onDeck(cf,pos), floor="floor", frame=cf, safe=function(p) return onDeck(cf,p) end}
			if s.phase == "swim" then
				local near = edge(cf,pos,0)
				local step = B.approach(s, dt, flat(near-pos), velocity, nil, ctx)
				if step then
					s.pos += step
					if onDeck(cf,s.pos) then count(m,"under") end
				else
					local land = B.landing(pos, near, cf.Position, 3.5)
					if not old and B.occupied(s,land,pirates,cf) then
						local drift = velocity + (V.yAxis*turn):Cross(near-cf.Position)
						s.pos += B.alongEdge(flat(near-pos), drift, dt)
						count(m,"reposition")
						continue
					end
					s.phase, s.start, s.bt = "jump", pos, 0
					s.from = cf:PointToObjectSpace(pos)
					s.landing = cf:PointToObjectSpace(land)
				end
			elseif s.phase == "jump" then
				s.bt += dt
				local land = cf * s.landing
				local to = old and V.new(land.X, 3, land.Z) or land
				s.pos = B.jump(old and s.start or cf*s.from, to, s.bt)
				if onDeck(cf,s.pos) and s.pos.Y < 2.95 then count(m,"under") end
				if s.bt >= B.BOARD_TIME then
					if not onDeck(cf,s.pos) then
						count(m,"missedDeck")
						s.phase, s.pos = "swim", flat(s.pos)+V.yAxis
					else
						if math.abs(s.pos.Y-3.5) > .05 then count(m,"snap") end
						s.pos = flat(s.pos)+V.yAxis*3.5
						s.phase = "deck"
						if not s.arrived then s.arrived = true count(m,"boarded") end
					end
				end
			else
				deckCount += 1
				local target = B.choose(pos, players, s, ctx)
				s.target = target and target.id
				if target then
					targets[target.id] = true
					if not target.valid then count(m,"badTarget") end
				end
				local action, value = B.fight(s,t+100,pos,target,nil,.7,ctx)
				if not old and action=="hold" then
					assert(s.pending or (s.ready and s.ready>t+100), "простой без замаха и перезарядки")
				end
				if action == "walk" or action == "dodge" then
					local delta = flat(value-pos)
					if delta.Magnitude > .01 then s.pos += delta.Unit * math.min(delta.Magnitude, B.WALK_SPEED*dt) end
					if action == "dodge" then count(m,"sidestep") end
					if not onDeck(cf,s.pos) then
						count(m,"fell")
						s.phase,s.pos,s.target = "swim",flat(s.pos)+V.yAxis,nil
					end
				elseif action == "warn" then
					count(m,"warnings")
					s.warned = t
					if value == "player" and seed%3 == 0 then dodging[target.id] = t+.9 end
				elseif action == "hit" then
					if not s.warned or t-s.warned < .45 then count(m,"instant") end
					s.warned = nil
					if value == "raft" then count(m,"raft")
					else
						count(m,"hits")
						if not target.valid then count(m,"badHit") end
					end
				elseif action == "idle" then count(m,"idle")
				elseif action == "miss" then count(m,"miss") end
				for _, other in pirates do
					if other.id >= s.id then continue end
					local pair = 10*s.id+other.id
					if other.phase=="deck" and (other.pos-s.pos).Magnitude < 2 then
						count(m,"stack")
						close[pair] = (close[pair] or 0)+1
						if close[pair]==10 then count(m,"stackSecond") end
					else
						close[pair] = 0
					end
				end
			end
		end
		if eligible >= 2 and deckCount >= 2 then
			count(m,"multi")
			local a = next(targets)
			if a and next(targets,a) then count(m,"split") end
		end
		prev = cf
	end
	for _, s in pirates do
		local aboard = s.phase=="deck"
		if not B.retreat(true,s) then continue end
		local last = prev
		for i=1,60 do
			local t = 36+i*dt
			local cf = C.new(velocity*t) * C.Angles(0, turn*t, 0)
			if aboard then s.pos = cf * last:PointToObjectSpace(s.pos) end
			local action, away, p = B.withdraw(s.pos, cf.Position, 1, i*dt, dt, aboard)
			if action=="remove" then
				assert(not aboard and s.pos.Y < 0 and not onDeck(cf,s.pos))
				count(m,"retreat")
				break
			elseif action=="run" then
				s.pos += away*(B.WALK_SPEED*dt)
				aboard = onDeck(cf,s.pos)
			else
				assert((p-s.pos).Magnitude <= 20*dt+.001)
				s.pos = p
			end
			last = cf
		end
	end
end

local total = {}
for n=1,4 do
	local m = {}
	for seed=1,80 do run(m,n,seed) end
	print(n,"игроков",m)
	for key,v in m do total[key] = (total[key] or 0)+v end
end
print(path, "320 боёв",total)
assert(total.boarded == 960 and total.hits > 0)
if old then
	assert(total.instant == total.hits and total.badHit > 0 and total.idle > 0)
	return
end
for _, key in {"instant","badHit","badTarget","idle","under","missedDeck","snap","fell","stackSecond"} do
	assert(not total[key], key)
end
assert(total.retreat == 960 and total.raft > 0 and total.miss > 0 and total.sidestep > 0)
assert(total.split / total.multi > .85 and total.stack < 2000)

-- Контакт в той же точке движущегося плота и с той же целью.
local a = {id=1, hp=100, deck=true, pos=V.xAxis*4}
local b = {id=2, hp=100, deck=true, pos=V.zAxis*3}
local world = {frame=C.new(), deck=true, floor="tile", players={a,b}, others={}, now=0,
	safe=function() return true end, roll=.1, signRoll=.7}
local function fight(s, time, target, obstacle)
	world.now = time
	return B.fight(s, time, world.frame.Position, target, obstacle, .7, world)
end
local s = {}
assert(fight(s,0,a)=="warn" and fight(s,.55,a)=="hold")
world.frame = C.new(12,0,9) * C.Angles(0,1.3,math.pi/2)
a.pos = world.frame * a.pos
assert(fight(s,.61,a)=="hit")
world.frame, a.pos = C.new(), V.xAxis*4
assert(fight(s,1.5,a)=="warn")
a.pos = V.zAxis*4
assert(fight(s,2.2,a)=="miss", "ушёл вбок, остался в радиусе")
for _, flag in {"rescue","protected","left","dead","water"} do
	local state = {}
	assert(fight(state,0,a)=="warn")
	local moved = table.clone(a)
	moved.rescue, moved.protected = flag=="rescue" and "carried", flag=="protected"
	moved.hp, moved.deck = flag=="dead" and 0 or 100, flag~="water"
	local target = B.choose(V.zero, flag=="left" and {b} or {moved,b}, state, world)
	assert(target==b and fight(state,.61,target)=="miss", flag)
end
s = {}
assert(fight(s,0,a,"wall")=="warn" and fight(s,.61,a,nil)=="miss")
assert(fight(s,2,a,"wall")=="warn")
local action, value = fight(s,2.61,a,"wall")
assert(action=="hit" and value=="wall")
s = {}
a.pos = V.xAxis*12
assert(fight(s,0,a)=="walk")
action, value = fight(s,1.1,a)
assert(action=="warn" and value=="raft")
action, value = fight(s,1.8,nil)
assert(action=="hit" and value=="raft")
s = {}
world.safe = function() return false end
assert(fight(s,0,a)=="warn")
world.deck = false
assert(fight(s,.61,nil)=="miss")
world.deck = true
world.safe = function() return true end
a.aiming = true
assert(fight({},0,a)=="dodge")
world.roll = .9
assert(fight({},0,a)=="walk")
for _, phase in {"swim","jump","deck"} do
	s = {phase=phase, pending={id=1}, target=1}
	assert(not B.retreat(false,s) and B.retreat(true,s))
	assert(s.phase=="retreat" and not s.pending and not s.target)
end
print("OK — замах, смена цели, стена, застревание, острога, рассвет")
