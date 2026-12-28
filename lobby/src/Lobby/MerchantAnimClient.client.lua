--[[
	MerchantAnimClient (клиент). В тестовом плейсе — Script с RunContext = Client прямо
	в папке набора; в лобби — LocalScript в StarterPlayerScripts.

	⚠️ У КАЖДОГО ИГРОКА СВОЙ ТОРГОВЕЦ. Лобби общее, но реагировать торговец должен на
	СВОЕГО покупателя: открыл меню ты — машет тебе, купил ты — радуется тебе. Поэтому
	что играть, решает этот скрипт у каждого клиента сам, а не сервер для всех:
	  • ожидание — свой случайный порядок клипов, смотрит на тебя;
	  • меню — локальное событие kit.MenuSignal ("Open"/"Close") от меню арсенала;
	  • покупка/отказ — сервер после проверки шлёт ТОЛЬКО покупателю
	    kit.ShopSignal:FireClient(player, "Purchase"/"Decline").
	Это работает, потому что поза (Motor6D.Transform), монета и эффекты и так живут
	только на клиенте и не реплицируются: каждый видит свою версию одной модели.

	Каждый кадр: текущий клип → поза → Motor6D.Transform, плюс взгляд (на тебя или на
	летящую монету), лицо и монета.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- набор: рядом со скриптом (тестовый плейс) или ReplicatedStorage.MerchantKit (лобби)
local kit = script.Parent:FindFirstChild("MerchantAnim") and script.Parent
	or game:GetService("ReplicatedStorage"):WaitForChild("MerchantKit")
local Anim = require(kit:WaitForChild("MerchantAnim"))
local player = Players.LocalPlayer

local function flag(name)
	local v = kit:FindFirstChild(name)
	return v ~= nil and v:IsA("BoolValue") and v.Value
end

--[[ ⚠️ В ЛОББИ ВКЛЮЧЁН StreamingEnabled.
     Торговец и его детали доезжают до клиента не сразу и не все разом, поэтому
     ждём без потолка: и саму модель, и все шесть суставов. Прежний лимит в
     10 секунд при стриминге мог молча оставить торговца столбом. ]]
local model, r, err
local told, waitStart = false, os.clock()
while true do
	model = Anim.findRig(kit)
	if model then
		r, err = Anim.rig(model)
		if r then
			break
		end
	end
	if not told and os.clock() - waitStart > 15 then
		told = true
		warn("[MerchantAnim] всё ещё жду торговца: " .. tostring(err or "модели Merchant нет в Workspace"))
	end
	task.wait(0.5)
end

-- прилавок: берём то, что нашёл сервер, чтобы позы совпадали у всех
local waited = 0
while not model:GetAttribute("CounterChecked") and waited < 5 do
	waited += task.wait(0.1)
end
local top = model:GetAttribute("CounterTopY")
local ctx = { counter = top ~= nil, s = r.s }

local hasLegacy = Anim.loadLegacy(r)
if not hasLegacy then
	warn("[MerchantAnim] Нет ReplicatedStorage.MerchantClips — приветствие и разговор будут упрощёнными")
end

-- ── монета ──
local coin = Instance.new("Part")
coin.Name = "MerchantCoin"
coin.Anchored = true
coin.CanCollide = false
coin.CanQuery = false
coin.CanTouch = false
coin.CastShadow = false
coin.Size = Vector3.new(2, 2, 0.34) * Anim.COIN_RADIUS * r.s
coin.Transparency = 1
local mesh = Instance.new("SpecialMesh")
mesh.MeshType = Enum.MeshType.FileMesh
local src = workspace:FindFirstChild("PirateCash", true)
local srcMesh = src and src:FindFirstChildWhichIsA("SpecialMesh")
mesh.MeshId = srcMesh and srcMesh.MeshId or "rbxasset://textures/PirateCashGlow/PirateCash.mesh"
mesh.TextureId = srcMesh and srcMesh.TextureId or "rbxasset://textures/PirateCashGlow/Color.png"
mesh.Scale = Vector3.one * Anim.COIN_RADIUS * r.s -- меш монеты 2 × 2 × 0.34 стада
mesh.Parent = coin
coin.Parent = workspace

-- ── лицо ──
local faceParts = {}
for _, n in Anim.FACES do
	faceParts[n] = model:FindFirstChild(n)
end
local shownFace
local nextBlink, blinkUntil = os.clock() + 2, 0

local function setFace(face)
	if face == shownFace then
		return
	end
	if not faceParts[face] then
		face = "Neutral"
	end
	for n, part in faceParts do
		part.Transparency = n == face and 0 or 1
	end
	shownFace = face
end

-- ── эффекты покупки (только у клиента, серверу не нужны) ──
-- Купюры хлопают вокруг торговца небольшим взрывом (радиус ~2–3 стада) и тают,
-- плюс золотые искры. Без полёта от игрока и без веера к покупателям.
local CASH_TEXTURE = "rbxassetid://114517084687350" -- Cash_Stack
local fxAttachment = Instance.new("Attachment")
fxAttachment.Name = "MerchantFx"
fxAttachment.Position = Vector3.new(0, 0.8 * r.s, 0.4 * r.s) -- грудь торговца
fxAttachment.Parent = r.hrp

local emitters = {}

local cash = Instance.new("ParticleEmitter")
cash.Name = "CashBurst"
cash.Texture = CASH_TEXTURE
cash.Enabled = false
cash.Rate = 0
cash.EmissionDirection = Enum.NormalId.Top
cash.SpreadAngle = Vector2.new(180, 180) -- во все стороны
-- большое сопротивление гасит скорость: купюры разлетаются на ~2–3 стада и зависают
cash.Speed = NumberRange.new(7 * r.s, 11 * r.s)
cash.Drag = 4
cash.Acceleration = Vector3.new(0, -2 * r.s, 0) -- чуть оседают
cash.Lifetime = NumberRange.new(0.9, 1.3)
cash.Rotation = NumberRange.new(0, 360)
cash.RotSpeed = NumberRange.new(-200, 200)
cash.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.2 * r.s),
	NumberSequenceKeypoint.new(0.15, 1.0 * r.s, 0.2 * r.s),
	NumberSequenceKeypoint.new(1, 0.7 * r.s, 0.15 * r.s),
})
cash.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.65, 0),
	NumberSequenceKeypoint.new(1, 1),
})
cash.Parent = fxAttachment
emitters.cash = cash

