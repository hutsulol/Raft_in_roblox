--------------------------------------------------------------------
-- ClassStandBuild (лобби): подставка под персонажа класса.
-- Чистая сборка деталей, без игры: ею же рисуется предпросмотр.
-- Места стоят по бокам дорожки от причала, лицом к тем, кто сходит с него.
--------------------------------------------------------------------
local M = {}
local rgb = Color3.fromRGB
local GROUND = -153.9

-- место, поворот; первые два ближе к дорожке
M.SPOTS = {
	{ 45, 52, -14 }, { 73, 52, 14 }, { 36, 56, -22 }, { 82, 56, 22 }, { 28, 62, -30 }, { 90, 62, 30 },
}
M.LOOK = {
	diver = { color = rgb(40, 150, 230), models = { "StarterCharacter" } },
	survivor = { color = rgb(232, 120, 40), models = { "survivor", "survivor_NPC" } },
}
M.SCALE = 1.25

local function part(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end
local UP = CFrame.Angles(0, 0, math.rad(90))   -- цилиндр лежит вдоль X, ставим его

function M.build(id, index)
	local spot = M.SPOTS[index]
	if not spot then return nil end
	local color = (M.LOOK[id] or {}).color or rgb(150, 90, 220)
	local model = Instance.new("Model")
	model.Name = "ClassStand_" .. id
	local base = CFrame.new(spot[1], GROUND, spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0)
	local cyl = Enum.PartType.Cylinder
	part(model, "Foot", Vector3.new(4.2, 7.4, 7.4), base * CFrame.new(0, -1.3, 0) * UP, rgb(122, 74, 42), Enum.Material.Wood, cyl)
	part(model, "Ring", Vector3.new(0.35, 7.8, 7.8), base * CFrame.new(0, 0.95, 0) * UP, rgb(255, 190, 40), nil, cyl)
	part(model, "Top", Vector3.new(0.5, 6.6, 6.6), base * CFrame.new(0, 1.3, 0) * UP, color, nil, cyl)
	local glow = part(model, "Glow", Vector3.new(0.12, 5.6, 5.6), base * CFrame.new(0, 1.58, 0) * UP, color:Lerp(Color3.new(1, 1, 1), 0.45), Enum.Material.Neon, cyl)
	glow.CastShadow = false
	-- задник с лучами: персонаж читается издалека на фоне травы
	part(model, "Back", Vector3.new(0.4, 9.6, 9.6), base * CFrame.new(0, 5.6, 3) * CFrame.Angles(0, math.rad(90), 0), color:Lerp(Color3.new(0, 0, 0), 0.25), nil, cyl)
	part(model, "BackRim", Vector3.new(0.3, 10.4, 10.4), base * CFrame.new(0, 5.6, 3.12) * CFrame.Angles(0, math.rad(90), 0), rgb(255, 190, 40), nil, cyl)
	for i = 0, 7 do
		local ray = part(model, "Ray", Vector3.new(0.62, 3.6, 0.1), base * CFrame.new(0, 5.6, 2.76) * CFrame.Angles(0, 0, math.rad(i * 45)) * CFrame.new(0, 2.6, 0), color:Lerp(Color3.new(1, 1, 1), 0.35))
		ray.CanCollide, ray.CastShadow = false, false
	end
	model.PrimaryPart = glow
	return model, base * CFrame.new(0, 1.64, 0)
end

return M
