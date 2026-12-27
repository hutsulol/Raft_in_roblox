-- Local artwork, shared by inventory slots, recipe costs and reward cards.
-- Legacy asset IDs remain valid for older clients or when the image budget is exhausted.
local data = require(script.Parent:WaitForChild("IronPixels"))
local FALLBACK = {
	["rbxassetid://92407877736322"] = "Sand",
	["rbxassetid://139059474647090"] = "Wet_Brick",
	["rbxassetid://97609326528615"] = "Dry_Brick",
	["rbxassetid://129473903672183"] = "Clay",
	["rbxassetid://78456892304314"] = "Iron_Ore",
	["rbxassetid://72890243946368"] = "Iron_Ingot",
	["rbxassetid://99725173670942"] = "Iron_Ingot",
}
local cache = {}
local function decode(key)
	local codec = game:GetService("EncodingService")
	local packed = codec:Base64Decode(buffer.fromstring(data[key]))
	local pixels = codec:DecompressBuffer(packed, Enum.CompressionAlgorithm.Zstd)
	local size = Vector2.new(128,128)
	local image = assert(game:GetService("AssetService"):CreateEditableImage({Size = size}), "image budget")
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	return Content.fromObject(image)
end

local function content(id)
	local key = FALLBACK[id]
	if key then
		if cache[key] == nil then
			local ok, result = pcall(decode, key)
			cache[key] = ok and result or false
			if not ok then warn("[IronArt]", key, result) end
		end
		if cache[key] then return cache[key] end
	end
	return if id and id ~= "" then Content.fromUri(id) else Content.none
end

-- Server-made diver crate billboards also need the client-only image.
if game:GetService("RunService"):IsClient() then
	local collection = game:GetService("CollectionService")
	local function paintPrize(icon)
		if icon:IsA("ImageLabel") then icon.ImageContent = content("rbxassetid://72890243946368") end
	end
	collection:GetInstanceAddedSignal("IronIngotPrize"):Connect(paintPrize)
	for _, icon in collection:GetTagged("IronIngotPrize") do paintPrize(icon) end
end
return content
