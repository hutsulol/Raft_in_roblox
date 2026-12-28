-- ReplicatedFirst. Prepare the entry view first, then warm unopened menus.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")

-- ReplicatedStorage may not have arrived yet. Never compete with an ocean loader.
local ocean = {[77272676169005]=true, [102373706486912]=true, [139922101356393]=true}
if ocean[game.PlaceId] then return end
local build = ReplicatedStorage:FindFirstChild("BuildInfo")
if build then
	local ok, here = pcall(function() return require(build).place() end)
	if ok and here and here.what == "океан" then return end
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local started = os.clock()
local MAX_WAIT = 20
local gui = Instance.new("ScreenGui")
gui.Name = "LobbyLoadingScreen"
gui.ScreenInsets = Enum.ScreenInsets.None
gui.ClipToDeviceSafeArea = false
gui.ResetOnSpawn = false
gui.DisplayOrder = 10000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local curtain = Instance.new("Frame")
curtain.Name = "Curtain"
curtain.Size = UDim2.fromScale(1,1)
curtain.BackgroundColor3 = Color3.new(1,1,1)
curtain.BorderSizePixel = 0
curtain.Active = true
curtain.Parent = gui
local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new(Color3.fromHex("102C49"),Color3.fromHex("0F0A28"))
gradient.Rotation = 90
gradient.Parent = curtain

local title = Instance.new("TextLabel")
title.AnchorPoint = Vector2.new(.5,.5)
title.Position = UDim2.fromScale(.5,.5)
title.Size = UDim2.fromScale(.86,.12)
title.BackgroundTransparency = 1
title.FontFace = Font.new(Font.fromEnum(Enum.Font.Nunito).Family,Enum.FontWeight.ExtraBold,Enum.FontStyle.Italic)
title.Text = "ЗАГРУЗКА…"
title.TextScaled = true
title.TextColor3 = Color3.fromHex("A7F2FF")
Instance.new("UITextSizeConstraint",title).MaxTextSize = 42
title.Parent = curtain
local titleInk = Instance.new("UIStroke")
titleInk.Thickness = 2
titleInk.Color = Color3.fromHex("0E6D85")
titleInk.Parent = title
local pulse = TweenService:Create(title,TweenInfo.new(.84,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),{TextTransparency=.28})
pulse:Play()

-- Let the default camera and the renderer settle under the cover. Parking the
-- camera high above the map delays both streaming and visible texture uploads.
local finished = false
local action = "LobbyArrivalMovement"
local function reveal(reason)
	if finished then return end
	finished = true
	pulse:Cancel()
	ContextActionService:UnbindAction(action)
	print(("[LobbyLoading] %s (%.2fs)"):format(reason,os.clock()-started))
	local info = TweenInfo.new(.42,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut)
	TweenService:Create(curtain,info,{BackgroundTransparency=1}):Play()
	TweenService:Create(title,info,{TextTransparency=1}):Play()
	TweenService:Create(titleInk,info,{Transparency=1}):Play()
	task.delay(info.Time+.05,function() gui:Destroy() end)
