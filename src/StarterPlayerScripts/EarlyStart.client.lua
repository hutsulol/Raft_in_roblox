--------------------------------------------------------------------
-- EarlyStart (клиент): табличка цели над прессом, выбор клетки сверху и сцена
-- освобождённого с чемоданом. Все решения принимает EarlyStart.server.
--------------------------------------------------------------------
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local E = require(RS:WaitForChild("EarlyStart"))
if not E.ENABLED then return end
local Scene = require(RS:WaitForChild("CaptiveScene"))
local Suitcase = require(RS:WaitForChild("CaptiveSuitcase"))
local Rig = require(RS:WaitForChild("FishingRig"))
local Face = require(RS:WaitForChild("CharacterFace"))
local player = Players.LocalPlayer
local evt = RS:WaitForChild("EarlyStartEvent")
local call = RS:WaitForChild("EarlyStartCall")
local V = Vector3.new

local FONT = Enum.Font.GothamBlack   -- во FredokaOne нет русских букв
local Prompts = game:GetService("ProximityPromptService")
local NAVY, SKY, GREEN, GOLD = Color3.fromHex("0F2F4F"), Color3.fromHex("4FC3F7"), Color3.fromHex("49D36B"), Color3.fromHex("FFD34D")
local WHITE = Color3.new(1, 1, 1)

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) return o end
local function border(o, c, t)
	new("UIStroke", { Color = c, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
	return o
end
local function label(props, parent)
	local base = { BackgroundTransparency = 1, Font = FONT, TextColor3 = WHITE, TextScaled = true }
	for k, v in pairs(props) do base[k] = v end
	return new("TextLabel", base, parent)
end
local function notify(title, body)
	if typeof(_G.Notify) == "function" then _G.Notify({ title = title, body = body or "", type = "info" }) end
end
local function raftNow()
	local raft = workspace:FindFirstChild("Raft")
	return raft and raft.PrimaryPart and raft or nil
end

-- ═══ экран сцены: затемнение, заголовок ═══
local gui = new("ScreenGui", { Name = "EarlyStartGui", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 60, Enabled = false }, player:WaitForChild("PlayerGui"))
local black = new("Frame", { Name = "Fade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 50 }, gui)
local head = new("Frame", { Name = "Head", AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 24),
	Size = UDim2.new(.62, 0, .13, 0), BackgroundTransparency = 1, Visible = false }, gui)
new("UISizeConstraint", { MaxSize = Vector2.new(620, 92), MinSize = Vector2.new(260, 58) }, head)
local headTitle = label({ Position = UDim2.fromScale(.04, .1), Size = UDim2.fromScale(.92, .46) }, head)
local headBody = label({ Position = UDim2.fromScale(.04, .58), Size = UDim2.fromScale(.92, .32) }, head)
-- без панели: текст лежит прямо на картинке и держится на тёмной обводке
for _, l in ipairs({ headTitle, headBody }) do
	new("UIStroke", { Thickness = 2.5, Color = Color3.fromHex("0B2238"), Transparency = .15 }, l)
end
local cancel = border(round(new("TextButton", { Name = "Cancel", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24),
	Size = UDim2.fromOffset(150, 52), BackgroundColor3 = Color3.fromHex("E4574D"), Font = FONT, Text = "Отмена", TextSize = 24,
	TextColor3 = WHITE, Visible = false }, gui), 16), WHITE, 2)

local function fade(to, sec)
	local t = TweenService:Create(black, TweenInfo.new(sec), { BackgroundTransparency = to })
	t:Play()
	t.Completed:Wait()
end

-- ═══ захват экрана: HUD спрятан, игрок стоит, камера наша ═══
local held = nil
local function hold(keep)
	if held then return end
	local cam = workspace.CurrentCamera
	local eye = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	held = { hidden = {}, fov = cam.FieldOfView, type = cam.CameraType, keep = keep or {}, prev = _G.CutsceneScreenGui,
		prompts = Prompts.Enabled, view = eye and CFrame.new(eye.Position):ToObjectSpace(cam.CFrame) }
	Prompts.Enabled = false   -- «Загрузить сырьё» висело поверх клеток
	-- HUD включает свои экраны и сам (плашка задания, таблички): пока сцена идёт, гасим и их
	held.watch = RunService.Heartbeat:Connect(function()
		for _, g in ipairs(player.PlayerGui:GetChildren()) do
			if g ~= gui and g.Enabled and not held.keep[g.Name] and (g:IsA("ScreenGui") or g:IsA("BillboardGui")) then
				g.Enabled = false
				held.hidden[g] = true
			end
		end
	end)
	for _, g in ipairs(player.PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g.Enabled and g ~= gui and not held.keep[g.Name] then
			g.Enabled = false
			held.hidden[g] = true
		end
	end
	gui.Enabled = true
	_G.CutsceneScreenGui = gui   -- кнопки HUD сами прячутся, пока экран включён
	cam.CameraType = Enum.CameraType.Scriptable
	CAS:BindActionAtPriority("EarlyStartBlock", function() return Enum.ContextActionResult.Sink end, false, 3000,
		Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward, Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump)
end
local function release()
	local h = held
	if not h then return end
	held = nil
	h.watch:Disconnect()
	Prompts.Enabled = h.prompts
	RunService:UnbindFromRenderStep("EarlyStartCamera")
	CAS:UnbindAction("EarlyStartBlock")
	for g in pairs(h.hidden) do if g.Parent then g.Enabled = true end end
	_G.CutsceneScreenGui = h.prev
	head.Visible, cancel.Visible = false, false
	black.BackgroundTransparency = 1
	gui.Enabled = false
	local cam = workspace.CurrentCamera
	-- обычная камера продолжает с того же взгляда, что был до сцены, а не сверху вниз
	local eye = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if eye and h.view then
		cam.CFrame = CFrame.new(eye.Position) * h.view
		cam.Focus = CFrame.new(eye.Position)
	end
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = h.fov
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then cam.CameraSubject = hum end
end
local function dead()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return not hum or hum.Health <= 0
end

-- ═══ выбор клетки сверху ═══
-- pick(cells, title, body, canCancel, onPick) → true, если клетка поставлена.
-- onPick(gx, gz) → ok, why. Камера уже должна быть захвачена (hold).
local function pick(cells, title, body, canCancel, onPick, alive)
	local raft = raftNow()
	if not raft or #cells == 0 then return false, "Нет свободных клеток" end
	local primary = raft.PrimaryPart
	local rest = primary:GetAttribute("RestCFrame") or primary.CFrame
	local turn = rest.Rotation:Inverse() * CFrame.Angles(0, primary:GetAttribute("RestYaw") or 0, 0)
	-- рамка клеток в осях сетки: из неё центр и размах камеры
	local lo, hi = V(1, 0, 1) * math.huge, V(1, 0, 1) * -math.huge
	local folder = new("Folder", { Name = "EarlyStartCells" }, workspace)
	local list = {}
	for _, c in ipairs(cells) do
		local g = turn:PointToObjectSpace(c.pos)
		lo, hi = V(math.min(lo.X, g.X), g.Y, math.min(lo.Z, g.Z)), V(math.max(hi.X, g.X), g.Y, math.max(hi.Z, g.Z))
		local p = new("Part", { Name = "Cell", Size = V(9.2, .5, 9.2), Anchored = true, CanCollide = false, CanQuery = false,
			CanTouch = false, Material = Enum.Material.Neon, Color = GREEN, Transparency = .55, CastShadow = false }, folder)
		local box = new("SelectionBox", { Adornee = p, Color3 = WHITE, LineThickness = .09, Transparency = .1 }, p)
		table.insert(list, { part = p, box = box, gx = c.gx, gz = c.gz, grid = g })
	end
	local mid = (lo + hi) / 2
	local half = math.max(hi.X - lo.X, hi.Z - lo.Z) / 2 + 5
	headTitle.Text, headBody.Text = title, body
	head.Visible, cancel.Visible = true, canCancel == true

	local cam = workspace.CurrentCamera
	local hover, chosen, stop, sending = nil, nil, false, false
	local function at(x, y)
		local ray = cam:ViewportPointToRay(x, y)
		local plane = primary.CFrame * turn * CFrame.new(mid)
		local o, d = plane:PointToObjectSpace(ray.Origin), plane:VectorToObjectSpace(ray.Direction)
		if math.abs(d.Y) < 1e-4 then return nil end
		local hit = o - d * (o.Y / d.Y) + mid
		for i, c in ipairs(list) do
			if math.abs(c.grid.X - hit.X) <= 5 and math.abs(c.grid.Z - hit.Z) <= 5 then return i end
		end
		return nil
	end
	local t0 = os.clock()
	RunService:BindToRenderStep("EarlyStartCamera", Enum.RenderPriority.Camera.Value + 5, function()
		if not primary.Parent then stop = true return end
		local base = primary.CFrame * turn
		local size = cam.ViewportSize
		local pos, look, fov = Scene.topCam(half, size.X / math.max(size.Y, 1))
		-- камера держит рыскание плота, но не качку: иначе вид сверху укачивает
		local f = base.LookVector
		local flat = CFrame.lookAlong((base * CFrame.new(mid)).Position, V(f.X, 0, f.Z).Unit)
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt((flat * CFrame.new(pos)).Position, (flat * CFrame.new(look)).Position, flat.LookVector)
		cam.FieldOfView = fov
		local k = .5 + .5 * math.sin((os.clock() - t0) * 4)
		for i, c in ipairs(list) do
			local on = i == hover
			c.part.CFrame = base * CFrame.new(c.grid + V(0, on and .7 or .25, 0))
			c.part.Color = on and GOLD or GREEN
			c.part.Transparency = on and .2 or .45 + .25 * k
		end
	end)
	local links = {
		UIS.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				local m = UIS:GetMouseLocation()
				hover = at(m.X, m.Y)
			end
		end),
		UIS.InputBegan:Connect(function(input, taken)
			if taken or sending then return end
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 then
				local m = UIS:GetMouseLocation()
				chosen = at(m.X, m.Y)
			elseif input.KeyCode == Enum.KeyCode.DPadRight or input.KeyCode == Enum.KeyCode.DPadLeft then
				hover = ((hover or 0) + (input.KeyCode == Enum.KeyCode.DPadRight and 0 or -2)) % #list + 1
			elseif input.KeyCode == Enum.KeyCode.ButtonA then
				chosen = hover
			elseif input.KeyCode == Enum.KeyCode.ButtonB and canCancel then
				stop = true
			end
		end),
		UIS.TouchTapInWorld:Connect(function(pos, taken)
			if taken or sending then return end
			-- TouchTapInWorld даёт точку без полосы сверху, лучу нужна полная
			local inset = game:GetService("GuiService"):GetGuiInset()
			chosen = at(pos.X + inset.X, pos.Y + inset.Y)
			hover = chosen
		end),
		cancel.Activated:Connect(function() if canCancel then stop = true end end),
	}
	local done, why = false, nil
	while not stop and not done do
		task.wait()
		if dead() or (alive and not alive()) then break end
		if chosen then
			local c = list[chosen]
			chosen, sending = nil, true
			headBody.Text = "Ставим…"
			local ok, res, reason = pcall(onPick, c.gx, c.gz)
			sending = false
			done, why = ok and res == true, ok and reason or nil
			if not done then headBody.Text = why or "Не получилось, выбери другую клетку" end
		end
	end
	for _, l in ipairs(links) do l:Disconnect() end
	folder:Destroy()
	head.Visible, cancel.Visible = false, false
	return done, why
end

-- ═══ табличка цели над прессом ═══
local board = new("BillboardGui", { Name = "EarlyGoalBoard", ResetOnSpawn = false, Size = UDim2.fromOffset(236, 96),   -- в пикселях: у самой камеры табличка в студах закрывала весь экран
	StudsOffsetWorldSpace = V(0, 8.2, 0), AlwaysOnTop = true, MaxDistance = 70, LightInfluence = 0, Enabled = false }, player.PlayerGui)
local card = border(round(new("Frame", { Size = UDim2.fromScale(.96, .94), Position = UDim2.fromScale(.02, .03), BackgroundColor3 = NAVY,
	BackgroundTransparency = .08 }, board), 16), SKY, 3)
local goalName = label({ Position = UDim2.fromScale(.05, .06), Size = UDim2.fromScale(.9, .32) }, card)
local goalHint = label({ Position = UDim2.fromScale(.05, .39), Size = UDim2.fromScale(.9, .19), TextColor3 = Color3.fromHex("CFEBFF") }, card)
local bar = round(new("Frame", { Position = UDim2.fromScale(.05, .64), Size = UDim2.fromScale(.9, .27), BackgroundColor3 = Color3.fromHex("0A1F36") }, card), 12)
local fill = round(new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = GOLD }, bar), 12)
local barText = label({ Position = UDim2.fromScale(.03, .1), Size = UDim2.fromScale(.94, .8), ZIndex = 3 }, bar)
new("UIStroke", { Color = NAVY, Thickness = 2 }, barText)
local prompt = new("ProximityPrompt", { Name = "EarlyGoalPrompt", KeyboardKeyCode = Enum.KeyCode.F, GamepadKeyCode = Enum.KeyCode.ButtonY,
	ActionText = "Купить", RequiresLineOfSight = false, HoldDuration = .25, MaxActivationDistance = 9, UIOffset = Vector2.new(0, -44), Enabled = false })

