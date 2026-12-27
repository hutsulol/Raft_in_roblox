-- The raft save system persists scalar attributes on each direct child.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RaftShake = require(ReplicatedStorage:WaitForChild("RaftShake"))
local PlaceCheck = require(ReplicatedStorage:WaitForChild("PlaceCheck"))
local AssetFind = require(ReplicatedStorage:WaitForChild("AssetFind"))
local Smelt = require(ReplicatedStorage:WaitForChild("Smelting"))
local TEX_FLAME = "rbxassetid://140408648514726"

local function getOrCreate(name)
	local r = ReplicatedStorage:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = ReplicatedStorage
	end
	return r
end
local actionEvent = getOrCreate("SmelterAction")

local function makeFire(firePart)
	local at = firePart:FindFirstChild("SmelterFireRoot")
	if not at then
		at = Instance.new("Attachment")
		at.Name = "SmelterFireRoot"
		at.Position = Vector3.new(0, firePart.Size.Y * 0.35, 0)
		at.Parent = firePart
	end

	local flame = at:FindFirstChild("SmelterFire")
	if not flame then
		flame = Instance.new("ParticleEmitter")
		flame.Name = "SmelterFire"
		flame.Texture = TEX_FLAME
		flame.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		flame.FlipbookFramerate = NumberRange.new(20, 20)
		flame.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		flame.FlipbookStartRandom = true   -- иначе все языки пульсируют хором
		flame.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		flame.Rate = 9
		flame.Lifetime = NumberRange.new(0.35, 0.55)
		flame.Speed = NumberRange.new(0.4, 0.8)
		flame.SpreadAngle = Vector2.new(6, 6)
		flame.Acceleration = Vector3.new(0, 1.6, 0)
		flame.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(0.35, 0.5),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		flame.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.6, 0.05),
			NumberSequenceKeypoint.new(1, 1),
		})
		flame.LightEmission = 1
		flame.LightInfluence = 0
		flame.ZOffset = 0.05
		flame.LockedToPart = true
		flame.Enabled = false
		flame.Parent = at
	end

	local light = at:FindFirstChild("SmelterFireLight")
	if not light then
		light = Instance.new("PointLight")
		light.Name = "SmelterFireLight"
		light.Color = Color3.fromRGB(255, 140, 55)
		light.Brightness = 1.2
		light.Range = 6
		light.Enabled = false
		light.Parent = at
	end
	return flame, light
end

local function makeEmbers(lip)
	local sparks = lip:FindFirstChild("Embers") or Instance.new("ParticleEmitter")
	sparks.Name = "Embers"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255,218,122), Color3.fromRGB(255,91,26))
	sparks.LightEmission, sparks.LightInfluence = 0.9, 0
	sparks.Size = NumberSequence.new(0.13, 0.025)
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0,0.8), NumberSequenceKeypoint.new(0.23,0.05),
		NumberSequenceKeypoint.new(1,1),
	})
	sparks.Rate = 12
	sparks.Lifetime = NumberRange.new(0.55,0.95)
	sparks.Speed = NumberRange.new(1.1,2.2)
	sparks.SpreadAngle = Vector2.new(31,31)
	sparks.LockedToPart = true
	sparks.Enabled = false
	sparks.Parent = lip
	return sparks
end

local stations = {}
local function publish(model, station)
	local s = station.state
	local key, done = Smelt.current(s)
	local burning = key ~= nil and not done and s.fuel > 0
	Smelt.save(model, s)
	station.planks.Transparency = if s.fuel > 0 then 0 else 1
	station.fire.Enabled = burning
	station.embers.Enabled = burning
	station.light.Enabled = burning
	for item, layer in station.layers do
		layer.raw.Transparency = if item == key and not done then 0 else 1
		layer.molten.Transparency = if item == key and done then 0 else 1
	end
	-- Heat in the bowl is independent of the wood fire underneath it.
	local glow = station.glow
	glow.Enabled = burning or done
	if glow.Enabled then
		glow.Color = if key == "Seaweed" and done then Color3.fromRGB(191,230,88)
			else Color3.fromRGB(255,136,51)
		glow.Brightness = if done then 0.96 else 0.8 + 1.15 * s[key]/Smelt.recipes[key].seconds
	end
end

local function registerSmelter(model)
	if model.Name ~= "Raft_smelter" or not model:IsA("Model") or stations[model] then return end
	local raft = model.Parent
	if not raft or raft.Name ~= "Raft" or raft.Parent ~= workspace then return end
	local body = model:FindFirstChild("raft_smelter_body")
	local planks = model:FindFirstChild("raft_smelter_planks")
	if not body or not planks then return end
	local layers = {}
	for key, recipe in Smelt.recipes do
		local raw = model:FindFirstChild(recipe.layer .. "_raw")
		local molten = model:FindFirstChild(recipe.layer .. "_molten")
		if not raw or not molten then return end
		layers[key] = {raw = raw, molten = molten}
	end
	-- The old iron layer has a pure green tint in the template.
	layers.Iron_Ore.molten.Color = Color3.fromRGB(255,179,93)
	model.PrimaryPart = body
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part ~= body then
			part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
			part.CastShadow = false
		end
	end
	local old = body:FindFirstChild("SmelterFuelPrompt")
	if old then old:Destroy() end
	local fire, light = makeFire(planks)
	local lip = body:FindFirstChild("Bowl") or Instance.new("Attachment")
	lip.Name, lip.Position, lip.Parent = "Bowl", Vector3.new(0,1.95,0), body
	local glow = lip:FindFirstChild("Heat") or Instance.new("PointLight")
	glow.Name, glow.Range, glow.Parent = "Heat", 4, lip
	local station = {body = body, layers = layers, planks = planks, fire = fire, light = light,
		glow = glow, embers = makeEmbers(lip), state = Smelt.restore(model), last = time()}
	stations[model] = station
	publish(model, station)
	CollectionService:AddTag(model, "RaftSmelter")
