--------------------------------------------------------------------
-- CaptiveSuitcase: чемодан освобождённого. Закрытый стоит у него на острове,
-- в сцене на плоту раскрывается: внутри снасти рыбацкого места.
-- Собран из простых деталей в натуральный размер (2.4 × 1.6 × 0.9).
--   local s = M.build()            модель, лежит крышкой вверх, низ на Y = 0
--   M.pose(s, cf, open, out)       open 0…1 — крышка, out 0…1 — снасти наружу
--------------------------------------------------------------------
local M = {}
local rgb, V = Color3.fromRGB, Vector3.new
local LEATHER, DARK, BRASS, LINING = rgb(142, 84, 46), rgb(92, 52, 30), rgb(226, 178, 74), rgb(206, 178, 132)

-- имя, размер, место, цвет, группа (body / lid / out), форма
local PARTS = {
	{ "Bottom", V(2.4, .12, 1.6), V(0, .06, 0), LEATHER, "body" },
	{ "Front", V(2.4, .5, .12), V(0, .31, -.74), LEATHER, "body" },
	{ "Back", V(2.4, .5, .12), V(0, .31, .74), LEATHER, "body" },
	{ "SideL", V(.12, .5, 1.36), V(-1.14, .31, 0), LEATHER, "body" },
	{ "SideR", V(.12, .5, 1.36), V(1.14, .31, 0), LEATHER, "body" },
	{ "Lining", V(2.16, .04, 1.36), V(0, .14, 0), LINING, "body" },
	{ "BeltL", V(.2, .54, 1.66), V(-.65, .29, 0), DARK, "body" },
	{ "BeltR", V(.2, .54, 1.66), V(.65, .29, 0), DARK, "body" },
	{ "Lid", V(2.44, .3, 1.64), V(0, .71, 0), LEATHER, "lid" },
	{ "LidLining", V(2.16, .04, 1.36), V(0, .55, 0), LINING, "lid" },
	{ "LidBeltL", V(.2, .34, 1.68), V(-.65, .71, 0), DARK, "lid" },
	{ "LidBeltR", V(.2, .34, 1.68), V(.65, .71, 0), DARK, "lid" },
	{ "LockL", V(.26, .26, .08), V(-.65, .58, -.86), BRASS, "lid" },
	{ "LockR", V(.26, .26, .08), V(.65, .58, -.86), BRASS, "lid" },
	{ "HandleA", V(.1, .1, .24), V(-.26, .36, -.9), DARK, "body" },
	{ "HandleB", V(.1, .1, .24), V(.26, .36, -.9), DARK, "body" },
	{ "HandleC", V(.62, .12, .12), V(0, .36, -1.03), DARK, "body" },
	-- снасти: удочка, катушка, моток сети, поплавок, баночка
	{ "Rod", V(2, .09, .09), V(0, .24, .42), rgb(196, 140, 78), "out" },
	{ "RodGrip", V(.5, .15, .15), V(-.78, .24, .42), rgb(60, 60, 66), "out" },
	{ "Reel", V(.16, .34, .34), V(-.4, .3, .28), rgb(196, 204, 214), "out", "Cylinder" },
	{ "Net", V(.62, .34, .62), V(.6, .32, -.2), rgb(70, 150, 120), "out", "Ball" },
	{ "Float", V(.3, .3, .3), V(.05, .3, -.36), rgb(226, 62, 48), "out", "Ball" },
	{ "Jar", V(.34, .3, .3), V(-.55, .3, -.3), rgb(110, 190, 230), "out" },
}
local HINGE = V(0, .56, .8)

function M.build()
	local m = Instance.new("Model")
	m.Name = "CaptiveSuitcase"
	for _, d in ipairs(PARTS) do
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = d[1], d[2], d[4]
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		if d[6] then p.Shape = Enum.PartType[d[6]] end
		p.CFrame = CFrame.new(d[3])
		p.Parent = m
	end
	m.PrimaryPart = m:FindFirstChild("Bottom")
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
				place = CFrame.new(d[3] * V(1 + .25 * k, 1, 1 + .25 * k) + V(0, 1.05 * k, -.15 * k)) * CFrame.Angles(.18 * k, 0, .1 * k)
			end
			p.CFrame = at * place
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
