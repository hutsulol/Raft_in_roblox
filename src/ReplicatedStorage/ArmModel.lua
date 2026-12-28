-- Модель в координатах экспорта (студы, -Z вперёд). Сохраняем авторские
-- PivotOffset и вложенные меши. Поворот каждой группы задаётся вокруг её pivot.
local Model = {}
local groups = { Magazine=true, Slide=true, Bolt=true, Hammer=true, Cylinder=true,
	Pump=true, Shell=true, Cover=true, Rocket=true, Belt=true }

function Model.read(model, d)
	local base = model:GetPivot()
	local m = { boxes={}, meshes={} }
	for _, name in { "Palm", "Grip2", "Muzzle", "Eject" } do
		local obj = model:FindFirstChild(name, true)
		if obj then
			local p = obj:IsA("Attachment") and obj.WorldPosition or obj:GetPivot().Position
			m[name] = base:PointToObjectSpace(p)
		end
	end
	if not (m.Palm and m.Muzzle) then return nil end
	if not m.Grip2 and not (d.slide or d.id == "Piton") then return nil end
	m.Grip2 = m.Grip2 or m.Palm
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		local group = part
		while group ~= model and not groups[group.Name] do group = group.Parent end
		local key = group ~= model and group.Name or "Body"
		local cf = base:ToObjectSpace(part.CFrame)
		if group ~= model then
			m[key] = base:PointToObjectSpace(group:GetPivot().Position)
			if (key == "Magazine" and not m.magGrip) or (key == "Cylinder" and not m.cylinderCenter) then
				local center = group:IsA("Model") and group:GetBoundingBox() or group.CFrame
				m[key == "Magazine" and "magGrip" or "cylinderCenter"] = base:PointToObjectSpace(center.Position)
			end
		end
		table.insert(m.meshes, { part=part, key=key, rest=cf })
		if key == "Body" and part.Transparency < 1 then
			table.insert(m.boxes, { cf=cf, half=part.Size / 2 })
		end
	end
	if d.timings.drop and not m.Magazine or d.slide and not m.Slide or d.bolt and not m.Bolt
		or d.id == "PKM" and not m.Cover or d.id == "Piton" and not m.Cylinder
		or d.id == "Rem" and not (m.Pump and m.Shell) or d.id == "RPG" and not m.Rocket
		or d.id ~= "RPG" and d.id ~= "Piton" and not m.Eject then return nil end
	return m
end

return Model