local sparkle = Instance.new("ParticleEmitter")
sparkle.Name = "GoldSparkle"
sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
sparkle.Enabled = false
sparkle.Rate = 0
sparkle.EmissionDirection = Enum.NormalId.Top
sparkle.SpreadAngle = Vector2.new(180, 180)
sparkle.Speed = NumberRange.new(6 * r.s, 10 * r.s)
sparkle.Drag = 3
sparkle.Lifetime = NumberRange.new(0.5, 0.9)
sparkle.LightEmission = 1
sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110), Color3.fromRGB(255, 170, 40))
sparkle.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.45 * r.s),
	NumberSequenceKeypoint.new(1, 0),
})
sparkle.Parent = fxAttachment
emitters.sparkle = sparkle

local fxSerial = 0
local function scheduleFx(st)
	local clip = st.clip
	if not clip.fx then
		return
	end
	fxSerial += 1
	local mySerial = fxSerial
	for _, e in clip.fx do
		local at, name, count = e[1], e[2], e[3]
		if emitters[name] then
			task.delay(at, function()
				if mySerial == fxSerial then -- клип не сменился, пока ждали
					emitters[name]:Emit(count)
				end
			end)
		end
	end
end

-- ── текущий и предыдущий клип (время — локальное os.clock) ──
local cur, prev

local function playClip(name)
	local clip = Anim.clips[name]
	if not clip then
		return
	end
	local now = os.clock()
	prev = cur
	cur = { clip = clip, start = now, blendAt = now }
	scheduleFx(cur)
end

local function evalAt(st, now)
	local t = math.clamp(now - st.start, 0, st.clip.duration)
	return st.clip.eval(t, ctx), t
end

-- ── взгляд ──
local function headOf(character)
	local h = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	return h and h.Position
end

-- свой торговец смотрит на СВОЕГО игрока: если тот впереди и не дальше 30 стадов
local function lookTarget()
	local p = headOf(player.Character)
	if not p then
		return nil
	end
	local v = p - r.hrp.Position
	local fwd = r.hrp.CFrame:VectorToWorldSpace(Vector3.zAxis)
	if v.Magnitude < 30 * r.s and v.Unit:Dot(fwd) > -0.2 then
		return p
	end
	return nil
end

local lookP, lookY, lookW = 0, 0, 0

