-- PoisonWaterTint (только клиент).
-- Заражение как ЧАСТЬ ВОДЫ, а не слой поверх: плавно сдвигает Terrain.WaterColor
-- к ядовито-бирюзовому, когда камера приближается к заражённому острову.
-- Волны, блики и пена Terrain при этом остаются как есть — красится сама вода.
--
-- WaterColor в Roblox один на весь океан, поэтому оттенок зависит от того, где
-- камера: у острова (внутри зоны) — сильнее, к краю зоны слабеет, за зоной —
-- исходный синий. Меняется только локально у этого игрока.
--
--   Tint.update(dt, center, radius, strength)
--     center   — мировая точка острова/станции
--     radius   — текущий радиус загрязнения (studs)
--     strength — 0..1, насколько загрязнение «пришло» (0 — выключено)
local Tint = {}

local TOXIC = Color3.fromRGB(50, 158, 78) -- бирюзово-зелёный, не кислотный
local MAX_MIX = 0.55 -- сколько максимум отдаём ядовитому цвету
local SPEED = 1.5 -- скорость сглаживания (1/с)

local terrain = workspace:FindFirstChildOfClass("Terrain")
local base: Color3? = nil
local mix = 0
local active = {} -- source -> { center, radius, strength, t }

local function smooth(a)
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

-- source — любой ключ (модель станции), чтобы несколько станций не мешали друг другу
function Tint.set(source, center: Vector3, radius: number, strength: number)
	active[source] = { center = center, radius = radius, strength = strength, t = os.clock() }
end

function Tint.clear(source)
	active[source] = nil
end

-- Уже сглаженная доля заражения у камеры для подводного тумана.
function Tint.strength()
	return mix / MAX_MIX
end

local function target(): number
	local cam = workspace.CurrentCamera
	if not cam then
		return 0
	end
	local p = cam.CFrame.Position
	local best = 0
	for source, a in active do
		if os.clock() - a.t > 3 then
			active[source] = nil -- источник перестал обновляться
			continue
		end
		local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(a.center.X, 0, a.center.Z)).Magnitude
		-- полная сила до 60% радиуса, плавный спад до радиуса + 120
		local k = 1 - smooth((d - a.radius * 0.6) / (a.radius * 0.4 + 120))
		best = math.max(best, k * math.clamp(a.strength, 0, 1))
	end
	return best * MAX_MIX
end

function Tint.step(dt)
	if not terrain then
		return
	end
	if not base then
		base = terrain.WaterColor
	end
	local want = target()
	mix += (want - mix) * (1 - math.exp(-dt * SPEED))
	if mix < 0.002 and want == 0 then
		mix = 0
	end
	terrain.WaterColor = base:Lerp(TOXIC, mix)
end

-- один общий цикл на клиента
game:GetService("RunService").Heartbeat:Connect(function(dt)
	Tint.step(math.min(dt, 0.1))
end)

return Tint