local goal, busy = nil, false
local function money() return player:GetAttribute("Pirate") or 0 end
local function paint()
	goal = E.byId[workspace:GetAttribute(E.GOAL_ATTR) or ""]
	board.Enabled = goal ~= nil and not held and board.Adornee ~= nil
	if not goal then prompt.Enabled = false return end
	goalName.Text, goalHint.Text = goal.name, goal.hint
	bar.Visible = goal.price ~= nil
	local ready = goal.price ~= nil and money() >= goal.price
	if goal.price then
		TweenService:Create(fill, TweenInfo.new(.3), { Size = UDim2.fromScale(math.clamp(money() / goal.price, 0, 1), 1),
			BackgroundColor3 = ready and GREEN or GOLD }):Play()
		barText.Text = ready and ("Купить за %d"):format(goal.price) or ("%d / %d монет"):format(math.min(money(), goal.price), goal.price)
	end
	prompt.ObjectText = goal.price and ("%s, %d монет"):format(goal.name, goal.price) or ""
	prompt.Enabled = ready and not busy and not held
end
player:GetAttributeChangedSignal("Pirate"):Connect(paint)
workspace:GetAttributeChangedSignal(E.GOAL_ATTR):Connect(paint)
task.spawn(function()
	while true do
		local raft = raftNow()
		local mill = raft and raft:FindFirstChild("TideMill")
		local intake = mill and mill.PrimaryPart and mill.PrimaryPart:FindFirstChild("Intake")
		if intake and prompt.Parent ~= intake then
			prompt.Parent = intake
			board.Adornee = mill.PrimaryPart
		end
		paint()
		task.wait(1)
	end
end)

