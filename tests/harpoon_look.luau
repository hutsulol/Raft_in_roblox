-- Показываем настоящую острогу на R6 из проекта, без запущенной Studio.
local r, fs, luau = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau")
local dir = "src/ReplicatedStorage/"
local V, C = r.Vector3, r.CFrame
local env = { Vector3 = V, CFrame = C, Instance = r.Instance, Enum = r.Enum, Color3 = r.Color3 }
local function load(name)
	return luau.load(fs.readFile(dir .. name .. ".lua"), { environment = env })()
end
local show, flight, motion = load("HarpoonShow"), load("HarpoonFlight"), load("WeaponMotion")
local actor = r.deserializeModel((fs.readFile(dir .. "Fisherman_R6.rbxmx"):gsub("^.-<roblox", "<roblox")))[1]
local frame = show.sequence(show.rig(actor), motion, flight)
local seen = {}
for i = 0, show.duration * 60 - 1 do
	local f = frame(i / 60)
	seen[f.label] = true
	local w = f.weapon
	local tip, butt = w * V.new(0, 0, -flight.TIP_LENGTH), w * V.new(0, 0, flight.BUTT_LENGTH)
	assert(math.min(tip.Y, butt.Y) > .05, "палуба " .. i)
	if not f.rope then
		local hand = f.root * f.parts["Right Arm"] * V.new(0, -1, 0)
		assert((hand - w.Position).Magnitude < .001, "хват " .. i)
	end
	if f.hold > .999 then
		local hand = w:PointToObjectSpace(f.other)
		assert(math.abs(hand.X) < .05 and math.abs(hand.Y) < .05 and hand.Z < -.9, "укол " .. i)
	end
	if f.label == "Полёт" then assert(tip.Z < butt.Z) end
	for _, name in { "Head", "Torso", "Right Leg", "Left Leg" } do
		local part = f.root * f.parts[name]
		local half = name == "Head" and V.one * .6 or actor[name].Size / 2
		local a, b = part:PointToObjectSpace(butt), part:PointToObjectSpace(tip)
		for j = 0, 64 do
			local p = a:Lerp(b, j / 64)
			assert(math.abs(p.X) > half.X or math.abs(p.Y) > half.Y or math.abs(p.Z) > half.Z, name .. " " .. i)
		end
	end
end
for _, label in { "Стойка", "Шаг", "Бег", "Укол", "Прицел", "Бросок", "Полёт", "Попадание", "Возврат", "Ловля" } do
	assert(seen[label], label)
end
local rs = r.Instance.new("Folder")
local function folder(name, parent)
	local o = r.Instance.new("Folder")
	o.Name, o.Parent = name, parent
	return o
end
local storage = { WaitForChild = function(_, key) return key end, FindFirstChild = function(_, key) return rs:FindFirstChild(key) end }
local run = { IsClient = function() return false end }
env.game = { GetService = function(_, key) return ({ ReplicatedStorage = storage, RunService = run })[key] end }
env.require = function(key) assert(key == "HarpoonFlight") return flight end
local model = load("HarpoonModel")
local tool = r.Instance.new("Tool")
local handle = model.handle(tool)
assert(handle.Transparency == 1 and handle.HarpoonLook:IsA("Part"))
assert(#handle.HarpoonLook:GetChildren() > 15)
local template = r.Instance.new("MeshPart")
template.Name, template.Parent = "Harpoon", folder("WeaponModels", rs)
local look, offset = model.look()
assert(look:IsA("MeshPart") and look ~= template and not look.CanCollide and not look.CanQuery)
assert(math.abs(look.Size.Z - 6.335) < .001 and math.abs(offset.Z - look.Size.Z / 2 + 3.62) < .001)
model.dress(handle)
assert(handle.HarpoonLook:IsA("MeshPart") and #handle:GetChildren() == 1)
print("OK острога: шаблон, ветка, две камеры, хват, укол, полёт, возврат, палуба")
