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
		if plate and want ~= face and faces[want] then
			face = want
			plate.TextureID = faces[want]
		end
	end
	function self.destroy() model:Destroy() end
	return self
end

-- картинки заранее: иначе при первом показе лица и карточки моргнут пустыми
function M.preload()
	local folder = ReplicatedStorage:WaitForChild("ClassFigures", 30)
	if not folder then warn("[Классы] в плейсе нет ReplicatedStorage.ClassFigures") return end
	local list = {}
	for _, m in ipairs(folder:GetChildren()) do
		table.insert(list, m)
		local bust = m:GetAttribute("Bust")
		if bust then table.insert(list, bust) end
		for _, v in ipairs(m.FaceTextures:GetChildren()) do table.insert(list, v.Value) end
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(list) end)
end

return M
