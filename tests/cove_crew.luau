-- Новые пират и пленный: замена актёров в клоне острова и позы парной сцены
-- на настоящих моделях (без Studio). С аргументом пишет кадры для рендера.
local fs, luau, R, process = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox"), require("@lune/process")
local V, CF = R.Vector3, R.CFrame
local ACT, MOD = "E:/Roblox-output/scene_actors.rbxm", "E:/Roblox-output/PirateMarines_v5_shoulders/upload/MarineModels.rbxm"
if not (fs.isFile(ACT) and fs.isFile(MOD)) then print("нет моделей на диске, пропуск") return end
R.implementMethod("Instance", "WaitForChild", function(self, n) return self:FindFirstChild(n) end)
local RS = R.Instance.new("Folder")
local mm = R.deserializeModel(fs.readFile(MOD))[1]
mm.Name = "MarineModels" mm.Parent = RS
local island = R.Instance.new("Model")
local folder = R.Instance.new("Folder") folder.Name = "StartCoveActors" folder.Parent = island
for _, m in R.deserializeModel(fs.readFile(ACT)) do m.Parent = folder end
local oldRoot = folder.Pirate_StationKeeper.HumanoidRootPart.CFrame
local captiveRoot = folder.Captive_Prisoner.HumanoidRootPart.CFrame
local GY = captiveRoot.Position.Y - 3.24
local env = {
	Vector3 = V, CFrame = CF, Instance = R.Instance, Enum = R.Enum, Color3 = R.Color3,
	RaycastParams = { new = function() return {} end },
	workspace = { Raycast = function(_, from, dir)
		return from.Y > GY and { Position = V.new(from.X, GY, from.Z), Normal = V.yAxis } or nil
	end, GetServerTimeNow = function() return 0 end },
}
local function load(path)
	return luau.load(fs.readFile(path), { environment = env, debugName = path })()
end
local Face = { Ensure = function(m, n) m:SetAttribute("FaceEmotion", n) end }
env.game = { GetService = function() return setmetatable({}, { __index = function(_, k)
	if k == "WaitForChild" then return function(_, n) return n end end
	return function(_, n) return RS:FindFirstChild(n) end
end }) end }
env.require = function() return Face end
local Crew = load("src/ReplicatedStorage/CoveCrew.lua")
local function soles(scene, world)
	local out = {}
	for t = 0, 41.5, 0.1 do
		local p = scene:evaluate(t)
		local w = world(scene.pirate, p.root, p.pose)
		local lo = math.huge
		for _, l in { "Left Leg", "Right Leg" } do lo = math.min(lo, (w[l] * V.new(0, -scene.pirate.j[l].size.Y / 2, 0)).Y) end
		table.insert(out, lo - GY)
	end
	return out
