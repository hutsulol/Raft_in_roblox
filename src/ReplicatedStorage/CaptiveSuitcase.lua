--------------------------------------------------------------------
-- CaptiveSuitcase: чемодан освобождённого. Закрытый стоит у него на острове,
-- в сцене на плоту раскрывается: внутри снасти рыбацкого места.
-- Собран из простых деталей в натуральный размер (2.4 × 1.6 × 0.9).
--   local s = M.build()            модель, лежит крышкой вверх, низ на Y = 0
--   M.pose(s, cf, open, out)       open 0…1 — крышка, out 0…1 — снасти наружу
--------------------------------------------------------------------
local M = {}
local rgb, V = Color3.fromRGB, Vector3.new
local TAN, HIDE, STRAP, BRASS, LINING, STITCH = rgb(176, 108, 58), rgb(150, 86, 44), rgb(84, 46, 28), rgb(232, 186, 84), rgb(196, 62, 54), rgb(226, 184, 124)

-- имя, размер, место, цвет, группа (body / lid / out), форма
local PARTS = {}
local function add(...) table.insert(PARTS, { ... }) end
-- коробка со скруглёнными рёбрами: четыре валика по углам и стенки между ними
local function shell(group, y, h, hide)
	add("Front", V(2.1, h, .16), V(0, y, -.72), hide, group)
	add("Back", V(2.1, h, .16), V(0, y, .72), hide, group)
	add("SideL", V(.16, h, 1.24), V(-1.12, y, 0), hide, group)
	add("SideR", V(.16, h, 1.24), V(1.12, y, 0), hide, group)
	for _, x in ipairs({ -1.05, 1.05 }) do
		for _, z in ipairs({ -.65, .65 }) do
			add("Edge", V(h, .3, .3), V(x, y, z), hide, group, "Upright")
			-- латунный уголок
			add("Corner", V(.17, .34, .34), V(x, group == "body" and .1 or .97, z), BRASS, group, "Upright")
		end
	end
end
shell("body", .3, .58, TAN)
add("Bottom", V(2.14, .1, 1.34), V(0, .07, 0), HIDE, "body")
add("Lining", V(2.08, .04, 1.28), V(0, .14, 0), LINING, "body")
add("Rim", V(2.3, .06, .07), V(0, .57, -.79), BRASS, "body")
shell("lid", .81, .38, HIDE)
add("Top", V(2.14, .1, 1.34), V(0, 1.02, 0), HIDE, "lid")
add("LidLining", V(2.08, .04, 1.28), V(0, .95, 0), LINING, "lid")
add("LidRim", V(2.3, .06, .07), V(0, .65, -.79), BRASS, "lid")
-- ремни с пряжками и строчкой
for _, x in ipairs({ -.62, .62 }) do
	add("Belt", V(.24, .56, .08), V(x, .3, -.83), STRAP, "body")
	add("BeltBack", V(.24, .56, .08), V(x, .3, .83), STRAP, "body")
	add("BeltTop", V(.24, .07, 1.68), V(x, 1.09, 0), STRAP, "lid")
	add("BeltLid", V(.24, .4, .08), V(x, .87, -.83), STRAP, "lid")
	add("Buckle", V(.36, .3, .07), V(x, .5, -.89), BRASS, "lid")
	add("BuckleHole", V(.2, .15, .08), V(x, .5, -.9), STRAP, "lid")
end
for _, z in ipairs({ -.5, .5 }) do add("Stitch", V(.86, .02, .05), V(0, 1.08, z), STITCH, "lid") end
-- ручка дугой на латунных кольцах
for _, x in ipairs({ -.3, .3 }) do
	add("Ring", V(.08, .2, .2), V(x, .36, -.86), BRASS, "body", "Cylinder")
	add("Grip", V(.13, .13, .26), V(x, .36, -.96), STRAP, "body")
