-- Общие правила выбора грядки. Сервер заново проверяет расстояние и предмет в руках.
local Target = {}

function Target.isPlanter(inst)
	return inst:IsA("Model") and not inst:GetAttribute("PlacementGhost")
		and (inst.Name == "Raft_planter" or inst:GetAttribute("IsPlanter") == true)
end

-- Только первый предмет под лучом: через стену и по соседству не сажаем.
function Target.fromHit(hit, world)
	while hit and hit ~= world do
		if hit:GetAttribute("PlacementGhost") then return nil end
		if Target.isPlanter(hit) then return hit end
		hit = hit.Parent
	end
	return nil
end

function Target.findBase(planter)
	local base = planter:FindFirstChild("Base", true)
	if base and base:IsA("BasePart") then return base end
	return planter:FindFirstChildWhichIsA("MeshPart")
		or planter:FindFirstChildWhichIsA("BasePart")
end

-- Пивот может остаться на месте установки, а деталь едет вместе с плотом.
function Target.inReach(planter, root)
	local base = Target.findBase(planter)
	return root ~= nil and base ~= nil and (root.Position - base.Position).Magnitude <= 14
end

function Target.intent(planter)
	if planter:GetAttribute("Crop") and planter:GetAttribute("Ripe") then return "harvest" end
	if not planter:GetAttribute("Watered") then return "water" end
	if not planter:GetAttribute("Crop") then return "plant" end
	return nil
end

function Target.cropForSeed(defs, key)
	if not key then return nil end
	for name, def in pairs(defs) do
		if def.seed == key then return name end
	end
	return nil
end

return Target