-- ── кадр ──
local function step(dt)
	if not cur or not model.Parent then
		return
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - r.hrp.Position).Magnitude > 250 then
		return -- далеко — не тратим кадр
	end

	local now = os.clock()
	local p, t = evalAt(cur, now)
	local out = Anim.build(r, p, top)

	local w = Anim.sm((now - cur.blendAt) / Anim.BLEND)
	if prev and w < 1 then
		local pp = evalAt(prev, now)
		local po = Anim.build(r, pp, top)
		for k, v in out.T do
			out.T[k] = (po.T[k] or CFrame.identity):Lerp(v, w)
		end
		out.torsoCF = Anim.torsoCF(r, out.T.Root)
	else
		prev = nil
	end

	-- монета
	local coinCF = Anim.coinCF(r, cur.clip, t, p, out, ctx, top)
	if coinCF then
		coin.CFrame = coinCF
		coin.Transparency = 0
	else
		coin.Transparency = 1
	end

	-- взгляд: на монету, если клип просит, иначе на игрока
	local target, weight
	if coinCF and (p.lookCoin or 0) > 0.01 then
		target, weight = coinCF.Position, p.lookCoin
	else
		target = lookTarget()
		weight = target and (p.look or 0) or 0
	end
	local k = math.min(1, dt * 9)
	if target then
		local tp, ty = Anim.lookAngles(r, out.torsoCF, target)
		lookP += (tp - lookP) * k
		lookY += (ty - lookY) * k
	end
	lookW += (weight - lookW) * math.min(1, dt * 5)
	if lookW > 0.001 then
		out.T.Neck = out.T.Neck:Lerp(CFrame.Angles(lookP, lookY, 0), lookW)
	end

	for key, motor in r.j do
		motor.Transform = out.T[key] or CFrame.identity
	end

	-- лицо + моргание поверх нейтрального
	local clock = os.clock()
	if clock > nextBlink then
		blinkUntil = clock + 0.13
		nextBlink = clock + 2.5 + math.random() * 3
	end
	local face = p.face or "Neutral"
	if face == "Neutral" and clock < blinkUntil then
		face = "Blink"
	end
	setFace(face)
end

-- камера за персонажем — только в тестовом плейсе (SpawnPlayers): там старая
-- витрина оставляла её неподвижной. В лобби камерой управляют меню, не трогаем.
if flag("SpawnPlayers") then
	local function followCharacter(char)
		local hum = char:WaitForChild("Humanoid", 10)
		local cam = workspace.CurrentCamera
		if hum and cam then
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = hum
		end
	end
	player.CharacterAdded:Connect(followCharacter)
	if player.Character then
		task.spawn(followCharacter, player.Character)
	end
end

-- после аниматора, иначе он затрёт позу в этом же кадре
RunService:BindToRenderStep("MerchantAnim", Enum.RenderPriority.Character.Value + 1, step)

-- ───────────────────── что играть (у каждого клиента своё) ─────────────────────
-- Ожидание: CoinFlip / CoinSpin / CoinInspect / LookAround — случайно, без повторов подряд.
-- Меню открыто: Greet → по кругу Listen, Pitch, Listen, Show.
-- Купил: Celebrate.  Не хватило: Decline.  Закрыл меню: Farewell → снова ожидание.
local PRIORITY = { react = 3, greet = 2, farewell = 1, attend = 0, idle = 0, none = 0 }
local menuOpen = false
local queue = {}
local current = { kind = "none" }
local interrupt = false

local function push(clipName, kind)
	local item = { clip = clipName, kind = kind }
	if kind == "react" then
		-- реакция на покупку важнее приветствий в очереди
		local pos = 1
		while queue[pos] and queue[pos].kind == "react" do
			pos += 1
		end
		table.insert(queue, pos, item)
	else
		table.insert(queue, item)
	end
	while #queue > 4 do
		table.remove(queue) -- не копим хвост, если жмут слишком часто
	end
	if PRIORITY[kind] > PRIORITY[current.kind] or current.kind == "idle" or current.kind == "attend" then
		interrupt = true
	end
end

-- "Open" / "Close" / "Purchase" / "Decline"
local function onShopEvent(kind)
	if kind == "Open" then
		if menuOpen then
			return
		end
		menuOpen = true
		push("Greet", "greet")
	elseif kind == "Close" then
		if not menuOpen then
			return
		end
		menuOpen = false
		for i = #queue, 1, -1 do
			if queue[i].kind == "greet" then
				table.remove(queue, i)
			end
		end
		push("Farewell", "farewell")
	elseif kind == "Purchase" then
		push("Celebrate", "react")
	elseif kind == "Decline" then
		push("Decline", "react")
	end
end

-- меню арсенала (клиент) → локально; покупка/отказ — от сервера, только этому игроку
kit:WaitForChild("MenuSignal").Event:Connect(onShopEvent)
kit:WaitForChild("ShopSignal").OnClientEvent:Connect(function(kind)
	if kind == "Purchase" or kind == "Decline" then
		onShopEvent(kind)
	end
end)

