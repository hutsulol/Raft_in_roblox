-- Общие правила больших и малых гарнизонов. Игроки и автор последнего
-- попадания не участвуют в проверке клетки.
local Garrison = {}
local bound = setmetatable({}, { __mode = "k" })

-- Подключаем до помещения в Enemies: обработчик полоски здоровья при
-- ранении сам включает Detected. Подозрение или шум ещё не означают тревогу.
function Garrison.arm(npc)
	if bound[npc] then return end
	local hum = npc:FindFirstChildWhichIsA("Humanoid", true)
	if not hum then return end
	bound[npc] = true
	local hp = hum.Health
	local aware = npc:GetAttribute("Detected") == true
	npc:GetAttributeChangedSignal("Detected"):Connect(function()
		-- У уже размещённого рига полоска может обработать попадание первой.
		if hum.Health >= hp then aware = npc:GetAttribute("Detected") == true end
	end)
	hum.HealthChanged:Connect(function(value)
		local silent = value > 0 and value < hp and not aware
		hp = value
		if silent then hum.Health = 0 end
	end)
end

-- WaterImmune сохраняем для мелководья. Добиваем, только если несколько
-- секунд подряд плыл, провалился под остров или потерял корень.
function Garrison.empty(enemies, since, now)
	local alive = false
	if not enemies then return true end
	for _, npc in enemies:GetChildren() do
		if not npc:IsA("Model") or npc:GetAttribute("Prisoner") then continue end
		local hum = npc:FindFirstChildWhichIsA("Humanoid", true)
		if not hum or hum.Health <= 0 then continue end
		local state = hum:GetState()
		if state == Enum.HumanoidStateType.Dead then continue end
		local root = hum.RootPart or npc:FindFirstChild("HumanoidRootPart", true)
			or npc:FindFirstChild("Torso", true)
		local lost = not root or state == Enum.HumanoidStateType.Swimming
			or state == Enum.HumanoidStateType.Freefall
			or hum.FloorMaterial == Enum.Material.Water
		if lost then
			since[npc] = since[npc] or now
			if now - since[npc] >= 5 then
				if _G.NightSummary then _G.NightSummary:ignore(npc) end
				hum.Health = 0
				continue
			end
		else
			since[npc] = nil
		end
		alive = true
	end
	return not alive
end

-- Решётки могут лежать внутри модели Cage и называться просто Part.
function Garrison.open(island)
	local opened = 0
	for _, part in island:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		local parent = part
		while parent and parent ~= island do
			if parent.Name:lower():find("cage", 1, true) then
				part.CanCollide = false
				part.Transparency = math.max(part.Transparency, .55)
				opened += 1
				break
			end
			parent = parent.Parent
		end
	end
	if opened == 0 then warn("[Острова] Не найдены решётки Cage на " .. island.Name) end
	return opened
end

function Garrison.watch(island, folderName, cage)
	task.spawn(function()
		local since = setmetatable({}, { __mode = "k" })
		while island.Parent do
			task.wait(1)
			if not island.Parent then return end
			if not Garrison.empty(island:FindFirstChild(folderName), since, os.clock()) then continue end
			if not cage or island:GetAttribute("PrisonersFreed") then return end
			if typeof(_G.FreePrisoners) == "function" then
				local ok, err = pcall(_G.FreePrisoners, island)
				if not ok then warn("[Острова] клетка: " .. tostring(err)) end
				if island:GetAttribute("PrisonersFreed") then return end
			end
		end
	end)
end

return Garrison
