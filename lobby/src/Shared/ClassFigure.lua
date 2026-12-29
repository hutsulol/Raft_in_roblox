--------------------------------------------------------------------
-- ClassFigure (лобби): живая фигура класса.
-- Модели лежат в ReplicatedStorage.ClassFigures.<id>: Root (заякорен), детали
-- на Motor6D, модуль Show с клипами и FaceTextures. Анимации играет код:
-- клип пишется прямо в Motor6D.Transform, загружать AnimationId не нужно.
--------------------------------------------------------------------
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local M = {}

local JOINT = {
	Torso = "RootJoint", Head = "Neck", ["Right Arm"] = "Right Shoulder", ["Left Arm"] = "Left Shoulder",
	["Right Leg"] = "Right Hip", ["Left Leg"] = "Left Hip",
}
local ROOT_HEIGHT = 3      -- центр Root над подошвами при масштабе 1
local BLEND = 0.22
local STERN = { magma = true, kraken = true }

-- лица, которые уже скачаны: незагруженное на модели выглядит серой маской
local loaded = {}

-- ключи клипа → CFrame, один раз на модуль
local baked = {}
local function clipsOf(module)
	if baked[module] then return baked[module] end
	local out = {}
	for name, clip in pairs(require(module).clips) do
		local keys = {}
		for i, k in ipairs(clip.keys) do
			local pose = {}
			for limb, n in pairs(k.p) do pose[limb] = CFrame.new(table.unpack(n)) end
			keys[i] = { t = k.t, pose = pose }
		end
		out[name] = { length = clip.length, loop = clip.loop, keys = keys }
	end
	baked[module] = out
	return out
end

-- поза клипа в момент t
function M.sample(clip, t)
	t = clip.loop and t % clip.length or math.clamp(t, 0, clip.length)
	local keys = clip.keys
	local i = 1
	while i < #keys - 1 and keys[i + 1].t <= t do i += 1 end
	local a, b = keys[i], keys[i + 1]
	local u = math.clamp((t - a.t) / math.max(b.t - a.t, 1e-4), 0, 1)
	local out = {}
	for limb, cf in pairs(a.pose) do out[limb] = cf:Lerp(b.pose[limb], u) end
	return out
end

function M.source(id)
	local folder = ReplicatedStorage:FindFirstChild("ClassFigures")
	return folder and folder:FindFirstChild(id)
end

function M.portrait(id)
	local src = M.source(id)
	return src and src:GetAttribute("Bust") or ""
end

function M.new(id, scale)
	local src = M.source(id)
	if not src then return nil end
	local model = src:Clone()
	if scale and scale ~= 1 then model:ScaleTo(scale) end
	scale = scale or 1
	local clips = clipsOf(src.Show)
	model.Show:Destroy()
	local motors, faces = {}, {}
	for limb, name in pairs(JOINT) do motors[limb] = model:FindFirstChild(name, true) end
	for _, v in ipairs(model.FaceTextures:GetChildren()) do faces[v.Name] = v.Value end
	local plate = model:FindFirstChild("FacePlate")
	loaded[id] = loaded[id] or {}
	local ready = loaded[id]
	local self = { model = model, id = id }
	local name, startAt = "Show_Idle", os.clock()
	local last, from, blendAt
	local face, nextBlink = nil, os.clock() + 1 + math.random() * 3

	-- floor: точка под подошвами, лицом в −Z
	function self.place(floor)
		model:PivotTo(floor * CFrame.new(0, ROOT_HEIGHT * scale, 0))
	end
	function self.play(clip)
		if not clips[clip] then return end
		from, blendAt = last, os.clock()
		name, startAt = clip, os.clock()
	end
	function self.step(now)
		local clip = clips[name]
		if not clip.loop and now - startAt >= clip.length then
			name, startAt = "Show_Idle", now   -- разовый клип кончается той же позой, с которой начинается покой
			clip = clips[name]
		end
		local pose = M.sample(clip, now - startAt)
		if from then
			local k = (now - blendAt) / BLEND
			if k >= 1 then from = nil
			else
				k = k * k * (3 - 2 * k)
				for limb, cf in pairs(pose) do pose[limb] = from[limb]:Lerp(cf, k) end
			end
		end
		last = pose
		for limb, cf in pairs(pose) do
			local m = motors[limb]
			if m then m.Transform = scale == 1 and cf or cf.Rotation + cf.Position * scale end
		end
		-- лицо: в покое моргает, на приёме улыбается или злится
		local want
		if name ~= "Show_Idle" then want = STERN[id] and "Angry_0" or "Happy_0"
		else
			if now > nextBlink + 0.13 then nextBlink = now + 2.5 + math.random() * 3 end
			want = now > nextBlink and "Idle_3" or "Idle_0"
		end
		if plate and want ~= face and faces[want] and ready[want] then
			face = want
			plate.TextureID = faces[want]
		end
	end
	function self.destroy() model:Destroy() end
	return self
end

--[[ Скачать текстуру мало: в видеопамять движок поднимает её, только когда деталь
     рисуется, и выгружает, когда не рисуется. Поэтому все фигуры и все лица стоят
     в почти прозрачном ViewportFrame в углу — как пушки в LobbyLoadingScreen. ]]
local function keepWarm(folder)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "LobbyWarmClasses", false, true, -1000
	local view = Instance.new("ViewportFrame")
	view.Size, view.BackgroundTransparency = UDim2.fromOffset(160, 80), 1
	view.ImageTransparency = 0.99   -- ровно 1 не рисуется вовсе
	view.Parent = gui
	local plates = 0
	for i, m in ipairs(folder:GetChildren()) do
		local copy = m:Clone()
		copy.Show:Destroy()
		copy:PivotTo(CFrame.new((i - 5.5) * 7, 4, 0))
		copy.Parent = view
		for _, v in ipairs(m.FaceTextures:GetChildren()) do
			local plate = m.FacePlate:Clone()
			plate.TextureID = v.Value
			plate.CFrame = CFrame.new((plates % 20 - 9.5) * 3.4, -4 - plates // 20 * 2, 0)
			plate.Parent = view
			plates += 1
		end
	end
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0, -52), Vector3.zero)   -- лица смотрят в -Z
	cam.Parent = view
	view.CurrentCamera = cam
	gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

-- картинки заранее: иначе при первом показе лица и карточки моргнут пустыми
function M.preload()
	local folder = ReplicatedStorage:WaitForChild("ClassFigures", 30)
	if not folder then warn("[Классы] в плейсе нет ReplicatedStorage.ClassFigures") return end
	keepWarm(folder)
	local CP = game:GetService("ContentProvider")
	local base = {}
	for _, m in ipairs(folder:GetChildren()) do
		loaded[m.Name] = loaded[m.Name] or {}
		table.insert(base, m)
		local bust = m:GetAttribute("Bust")
		if bust then table.insert(base, bust) end
	end
	pcall(CP.PreloadAsync, CP, base)
	for _, m in ipairs(folder:GetChildren()) do
		for _, v in ipairs(m.FaceTextures:GetChildren()) do
			-- деталь с этой картинкой: так движок грузит её именно как текстуру модели
			local probe = m.FacePlate:Clone()
			probe.TextureID = v.Value
			pcall(CP.PreloadAsync, CP, { probe })
			probe:Destroy()
			loaded[m.Name][v.Name] = true
		end
	end
end

return M
