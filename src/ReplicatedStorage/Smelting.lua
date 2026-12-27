-- One bowl, one batch. Keep the existing per-material attributes so older
-- raft saves can be resumed, even when both layers were occupied.
local Smelt = {
	logSeconds = 50, capacity = 4, reach = 10,
	order = {"Iron_Ore", "Seaweed"},
	recipes = {
		Iron_Ore = {name = "Руда", put = "Положить руду", take = "Забрать слиток",
			output = "Iron_Ingot", seconds = 80, prefix = "Iron", layer = "raft_smelter_iron"},
		Seaweed = {name = "Водоросли", put = "Положить водоросли", take = "Забрать клей",
			output = "Glue", seconds = 45, prefix = "Seaweed", layer = "raft_smelter_seaweed"},
	},
}

function Smelt.restore(model)
	local old = not model:GetAttribute("SmeltVersion")
	local s = {fuel = math.clamp(model:GetAttribute("FireLeft") or 0, 0, Smelt.capacity * Smelt.logSeconds),
		revision = model:GetAttribute("SmeltRevision") or 0}
	for _, key in Smelt.order do
		local mat = Smelt.recipes[key]
		local phase = model:GetAttribute(mat.prefix .. "State")
		if phase == "done" then
			s[key] = mat.seconds
		elseif phase == "raw" then
			local p = model:GetAttribute(mat.prefix .. "Prog") or 0
			s[key] = math.clamp(if old then p / 180 * mat.seconds else p, 0, mat.seconds)
		end
	end
	return s
end

function Smelt.save(model, s)
	model:SetAttribute("FireLeft", s.fuel)
	for _, key in Smelt.order do
		local mat = Smelt.recipes[key]
		local p = s[key]
		local phase = if not p then "none" elseif p >= mat.seconds then "done" else "raw"
		model:SetAttribute(mat.prefix .. "Prog", p or 0)
		model:SetAttribute(mat.prefix .. "State", phase)
	end
	model:SetAttribute("SmeltVersion", 2)
	model:SetAttribute("SmeltRevision", s.revision)
end

function Smelt.current(s)
	-- A completed old batch takes priority over an unfinished one.
	local pending
	for _, key in Smelt.order do
		local p = s[key]
		if p then
			if p >= Smelt.recipes[key].seconds then return key, true end
			pending = pending or key
		end
	end
	return pending, false
end

function Smelt.advance(s, dt)
	local key, done = Smelt.current(s)
	if done or not key or s.fuel <= 0 or dt <= 0 then return false end
	local duration = Smelt.recipes[key].seconds
	local left = duration - s[key]
	local used = math.min(dt, left, s.fuel)
	s.fuel -= used
	s[key] = if used >= left then duration else s[key] + used
	if s[key] >= duration then s.revision += 1 end
	return true
end

function Smelt.action(s, held)
	local key, done = Smelt.current(s)
	if done then return "collect", key end
	if not key and Smelt.recipes[held] then return "place", held end
	if s.fuel <= (Smelt.capacity - 1) * Smelt.logSeconds then return "fuel", "Log" end
	return nil
end

-- All three operations run without yielding. A stale input must not turn
-- into a different action when another player beats us to the bowl.
function Smelt.interact(s, held, action, key, revision, inventory, player)
	local want, item = Smelt.action(s, held)
	if not want or want ~= action or item ~= key or revision ~= s.revision then return false end
	if action == "collect" then
		local output = Smelt.recipes[key].output
		if inventory.GetInventoryCapacity(player, output) < 1 then return false, "full" end
		if inventory.AddResourceToInventory(player, output, 1) ~= 1 then return false end
		s[key] = nil
	else
		if inventory.RemoveResourceFromInventory(player, key, 1) ~= 1 then return false, "missing" end
		if action == "place" then s[key] = 0 else s.fuel += Smelt.logSeconds end
	end
	s.revision += 1
	if action == "collect" and key == "Iron_Ore" and inventory.OnQuestResource then
		pcall(inventory.OnQuestResource, player, Smelt.recipes[key].output, 1)
	end
	return true
end

return Smelt