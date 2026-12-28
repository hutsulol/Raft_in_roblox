--------------------------------------------------------------------
-- ArsenalKeeperClient.client.lua (лобби): оружейник за прилавком арсенала.
-- Модель Workspace.ArsenalKeeper, движения — KeeperMoves (кодом).
--   никого рядом  — чистит ружьё, проверяет прицел, облокачивается, тянется
--   подошёл       — здоровается (не чаще раза в 25 с) и смотрит на игрока
--   меню открыто  — слушает, рассказывает, показывает ружьё и стену
--   купил / не хватило / закрыл меню — радуется, разводит руками, прощается
-- Всё видит только свой игрок: суставы двигаются на клиенте.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")

local Moves = require(ReplicatedStorage:WaitForChild("KeeperMoves"))
local kit = ReplicatedStorage:WaitForChild("MerchantKit")
local player = Players.LocalPlayer

local NEAR, FAR = 14, 170
local GREET_EVERY = 25
local BLEND = 0.35
local JOINTS = { "RootJoint", "Neck", "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip" }

-- ⚠️ В лобби включён StreamingEnabled: детали доезжают не сразу, ждём без потолка.
local model = workspace:WaitForChild("ArsenalKeeper", math.huge)
local root = model:WaitForChild("HumanoidRootPart", math.huge)
local torso = model:WaitForChild("Torso", math.huge)
local motors = {}
for _, name in ipairs(JOINTS) do
	motors[name] = (name == "RootJoint" and root or torso):WaitForChild(name, math.huge)
end
local facePlate = model:WaitForChild("FacePlate", math.huge)
local rag = model:WaitForChild("Rag", math.huge)
local rifle = model:WaitForChild("Rifle", math.huge)
local rifleMid = CFrame.new(rifle:GetAttribute("Mid") or Vector3.zero)
local floor = root.CFrame * CFrame.new(0, -3, 0)   -- точка на полу, лицом в -Z

---------------------------------------------------------------- лицо
local faces, list = {}, {}
for _, v in ipairs(model:WaitForChild("FaceTextures", math.huge):GetChildren()) do
	faces[v.Name] = v.Value
	table.insert(list, v.Value)
end
-- картинки грузим заранее, иначе при первой смене лицо мигнёт пустым
task.spawn(function() pcall(ContentProvider.PreloadAsync, ContentProvider, list) end)

local shown
local nextBlink = os.clock() + 2
local function setFace(name, now)
	-- кадр _3 — глаза закрыты; моргают только эти три выражения
	if (name == "Idle" or name == "Happy" or name == "Focused") then
		if now > nextBlink + 0.13 then nextBlink = now + 2.5 + math.random() * 3 end
		name ..= now > nextBlink and "_3" or "_0"
	elseif not string.find(name, "_") then
		name ..= "_0"
	end
	if name ~= shown and faces[name] then
		shown = name
		facePlate.TextureID = faces[name]
	end
end

---------------------------------------------------------------- что играть
local queue = {}
local cur, startAt = "Polish", os.clock()
local curKind = "idle"
local from, blendAt          -- поза, из которой переходим
local lastOut
local menuOpen = false
local idle, attend = 0, 0

local function play(name, kind, now)
	from, blendAt = lastOut, now
	cur, curKind, startAt = name, kind, now
end
local function push(name, kind)
	if kind == "react" then table.insert(queue, 1, { name, kind }) else table.insert(queue, { name, kind }) end
	while #queue > 3 do table.remove(queue) end
	-- покупку не перебивает прощание; остальное обрываем сразу
	if curKind ~= "react" or kind == "react" then startAt = -math.huge end
end
local function nextClip(now)
	local item = table.remove(queue, 1)
	if item then
		play(item[1], item[2], now)
	elseif menuOpen then
		attend = attend % #Moves.ATTEND + 1
		play(Moves.ATTEND[attend], "attend", now)
	else
		idle = idle % #Moves.IDLE + 1
		play(Moves.IDLE[idle], "idle", now)
	end
end

local lastGreet = -math.huge
local function greet(now)
	if now - lastGreet < GREET_EVERY then return end
	lastGreet = now
	push("Greet", "greet")
end
kit:WaitForChild("MenuSignal").Event:Connect(function(kind)
	if kind == "Open" and not menuOpen then
		menuOpen = true
		attend = 0
		greet(os.clock())
		if curKind == "idle" then startAt = -math.huge end
	elseif kind == "Close" and menuOpen then
		menuOpen = false
		push("Farewell", "farewell")
	end
end)
kit:WaitForChild("ShopSignal").OnClientEvent:Connect(function(kind)
	if kind == "Purchase" then push("Sold", "react")
	elseif kind == "Decline" then push("NoMoney", "react") end
end)

---------------------------------------------------------------- кадр
local lookP, lookY, lookW = 0, 0, 0
local wasNear = false

RunService.PreSimulation:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not model.Parent or not cam or (cam.CFrame.Position - root.Position).Magnitude > FAR then return end
	local now = os.clock()

	-- взгляд на игрока: он впереди и недалеко
	local char = player.Character
	local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	local wantW = 0
	if head then
		local v = floor:PointToObjectSpace(head.Position) - Vector3.new(0, 4.5, 0)
		local dist = v.Magnitude
		if dist < 32 and v.Z < -0.5 then
			wantW = 1
			local yaw = math.clamp(math.deg(math.atan2(-v.X, -v.Z)), -55, 55)
			local pitch = math.clamp(math.deg(math.atan2(v.Y, math.sqrt(v.X * v.X + v.Z * v.Z))), -25, 25)
			local k = math.min(1, dt * 7)
			lookP += (pitch - lookP) * k
			lookY += (yaw - lookY) * k
		end
		local near = dist < NEAR and v.Z < 0
		if near and not wasNear and not menuOpen then greet(now) end
		wasNear = near
	end
	lookW += (wantW - lookW) * math.min(1, dt * 4)

	if now - startAt >= Moves.clips[cur].len then nextClip(now) end
	local out = Moves.pose(cur, now - startAt, lookP * lookW, lookY * lookW)
	if from then
		local k = (now - blendAt) / BLEND
		if k < 1 then out = Moves.blend(from, out, Moves.sm(k)) else from = nil end
	end
	lastOut = out

	for name, place in pairs(Moves.places(out)) do
		local m = motors[name]
		m.Transform = m.C0:Inverse() * place * m.C1
	end
	rifle.CFrame = floor * out.gun * rifleMid
	rag.LocalTransparencyModifier = out.rag and 0 or 1
	setFace(out.face, now)
end)
