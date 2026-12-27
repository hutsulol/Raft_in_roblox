-- lune run tests/raft_grounding.luau : плот у круглого острова, 2D, без физики Roblox
local fs, luau = require("@lune/fs"), require("@lune/luau")
local src = fs.readFile("src/ServerScriptService/RaftGrounding.lua")
local G = luau.load(luau.compile(src), { debugName = "RaftGrounding" })()
local ISLE, RAFT = { x = 0, z = 0, r = 82 }, 20

local function run(o)
	local g, dt = G.new(), 1 / 30
	local x, z = o.x or 5, o.z or -400
	local cx, cz = 0, 1
	local yaw = math.atan2(cx, cz)
	local log, stood, minGap, leftAt = {}, 0, 1e9, nil
	local vx, vz = 0, 0
	for f = 1, 600 * 30 do
		local t = f * dt
		if o.stroke and o.stroke(t, g) then g:stroke() end
		local want = math.atan2(cx, cz)
		local d = math.atan2(math.sin(want - yaw), math.cos(want - yaw))
		yaw += math.sign(d) * math.min(math.abs(d), .6 * dt)
		local fx, fz = math.sin(yaw), math.cos(yaw)
		local gap = math.sqrt(x * x + z * z) - ISLE.r - RAFT
		local toward = fx * -x + fz * -z > 0
		local limit = (toward and gap < 20) and math.max(0, gap * 1.45) or 1e9
		local speed = math.min(8, limit)
		local order, ev = g:step(dt, { wants = not (o.anchor and o.anchor(t)), speed = math.sqrt(vx * vx + vz * vz),
			blocked = limit < 1.5, x = x, z = z, radius = RAFT, fx = fx, fz = fz, flowX = 0, flowZ = 1, yawError = d,
			island = ISLE, ashore = o.ashore and o.ashore(t) or false, busy = o.busy and o.busy(t) or false })
		if ev then table.insert(log, ("%s@%d"):format(ev, t)) if ev == "left" then leftAt = leftAt or t end end
		vx, vz = fx * speed, fz * speed
		if o.anchor and o.anchor(t) then vx, vz = 0, 0 end
		if order then
			if order.course then cx, cz = order.course.x, order.course.z end
			vx, vz = order.x * order.speed, order.z * order.speed
			if o.snag and vx * o.snag[1] + vz * o.snag[2] > .9 * order.speed then vx, vz = 0, 0 end
		end
		x, z = x + vx * dt, z + vz * dt
		minGap = math.min(minGap, gap)
		if math.sqrt(vx * vx + vz * vz) < .5 then stood += dt end
	end
	return { log = table.concat(log, " "), stood = stood, gap = math.sqrt(x * x + z * z) - ISLE.r, left = leftAt, n = #log, minGap = minGap }
end

local bad = 0
local function check(name, r, ok)
	if not ok then bad += 1 end
	print(("%s %-34s стоял %3d с, в конце до берега %4d | %s"):format(ok and "OK  " or "FAIL", name, r.stood, r.gap, r.log))
end
local r = run({}) check("все на борту: уходит сам", r, r.left and r.left < 130 and r.gap > 300 and r.n == 3)
r = run({ ashore = function(t) return t > 40 and t < 300 end }) check("команда на берегу до 300 с: ждёт", r, r.left and r.left > 335 and r.gap > 300)
r = run({ busy = function() return true end }) check("задание идёт, все на борту", r, r.left and r.left > 150 and r.gap > 300)
r = run({ stroke = function(t, g) return g.mode == "aground" and math.floor(t * 30) % 60 == 0 end }) check("гребут: уходит за секунды", r, r.left and r.stood < 20)
r = run({ anchor = function(t) return t > 30 and t < 400 end }) check("якорь: стоит, пока опущен", r, r.stood > 365 and r.gap > 100)
r = run({ snag = { 0, -1 } }) check("корма упёрлась: другой угол", r, r.left and r.gap > 300)
r = run({ x = 90 }) check("задел краем", r, r.gap > 300)
r = run({ x = 300 }) check("мимо острова: не вмешивается", r, r.n == 0)
for deg = 0, 345, 15 do
	local a = math.rad(deg)
	local dx, dz = math.sin(a), math.cos(a)
	local hx, hz = G.safeCourse(0, -200, RAFT, dx, dz, { ISLE }, 450)
	local along = 200 * hz
	if along > 0 and math.abs(200 * hx) < 82 + RAFT then bad += 1 print("FAIL ветер на остров", deg) end
end
print(bad == 0 and "ВСЁ ПРОШЛО" or ("ПРОВАЛОВ: " .. bad))
if bad > 0 then require("@lune/process").exit(1) end