end
local OLD = R.Instance.new("Model")
local oldFolder = folder:Clone() oldFolder.Parent = OLD
assert(Crew.swap(island), "замена не прошла")
assert(not Crew.swap(island), "второй раз менять нельзя")
local pm, cm = folder.Pirate_StationKeeper, folder.Captive_Prisoner
assert(#folder:GetChildren() == 2)
assert((pm.HumanoidRootPart.CFrame.Position - oldRoot.Position).Magnitude < 0.01)
assert(pm:GetAttribute("CoveActorRole") == "Pirate" and cm:GetAttribute("CoveActorRole") == "Captive")
assert(cm:FindFirstChild("SceneRopes") and not cm:FindFirstChild("Shackle_L"))
local grips = 0
for _, d in pm:GetDescendants() do if d:IsA("Weld") and d.Name == "RightGrip" then grips += 1 end end
assert(grips == 1, "сабля одна")
-- каждая эмоция сцены есть среди кадров модели
for role, m in { Pirate = pm, Captive = cm } do
	for _, e in { "Focused", "Calm", "Happy", "Effort", "Fear", "Surprised", "Dead", "Sad", "Pain", "Relieved" } do
		local name = Crew.emotion(role, e)
		assert(m.FaceTextures:FindFirstChild(name .. "_0"), role .. " " .. e .. " -> " .. name)
	end
end
local Scene = load("src/ReplicatedStorage/StartCoveCaptiveScene.lua")
local scene = Scene.new(pm, cm, island)
print(("меч у горла: промах %.3f, пинок: %.3f"):format(scene.fit.throat, scene.fit.kick))
assert(scene.fit.throat < 0.15 and scene.fit.kick < 0.15, "точки сцены не сошлись")
local function world(rig, root, q)
	local out = { HumanoidRootPart = root }
	local torso = root * rig.j.Torso.piv * (q.Torso or CF.new()) * rig.j.Torso.o
	out.Torso = torso
	for part, j in rig.j do if part ~= "Torso" then out[part] = torso * j.piv * (q[part] or CF.new()) * j.o end end
	return out
end
local function low(w, rig)
	local lo = math.huge
	for _, l in { "Left Leg", "Right Leg" } do lo = math.min(lo, (w[l] * V.new(0, -rig.j[l].size.Y / 2, 0)).Y) end
	return lo - GY
end
local OldScene = load("src/ReplicatedStorage/StartCoveCaptiveScene.lua")
local was = soles(OldScene.new(oldFolder.Pirate_StationKeeper, oldFolder.Captive_Prisoner, OLD), world)
local worst, at = 0, 0
for i, y in soles(scene, world) do
	local d = math.max(-0.2 - y, y - math.max(was[i], 0))
	if d > worst then worst, at = d, (i - 1) * 0.1 end
end
print(("подошвы пирата: хуже прежней модели не более чем на %.2f (%.1f с)"):format(worst, at))
assert(worst < 0.2, "пират висит или тонет")
local _, stand = scene:evaluateFree(Scene.PiratePoses.guard, oldRoot, Scene.CaptivePoses.freeStand, 0, 0, 0, 0, nil)
local y = low(world(scene.captive, stand.root, stand.pose), scene.captive)
assert(math.abs(y) < 0.06, "освобождённый стоит на " .. y)

if process.args[1] then
	local text = fs.readFile("src/StarterPlayerScripts/PoisonCoveCutscene.client.lua")
	local a, b = text:find("local function approach", 1, true), text:find("local TOTAL", 1, true)
	local shots = luau.load("local Scene=...\nlocal V=Vector3.new\nlocal function smooth(t) t=math.clamp(t,0,1) return t*t*(3-2*t) end\n"
		.. text:sub(a, b - 1) .. "\nreturn SHOTS", { environment = env })(Scene)
	local d = scene.captive.root.CFrame.Position
	local handle = pm:FindFirstChild("RightGrip", true)
	local grip = handle.C0 * handle.C1:Inverse()
	local frames = {}
	local function nums(c) return { c:GetComponents() } end
	local function add(t, cam, look, fov, name)
		local p, c = scene:evaluate(t)
		local f = { name = name, P = {}, C = {}, cam = { cam.X, cam.Y, cam.Z }, look = { look.X, look.Y, look.Z }, fov = fov,
			pf = Crew.emotion("Pirate", p.emotion), cf = Crew.emotion("Captive", c.emotion) }
		local pw = world(scene.pirate, p.root, p.pose)
		for k, v in pw do f.P[k] = nums(v) end
		for k, v in world(scene.captive, c.root, c.pose) do f.C[k] = nums(v) end
		f.P.Handle = nums(pw["Right Arm"] * grip)
		table.insert(frames, f)
	end
	for i, s in shots do
		local n = tonumber(process.args[2] or "3")
		for k = 0, n - 1 do
			local a = (k + 0.5) / n
			local t = s[2] + a * s[1] * s[3]
			local p, c = scene:evaluate(t)
			local strike = c.root.Position - p.root.Position
			strike = V.new(strike.X, 0, strike.Z).Unit
			local cam, look, fov = s[4]({ throat = scene.fit.throatPoint, impact = scene.fit.kickPoint, strike = strike, anchor = scene.anchor, wide = true }, a)
			add(t, cam, look, fov, "s" .. i)
		end
	end
	fs.writeFile(process.args[1], require("@lune/serde").encode("json", { ground = GY, frames = frames }))
end
print("OK")