-- вверху экрана часы и кнопки Roblox: табличка съезжает под них, а не ложится поверх
RunService.RenderStepped:Connect(function()
	local camera, mill = workspace.CurrentCamera, board.Adornee
	if not board.Enabled or not camera or not mill then return end
	local at = camera:WorldToViewportPoint(mill.Position + board.StudsOffsetWorldSpace)
	local low = 160
	local down = at.Z > 0 and at.Y > -48 and at.Y < low and low - at.Y or 0
	board.SizeOffset = Vector2.new(0, -down / 96)
end)

prompt.Triggered:Connect(function()
	if busy or held or not goal or not goal.price then return end
	busy = true
	paint()
	local g = goal
	local ok, err = pcall(function()
		if g.kind ~= "net" then
			local done, why = call:InvokeServer("buy", g.id)
			notify(done and ("Куплено: " .. g.name) or (why or "Не получилось"), done and "Постройка в панели инструментов, поставь её на плот" or "")
			return
		end
		local cells = call:InvokeServer("cells", "net")
		hold()
		black.BackgroundTransparency = 1
		local done, why = pick(cells or {}, "Куда поставить сеть?", "Нажми на зелёную клетку", true, function(gx, gz)
			return call:InvokeServer("buy", g.id, gx, gz)
		end)
		release()
		if done then notify("Готово: " .. g.name, g.hint) elseif why then notify(why) end
	end)
	if not ok then warn("[Новое начало] покупка: " .. tostring(err)) release() end
	busy = false
	paint()
end)

