-- Из корня проекта: ./bin/lune.exe run tools/harpoon/bake.luau
local r, fs, luau, serde = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau"), require("@lune/serde")
local dir = "src/ReplicatedStorage/"
local function module(name)
	return luau.load(fs.readFile(dir .. name .. ".lua"), { environment = { Vector3 = r.Vector3, CFrame = r.CFrame } })()
end
local function actor(name)
	return r.deserializeModel((fs.readFile(dir .. name .. ".rbxmx"):gsub("^.-<roblox", "<roblox")))[1]
end
local show, flight = module("HarpoonShow"), module("HarpoonFlight")
local hero, pirate = actor("Fisherman_R6"), actor("SurvivorPirate")
local frame = show.sequence(show.rig(hero), module("WeaponMotion"), flight)
local function vec(v) return { v.X, v.Y, v.Z } end
local function cf(c) return { c:GetComponents() } end
local data = { frames = {}, hero = {}, pirate = {}, butt = { 0, 0, flight.BUTT_LENGTH } }
for key, model in { hero = hero, pirate = pirate } do
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			data[key][p.Name] = { size = vec(p.Size), color = p.Color:ToHex(), cf = cf(model.HumanoidRootPart.CFrame:ToObjectSpace(p.CFrame)) }
		end
	end
end
for i = 0, show.duration * 30 - 1 do
	local f = frame(i / 30)
	local parts = {}
	for n, c in f.parts do parts[n] = cf(f.root * c) end
	table.insert(data.frames, {
		camera = cf(f.camera), fov = f.fov, weapon = cf(f.weapon), parts = parts, pirate = cf(f.pirate),
		grip = vec(f.grip), rope = f.rope, label = f.label, slow = f.slow, side = f.side, t = f.t,
	})
end
fs.writeFile("bin/harpoon.json", serde.encode("json", data))
print("Кадров", #data.frames)