local function hold(seconds)
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if interrupt then
			interrupt = false
			return
		end
		RunService.Heartbeat:Wait()
	end
end

task.spawn(function()
	local rng = Random.new()
	local attendIdx, lastIdle = 0, nil
	while model.Parent do
		local item = table.remove(queue, 1)
		if item and item.kind == "greet" and not menuOpen then
			continue -- закрыл меню, пока ждал приветствия
		end
		if item then
			current = item
			playClip(item.clip)
			hold(Anim.clips[item.clip].duration)
		elseif menuOpen then
			attendIdx = attendIdx % #Anim.ATTEND + 1
			local name = Anim.ATTEND[attendIdx]
			current = { kind = "attend" }
			playClip(name)
			hold(Anim.clips[name].duration)
		else
			attendIdx = 0
			-- атрибут модели DebugClip = "CoinSpin" и т.п. — крутить один клип для просмотра
			local forced = model:GetAttribute("DebugClip")
			local name = (forced and Anim.clips[forced]) and forced or Anim.pickIdle(ctx.counter, lastIdle, rng)
			lastIdle = name
			current = { kind = "idle" }
			playClip(name)
			hold(Anim.clips[name].duration)
		end
	end
end)

-- ───────────────────── тестовая панель (DemoMenu = true) ─────────────────────
-- Всегда на экране слева: открыть/закрыть меню арсенала, купить, «нет денег».
-- Кнопка «Торговать» над торговцем делает то же, что «Открыть меню».
if not flag("DemoMenu") then
	return
end
-- панель — только для теста: всё локально, сервер не участвует
local anchor = r.hrp:WaitForChild("PromptAnchor", 15)
local prompt = anchor and anchor:WaitForChild("MerchantPrompt", 15)

local gui = Instance.new("ScreenGui")
gui.Name = "MerchantTestPanel"
gui.ResetOnSpawn = false

local frame = Instance.new("Frame")
frame.AnchorPoint = Vector2.new(0, 0.5)
frame.Position = UDim2.new(0, 16, 0.5, 0)
frame.Size = UDim2.fromOffset(250, 0)
frame.AutomaticSize = Enum.AutomaticSize.Y
frame.BackgroundColor3 = Color3.fromRGB(32, 26, 20)
frame.BackgroundTransparency = 0.1
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)
local pad = Instance.new("UIPadding", frame)
for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
	pad[side] = UDim.new(0, 12)
end
local list = Instance.new("UIListLayout", frame)
list.Padding = UDim.new(0, 8)
list.SortOrder = Enum.SortOrder.LayoutOrder

local function label(text, order, size, color)
	local l = Instance.new("TextLabel")
	l.LayoutOrder = order
	l.Size = UDim2.new(1, 0, 0, size + 6)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = color
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = frame
	return l
end

local function button(text, color, order, onClick)
	local b = Instance.new("TextButton")
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 40)
	b.BackgroundColor3 = color
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 16
	b.AutoButtonColor = true
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.Activated:Connect(onClick)
	b.Parent = frame
	return b
end

label("Тест торговца", 0, 18, Color3.fromRGB(240, 210, 150))
local status = label("", 1, 14, Color3.fromRGB(200, 190, 170))

local toggleBtn
local function refresh()
	status.Text = menuOpen and "Меню арсенала: открыто" or "Меню арсенала: закрыто"
	toggleBtn.Text = menuOpen and "Закрыть меню арсенала" or "Открыть меню арсенала"
	toggleBtn.BackgroundColor3 = menuOpen and Color3.fromRGB(110, 40, 40) or Color3.fromRGB(45, 90, 140)
	if prompt then
		prompt.Enabled = not menuOpen
	end
end

local function setOpen(open)
	if open == menuOpen then
		return
	end
	onShopEvent(open and "Open" or "Close")
	refresh()
end

-- покупка без открытого меню не бывает: сначала откроем, реакция «купил» встанет следом
local function react(action)
	if not menuOpen then
		setOpen(true)
	end
	onShopEvent(action == "Buy" and "Purchase" or "Decline")
end

toggleBtn = button("", Color3.new(), 2, function()
	setOpen(not menuOpen)
end)
button("Купить", Color3.fromRGB(46, 125, 70), 3, function()
	react("Buy")
end)
button("Не хватает денег", Color3.fromRGB(140, 90, 40), 4, function()
	react("Fail")
end)
refresh()
gui.Parent = player:WaitForChild("PlayerGui")

if prompt then
	prompt.Triggered:Connect(function()
		setOpen(true)
	end)
end
