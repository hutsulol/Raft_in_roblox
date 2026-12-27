-- Лица морпехов: каждый кадр, который просит CharacterFace, нарисован; старые эмоции не изменились.
local fs = require("@lune/fs")
local Face = require("../src/ReplicatedStorage/CharacterFace")
local function at(n, t) local s, l = Face.Evaluate(n, t); return s .. "_" .. l end
local need = {}
for _, name in Face.Names do
	for i = 0, 1000 do
		local s, l, blink = Face.Evaluate(name, i / 100)
		for k = l, if blink then 3 else l do need[s .. "_" .. k] = true end
	end
end
-- общие эмоции, которых у морпехов нет (их им никто не ставит)
local marine = { Happy = true, Focused = true, Sad = true, Surprised = true, Scared = true, ScaredShake = true }
local civil = { Surprised = true, Rage = true, RageShake = true, RageClench = true }
local function check(dir, skip, list)
	if not fs.isDir(dir) then return end
	for _, v in list do
		for key in need do
			if not skip[key:match("^(%a+)_")] then assert(fs.isFile(dir .. v .. "/" .. key .. ".png"), v .. " нет кадра " .. key) end
		end
		assert(fs.isFile(dir .. v .. "/Surprised_0.png"))
	end
end
check("E:/Roblox-output/PirateMarines_v2_faces/textures/", marine, { "boarder", "gunner", "bosun" })
check("E:/Roblox-output/PirateCivilians_v1/textures/", civil, { "loader", "mechanic" })
check("E:/Roblox-output/PirateMarines_v4_classic/textures/", marine, { "private_1", "private_2", "private_3", "rifleman_1", "rifleman_2", "rifleman_3", "corporal_1", "corporal_2", "corporal_3", "sergeant_1", "sergeant_2", "sergeant_3", "officer_1", "officer_2", "officer_3" })
check("E:/Roblox-output/PirateMarines_v4_classic/textures/", civil, { "prisoner" })
assert(at("Scared", .1) == "Surprised_0" and at("Scared", 1.05) == "Scared_0" and at("Scared", 1.15) == "ScaredShake_0")
assert(at("Idle", 1) == "Idle_0" and at("Angry", 5) == "Angry_0" and at("Нет такой", 1) == "Idle_0")
assert(at("FallingAsleep", .1) == "Tired_0" and at("FallingAsleep", 1) == "Yawning_1" and at("WakingUp", .1) == "Sleeping_3" and at("WakingUp", 5) == "Idle_0")
assert(at("Rage", 0) == "Rage_0" and at("Rage", .1) == "RageShake_0" and at("Rage", 1.3) == "RageClench_0" and at("Rage", 1.71) == "Rage_0")
assert(at("Hit", .1) == "Hit_0" and at("Hit", 1) == "Angry_0" and at("Dead", 9) == "SleepingBreath_3")
print("marine_faces: OK")
