--[[ Облик остроги. Древко смотрит жалом в -Z, кулак держит начало координат.
     Модель сделана в Blender и лежит в HarpoonMesh; клиент один раз собирает её
     в EditableMesh. На сервере и в иконках работает та же острога из простых деталей. ]]
local RS = game:GetService("ReplicatedStorage")
local M = { NAME = "Harpoon", BUTT = Vector3.new(0, 0, 2.7), TIP = Vector3.new(0, 0, -3.6) }
local V, C = Vector3.new, CFrame.new

local function part(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, cf, Color3.fromHex(color), material or Enum.Material.Wood
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
	p.Parent = parent
	return p
end

-- Детали в начале координат; первая из них — Handle
function M.simple(parent)
	local handle = part(parent, "Handle", V(.2, .2, 4.95), C(), "A9713D")
	local function add(name, size, cf, color, material)
		local p = part(handle, name, size, cf, color, material)
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0, w.Parent = handle, p, cf, p
		return p
	end
	add("Wrap", V(.29, .29, .7), C(0, 0, 0), "D9BE86", Enum.Material.Fabric)
	add("Wrap", V(.36, .36, .62), C(0, 0, -2), "D9BE86", Enum.Material.Fabric)
	for i = 0, 2 do
		local turn = CFrame.Angles(0, 0, math.rad(120 * i))
		local color = i == 0 and "D2412A" or "F1E7CB"
		add("Tine", V(.13, .08, 1.4), turn * C(0, .17, -2.4) * CFrame.Angles(math.rad(4), 0, 0), color, Enum.Material.SmoothPlastic)
		local tip = add("Tip", V(.24, .07, .55), turn * C(0, .225, -3.28), "FFF8E6", Enum.Material.SmoothPlastic)
		local wedge = Instance.new("SpecialMesh")
		wedge.MeshType, wedge.Scale, wedge.Parent = Enum.MeshType.Brick, V(.7, 1, 1), tip
	end
	return handle
end

local master, tried
local function build()
	local assets = game:GetService("AssetService")
	local pack = require(RS:WaitForChild("HarpoonMesh"))
	local data = game:GetService("EncodingService"):Base64Decode(buffer.fromstring(pack.data))
	local at = 0
	local function u16() at += 2 return buffer.readu16(data, at - 2) end
	local function vec()
		at += 6
		return V(buffer.readi16(data, at - 6), buffer.readi16(data, at - 4), buffer.readi16(data, at - 2)) / pack.scale
	end
	local nv, nn, nf = u16(), u16(), u16()
	local mesh = assert(assets:CreateEditableMesh(), "нет памяти под меш")
	local raw, verts, normals, colors = {}, {}, {}, {}
	local lo, hi = V(9, 9, 9), V(-9, -9, -9)
	for i = 1, nv do raw[i] = vec() lo, hi = lo:Min(raw[i]), hi:Max(raw[i]) end
	local center = (lo + hi) / 2
	for i = 1, nv do verts[i] = mesh:AddVertex(raw[i] - center) end
	for i = 1, nn do normals[i] = mesh:AddNormal(vec().Unit) end
	for i, hex in pack.palette do colors[i] = mesh:AddColor(Color3.fromHex(hex), 1) end
	for _ = 1, nf do
		local a, b, c, x, y, z = u16(), u16(), u16(), u16(), u16(), u16()
		local color = colors[buffer.readu8(data, at) + 1]
		at += 1
		local face = mesh:AddTriangle(verts[a + 1], verts[b + 1], verts[c + 1])
		mesh:SetFaceNormals(face, { normals[x + 1], normals[y + 1], normals[z + 1] })
		mesh:SetFaceColors(face, { color, color, color })
	end
	mesh:RemoveUnused()
	local ok, fixed = pcall(function()
		return assets:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	end)
	if ok and fixed then mesh:Destroy() mesh = fixed end
	local p = assets:CreateMeshPartAsync(Content.fromObject(mesh))
	p.Name, p.Color, p.Material = "HarpoonLook", Color3.new(1, 1, 1), Enum.Material.SmoothPlastic
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
	return { part = p, offset = C(center) }
end
-- Только клиент: копия красивой модели и её сдвиг от кулака; nil, если меши недоступны
function M.look()
	if not master and not tried then
		tried = true
		local ok, res = pcall(build)
		if ok then master = res else warn("[Острога] меш не собран, остаётся простая модель: " .. tostring(res)) end
	end
	if not master then return nil end
	return master.part:Clone(), master.offset
end
return M
