local StoryIslandSave = {}

-- Номер куста зависит от места в модели, а не от порядка GetDescendants.
local function prepareField(island, opts)
	local crops = {}
	for _, d in ipairs(island:GetDescendants()) do
		if d:IsA("BasePart") and d.Name:sub(1, 13) == "Virus_crop_sm" then
			table.insert(crops, d)
		end
	end
	table.sort(crops, function(a, b)
		local x, y = a.Position, b.Position
		if x.X ~= y.X then return x.X < y.X end
		if x.Z ~= y.Z then return x.Z < y.Z end
		if x.Y ~= y.Y then return x.Y < y.Y end
		return a.Name < b.Name
	end)
	local burnt, count = {}, 0
	for token in string.gmatch(opts.burntCrops or "", "%d+") do
		local i = tonumber(token)
		if crops[i] and not burnt[i] then burnt[i], count = true, count + 1 end
	end
	-- В старом сейве известен только счётчик.
	local ids, removed = {}, {}
	for i, crop in ipairs(crops) do
		if not burnt[i] and count < (opts.burns or 0) then burnt[i], count = true, count + 1 end
		if burnt[i] then
			table.insert(ids, tostring(i))
			table.insert(removed, crop)
		else
			crop:SetAttribute("OutpostCropId", i)
		end
	end
	island:SetAttribute("OutpostCropTotal", #crops)
	island:SetAttribute("BurntCrops", table.concat(ids, ","))
	return removed
end

function StoryIslandSave.apply(island, opts)
	if island.Name == "OutpostIsle_SCENE" then
		return prepareField(island, opts)
	elseif island.Name == "StartIsle_SCENE" and opts.stationDisabled then
		for _, d in ipairs(island:GetDescendants()) do
			if d:GetAttribute("PoisonMechanicsVersion") == 1 then
				d:SetAttribute("PoisonStationDisabled", true)
				d:SetAttribute("PoisonFlowEnabled", false)
			end
		end
	end
end

return StoryIslandSave
