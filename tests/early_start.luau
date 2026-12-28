-- Новое начало: лестница покупок, клетки, приход освобождённого, позы сцены.
-- С аргументом пишет кадры сцены для рендера.
local fs, luau, R, process, task = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox"), require("@lune/process"), require("@lune/task")
local V, CF = R.Vector3, R.CFrame
local E = require("../src/ReplicatedStorage/EarlyStart")

-- ── лестница целей ──
local done = {}
local order = {}
for _, step in { "intro", "intro", "intro", "farm", "tavern" } do
	local g = E.next(done, step)
	table.insert(order, g.id)
	done[g.id] = true
end
assert(table.concat(order, " ") == "net1 net2 fishing farm tavern", table.concat(order, " "))
assert(E.next(done, "done") == nil)
assert(E.next(E.restore(nil, "tavern").done, "tavern").id == "tavern", "старый сейв сразу видит таверну")
assert(E.next(E.restore(nil, "farm").done, "farm").id == "farm" and E.restore(nil, "farm").map)
assert(E.next(E.restore(nil, "intro").done, "intro").id == "net1" and not E.restore(nil, "intro").map)

-- ── ко второй минуте: 3 бревна, потом хлам в пресс (3 монеты, 3.35 с на штуку) ──
local function firstBuy(rate, learn)
	local caught, pressed, free = 0, 0, 0
	for t = 0, 600, .05 do
		if t > learn then caught += rate * .05 end
		if math.floor(caught) - 3 > pressed and t >= free then
			pressed += 1 free = t + 3.35
			if pressed * 3 >= E.byId.net1.price then return free end
		end
	end