end
add("Handle", V(.62, .17, .17), V(0, .36, -1.06), STRAP, "body", "Cylinder")
-- снасти: удочка из двух колен с пробковой ручкой, катушка, поплавок с белым
-- низом, моток верёвки и рыба на верхушке
add("Rod", V(1.2, .07, .07), V(.4, .26, .4), rgb(120, 70, 40), "out", "Cylinder")
add("RodCork", V(.62, .15, .15), V(-.5, .26, .4), rgb(222, 180, 122), "out", "Cylinder")
add("RodCap", V(.08, .18, .18), V(-.84, .26, .4), BRASS, "out", "Cylinder")
add("Reel", V(.2, .36, .36), V(-.16, .3, .2), rgb(70, 78, 92), "out", "Cylinder")
add("ReelFace", V(.24, .22, .22), V(-.16, .3, .2), BRASS, "out", "Cylinder")
add("Rope", V(.2, .52, .52), V(.62, .3, -.24), rgb(226, 196, 140), "out", "Upright")
add("RopeHole", V(.21, .22, .22), V(.62, .3, -.24), rgb(140, 100, 62), "out", "Upright")
add("Float", V(.3, .3, .3), V(-.02, .36, -.34), rgb(226, 52, 40), "out", "Ball")
add("FloatLow", V(.27, .27, .27), V(-.02, .29, -.34), rgb(245, 245, 240), "out", "Ball")
add("FloatPin", V(.18, .06, .06), V(-.02, .54, -.34), rgb(245, 245, 240), "out", "Upright")
for i, d in ipairs(PARTS) do d[1] = d[1] .. i end   -- имена разные: деталь ищем по имени
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)   -- цилиндр стоймя
local HINGE = V(0, .61, .8)

function M.build()
	local m = Instance.new("Model")
	m.Name = "CaptiveSuitcase"
	for _, d in ipairs(PARTS) do
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = d[1], d[2], d[4]
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		if d[6] then p.Shape = Enum.PartType[d[6] == "Upright" and "Cylinder" or d[6]] end
		if d[4] == BRASS then p.Material = Enum.Material.Metal end
		p.CFrame = CFrame.new(d[3]) * (d[6] == "Upright" and UPRIGHT or CFrame.new())
		p.Parent = m
	end
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	return m
end

function M.pose(m, at, open, out)
	local lid = CFrame.new(HINGE) * CFrame.Angles(math.rad(105) * (open or 0), 0, 0) * CFrame.new(-HINGE)
	for _, d in ipairs(PARTS) do
		local p = m:FindFirstChild(d[1])
		if p then
			local place = CFrame.new(d[3])
			if d[5] == "lid" then
				place = lid * place
			elseif d[5] == "out" then
				local k = math.sin(math.clamp(out or 0, 0, 1) * math.pi / 2)
				place = CFrame.new(0, .95 * k, -.1 * k) * CFrame.Angles(math.rad(24) * k, 0, 0) * place
			end
			p.CFrame = at * place * (d[6] == "Upright" and UPRIGHT or CFrame.new())
		end
	end
end

-- На остров: стоит сбоку и позади пленного, на земле. ground(pos) → высота или nil.
function M.placeNear(island, captive, ground)
	if island:FindFirstChild("CaptiveSuitcase") then return nil end
	local root = captive:FindFirstChild("HumanoidRootPart")
	if not root then return nil end
	local look = root.CFrame.LookVector
	local flat = CFrame.lookAlong(root.Position, Vector3.new(look.X, 0, look.Z).Unit)
	for _, o in ipairs({ V(3, 0, 2.2), V(-3, 0, 2.2), V(0, 0, 3.4) }) do
		local p = flat:PointToWorldSpace(o)
		local y = ground(p)
		if y and math.abs(y - (root.Position.Y - 2)) < 3 then
			local m = M.build()
			M.pose(m, CFrame.new(p.X, y, p.Z) * flat.Rotation * CFrame.Angles(0, .5, 0), 0, 0)
			m.Parent = island
			return m
		end
	end
	return nil
end

return M