end
gui.Parent = playerGui
task.delay(MAX_WAIT,function() reveal("timeout") end)
ContextActionService:BindActionAtPriority(action,function()
	return Enum.ContextActionResult.Sink
end,false,Enum.ContextActionPriority.High.Value,unpack(Enum.PlayerActions:GetEnumItems()))
task.spawn(function()
	RunService.RenderStepped:Wait()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

-- World and first-row icons are independent. Streaming can introduce a
-- second batch of meshes after Loaded, so check the real scene again.
local worldReady, iconsReady = false,false
local function spawnRoot()
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and root and root:IsDescendantOf(workspace) then return root end
end

local function cameraReady()
	local cam, root = workspace.CurrentCamera, spawnRoot()
	return root and cam and cam.CameraSubject and cam.ViewportSize.Y > 1
		and (cam.CFrame.Position-root.Position).Magnitude < 60
end

task.spawn(function()
	local settledAt,assetsAt
	while not finished do
		local ready = worldReady and iconsReady and cameraReady()
		if ready then
			-- A successful fetch can precede the first decoded ImageLabel by a
			-- few frames. A removed icon must never stall an otherwise ready view.
			assetsAt = assetsAt or os.clock()
			if os.clock()-assetsAt < 1.5 then
				local bar = playerGui:FindFirstChild("LobbyMenuBar")
				local row = bar and bar:FindFirstChild("MenuBar")
				ready = row ~= nil
				if row then
					for _,item in ipairs(row:GetDescendants()) do
						if (item:IsA("ImageLabel") or item:IsA("ImageButton"))
							and item.Image ~= "" and not item.IsLoaded then
							ready = false
							break
						end
					end
				end
			end
		end
		if ready then
			settledAt = settledAt or os.clock()
			if os.clock()-settledAt >= .22 then reveal("ready") break end
		else
			settledAt = nil
		end
		RunService.RenderStepped:Wait()
	end
end)

local function arrivalScene()
	local model = workspace:FindFirstChild("Model")
	local lobby = model and model:FindFirstChild("Lobby")
	local env = lobby and lobby:FindFirstChild("Environment")
	if not env then return end
	return env, workspace:FindFirstChild("Pier"), workspace:FindFirstChild("Lobby_set")
end

task.spawn(function()
	if not workspace.StreamingEnabled then return end
	local spawn = workspace:WaitForChild("SpawnLocation",5)
	local root = spawnRoot() or spawn
	if root and not finished then
		-- Halfway between the spawn pier and the far side of the main island.
		pcall(function() player:RequestStreamAroundAsync(root.Position + Vector3.new(0,0,42),6) end)
	end
end)

local sceneIds = {}
local function preloadScene()
	local env,pier,pads = arrivalScene()
	if not (env and pier and pads) then return false end
	local batch = {}
	local function collect(root,minSize)
		if not root then return false end
		local found = false
		for _,part in ipairs(root:GetDescendants()) do
			if not part:IsA("MeshPart") or part.Transparency >= 1 or part.Size.Magnitude < minSize then continue end
			found = true
			local key = "mesh:" .. part.MeshId .. "|" .. part.TextureID
			if not sceneIds[key] then
				sceneIds[key] = true
				table.insert(batch,part)
			end
		end
		return found
	end
	-- Dedupe repeating boards and palms. Small boat fittings, ropes and
	-- showcases must not hold up the first view of the harbour.
	local complete = collect(env:FindFirstChild("MainIsland"),0)
	complete = collect(pier,0) and complete
	complete = collect(pads,10) and complete
	complete = collect(env:FindFirstChild("Boat"),24) and complete
	for _,name in ipairs({"Left island","Right island"}) do
		complete = collect(env:FindFirstChild(name),10) and complete
	end
	if #batch > 0 then
		local ok,err = pcall(function()
			local retry = {}
			ContentProvider:PreloadAsync(batch,function(id,status)
				if status ~= Enum.AssetFetchStatus.Success then table.insert(retry,id) end
			end)
			if #retry > 0 and not finished then
				warn("[LobbyLoading] retrying entry assets",#retry)
				ContentProvider:PreloadAsync(retry)
			end
		end)
		if not ok then
			warn("[LobbyLoading]",err)
			for _,part in ipairs(batch) do sceneIds["mesh:" .. part.MeshId .. "|" .. part.TextureID] = nil end
			task.wait(.5)
		end
		return false
	end
	return complete
end

task.spawn(function()
	if not game:IsLoaded() then game.Loaded:Wait() end
	local stable = 0
	while not finished do
		stable = preloadScene() and stable+1 or 0
		if stable >= 2 then worldReady = true break end
		task.wait(.12)
	end
end)

-- Existing cache for UI, shop previews, sounds and other scenes.
local seenKey = {}
local queue = {}          -- то, что ещё не отдано в PreloadAsync
local stat = { total = 0, done = 0, ok = 0, fail = 0, world = 0, gui = 0, list = 0 }

local function addInst(inst, key, src)
	if key then
		if key == "" or seenKey[key] then return end
		seenKey[key] = true
	end
	queue[#queue + 1] = inst
	stat.total += 1
	stat[src] += 1
end

--[[ ⚠️ ПРОГРЕТАЯ КАРТИНКА ДОЛЖНА ГДЕ-ТО ЖИТЬ, ИНАЧЕ ЕЁ ВЫГРУЗЯТ.
     Первая версия грела картинки через ImageLabel без родителя: PreloadAsync
     их скачивал, ярлыки уходили сборщику мусора, и текстура, которую ничто
     не рисует, вылетала из памяти. Итог: «Награды» на первом открытии всё
     равно пустые — картинка уже на диске, но в видеопамять её поднимают
     заново, и пара кадров меню без картинок.
     Поэтому каждая прогретая картинка висит весь сеанс в своём ScreenGui:
     1×1 пиксель в углу, почти полная прозрачность — игроку не видно, а
     движок считает текстуру нужной и держит её загруженной. ]]
local warmGui = Instance.new("ScreenGui")
warmGui.Name = "LobbyWarmImages"
warmGui.ResetOnSpawn = false
warmGui.IgnoreGuiInset = true
warmGui.DisplayOrder = -1000
warmGui.Parent = playerGui

local function addImage(id, src)
	if type(id) ~= "string" or id == "" or seenKey[id] then return end
	local l = Instance.new("ImageLabel")
	l.Name = "Warm"
	l.Size = UDim2.fromOffset(1, 1)
	l.BackgroundTransparency = 1
	l.ImageTransparency = 0.99 -- ровно 1 движок не рисует вовсе — тогда и держать не станет
	l.Image = id
	l.Parent = warmGui
	addInst(l, id, src)
end

local function addSound(id, src)
	if type(id) ~= "string" or id == "" or seenKey[id] then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	addInst(s, id, src)
end

-- ключ для склейки дубликатов: одна текстура на сотне досок качается один раз.
-- У SurfaceAppearance, UnionOperation и MaterialVariant содержимое скрипту не
-- прочитать — их отдаём поштучно, PreloadAsync сам не качает одно дважды.
local function keyOf(d)
	if d:IsA("MeshPart") then return "mesh:" .. d.MeshId .. "|" .. d.TextureID end
	if d:IsA("SpecialMesh") or d:IsA("FileMesh") then return "mesh:" .. d.MeshId .. "|" .. d.TextureId end
	if d:IsA("Decal") then return d.Texture end -- Texture наследует Decal
	if d:IsA("ImageLabel") or d:IsA("ImageButton") then return d.Image end
	if d:IsA("Sound") then return d.SoundId end
	if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then return d.Texture end
	if d:IsA("Animation") then return d.AnimationId end
	if d:IsA("Shirt") then return d.ShirtTemplate end
	if d:IsA("Pants") then return d.PantsTemplate end
	if d:IsA("ShirtGraphic") then return d.Graphic end
	if d:IsA("SurfaceAppearance") or d:IsA("UnionOperation") or d:IsA("MaterialVariant")
		or d:IsA("Sky") then return false end
	return nil -- без контента: обычный Part, Frame и т.п.
end

--[[ ⚠️ ВИТРИНЫ НАДО НЕ ПРОСТО СКАЧАТЬ, А РИСОВАТЬ.
     Пушки Арсенала погашены прозрачностью, пока их не выбрали. Скачать их
     текстуры PreloadAsync может, но в видеопамять 3D-текстуру движок
     поднимает, только когда деталь реально РИСУЕТСЯ — и выгружает, когда
     её никто не рисует. Итог у владельца: выбрал «Пулемёт II» — модель
     серая, текстура начинает грузиться только сейчас.
     Не помогло и держать TextureID в 1-пиксельных ImageLabel: 2D-картинка
     и текстура меша у движка — разные вещи (проверено в Studio).
     Поэтому рисуем витрину по-настоящему, но так, что игроку не видно:
     копия витрины (все детали проявлены) стоит в ViewportFrame в углу
     экрана с прозрачностью 0.99. Движок рендерит её каждый кадр — значит,
     текстуры всех пушек загружены и висят в памяти, пока игрок в лобби.
     Скрипты из копии вырезаем: в PlayerGui LocalScript запустился бы. ]]
local warmViews = 0
local function warmViewport(src)
	local okArch = pcall(function() src.Archivable = true end)
	local ok, copy = pcall(function() return src:Clone() end)
	if not okArch or not ok or not copy then return end

	local model = copy
	if not copy:IsA("Model") then -- папка-витрина: у неё нет GetBoundingBox
		model = Instance.new("Model")
		copy.Parent = model
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ParticleEmitter")
			or d:IsA("ProximityPrompt") or d:IsA("Humanoid") or d:IsA("Animator") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			-- в самом плейсе у части пушек прозрачность стоит единицей (их
			-- проявляет меню) — невидимую деталь движок не рисует, проявляем
			d.Transparency = 0
			d.CastShadow = false
		elseif d:IsA("Decal") then
			d.Transparency = 0
		end
	end

	local view = Instance.new("ViewportFrame")
	view.Name = "Warm_" .. src.Name
	view.Size = UDim2.fromOffset(128, 128)
	view.Position = UDim2.fromOffset(warmViews * 2, 0) -- в углу, друг на друге
	view.BackgroundTransparency = 1
	view.ImageTransparency = 0.99 -- ровно 1 не рисуется вовсе
	view.Parent = warmGui
	model.Parent = view

	local cam = Instance.new("Camera")
	local okBox, cf, size = pcall(function() return model:GetBoundingBox() end)
	if okBox then
		local dist = math.max(size.X, size.Y, size.Z) * 1.2 + 2
		cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist, dist * 0.5, dist), cf.Position)
	end
	cam.Parent = view
	view.CurrentCamera = cam
	warmViews += 1
end

local function scanTree(root, src)
	if not root then return end
	local list = { root }
	for _, d in ipairs(root:GetDescendants()) do list[#list + 1] = d end
	for _, d in ipairs(list) do
		-- картинки готовых GUI греем через тот же «живой» ярлык: сами они
		-- лежат в выключенных окнах и текстуру в памяти не удержат
		if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Parent ~= warmGui then
			addImage(d.Image, src)
			continue
		end
		local ok, key = pcall(keyOf, d)
		if ok and key ~= nil then
			addInst(d, key ~= false and key or nil, src)
		end
	end
end

-- иконки из конфига оружия (и всё прочее, что в нём выглядит как картинка)
local function scanConfig(t, depth, visited)
	if depth > 6 or visited[t] then return end
	visited[t] = true
	for _, v in pairs(t) do
		if type(v) == "string" and string.find(v, "^rbxassetid://") then
			addImage(v, "list")
		elseif type(v) == "table" then
			scanConfig(v, depth + 1, visited)
		end
	end
end

-- отдаёт в PreloadAsync всё, что накопилось в очереди, и ждёт
local function flush()
	if #queue == 0 then return end
	local batch = queue
	queue = {}
	pcall(function()
		ContentProvider:PreloadAsync(batch, function(_, status)
			if status == Enum.AssetFetchStatus.Success then stat.ok += 1 else stat.fail += 1 end
		end)
	end)
end

task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local preloadStart = os.clock()


	-- 1) первым делом нижняя панель и HUD: их игрок видит в ту же секунду
	local listMod = ReplicatedStorage:FindFirstChild("LobbyPreloadList")
	local L = {}
	if listMod then
		local ok, res = pcall(require, listMod)
		if ok and type(res) == "table" then L = res end
	else
		warn("[LobbyPreload] нет ReplicatedStorage.LobbyPreloadList — строковые ID меню не прогреются")
	end
	for _, id in ipairs(L.priority or {}) do addImage(id, "list") end
	flush()

	iconsReady = true
	while not (worldReady or finished) do task.wait(.1) end

	-- Cache just the ocean's first view between lobby arrival and departure.
	-- The lobby never waits for the destination or for hidden storefronts.
	local landing = {
		"rbxassetid://111898515497348", -- loading art
		"rbxassetid://77877827018725", "rbxassetid://91561670800551", -- OceanRaft
		"rbxassetid://115060973370375", -- water
		"rbxassetid://124483825724345", "rbxassetid://92705321766079",
		"rbxassetid://119289779667517", "rbxassetid://115729333875612",
		"rbxassetid://100575830008816", "rbxassetid://99463625885697",
		"rbxassetid://94532002902876",
	}
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync(landing) end)
	end)

	-- 2) картинки и звуки всех меню + готовые GUI
	for _, id in ipairs(L.images or {}) do addImage(id, "list") end
	for _, id in ipairs(L.sounds or {}) do addSound(id, "list") end
	local cfgMod = ReplicatedStorage:FindFirstChild("WeaponUpgradeConfig")
	if cfgMod then
		local ok, Config = pcall(require, cfgMod)
		if ok and type(Config) == "table" then scanConfig(Config, 0, {}) end
	end
	pcall(function() scanTree(game:GetService("StarterGui"), "gui") end)
	scanTree(playerGui, "gui")

	-- 3) Keep hidden weapons and characters warm after the arrival scene.
	local showcases = {
		arsenal_circle = true,                                        -- WeaponUpgradeUI.ARSENAL_MODEL
		startercharacter = true, diver = true, divercharacter = true, -- ClassMenuUI: дайвер
		survivor = true, survivorcharacter = true,                    -- ClassMenuUI: выживший
	}
	local roots = { workspace, ReplicatedStorage, game:GetService("StarterPlayer") }
	local found = 0
	for _, r in ipairs(roots) do
		for _, d in ipairs(r:GetDescendants()) do
			if (d:IsA("Model") or d:IsA("Folder")) and showcases[string.lower(d.Name)] then
				scanTree(d, "world")
				warmViewport(d)
				found += 1
			end
		end
	end
	if found == 0 then
		warn("[LobbyPreload] витрины Арсенала и классов не найдены (StreamingEnabled="
			.. tostring(workspace.StreamingEnabled) .. ") — пушки догрузятся при выборе")
	end
	flush()

	-- меню лобби строятся своими скриптами параллельно: GUI, появившиеся
	-- за время загрузки, проходим ещё раз (дубликаты отсеются)
	scanTree(playerGui, "gui")
	flush()

	print(("[LobbyPreload] меню и витрины: прогружено %d ассетов за %.1f с (успешно %d, с ошибкой %d; витрины %d шт., ассетов мира %d, GUI %d, список %d; StreamingEnabled=%s)")
		:format(stat.total, os.clock() - preloadStart, stat.ok, stat.fail, warmViews,
			stat.world, stat.gui, stat.list, tostring(workspace.StreamingEnabled)))

	if playerGui:FindFirstChild("TeleportIrisOut") then return end
	-- 4) остальной мир, ReplicatedStorage, небо и звуки
	local bgStart, before = os.clock(), stat.total
	scanTree(workspace, "world")
	scanTree(ReplicatedStorage, "world")
	scanTree(game:GetService("Lighting"), "world")
	scanTree(game:GetService("SoundService"), "world")
	flush()
	print(("[LobbyPreload] мир: догружено ещё %d ассетов мира за %.1f с (всего %d, с ошибкой %d)")
		:format(stat.total - before, os.clock() - bgStart, stat.total, stat.fail))
end)
