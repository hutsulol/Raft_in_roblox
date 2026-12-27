-- ./bin/lune.exe run tests/merchant_route.luau
local fs, luau, roblox = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, C = roblox.Vector3, roblox.CFrame
local Route = luau.load(fs.readFile("src/ReplicatedStorage/MerchantRoute.lua"), {
	environment = { Vector3 = V }, debugName = "MerchantRoute",
})()
local speed = 140/16

-- Независимая проверка: через каждые полстуда меряем зазор до прямоугольника
-- плота и ближайшей к острову точки корпуса, а не только до оси маршрута.
local count = 0
for _, size in ipairs({ {5, 5}, {15, 15}, {65, 12}, {25, 115} }) do
	for _, yaw in ipairs({ 0, 17, 90, 137, 251, 315 }) do
		local raft = C.new(161, 3, -493) * C.Angles(0, math.rad(yaw), 0)
		local w, l = size[1], size[2]
		for i = 0, 3 do
			local edge, along = if i%2 == 0 then l else w, if i%2 == 0 then w else l
			local frame = raft * C.Angles(0, i*math.pi/2, 0)
			local hull = frame * C.new(along*0.6, 0, edge+16.4)
			-- Бревно лежит на боку. Размер по локальной Y задаёт ширину плота.
			local box = Route.box(hull:ToObjectSpace(raft * C.Angles(0, 0, math.pi/2)), V.new(2, 2*w, 2*l))
			assert(math.abs(box.w-along) < .001 and math.abs(box.l-edge) < .001)
			assert(Route.choose({box}, 140, speed).Z > .999)
			local island = { x = 10, z = 78, r = 43 }
			local dir = assert(Route.choose({box, island}, 140, speed))
			assert(dir.X < 0 and math.abs(dir.Magnitude-1) < .001)
			for j = 0, 280 do
				local p = dir * (j/2)
				local dz = frame:PointToObjectSpace(hull * p).Z - 15
				assert(dz > edge, "нос пересёк борт")
				local x = math.max(0, math.abs(p.X-island.x)-8.5)
				local z = math.max(0, math.abs(p.Z-island.z)-15.5)
				assert(x*x+z*z > island.r^2, "корпус задел остров")
			end
			count += 1
		end
	end
end
print("OK размеры, курсы, четыре борта, остров:", count)

local out = V.new(0, 0, 1)
-- Край корпуса и конец пути тоже должны пройти. Тонкую стену нельзя перескочить.
for _, obstacle in ipairs({
	{ x = 13, z = 60, r = 6 },
	{ x = 0, z = 155, r = 1 },
	{ x = 0, z = 35.17, w = 5, l = .01 },
	{ x = 0, z = 41, w = 20, l = 8 },
}) do
	assert(assert(Route.choose({obstacle}, 140, speed, out)).Z < .999)
end
local moving = { x = 15, z = 0, w = 5, l = 9, vx = -8, vz = 0 }
assert(assert(Route.choose({moving}, 100, speed, out)).X < -.5, "плот догоняет сбоку")
local touching = { x = 0, z = 53, r = 40 }
assert(assert(Route.choose({touching}, 140, speed)).Z < 0, "на мели уходим от берега")
assert(not Route.choose({touching, { x = 0, z = -25, w = 40, l = 12 }}, 140, speed))
print("OK границы, движение, мель и перекрытый выход")

-- Полный рейс: после отхода плот поворачивает, движется и растёт, прямо за
-- кормой берег. Проверяем промежуточные положения, в том числе МЕЖДУ замерами.
local function raftAt(t)
	local cf = C.new(-4*t, 0, 3*t-31.4) * C.Angles(0, .13*t, 0)
	local size = V.new(30 + 10*math.floor(t/2), 2, 30)
	return cf, size
end
local pos, course = V.zero, nil
local shore = V.new(15, 0, 95)
for tick = 0, 106 do
	local t = tick*.15
	local cf, size = raftAt(t)
	local b = Route.box(cf-pos, size, V.new(-4,0,3))
	local offset = shore-pos
	course = assert(Route.choose({b, {x=offset.X, z=offset.Z, r=55}}, (16-t)*speed, speed, course))
	local dt = math.min(.15, 16-t)
	for j = 1, 5 do
		local at = pos + course * (speed*dt*j/5)
		local actual, dims = raftAt(t + dt*j/5)
		local raftBox = Route.box(actual-at, dims)
		assert(math.abs(raftBox.x) > raftBox.w+8.32 or math.abs(raftBox.z) > raftBox.l+15)
		local gap = shore-at
		assert(math.max(0, math.abs(gap.X)-8.32)^2 + math.max(0, math.abs(gap.Z)-15)^2 > 55^2)
	end
	pos += course * (speed*dt)
end
assert(pos.Magnitude > 120)
print("OK 16 секунд с поворотом и ростом плота у берега")