end

local function update(model, st)
	local now = time()
	local dt = now - st.last
	st.last = now
	if Smelt.advance(st.state, dt) then publish(model, st) end
end

local function notify(player, message)
	if _G.NotifyPlayer then
		_G.NotifyPlayer(player, {type = "warn", title = "Плавильня", body = message})
	end
end
local cooldown = setmetatable({}, {__mode = "k"})
actionEvent.OnServerEvent:Connect(function(player, action, model, key, revision)
	if typeof(model) ~= "Instance" or not stations[model] then return end
	local st = stations[model]
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not hum or hum.Health <= 0 or hum.Sit or st.busy then return end
	if not model.Parent or model.Parent ~= workspace:FindFirstChild("Raft")
		or (root.Position - st.body.Position).Magnitude > Smelt.reach + 2 then return end
	if not (_G.GetInventoryCapacity and _G.RemoveResourceFromInventory and _G.AddResourceToInventory
		and _G.SendInventory) or (cooldown[player] or 0) > time() then return end
	local held = not char:FindFirstChildOfClass("Tool") and player:GetAttribute("HeldCargo") or nil
	update(model, st)
	cooldown[player] = time() + 0.16
	st.busy = true
	local ok, changed, reason = pcall(Smelt.interact, st.state, held, action, key, revision, _G, player)
	st.busy = false
	if not ok then
		warn("[Smelter]", changed)
	elseif changed then
		publish(model, st)
		if action ~= "collect" then _G.SendInventory(player) end
	elseif reason == "full" then
		notify(player, "Освободи слот. Готовый предмет останется в печи.")
	elseif reason == "missing" then
		notify(player, if action == "fuel" then "В рюкзаке нет брёвен" else "Сырьё закончилось")
	end
end)

-- Register placements and restored rafts without scanning the entire ocean.
local function watchRaft(raft)
	if raft.Name ~= "Raft" then return end
	local added = raft.ChildAdded:Connect(registerSmelter)
	for _, model in raft:GetChildren() do registerSmelter(model) end
	raft.AncestryChanged:Connect(function()
		if raft.Parent ~= workspace then added:Disconnect() end
	end)
end
workspace.ChildAdded:Connect(watchRaft)
local initialRaft = workspace:FindFirstChild("Raft")
if initialRaft then watchRaft(initialRaft) end
task.spawn(function()
	while task.wait(0.5) do
		for model, st in stations do
			if not model.Parent or model.Parent.Parent ~= workspace or model.Parent.Name ~= "Raft" then
				stations[model] = nil
				CollectionService:RemoveTag(model, "RaftSmelter")
			elseif not st.busy then
				update(model, st)
			end
		end
	end
end)

local cupActionEvent = getOrCreate("CupAction")
cupActionEvent.OnServerEvent:Connect(function(player, action, target)
	if action ~= "placeSmelter" then return end

	local char = player.Character
	if not char then return end
	local tool = char:FindFirstChildWhichIsA("Tool")
	if not tool or tool.Name ~= "Raft_smelter" then return end

	local raft = workspace:FindFirstChild("Raft")
	if not raft or not raft.PrimaryPart then return end
	if typeof(target) ~= "CFrame" then return end

	local template = AssetFind.find("Raft_smelter")
	if not template then
		warn("[Плавильня] шаблона Raft_smelter нет ни в ReplicatedStorage, ни в мире — ставить нечего")
		return
	end

	local worldCF = raft.PrimaryPart.CFrame:ToWorldSpace(target)
	local smelter = template:Clone()
	smelter.Name = "Raft_smelter"

	-- The placement ghost omits the ingredients. Match its body pivot exactly,
	-- otherwise the taller, invisible ore layer sinks the whole stove.
	local body = smelter:FindFirstChild("raft_smelter_body")
	if not body then smelter:Destroy() return end
	smelter.WorldPivot = CFrame.new(body.Position)
	smelter:PivotTo(worldCF)
	if PlaceCheck.refuseIfBlocked(smelter, raft, player) then return end   -- в предмет ставить нельзя

	-- как у печки: заякорить → приварить к плоту → отпустить, скорость вернуть
	local primary = raft.PrimaryPart
	local linVel = primary.AssemblyLinearVelocity
	local angVel = primary.AssemblyAngularVelocity
	for _, part in ipairs(smelter:GetDescendants()) do
		if part:IsA("BasePart") then part.Anchored = true end
	end
	for _, part in ipairs(smelter:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Massless = true   -- без массы: иначе сборка теряет ход (рывок плота)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = part
			weld.Part1 = primary
			weld.Parent = part
		end
	end
	for _, part in ipairs(smelter:GetDescendants()) do
		if part:IsA("BasePart") then part.Anchored = false end
	end
	primary.AssemblyLinearVelocity = linVel
	primary.AssemblyAngularVelocity = angVel
	RaftShake.notify()   -- скорость ещё раз после шага физики + удержать игроков (RaftShake)

	smelter.Parent = raft
	tool:Destroy()
	registerSmelter(smelter)
	print(("[Плавильня] %s поставил плавильню на плот"):format(player.Name))
end)