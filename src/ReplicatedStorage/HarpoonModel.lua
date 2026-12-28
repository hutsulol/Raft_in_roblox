-- Один облик для рук, полёта, дропа и иконок. Начало координат — кулак.
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Flight = require(RS:WaitForChild("HarpoonFlight"))
local V, C = Vector3.new, CFrame.new
local M = { NAME = "Harpoon", BUTT = V(0, 0, Flight.BUTT_LENGTH), TIP = V(0, 0, -Flight.TIP_LENGTH) }
-- Центр габаритов Body из Ostroga.glb, не середина между жалом и комлем.
local center = V(0, -.11127445, -.4525)
local size = V(.418681, .932252, 6.335)

local function prepare(p)
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, false, true
	return p
end
local function attach(handle, p, cf)
	p.CFrame = handle.CFrame * cf
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0, w.Parent = handle, p, cf, p
	p.Parent = handle
end

-- Последний запасной вариант: изогнутая ветка с сучками и тремя разными зубцами.
local function branch()
	local root = prepare(Instance.new("Part"))
	root.Size, root.CFrame, root.Color, root.Material = V(.27, .27, .76), C(), Color3.fromHex("B49466"), Enum.Material.Fabric
	local function rod(a, b, d, color, material)
		local p = prepare(Instance.new("Part"))
		p.Name, p.Color, p.Material = "Branch", Color3.fromHex(color), material or Enum.Material.Wood
		p.Shape = Enum.PartType.Cylinder
		p.Size = V((a - b).Magnitude + .015, d, d)
		attach(root, p, CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0))
	end
	local knots = { M.BUTT, V(.05, -.08, 2.2), V(0, -.03, 1.65), V(-.04, .05, .94),
		V(0, 0, .28), V(0, 0, -.3), V(.03, -.09, -1), V(0, .03, -1.65), V(0, 0, -2.37) }
	for i = 2, #knots do rod(knots[i-1], knots[i], .196, i % 2 == 0 and "845731" or "91643E") end
	rod(knots[4], V(-.08, .31, 1.13), .108, "785031")
	rod(knots[3]:Lerp(knots[2], .6), V(.04, -.27, 1.98), .09, "735032")
	rod(knots[7], V(.1, -.22, -.9), .09, "805632")
	for i = 0, 5 do
		local z = -1.68 - i * .125
		rod(V(0, 0, z), V(0, 0, z - .12), i % 2 == 0 and .39 or .37, i % 2 == 0 and "CBB083" or "AB8D62", Enum.Material.Fabric)
		local g = .33 - i * .13
		rod(V(0, 0, g), V(0, 0, g - .07), .296, "D5B987", Enum.Material.Fabric)
	end
	rod(V(0, -.1, -1.86), V(.04, -.55, -1.68), .055, "B6966B", Enum.Material.Fabric)
	for i = -1, 1 do
		local tip = i == 0 and M.TIP or V(0, i * .32, -3.4)
		local fork = V(0, i * .26, -2.92)
		local col = i == 1 and "CF493D" or i == 0 and "785335" or "EFE6CA"
		rod(V(0, i * .08, -2.22), fork, .097, col, Enum.Material.SmoothPlastic)
		rod(fork, tip, .064, col, Enum.Material.SmoothPlastic)
		if i ~= 0 then rod(fork, fork + V(0, i * .102, .16), .067, col, Enum.Material.SmoothPlastic) end
	end
	return root
end

local function build()
	local assets = game:GetService("AssetService")
	local pack = require(RS:WaitForChild("HarpoonMesh"))
	local codec = game:GetService("EncodingService")
	local data = codec:DecompressBuffer(codec:Base64Decode(buffer.fromstring(pack.data)), Enum.CompressionAlgorithm.Zstd)
	local nv, nf = buffer.readu16(data, 0), buffer.readu16(data, 2)
	local mesh = assert(assets:CreateEditableMesh(), "нет памяти под меш")
	local verts, normals, colors = {}, {}, {}
	for i = 0, nv - 1 do
		local j, k = 4 + 6 * i, 4 + 6 * nv + 3 * i
		local v = V(buffer.readi16(data, j), buffer.readi16(data, j + 2), buffer.readi16(data, j + 4))
		verts[i] = mesh:AddVertex(v / pack.scale - center)
		normals[i] = mesh:AddNormal(V(buffer.readi8(data, k), buffer.readi8(data, k + 1), buffer.readi8(data, k + 2)).Unit)
	end
	for i, hex in pack.palette do colors[i] = mesh:AddColor(Color3.fromHex(hex), 1) end
	local uv = mesh:AddUV(Vector2.zero)
	local start = 4 + 9 * nv
	for i = 0, nf - 1 do
		local j = start + 6 * i
		local a, b, c = buffer.readu16(data, j), buffer.readu16(data, j + 2), buffer.readu16(data, j + 4)
		local color = colors[buffer.readu8(data, start + 6 * nf + i) + 1]
		local face = mesh:AddTriangle(verts[a], verts[b], verts[c])
		mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		mesh:SetFaceColors(face, { color, color, color })
		mesh:SetFaceUVs(face, { uv, uv, uv })
	end
	mesh:RemoveUnused()
	local ok, fixed = pcall(function()
		return assets:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	end)
	if ok and fixed then mesh:Destroy() mesh = fixed end
	local p = assets:CreateMeshPartAsync(Content.fromObject(mesh))
	p.Color, p.Material = Color3.new(1, 1, 1), Enum.Material.SmoothPlastic
	return p
end

-- Создание меша уступает поток. Остальные копии ждут тот же результат.
local master, building, failed
local function editable()
	if building then building.Event:Wait() end
	if not master and not failed then
		building = Instance.new("BindableEvent")
		local ok, result = pcall(build)
		if ok then master = result else
			failed = true
			warn("[Острога] EditableMesh недоступен, использую ветку: " .. tostring(result))
		end
		building:Fire()
		building:Destroy()
		building = nil
	end
	return master
end

function M.look()
	local folder = RS:FindFirstChild("WeaponModels")
	local source = folder and folder:FindFirstChild(M.NAME)
	if not (source and source:IsA("MeshPart") and source.Archivable) then
		-- EditableMesh не реплицируется. Каждый клиент собирает его сам.
		source = Run:IsClient() and editable() or nil
	end
	local p = source and prepare(source:Clone()) or branch()
	if source then p.Size, p.Transparency = size, 0 end
	p.Name = "HarpoonLook"
	p.CFrame = source and C(center) or C()
	return p, p.CFrame
end

function M.handle(parent)
	local handle = prepare(Instance.new("Part"))
	handle.Name, handle.Size, handle.Transparency, handle.CFrame = "Handle", V(.2, .2, .2), 1, C()
	handle.Parent = parent
	local body, offset = M.look()
	attach(handle, body, offset)
	return handle
end

-- Клиент заменяет только резервную ветку, оставленную сервером.
function M.dress(handle)
	local old = handle:FindFirstChild("HarpoonLook")
	if old and old:IsA("MeshPart") then return end
	local body, offset = M.look()
	if not handle.Parent or (old and not body:IsA("MeshPart")) then body:Destroy() return end
	if old then old:Destroy() end
	attach(handle, body, offset)
end
return M