-- ═══ освобождённый с чемоданом ═══
local aborted = false
local function say(key)
	if typeof(_G.StartLocalDialogue) ~= "function" then return end
	pcall(_G.StartLocalDialogue, key, true)
	local t0 = os.clock()
	task.wait(.3)
	while typeof(_G.DialogueCurrentKey) == "function" and _G.DialogueCurrentKey() ~= nil and os.clock() - t0 < 60 do
		if aborted or dead() then return end
		task.wait(.05)
	end
end

-- место на палубе перед игроком: пол под ногами и свободно в рост человека.
-- Отдаёт место в осях PrimaryPart: плот движется, сцена едет вместе с ним.
local function stage(raft, root)
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { raft }
	local look = root.CFrame.LookVector
	local fwd = CFrame.lookAlong(root.Position, V(look.X, 0, look.Z).Unit)
	local best = nil
	for _, dist in ipairs({ 7, 5.5, 9 }) do
		for _, deg in ipairs({ 0, 35, -35, 70, -70, 110, -110, 150, -150, 180 }) do
			local p = (fwd * CFrame.Angles(0, math.rad(deg), 0) * CFrame.new(0, 0, -dist)).Position
			local hit = workspace:Raycast(p + V(0, 3, 0), V(0, -14, 0), ray)
			if hit and hit.Normal.Y > .9 then
				local face = CFrame.lookAt(hit.Position, V(root.Position.X, hit.Position.Y, root.Position.Z))
				best = best or face
				local over = OverlapParams.new()
				over.FilterDescendantsInstances = { player.Character }
				if #workspace:GetPartBoundsInBox(face * CFrame.new(0, 3.4, -1.6), V(4.4, 5, 5), over) == 0 then
					return raft.PrimaryPart.CFrame:ToObjectSpace(face)
				end
			end
		end
	end
	return best and raft.PrimaryPart.CFrame:ToObjectSpace(best)