end
for name, c in { ["новичок"] = { .26, 45 }, ["обычный"] = { .36, 30 }, ["ловкий"] = { .46, 20 } } do
	local t = firstBuy(c[1], c[2])
	print(("%s: первая постройка на %d:%02d"):format(name, t // 60, t % 60))
	assert(t < 130, "первая постройка позже второй минуты")
end

-- ── клетки станции ──
local floor = {}
for x = -1, 1 do for z = -1, 1 do table.insert(floor, { x = x, z = z }) end end
local free = {}
for i = -1, 1 do for _, c in { { 2, i }, { -2, i }, { i, 2 }, { i, -2 } } do table.insert(free, { gx = c[1], gz = c[2], pos = V.new(c[1] * 10, 0, c[2] * 10) }) end end
assert(#E.stationCells(free, floor) == 12)
-- дыра внутри настила: воды рядом нет
local ring = {}
for x = -1, 1 do for z = -1, 1 do if x ~= 0 or z ~= 0 then table.insert(ring, { x = x, z = z }) end end end
assert(#E.stationCells({ { gx = 0, gz = 0 } }, ring) == 0)

-- ── сервер целиком на подменах ──
local function signal()
	local list = {}
	return { Connect = function(_, f) table.insert(list, f) end, fire = function(...) for _, f in list do f(...) end end }
end
local function attrs(o)
	o.a = o.a or {}
	o.GetAttribute = function(s, k) return s.a[k] end
	o.SetAttribute = function(s, k, v) s.a[k] = v end
	return o
end
local function world(day)
	local W = { log = {}, coins = 0, sent = {}, tiles = {}, blocked = {} }
	local env = { Vector3 = V, CFrame = CF, Enum = R.Enum, print = function() end, warn = function(m) table.insert(W.log, m) end }
	W.clock = 0
	env.os = { clock = function() return W.clock end }
	env.typeof = typeof
	local press = { Position = V.new(0, 0, 10) }
	local raft = attrs({ PrimaryPart = {}, FindFirstChild = function(_, n) return n == "TideMill" and { PrimaryPart = press } or nil end })
	env.workspace = attrs({ FindFirstChild = function(_, n) return n == "Raft" and raft or nil end, Raycast = function(_, p) return math.abs(p.X) < 20 and {} or nil end })
	env.RaycastParams = { new = function() return {} end }
	local remotes = {}
	env.Instance = { new = function(c)
		local r = { ClassName = c, OnServerEvent = signal() }
		r.FireClient = function(_, p, ...) table.insert(W.sent, { p, ... }) end
		r.FireAllClients = function(_, ...) table.insert(W.sent, { "all", ... }) end
		remotes[c] = r
		return r
	end }
	W.players = {}
	W.leave = signal()
	local rs = { WaitForChild = function(_, n) return n end, FindFirstChild = function(_, n) return n == "DayCount" and { Value = W.day } or nil end }
	W.day = day or 1
	env.game = { GetService = function(_, n) return n == "Players" and { GetPlayers = function() return W.players end, PlayerRemoving = W.leave } or rs end }
	env.require = function() return E end
	env.task = { wait = function() coroutine.yield() end, spawn = function(f, ...) local co = coroutine.create(f) local ok, e = coroutine.resume(co, ...) assert(ok, e) W.main = W.main or co end }
	W.st = { stage = "intro" }
	local G = {}
	env._G = G
	G.MerchantStoryState = function() return W.st, true end
	G.MerchantStorySettled = function() W.st.stage = "farm" end
	G.MerchantStoryBuy = function(_, kind, pay) if not pay() then return false, "Не хватает монет" end W.st.stage = kind == "farm" and "tavern" or "tavern_build" return true end
	G.RaftFreeCells = function() return free, floor end
	G.BuildRaftCell = function(_, kind, x, z) if W.fail then return nil end local t = { kind, x, z, Destroy = function(s) s.gone = true end } table.insert(W.tiles, t) return t end
	G.PlaceFishingSpot = function() return not W.dry and {} or nil end
	G.SpendPirate = function(_, n) if W.coins < n then return false end W.coins -= n return true end
	G.AddPirate = function(_, n) W.coins += n end
	G.GrantSurvivor = function(p, id) W.granted = { p, id } return true end
	G.SurvivorAssignTo = function(p, id) W.tries = (W.tries or 0) + 1 W.assigned = W.tries > 2 return W.assigned, "станции нет" end
	G.OnQuestEvent = function(_, e) table.insert(W.log, e) end
	G.TrackQuest = function(_, id) W.quest = id end
	G.GetQuestState = function(p) return p.q end
	W.add = function(name, x)
		local root = { Position = V.new(x or 0, 3, 0) }
		local p = attrs({ Name = name, DisplayName = name, UserId = #W.players + 1, a = { RaftSaveApplied = true }, q = { permanentlyCompleted = {}, unlocked = {} } })
		p.Character = { root = root, FindFirstChildOfClass = function() return { Health = 100, Sit = false } end, FindFirstChild = function() return root end }
		table.insert(W.players, p)
		return p
	end
	luau.load(fs.readFile("src/ServerScriptService/EarlyStart.server.lua"), { environment = env, debugName = "EarlyStart.server" })()
	W.env, W.ws = env, env.workspace
	W.step = function(n) for _ = 1, n or 1 do W.clock += 1 assert(coroutine.resume(W.main)) end end
	W.call = function(...) return remotes.RemoteFunction.OnServerInvoke(...) end
	W.fire = function(...) remotes.RemoteEvent.OnServerEvent.fire(...) end
	W.scene = function() for i = #W.sent, 1, -1 do if W.sent[i][2] == "scene" then return W.sent[i][1], W.sent[i][3] end end end
	return W
end
-- вызовы, внутри которых есть task.wait, гоняем в корутине
local function run(W, ...)
	local out
	local args = table.pack(...)
	local co = coroutine.create(function() out = table.pack(W.call(table.unpack(args, 1, args.n))) end)
	while coroutine.status(co) ~= "dead" do assert(coroutine.resume(co)) end
	return table.unpack(out, 1, out.n)
end

do -- один игрок: сеть, потом жилец
	local W = world()
	local p = W.add("A")
	W.step(2)
	assert(W.ws.a.EarlyGoal == "net1" and not W.quest)
	p.q.permanentlyCompleted.onboarding_logs = true
	W.step()
	assert(W.quest == "early_first_building")
	assert(not run(W, p, "buy", "net1", 2, 0), "без монет нельзя")
	W.coins = 26
	assert(not run(W, p, "buy", "net1", 0, 0) and W.coins == 26, "занятая клетка денег не берёт")
	assert(not run(W, p, "buy", "net1", "2", {}) and W.coins == 26)
	W.fail = true
	assert(not run(W, p, "buy", "net1", 2, 0) and W.coins == 26, "не встала — деньги вернулись")
	W.fail = nil
	assert(not run(W, p, "buy", "net2", 2, 0), "вторую раньше первой нельзя")
	assert(run(W, p, "buy", "net1", 2, 0) and W.coins == 2 and #W.tiles == 1)
	assert(table.find(W.log, "bought:EarlyNet") and W.ws.a.EarlyGoal == "net2")
	assert(not run(W, p, "place", 2, 1), "без сцены клетку не выбрать")
	assert(run(W, p, "cells", "gift") == nil)
	W.ws.a.CoveCaptiveFreed, W.ws.a.CoveCaptiveFreedBy = true, 1
	p.Character.root.Position = V.new(300, 3, 0)
	W.step(20)
	assert(W.scene() == nil, "пока игрок на острове, сцены нет")
	p.Character.root.Position = V.new(0, 3, 0)
	W.step(1)
	assert(W.scene() == p and select(2, W.scene()) == "CaptiveThanks")
	assert(#run(W, p, "cells", "gift") == 12)
	W.dry = true
	assert(not run(W, p, "place", 2, 1) and W.tiles[2].gone, "нет воды — клетка убрана")
	W.dry = nil
	assert(run(W, p, "place", 2, 1))
	assert(W.st.stage == "farm" and W.granted[2] == "captive" and W.st.early.map and W.ws.a[E.MAP_ATTR])
	assert(W.ws.a.EarlyGoal == "net2", "вторая сеть остаётся целью: " .. W.ws.a.EarlyGoal)
	assert(not run(W, p, "place", 2, 1), "второй раз не поселить")
	W.coins = 1000
	assert(run(W, p, "buy", "net2", 2, 1) and run(W, p, "buy", "farm") and run(W, p, "buy", "tavern"))
	assert(W.ws.a.EarlyGoal == "" and W.coins == 1000 - 45 - 150 - 400)
	assert(#W.log == 1, table.concat(W.log, "; "))
end
do -- вдвоём: первым выбирает освободивший; вышел — сцену получает другой
	local W = world()
	local a, b = W.add("A"), W.add("B")
	W.ws.a.CoveCaptiveFreed, W.ws.a.CoveCaptiveFreedBy = true, 2
	W.step(6)
	assert(W.scene() == b)
	assert(not run(W, a, "place", 2, 1), "чужую сцену не закончить")
	table.remove(W.players, 2) W.leave.fire(b)
	W.step(2)
	assert(W.scene() == a)
	-- этот закрыл сцену: жилец всё равно поселится сам
	W.fire(a, "cancel")
	assert(W.st.stage == "intro")
	local co = W.main
	W.step(4)
	assert(W.st.stage == "farm" and W.granted[1] == a, "сцена закрыта, а житель пропал")
end
do -- не выбрал за отведённое время
	local W = world()
	local a = W.add("A")
	W.ws.a.CoveCaptiveFreed = true
	W.step(6) W.step(E.SCENE_LIMIT + 4)
	assert(W.st.stage == "farm")
end
do -- пленного не освободили: на 4-й день выбрался сам
	local W = world(3)
	W.add("A") W.step(20)
	assert(W.scene() == nil)
	W.day = 4 W.step(6)
	assert(select(2, W.scene()) == "CaptiveEscaped")
end
do -- старый сейв: этап дальше — сцены нет, карта открыта
	local W = world()
	W.st.stage = "tavern"
	W.add("A") W.ws.a.CoveCaptiveFreed = true W.step(10)
	assert(W.scene() == nil and W.ws.a[E.MAP_ATTR] and W.ws.a.EarlyGoal == "tavern")
end
print("сервер: покупки, сцена, выход, время, побег, старый сейв — OK")

-- ── тексты и житель ──
local text = fs.readFile("src/ReplicatedStorage/DialogueDefs.lua")
for _, k in { "CaptiveFollows", "CaptiveThanks", "CaptiveEscaped" } do assert(text:find(k .. " = {", 1, true), k) end

-- ── сцена на настоящей модели ──
local MOD = "E:/Roblox-output/PirateMarines_v5_shoulders/upload/MarineModels.rbxm"
if not fs.isFile(MOD) then print("нет моделей на диске, сцена пропущена") return end
local pose = setmetatable({}, { __mode = "k" })
R.implementProperty("Motor6D", "Pose", function(j) return pose[j] or CF.new() end, function(j, v) pose[j] = v end)
local env = { Vector3 = V, CFrame = CF, Color3 = R.Color3, Enum = R.Enum, Instance = R.Instance }
local function load(name) return luau.load((fs.readFile("src/ReplicatedStorage/" .. name .. ".lua"):gsub("%.Transform", ".Pose")), { environment = env, debugName = name })() end
local Scene, Case, Rig = load("CaptiveScene"), load("CaptiveSuitcase"), load("FishingRig")
local man = R.deserializeModel(fs.readFile(MOD))[1].Captive
for _, k in { "Tired_0", "Happy_0", "Focused_0" } do assert(man.FaceTextures:FindFirstChild(k), k) end
local rig = assert(Rig.attach(man), "суставы модели не подходят рыбаку")
assert(pcall(Rig.measure, man, 1) and Rig.hand(man, "Right") and Rig.hand(man, "Left"), "станция не посадит эту модель")
local case = Case.build()
local function solve(root)
	local w = { [man.HumanoidRootPart] = root }
	for _ = 1, 4 do
		for _, d in man:GetDescendants() do
			if d:IsA("Motor6D") and w[d.Part0] and not w[d.Part1] then w[d.Part1] = w[d.Part0] * d.C0 * d.Pose * d.C1:Inverse() end
		end
	end
	return w
end
local frames = {}
local low, high = 0, 0
local function shot(phase, t, record)
	local v, left, down, open, out = nil, 0, 0, 0, 0
	local eye, look, fov
	if phase == "walk" then v, left = Scene.walk(t) eye, look, fov = Scene.walkCam(t)
	elseif phase == "talk" then v = Scene.talk(t) eye, look, fov = Scene.talkCam(t) down = 0
	else v, down, open, out = Scene.unpack(t) eye, look, fov = Scene.unpackCam(t) end
	rig:apply(v, 10)
	local w = solve(CF.new(0, 3, left))
	local sole = math.huge
	for _, n in { "Left Leg", "Right Leg" } do
		local p = man[n]
		for _, x in { -.5, .5 } do for _, z in { -.5, .5 } do sole = math.min(sole, (w[p] * V.new(p.Size.X * x, -p.Size.Y / 2, p.Size.Z * z)).Y) end end
	end
	low, high = math.min(low, sole), math.max(high, sole)
	local hand = Rig.hand(man, "Right")
	local grip = w[hand] * CF.new(0, -hand.Size.Y * .5 - .1, 0)
	local inHand = CF.new(grip.Position) * CF.Angles(0, math.pi / 2, 0) * CF.Angles(math.pi / 2, 0, 0) * CF.new(0, -.36, 1.03)
	Case.pose(case, inHand:Lerp(Scene.CASE, down), open, out)
	if record then
		local f = { fov = fov, cam = { eye.X, eye.Y, eye.Z }, look = { look.X, look.Y, look.Z }, C = {}, case = {},
			face = phase == "walk" and "Tired" or phase == "talk" and "Happy" or (out > .3 and "Happy" or "Focused") }
		for p, c in w do f.C[p.Name] = { c:GetComponents() } end
		for _, p in case:GetChildren() do
			table.insert(f.case, { cf = { p.CFrame:GetComponents() }, size = { p.Size.X, p.Size.Y, p.Size.Z }, color = { p.Color.R, p.Color.G, p.Color.B }, shape = p.Shape.Name, metal = p.Material == R.Enum.Material.Metal })
		end
		table.insert(frames, f)
	end
	return w
end
for t = 0, Scene.WALK, .05 do shot("walk", t) end
for t = 0, 12, .1 do shot("talk", t) end
print(("подошвы: от %.2f до %.2f студа"):format(low, high))
assert(low > -.25 and high < .45, "ходит под палубой или висит")
local worstAt = 0
for t = 0, Scene.UNPACK, .05 do local was = low shot("unpack", t) if low < was then worstAt = t end end
print(("на колене: ниже палубы на %.2f (%.2f с)"):format(-low, worstAt))
assert(low > -.35, "нога уходит в палубу")
-- вид сверху: все клетки в кадре на телефоне и ПК
for _, asp in { 16 / 9, 19.5 / 9, 4 / 3, 9 / 16 } do
	for _, half in { 20, 35, 60 } do
		local eye, look, fov = Scene.topCam(half, asp)
		local cam = CF.lookAt(eye, look, V.new(0, 0, -1))
		for _, c in { { half, half }, { -half, half }, { half, -half }, { -half, -half } } do
			local q = cam:PointToObjectSpace(V.new(c[1], 0, c[2]))
			local ty = math.tan(math.rad(fov / 2))
			if asp > 1 then assert(q.Y / -q.Z < ty * .74, ("клетка под заголовком: %d при %.2f"):format(half, asp)) end
			assert(math.abs(q.Y / -q.Z) < ty and math.abs(q.X / -q.Z) < ty * asp, ("клетка за кадром: %d при %.2f"):format(half, asp))
		end
	end
end
if process.args[1] then
	for _, s in { { "walk", .7 }, { "walk", 2.3 }, { "talk", 1.6 }, { "talk", 5 }, { "unpack", .75 }, { "unpack", 2.1 }, { "unpack", 4.4 } } do shot(s[1], s[2], true) end
	fs.writeFile(process.args[1], require("@lune/serde").encode("json", { ground = 0, frames = frames }))
end
print("OK")
