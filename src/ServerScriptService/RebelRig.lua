-- Common R6 equipment setup for island rebels and the deck watch.
local PLATE_HINTS = { "plate", "armour", "armor", "vest", "chest" }

local function fixPlate(model)
	local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
	if not torso then return end

	local front = torso:FindFirstChild("BodyFrontAttachment")
	if not front then
		front = Instance.new("Attachment")
		front.Name = "BodyFrontAttachment"
		front.Position = Vector3.new(0, 0.2, -0.55)   -- стандартная точка R6
		front.Parent = torso
	end

	for _, acc in ipairs(model:GetChildren()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			local key = (acc.Name .. " " .. (handle and handle.Name or "")):lower()
			local isPlate = false
			for _, hint in ipairs(PLATE_HINTS) do
				if key:find(hint, 1, true) then isPlate = true break end
			end
			local att = handle and handle:FindFirstChildWhichIsA("Attachment")
			if isPlate and att and att.Name ~= "BodyFrontAttachment" then
				acc.Parent = nil
				att.Name = "BodyFrontAttachment"
				pcall(function() acc.AccessoryType = Enum.AccessoryType.Front end)
				acc.Parent = model
			end
		end
	end
end

return fixPlate