end

local function captiveModel()
	local folder = RS:FindFirstChild("MarineModels")
	local src = folder and folder:FindFirstChild("Captive")
	if not src then return nil end
	local m = src:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d.Name == "Shackle_L" or d.Name == "Shackle_R" then d:Destroy() end
	end
	local root = m:FindFirstChild("HumanoidRootPart")
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
		end
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
	m.PrimaryPart = root
	m.Name = "CaptiveGuest"
	return m
end

local function play(key)
	local raft, char = raftNow(), player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local man = captiveModel()
	local place = raft and root and stage(raft, root)
	if not raft or not root then evt:FireServer("cancel") return end
	aborted = false
	hold({ DialogueGui = true, DialoguePortraitShelf = true })
	if typeof(_G.DialogueScene) == "function" then _G.DialogueScene(true, { "CaptiveFollows" }) end
	gui.DisplayOrder = 39   -- реплика выше затемнения сцены
	fade(0, .5)
	local rig = man and Rig.attach(man)
	local case = Suitcase.build()
	if place and rig then
		local primary = raft.PrimaryPart
		local cam = workspace.CurrentCamera
		man.Parent, case.Parent = workspace, workspace
		Face.Set(man, "Tired")
		local hand = Rig.hand(man, "Right")
		local phase, t0, mood = "walk", os.clock(), "Tired"
		local line, lineAt = 1, nil   -- реплика на экране и когда она началась
		local function to(name) phase, t0 = name, os.clock() end
		local function feel(name) if mood ~= name then mood = name Face.Set(man, name) end end
		RunService:BindToRenderStep("EarlyStartCamera", Enum.RenderPriority.Camera.Value + 5, function(dt)
			if not primary.Parent then return end
			local t = os.clock() - t0
			local base = primary.CFrame * place
			local pose, left, down, open, out = nil, 0, 0, 0, 0
			local eye, look, fov
			if phase == "walk" then
				pose, left = Scene.walk(t)
				eye, look, fov = Scene.walkCam(t)
			elseif phase == "talk" then
				local shown, index = nil, 0
				if typeof(_G.DialogueCurrentKey) == "function" then shown, index = _G.DialogueCurrentKey() end
				if shown == key and index and index >= 1 and (not lineAt or index ~= line) then
					line, lineAt = index, os.clock()
				end
				pose = Scene.talk(os.clock() - (lineAt or t0), math.clamp(line, 1, 3))
				eye, look, fov = Scene.talkCam(t)
				feel("Happy")
			else
				pose, down, open, out = Scene.unpack(t)
				eye, look, fov = Scene.unpackCam(t)
				feel(out > .3 and "Happy" or "Focused")
			end
			man.PrimaryPart.CFrame = base * CFrame.new(0, 3, left)
			rig:apply(pose, dt)
			-- чемодан: ручка в кулаке, потом плавно на палубу
			local grip = hand.CFrame * CFrame.new(0, -hand.Size.Y * .5 - .1, 0)
			local inHand = CFrame.new(grip.Position) * base.Rotation * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, -.36, 1.03)
			Suitcase.pose(case, inHand:Lerp(base * Scene.CASE, down), open, out)
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(base:PointToWorldSpace(eye), base:PointToWorldSpace(look))
			cam.FieldOfView = fov
		end)
		task.wait(.2)
		fade(1, .5)
		task.wait(math.max(0, Scene.WALK - .7))
		to("talk")
		say(key)
		if not aborted and not dead() then
			to("unpack")
			task.wait(Scene.UNPACK - .6)
		end
		fade(0, .6)
		RunService:UnbindFromRenderStep("EarlyStartCamera")
	else
		warn("[Новое начало] модели освобождённого или места для сцены нет, сразу выбор клетки")
		if man then say(key) end
	end
	if man then man:Destroy() end
	case:Destroy()

	local spotAt = nil
	local placed = false
	if not aborted and not dead() then
		local cells = call:InvokeServer("cells", "gift") or {}
		task.spawn(function() task.wait(.15) fade(1, .6) end)
		placed = pick(cells, "Где он будет рыбачить?", "Выбери свободную клетку у плота", false, function(gx, gz)
			for _, c in ipairs(cells) do if c.gx == gx and c.gz == gz then spotAt = c.pos end end
			return call:InvokeServer("place", gx, gz)
		end, function() return not aborted end)
	end
	if placed and spotAt then
		-- показать новое место: клетка, станция и сам рыбак за работой
		fade(0, .35)
		RunService:UnbindFromRenderStep("EarlyStartCamera")
		local primary = raft.PrimaryPart
		local cam = workspace.CurrentCamera
		local t0 = os.clock()
		RunService:BindToRenderStep("EarlyStartCamera", Enum.RenderPriority.Camera.Value + 5, function()
			if not primary.Parent then return end
			local at = primary.CFrame:PointToWorldSpace(spotAt)
			local mid = V(primary.Position.X, at.Y, primary.Position.Z)
			local side = CFrame.lookAt(at, mid) * CFrame.Angles(0, math.rad(38 + (os.clock() - t0) * 4), 0)
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt((side * CFrame.new(0, 9, -17)).Position, at + V(0, 3, 0))
			cam.FieldOfView = 50
		end)
		headTitle.Text, headBody.Text = "Рыбак за работой", "Открыты команда и карта островов"
		head.AnchorPoint, head.Position = Vector2.new(.5, 1), UDim2.new(.5, 0, 1, -28)   -- сверху табличка здания
		head.Visible = true
		fade(1, .4)
		task.wait(4.2)
		fade(0, .35)
	end
	release()
	head.AnchorPoint, head.Position = Vector2.new(.5, 0), UDim2.new(.5, 0, 0, 24)
	if typeof(_G.DialogueScene) == "function" then _G.DialogueScene(false) end
	gui.DisplayOrder = 60
	if not placed then evt:FireServer("cancel") end
end

evt.OnClientEvent:Connect(function(action, key)
	if action == "scene" then
		-- выбор клетки для сети или другая катсцена: дождёмся конца
		while held or (_G.CutsceneScreenGui and _G.CutsceneScreenGui.Enabled) do task.wait(.2) end
		local ok, err = pcall(play, key)
		if not ok then
			warn("[Новое начало] сцена: " .. tostring(err))
			RunService:UnbindFromRenderStep("EarlyStartCamera")
			release()
			if typeof(_G.DialogueScene) == "function" then _G.DialogueScene(false) end
			evt:FireServer("cancel")
		end
	elseif action == "close" then
		aborted = true
	elseif action == "open" then
		notify("Открыто: команда и карта островов", "Рыбак приносит монеты за улов")
	end
end)