-- Настоящие серверные переходы с часами и пространственным запросом вместо Studio.
local src = fs.readFile("src/ServerScriptService/MerchantYacht.server.lua")
local function section(first, last)
	local i = assert(src:find(first, 1, true))
	return src:sub(i, assert(src:find(last, i+1, true))-1)
end
local now, parts, players = 100, {}, {}
local primary = { Position = V.new(100, 1, 200), GetAttribute = function() return math.pi/2 end,
	GetVelocityAtPosition = function() return V.new(2, 0, 0) end }
local raft = { PrimaryPart = primary }
local world = {
	GetServerTimeNow = function() return now end, GetPartBoundsInBox = function() return parts end,
	Raycast = function() return nil end,
}
local env = {
	Vector3 = V, CFrame = C, Enum = roblox.Enum, workspace = world, Route = Route, LOG = "Тест",
	Players = { GetPlayers = function() return players end }, _G = {},
	OverlapParams = { new = function() return {} end }, RaycastParams = { new = function() return {} end },
	raftModel = function() return raft end, promptOf = function() return nil end,
}
local start, step = luau.load(section("local CFG =", "local function raftModel")
	.. section("local function raftFlat", "local function waterSurfaceAt")
	.. section("local function unweld", "local function step")
	.. section("local function step", "-- ═══════════ API")
	.. "return function(v,r) voyage=v startLeaving(v,r) end, step", {environment = env})()
local function visit()
	local model = { SetAttribute = function(m,k,v) m[k]=v end, GetAttribute = function(m,k) return m[k] end,
		Destroy = function(m) m.destroyed=true end }
	return { model = model, hull = {CFrame=C.identity}, dockRel = C.new(0, 0, 30), moored = true,
		conn = { Disconnect = function(c) c.closed=true end } }
end
local function character(pos)
	local root = { Position = pos, CFrame = C.new(pos), Size = V.new(2,2,1) }
	local hum = { Health = 100, HipHeight = 2, GetState = function() return roblox.Enum.HumanoidStateType.Running end }
	table.insert(players, { Character = { FindFirstChild = function() return root end, FindFirstChildOfClass = function() return hum end } })
	return root
end
local passenger = character(V.new(130, 6, 200))
local other = character(V.new(100, 6, 200))
local swimmer = character(V.new(130, 6, 201))
players[3].Character:FindFirstChildOfClass().GetState = function() return roblox.Enum.HumanoidStateType.Swimming end
local v = visit()
start(v, raft)
local m = v.model
assert(m.VoyageState == "Leaving" and (m.LeaveFrom.Position - V.new(130,1,200)).Magnitude < .01)
assert(passenger.CFrame.X < 104 and passenger.AssemblyLinearVelocity.X == 2 and other.CFrame.X == 100)
assert(swimmer.CFrame.X == 130 and not swimmer.AssemblyLinearVelocity)
assert(Route.blocks(m, now, m.LeaveFrom.Position) and not Route.blocks(m, now, primary.Position))
assert(Route.blocks(m, now, m.LeaveFrom * V.new(15,0,0)), "угол клетки попал под борт")
assert(not Route.blocks(m, now, m.LeaveFrom * V.new(16,0,0)))
assert(Route.at(m, now+10).X < 134, "без подтверждения клиент ушёл дальше")
primary.Position = V.new(-300,0,0)
now += .2
local before = Route.at(m, now)
parts = {{ IsDescendantOf = function() return true end, Transparency = 0, Size = V.new(10,2,10),
	CFrame = before * C.new(0,0,40), GetVelocityAtPosition = function() return V.zero end }}
step(v)
assert(m.LeaveVelocity.X < speed-.1 and (Route.at(m,now).Position-before.Position).Magnitude < .001)
parts = {}
local savedRaft = raft
raft = nil
now += 1
step(v)
assert((Route.at(m,now).Position-before.Position).Magnitude <= speed*Route.HORIZON+.01)
now = 116
step(v)
assert(m.destroyed and v.conn.closed, "перестроение продлило рейс")
raft = savedRaft
v = visit()
parts = {{ IsDescendantOf = function() return true end, Transparency = 0, Size = V.new(30,2,30),
	CFrame = C.new(primary.Position), GetVelocityAtPosition = function() return V.new(18,0,0) end }}
start(v, raft)
assert(v.model.LeaveVelocity.X > 18, "после гребка плот настиг яхту")
now += 16
step(v)
assert(v.model.destroyed and v.conn.closed)
parts, raft = {}, nil
v = visit()
v.stranded = true
env._G.IslandPositions = {{center=V.zero, radius=100}}
start(v, nil)
assert(v.model.destroyed and v.conn.closed, "перекрытый рейс остался висеть")
print("OK пассажир, достройка и пропажа плота, синхронизация, уборка")
