-- Выпуклые оболочки из плейса. В отличие от Size они сохраняют дверные проёмы.
local serde = require("@lune/serde")
local V = require("@lune/roblox").Vector3

local function mesh(part, data)
	local raw = serde.decompress("zstd", data:sub(13))
	local count, vertices, _, _, _, skip, bits, bytes = string.unpack("<I4I4I4I4I4I4I4I4", raw)
	local start = 61 + skip
	local word, left, offset = 0, 0, 0
	local function read()
		if left == 0 then
			word = string.unpack("<I4", raw, start + offset // 8)
			left = math.min(32, bits - offset)
			offset += left
		end
		left -= 1
		return bit32.extract(word, left)
	end
	local groups, size, branches = {}, 3, 1
	local scale = part.Size / part.InitialSize
	local cursor = start + bytes
	-- Код обхода треугольников. 0 добавляет вершину, 100 ветвится, 111 закрывает ветку.
	while left > 0 or offset < bits do
		if read() == 0 then
			size += 1
		else
			local code = read() * 2 + read()
			if code == 0 then branches += 1 elseif code == 3 then branches -= 1 end
		end
		if branches == 0 then
			local points = {}
			for i = 1, size do
				local x, y, z, nextPos = string.unpack("<fff", raw, cursor)
				cursor = nextPos
				points[i] = part.CFrame * (V.new(x, y, z) * scale)
			end
			table.insert(groups, points)
			size, branches = 3, 1
		end
	end
	assert(#groups == count and cursor == start + bytes + vertices * 12, part.Name)
	-- У точной декомпозиции часть тел хранится отдельным индексированным списком.
	if skip > 0 then
		local n = string.unpack("<I4", raw, 61)
		local offsets = 65 + n*4 + string.unpack("<I4", raw, 61+n*4)*4
		assert(string.unpack("<I4", raw, offsets) == n)
		local first = offsets + 4 + n*4
		for i = 1, n-1 do
			local a, b = string.unpack("<I4I4", raw, offsets + i*4)
			local points = {}
			for j = a, b-1, 3 do
				local x, y, z = string.unpack("<fff", raw, first + j*4)
				table.insert(points, part.CFrame * (V.new(x, y, z) * scale))
			end
			table.insert(groups, points)
		end
	end
	return groups
end

return function(part)
	if part:IsA("MeshPart") then
		local data = part.PhysicalConfigData
		if data:sub(1, 8) == "CSGPHS\8\0" and #data > 12 then
			local groups = mesh(part, data)
			if #groups > 0 then return groups end
		end
	end
	local points = {}
	for _, x in {-1, 1} do
		for _, y in {-1, 1} do
			for _, z in {-1, 1} do
				if part:IsA("WedgePart") and y == 1 and z == -1 then continue end
				table.insert(points, part.CFrame * (V.new(x, y, z) * part.Size / 2))
			end
		end
	end
	return {points}
end
