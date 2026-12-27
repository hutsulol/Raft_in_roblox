-- Последний часовой на пляже. После первого доклада игрок пропадает.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local world = require("./bastion_world")
local Squad = luau.load(fs.readFile("src/ServerScriptService/BastionSquad.lua"))()
local env = { ground = world.ground, obstacle = world.obstacle, los = world.los, random = math.random }

local function run(contact)
	math.randomseed(73)
	local brain = Squad.new(env)
	assert(brain:build())
	local s = { post = "Beach", hp = 100, x = 3, z = 30, lx = 0, lz = 1, detected = true }
	s.y = world.ground(s.x, s.z) + 3
	local p = { id = 1, x = 3, y = world.ground(3, 42) + 3, z = 42, vx = 0, vz = 0 }
	local travel, still, longest = 0, 0, 0
	for i = 1, 260 do
		local t = i * .12
		brain:step(t, { s }, contact and i == 1 and { p } or {})
		if contact and i == 1 then assert(s.sees == p) end
		local o = s.order
		if o.standDown then s.detected = false end
		local d = o.x and math.sqrt((o.x - s.x)^2 + (o.z - s.z)^2) or 0
		local step = d > .01 and math.min(d, o.speed * .12) or 0
		if step > 0 then
			s.x += (o.x - s.x) * step / d
			s.z += (o.z - s.z) * step / d
			s.y = world.ground(s.x, s.z) + 3
		end
		if t > 3.2 and t < (contact and 28 or 12) then
			travel += step
			still = step == 0 and still + .12 or 0
			longest = math.max(longest, still)
		end
	end
	print(("%s: за окно поиска пройдено %.1f, простой до %.2f с, тревога %s"):format(
		contact and "потерял цель" or "тревога без цели", travel, longest, tostring(s.aware)))
	return travel > 10 and longest < 5 and not s.aware
end

local lost, empty = run(true), run(false)
assert(lost and empty, "последний пират застыл или не вернулся к дежурству")

-- Двое видят цель, один погибает в бою. На ровной площадке укрытий нет:
-- одиночка должен и стрелять, и менять позицию между очередями.
math.randomseed(17)
local open = Squad.new({
	ground = function() return 3 end, obstacle = function() return nil end,
	los = function() return true end, random = math.random,
})
assert(open:build())
local last = {post = "Beach", hp = 100, x = 0, y = 6, z = 12, lx = 0, lz = 1, detected = true}
local ally = table.clone(last)
ally.x = -12
local target = {id = 1, x = 0, y = 6, z = 48, vx = 0, vz = 0}
open:step(0, {last, ally}, {target})
local idle, longest, shots = 0, 0, 0
for i = 1, 150 do
	open:step(i * .12, {last}, {target})
	local o = last.order
	if o.fire then shots += 1 end
	if o.x then
		local d = math.sqrt((o.x-last.x)^2 + (o.z-last.z)^2)
		local k = math.min(1, o.speed * .12 / d)
		last.x += (o.x - last.x) * k
		last.z += (o.z - last.z) * k
		idle = 0
	else
		idle += .12
		longest = math.max(longest, idle)
	end
end
print(("без укрытий: очередей %d, без смены позиции до %.2f с"):format(shots, longest))
assert(shots > 2 and longest < 6)
