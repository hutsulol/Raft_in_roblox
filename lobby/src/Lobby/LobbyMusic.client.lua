--[[
	МУЗЫКА В ЛОББИ (ROBLOX-29).

	Треки: основной — «Cozy Pirates» (CFG.DEFAULT_TRACKS, свой трек из Suno).
	Дополнительно можно положить любые Sound в ReplicatedStorage.Sounds.LobbyMusic
	в Studio — тогда играют они (в случайном порядке, без повтора подряд), а
	основной трек остаётся запасным. Один трек играет бесшовной петлёй.

	Звук «издалека»: на всю группу повешены эквалайзер (срезаны высокие —
	мягко, «за стеной») и реверберация (будто из бухты). Сила — ползунками в панели на кнопке ноты, по умолчанию — CFG.MIXER.

	Фон моря (необязательно) — Sound ReplicatedStorage.Sounds.LobbyAmbience:
	играет по кругу тихо под музыкой.

	Всё звучит через свою SoundGroup — кнопка «звук вкл/выкл» вверху справа
	гасит музыку и фон разом. Выбор держится до конца сессии (атрибут игрока
	LobbyMusicMuted) — сохранение между заходами можно добавить позже.

	Телепорт в океан: экран телепорта (TeleportLoadingScreen) создаёт в
	PlayerGui шторку TeleportIrisOut — как только она появилась, музыка
	плавно затихает, чтобы не спорить со звуком перехода.
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Layout = require(ReplicatedStorage:WaitForChild("LobbyLayout"))
local SoundService      = game:GetService("SoundService")
local TweenService      = game:GetService("TweenService")

local LOG = "[Музыка лобби]"

-- все настройки — одной таблицей (меньше локальных переменных на файл)
local CFG = {
	-- основной трек лобби (свой трек из Suno, загружен владельцем)
	DEFAULT_TRACKS  = {
		{ name = "Cozy Pirates", id = "rbxassetid://85257941384754" },
	},
	-- микшер на кнопке ноты: три ползунка 0…1, здесь — значения по умолчанию.
	--   volume — громкость всей музыки;
	--   soft   — мягкость: срез высоких (0 — как есть, 1 — глухо «за стеной», −24 дБ);
	--   echo   — эхо «из бухты» (0 — сухо, 1 — гулко).
	-- Двигаешь ползунки в игре → в Output печатаются числа, их можно вписать сюда.
	MIXER           = { volume = 0.55, soft = 0.5, echo = 0.25 },
	MUSIC_VOLUME    = 0.35,  -- громкость треков
	AMBIENT_VOLUME  = 0.25,  -- громкость моря
	FADE_IN         = 2.5,   -- с, появление трека
	FADE_OUT        = 2.5,   -- с, затухание в конце трека
	GAP             = 3,     -- с, тишина между треками
	LOAD_TIMEOUT    = 10,    -- с, сколько ждём загрузку трека
	TELEPORT_FADE   = 1.2,   -- с, затухание при телепорте
	BUTTON_SIZE     = 44,    -- px, кнопка звука (палец на телефоне)
	BUTTON_TOP      = 64,    -- px от верха — под системной панелью Roblox
	BUTTON_RIGHT    = 16,    -- px от правого края
	OUTLINE         = Color3.fromHex("1A1626"),
	FILL            = Color3.fromHex("2B2740"),
	ON_COLOR        = Color3.fromHex("9BE86A"),
	OFF_COLOR       = Color3.fromHex("FF6B5E"),
}

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ═══════════ звуковая группа: одна ручка громкости на всё ═══════════
local group = Instance.new("SoundGroup")
group.Name = "LobbyMusicGroup"
group.Volume = 1
group.Parent = SoundService

-- «издалека»: эффекты на всю группу (и музыка, и фон моря)
local eq = Instance.new("EqualizerSoundEffect")
eq.LowGain = 0
eq.Priority = 1
eq.Parent = group

local reverb = Instance.new("ReverbSoundEffect")
reverb.Density = 0.9
reverb.Diffusion = 0.9
reverb.Priority = 2
reverb.Parent = group

-- значения микшера: сначала то, что игрок уже выставил в этой сессии, иначе — по умолчанию
local function attrOr(name, default)
	local v = player:GetAttribute(name)
	if typeof(v) == "number" then return math.clamp(v, 0, 1) end
	return default
end

local state = {
	muted = player:GetAttribute("LobbyMusicMuted") == true,
	stopped = false,   -- после телепорта больше ничего не играем
	current = nil,     -- играющий сейчас Sound
	lastIndex = 0,
	mix = {
		volume = attrOr("LobbyMusicVolume", CFG.MIXER.volume),
		soft   = attrOr("LobbyMusicSoft", CFG.MIXER.soft),
		echo   = attrOr("LobbyMusicEcho", CFG.MIXER.echo),
	},
}

local function tweenVolume(obj, target, seconds)
	local t = TweenService:Create(obj, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Volume = target })
	t:Play()
	return t
end

-- ползунки → эквалайзер и эхо
local function applyMixer()
	local m = state.mix
	eq.HighGain = -24 * m.soft
	eq.MidGain = -6 * m.soft
	reverb.WetLevel = -30 + 24 * m.echo     -- −30 дБ (почти нет) … −6 дБ (гулко)
	reverb.DryLevel = -4 * m.echo
	reverb.DecayTime = 0.6 + 2.2 * m.echo   -- 0,6 … 2,8 с
end
applyMixer()

local function applyMute(instant)
	if state.stopped then return end
	local target = state.muted and 0 or state.mix.volume
	if instant then group.Volume = target else tweenVolume(group, target, 0.4) end
end
applyMute(true)

-- ═══════════ источники звука в плейсе ═══════════
local soundsFolder = ReplicatedStorage:WaitForChild("Sounds", 10)
local musicFolder = soundsFolder and soundsFolder:WaitForChild("LobbyMusic", 2)   -- папки нет → сразу основной трек

-- треки из папки в плейсе; если их нет — основной трек из CFG.DEFAULT_TRACKS
local function collectTracks()
	local list = {}
	if musicFolder then
		for _, s in ipairs(musicFolder:GetChildren()) do
			if s:IsA("Sound") and s.SoundId ~= "" then table.insert(list, s) end
		end
	end
	if #list == 0 then
		for _, t in ipairs(CFG.DEFAULT_TRACKS) do
			local s = Instance.new("Sound")
			s.Name = t.name
			s.SoundId = t.id
			table.insert(list, s)
		end
	end
	return list
end

local function waitLoaded(sound)
	if sound.IsLoaded then return true end
	local loaded = false
	local conn = sound.Loaded:Connect(function() loaded = true end)
	local t0 = os.clock()
	while not loaded and not sound.IsLoaded and os.clock() - t0 < CFG.LOAD_TIMEOUT do
		task.wait(0.1)
	end
	conn:Disconnect()
	return sound.IsLoaded
end

-- фон моря: по кругу, тихо
task.spawn(function()
	local amb = soundsFolder and soundsFolder:FindFirstChild("LobbyAmbience")
	if not (amb and amb:IsA("Sound")) then return end
	local s = amb:Clone()
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = SoundService
	s:Play()
	tweenVolume(s, CFG.AMBIENT_VOLUME, CFG.FADE_IN)
end)

-- случайный трек, но не тот же, что только что играл
local function pickIndex(count)
	if count <= 1 then return 1 end
	local i = math.random(1, count - 1)
	if i >= state.lastIndex then i = i + 1 end
	return i
end

local function playOne(template)
	local s = template:Clone()
	s.Looped = false
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = SoundService
	if not waitLoaded(s) or s.TimeLength <= 0 then
		warn(LOG, "трек не загрузился, пропускаю:", template.Name, template.SoundId)
		s:Destroy()
		return false
	end
	state.current = s
	s:Play()
	tweenVolume(s, CFG.MUSIC_VOLUME, CFG.FADE_IN)

	-- ждём конца трека; за FADE_OUT до конца — затухание
	local fadeAt = math.max(0, s.TimeLength - CFG.FADE_OUT)
	local ended = false
	local conn = s.Ended:Connect(function() ended = true end)
	local fading = false
	while not ended and not state.stopped and s.Parent do
		if not fading and s.TimePosition >= fadeAt then
			fading = true
			tweenVolume(s, 0, CFG.FADE_OUT)
		end
		task.wait(0.25)
	end
	conn:Disconnect()
	if not state.stopped then s:Destroy() end
	state.current = nil
	return true
end

-- один трек — бесшовная петля без затуханий и пауз
local function playLoop(template)
	local s = template:Clone()
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = SoundService
	if not waitLoaded(s) then
		warn(LOG, "трек не загрузился:", template.Name, template.SoundId)
		s:Destroy()
		return
	end
	state.current = s
	s:Play()
	tweenVolume(s, CFG.MUSIC_VOLUME, CFG.FADE_IN)
end

task.spawn(function()
	local tracks = collectTracks()
	if #tracks == 0 then
		warn(LOG, "нет треков: ни в ReplicatedStorage.Sounds.LobbyMusic, ни в CFG.DEFAULT_TRACKS")
		return
	end
	print(LOG, "треков в плейлисте:", #tracks)
	if #tracks == 1 then
		playLoop(tracks[1])
		return
	end
	local fails = 0
	while not state.stopped do
		local i = pickIndex(#tracks)
		state.lastIndex = i
		if playOne(tracks[i]) then
			fails = 0
		else
			fails = fails + 1
			if fails >= #tracks then
				warn(LOG, "ни один трек не загрузился — музыка выключена")
				return
			end
		end
		if not state.stopped then task.wait(CFG.GAP) end
	end
end)

-- ═══════════ телепорт: плавно гасим всё ═══════════
local function onTeleport()
	if state.stopped then return end
	state.stopped = true
	tweenVolume(group, 0, CFG.TELEPORT_FADE)
end
playerGui.ChildAdded:Connect(function(child)
	if child.Name == "TeleportIrisOut" then onTeleport() end
end)

-- ═══════════ кнопка «звук вкл / выкл» ═══════════
local gui = Instance.new("ScreenGui")
gui.Name = "LobbyMusicButton"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
gui.DisplayOrder = 56          -- над панелью меню (55), под окнами (120)
gui.Parent = playerGui

local btn = Instance.new("TextButton")
btn.Name = "Toggle"
btn.AnchorPoint = Vector2.new(1, 0)
btn.Position = UDim2.new(1, -CFG.BUTTON_RIGHT, 0, CFG.BUTTON_TOP)
btn.Size = UDim2.fromOffset(CFG.BUTTON_SIZE, CFG.BUTTON_SIZE)
btn.BackgroundColor3 = CFG.FILL
btn.AutoButtonColor = true
btn.Text = "♪"
btn.TextSize = 24
btn.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
btn.TextColor3 = CFG.ON_COLOR
btn.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(1, 0)
corner.Parent = btn

local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Color = CFG.OUTLINE
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border   -- Contextual на кнопке рамку не рисует
stroke.Parent = btn

-- красная черта поверх ноты, когда звук выключен
local slash = Instance.new("Frame")
slash.Name = "Slash"
slash.AnchorPoint = Vector2.new(0.5, 0.5)
slash.Position = UDim2.fromScale(0.5, 0.5)
slash.Size = UDim2.new(0.75, 0, 0, 4)
slash.Rotation = -45
slash.BorderSizePixel = 0
slash.BackgroundColor3 = CFG.OFF_COLOR
slash.Parent = btn

local function refreshButton()
	btn.TextColor3 = state.muted and CFG.OFF_COLOR or CFG.ON_COLOR
	slash.Visible = state.muted
end
refreshButton()

-- ═══════════ панель микшера: открывается кнопкой ноты ═══════════
local UserInputService = game:GetService("UserInputService")
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local UI = { W = 250, PAD = 14, ROW = 54, TOP = 52 }

local function round(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = obj
end
local function outline(obj, thickness)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = CFG.OUTLINE
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
end
local function label(parent, text, size, pos, align)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.Text = text
	l.TextSize = 16
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.Size = size
	l.Position = pos
	l.Parent = parent
	return l
end

local panel = Instance.new("Frame")
panel.Name = "MixerPanel"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -CFG.BUTTON_RIGHT, 0, CFG.BUTTON_TOP + CFG.BUTTON_SIZE + 10)
panel.Size = UDim2.fromOffset(UI.W, UI.TOP + UI.ROW * 3 + 8)
panel.BackgroundColor3 = CFG.FILL
panel.Visible = false
panel.Parent = gui
local mixerScale = Instance.new("UIScale")
mixerScale.Parent = panel
local function placeMixer()
	local m = Layout.metrics(gui.AbsoluteSize)
	local s = m.scale
	local inMenu = playerGui:GetAttribute("LobbyMenuOpen")
	local diameter = math.max(32, CFG.BUTTON_SIZE * s)
	local edge = m.pad + 10 * s
	local right = inMenu and edge + math.max(32, 62 * s) + 8 * s or edge
	local top = inMenu and edge or m.pad + CFG.BUTTON_TOP * s
	btn.Size = UDim2.fromOffset(diameter, diameter)
	btn.TextSize = math.round(diameter * 0.52)
	btn.Position = UDim2.new(1, -right, 0, top)
	mixerScale.Scale = math.min(math.max(0.65, s), m.width * 0.94 / UI.W)
	panel.Position = UDim2.new(1, -edge, 0, top + diameter + 8 * s)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeMixer)
playerGui:GetAttributeChangedSignal("LobbyMenuOpen"):Connect(placeMixer)
placeMixer()
round(panel, UDim.new(0, 16))
outline(panel, 3)

label(panel, "МУЗЫКА", UDim2.new(0, 120, 0, 24), UDim2.fromOffset(UI.PAD, 14))

-- тумблер вкл / выкл
local muteBtn = Instance.new("TextButton")
muteBtn.AnchorPoint = Vector2.new(1, 0)
muteBtn.Position = UDim2.new(1, -UI.PAD, 0, 10)
muteBtn.Size = UDim2.fromOffset(84, 32)
muteBtn.FontFace = FONT
muteBtn.TextSize = 16
muteBtn.TextColor3 = Color3.new(1, 1, 1)
muteBtn.AutoButtonColor = true
muteBtn.Parent = panel
round(muteBtn, UDim.new(1, 0))
outline(muteBtn, 2)

local function refreshMute()
	refreshButton()
	muteBtn.Text = state.muted and "ВЫКЛ" or "ВКЛ"
	muteBtn.BackgroundColor3 = state.muted and CFG.OFF_COLOR or Color3.fromHex("4DB43A")
end
refreshMute()

local function printMix()
	local m = state.mix
	print(LOG, string.format("микшер: volume = %.2f, soft = %.2f, echo = %.2f  (впишите в CFG.MIXER, чтобы сделать по умолчанию)", m.volume, m.soft, m.echo))
end

-- ползунок: ведём мышью или пальцем по всей полосе
local function slider(index, title, key, attr)
	local y = UI.TOP + (index - 1) * UI.ROW
	label(panel, title, UDim2.new(0, 150, 0, 20), UDim2.fromOffset(UI.PAD, y))
	local valueLbl = label(panel, "", UDim2.new(0, 60, 0, 20), UDim2.new(1, -UI.PAD - 60, 0, y), Enum.TextXAlignment.Right)

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(UI.PAD, y + 28)
	track.Size = UDim2.new(1, -UI.PAD * 2, 0, 10)
	track.BackgroundColor3 = CFG.OUTLINE
	track.Parent = panel
	round(track, UDim.new(1, 0))

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = CFG.ON_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = track
	round(fill, UDim.new(1, 0))

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(22, 22)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.ZIndex = 3
	knob.Parent = track
	round(knob, UDim.new(1, 0))
	outline(knob, 2)

	-- невидимая широкая зона для пальца
	local hit = Instance.new("TextButton")
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.AnchorPoint = Vector2.new(0, 0.5)
	hit.Position = UDim2.new(0, -10, 0.5, 0)
	hit.Size = UDim2.new(1, 20, 0, 40)
	hit.ZIndex = 4
	hit.Parent = track

	local function draw()
		local v = state.mix[key]
		fill.Size = UDim2.new(v, 0, 1, 0)
		knob.Position = UDim2.new(v, 0, 0.5, 0)
		valueLbl.Text = math.floor(v * 100 + 0.5) .. " %"
	end
	local function setFromX(x)
		local w = track.AbsoluteSize.X
		if w <= 0 then return end
		local v = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
		state.mix[key] = v
		player:SetAttribute(attr, v)
		if key == "volume" then applyMute(true) else applyMixer() end
		draw()
	end

	local dragging = false
	hit.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not dragging then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = false
			printMix()
		end
	end)
	draw()
end

slider(1, "Громкость", "volume", "LobbyMusicVolume")
slider(2, "Мягкость (глуше)", "soft", "LobbyMusicSoft")
slider(3, "Эхо (издалека)", "echo", "LobbyMusicEcho")

muteBtn.Activated:Connect(function()
	state.muted = not state.muted
	player:SetAttribute("LobbyMusicMuted", state.muted)
	applyMute(false)
	refreshMute()
end)

-- кнопка ноты открывает и закрывает панель
btn.Activated:Connect(function()
	panel.Visible = not panel.Visible
end)

print(LOG, "готово, звук", state.muted and "выключен" or "включён")
