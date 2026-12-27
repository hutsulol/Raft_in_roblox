-- Quest HUD presentation. Gameplay, hints and reward payout remain in their controllers.
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Presentation = {}
local headshots = {}
local nextCameraId = 0
local WHITE, GOLD = Color3.new(1, 1, 1), Color3.fromRGB(255, 210, 58)
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function stroke(o, color, width)
	return make("UIStroke", {Color = color or Color3.new(), Thickness = width or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
local function corner(o, radius)
	make("UICorner", {CornerRadius = UDim.new(0, radius)}, o)
end
local function label(parent, text, x, y, w, h, size, color)
	local o = make("TextLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h), Font = Enum.Font.GothamBlack, Text = text,
		TextSize = size, TextColor3 = color or WHITE, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd}, parent)
	make("UIStroke", {Color = Color3.new(), Thickness = size < 15 and 0.8 or 1.7}, o)
	return o
end
local function tween(o, seconds, props, style)
	local t = TweenService:Create(o, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out), props)
	t:Play()
	return t
end
local function cutscene()
	local camera = workspace.CurrentCamera
	return not camera or camera.CameraType == Enum.CameraType.Scriptable
		or workspace:GetAttribute("PoisonCoveCutscenePlaying") or _G.CutsceneScreenGui ~= nil
end
local fades = setmetatable({}, {__mode = "k"})
local function fadeGroup(group, alpha, seconds)
	for _, running in ipairs(fades[group] or {}) do running:Cancel() end
	fades[group] = {}
	for _, o in ipairs(group:GetDescendants()) do
		local props = {}
			if o:IsA("GuiObject") then props.BackgroundTransparency = o.BackgroundTransparency end
			if o:IsA("TextLabel") or o:IsA("TextButton") then props.TextTransparency = o.TextTransparency end
			if o:IsA("ImageLabel") then props.ImageTransparency = o.ImageTransparency end
			if o:IsA("UIStroke") then props.Transparency = o.Transparency end
		-- Keep baselines on the instances, including decorative objects without
		-- Lua references, so garbage collection cannot erase their fade state.
		for key, value in pairs(props) do
			local attribute = "QuestBase" .. key
			local baseline = o:GetAttribute(attribute)
			if baseline == nil then o:SetAttribute(attribute, value) else props[key] = baseline end
		end
		local target = {}
		for key, value in pairs(props) do target[key] = value + (1 - value) * alpha end
		if seconds == 0 then
			for key, value in pairs(target) do o[key] = value end
		elseif next(target) then
			table.insert(fades[group], tween(o, seconds, target))
		end
	end
end

-- Квесты без заставки «Новое задание»: трекер просто показывает их сразу.
-- Первый квест активен с первой секунды забега (владелец, 2026-11-24).
Presentation.NO_INTRO = { onboarding_logs = true }

function Presentation.new(player)
	local self = setmetatable({seen = {}, failureSerial = 0, introSerial = 0}, {__index = Presentation})
	self.player = player
	self.screen = make("ScreenGui", {Name = "QuestTrackerGui", ResetOnSpawn = false,
		IgnoreGuiInset = false, DisplayOrder = 80, Enabled = false}, player:WaitForChild("PlayerGui"))
	self.root = make("Frame", {Name = "Tracker", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(18, 20), Size = UDim2.fromOffset(264, 72)}, self.screen)
	self.content = make("Frame", {Name = "Content", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8,4), Size = UDim2.new(1,-16,1,-12)}, self.root)
	self.giverPortrait = make("ImageLabel", {Name = "QuestGiver", Position = UDim2.fromOffset(0, -2),
		Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Color3.fromRGB(29, 66, 102),
		BorderSizePixel = 0, Image = "", ScaleType = Enum.ScaleType.Crop}, self.content)
	corner(self.giverPortrait, 14)
	stroke(self.giverPortrait, Color3.fromRGB(74, 144, 220), 1.5)
	self.giverPlaceholder = label(self.giverPortrait, "☻", 0, 0, 28, 28, 20, Color3.fromRGB(127, 192, 255))
	self.giverPlaceholder.TextXAlignment = Enum.TextXAlignment.Center
	self.heading = label(self.content, "", 36, 0, 176, 28, 16)
	self.heading:FindFirstChildOfClass("UIStroke").Thickness = 0.6
	local diamond = make("Frame", {Name = "ObjectiveDiamond", AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(6, 40), Size = UDim2.fromOffset(7, 7), Rotation = 45,
		BackgroundColor3 = GOLD, BorderSizePixel = 0}, self.content)
	stroke(diamond, Color3.fromRGB(16, 23, 34), 1)
	make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(3, 3), BackgroundColor3 = Color3.fromRGB(32, 66, 78), BorderSizePixel = 0}, diamond)
	self.objective = label(self.content, "", 19, 31, 179, 19, 13)
	self.objective:FindFirstChildOfClass("UIStroke").Thickness = 0.5
	self.helpWrap = make("Frame", {BackgroundTransparency = 1, Position = UDim2.fromOffset(220, 0),
		Size = UDim2.fromOffset(28, 30)}, self.content)
	local shadow = make("Frame", {Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Color3.new(), BorderSizePixel = 0}, self.helpWrap)
	corner(shadow, 8)
	self.glow = make("Frame", {Position = UDim2.fromOffset(-3, -3), Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Color3.fromRGB(70, 170, 255), BackgroundTransparency = 0.8, Visible = false,
		BorderSizePixel = 0}, self.helpWrap)
	corner(self.glow, 10)
	stroke(self.glow, GOLD, 1.5)
	self.help = make("TextButton", {Size = UDim2.fromOffset(28, 28), BackgroundColor3 = WHITE,
		Text = "", TextSize = 19, Font = Enum.Font.GothamBlack, TextColor3 = WHITE,
		AutoButtonColor = true, ZIndex = 2}, self.helpWrap)
	corner(self.help, 8)
	stroke(self.help, Color3.fromRGB(18, 27, 40), 2)
	self.helpGradient = make("UIGradient", {Rotation = 90, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(152, 162, 173)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(100, 111, 126)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(72, 83, 98))})}, self.help)
	local highlight = make("Frame", {Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -8, 0, 1),
		BackgroundColor3 = WHITE, BackgroundTransparency = 0.4, BorderSizePixel = 0, ZIndex = 3}, self.help)
	local innerRim = make("Frame", {Name = "InnerRim", Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4), BackgroundTransparency = 1, ZIndex = 3}, self.help)
	corner(innerRim, 6)
	stroke(innerRim, Color3.fromRGB(181, 231, 255), 1).Transparency = 0.25
	-- Keep the glyph on its own layer: the button's gradient also tints its text.
	self.helpGlyph = make("TextLabel", {Name = "QuestionMark", BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), Text = "?", TextSize = 21, Font = Enum.Font.FredokaOne,
		TextColor3 = WHITE, ZIndex = 4, Active = false}, self.help)
	make("UIStroke", {Color = Color3.fromRGB(22, 50, 76), Thickness = 0.7}, self.helpGlyph)
	-- Progress is independent of the title/failure crossfade. A failed bonus
	-- does not cancel the quest or hide the current objective's progress.
	self.progress = make("Frame", {Name = "Progress", BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1)}, self.root)
	local bar = make("Frame", {Name = "Track", Position = UDim2.fromOffset(8, 59), Size = UDim2.fromOffset(248, 7),
		BackgroundColor3 = Color3.fromRGB(13, 21, 45), BackgroundTransparency = 0.36,
		BorderSizePixel = 0, ClipsDescendants = true}, self.progress)
	corner(bar, 3)
	stroke(bar, Color3.fromRGB(16, 23, 34), 1)
	self.fill = make("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0}, bar)
	make("UIGradient", {Rotation = 90, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(111, 220, 95)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(53, 180, 53)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(31, 122, 36))})}, self.fill)
	self.counter = label(self.progress, "", 211, 35, 45, 19, 12)
	self.counter.TextXAlignment = Enum.TextXAlignment.Right
	self.timer = label(self.content, "", 0, 67, 90, 20, 14, Color3.fromRGB(255, 107, 90))
	self.timer.Visible = false
	self.penalty = label(self.content, "", 0, 65, 244, 19, 11, GOLD)
	self.penalty.Visible = false
	self.penaltyIcon = make("ImageLabel", {BackgroundTransparency = 1, Position = UDim2.fromOffset(80, 2),
		Size = UDim2.fromOffset(15, 15)}, self.penalty)
	self.penaltyValue = label(self.penalty, "", 98, 0, 39, 19, 11, GOLD)
	self.penaltyValue.RichText = true
	local penaltyReason = label(self.penalty, "Условие не выполнено", 141, 0, 107, 28, 9, Color3.fromRGB(213, 221, 218))
	penaltyReason.TextWrapped = true
	penaltyReason.TextTruncate = Enum.TextTruncate.None
	self.failure = make("Frame", {Name = "ConditionFailed", BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), Visible = false}, self.root)
	local badgeShadow = make("Frame", {Position = UDim2.fromOffset(0, 10), Size = UDim2.fromOffset(39, 39),
		BackgroundColor3 = Color3.new(), BorderSizePixel = 0}, self.failure)
	corner(badgeShadow, 20)
	self.badge = make("Frame", {Position = UDim2.fromOffset(0, 6), Size = UDim2.fromOffset(39, 39),
		BackgroundColor3 = Color3.fromRGB(220, 64, 50), BorderSizePixel = 0}, self.failure)
	corner(self.badge, 20)
	stroke(self.badge)
	make("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 162, 112), Color3.fromRGB(171, 35, 30))}, self.badge)
	local inner = make("Frame", {Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(27, 27),
		BackgroundColor3 = Color3.fromRGB(108, 37, 36), BorderSizePixel = 0}, self.badge)
	corner(inner, 15)
	for _, angle in ipairs({45, -45}) do
		local line = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(19, 5), Rotation = angle, BackgroundColor3 = WHITE, BorderSizePixel = 0}, inner)
		corner(line, 2)
	end
	label(self.failure, "Миссия провалена", 49, 4, 195, 25, 17, Color3.fromRGB(255, 169, 132))
	self.reason = label(self.failure, "Вас заметили", 49, 30, 195, 22, 13)
	self.failureLine = make("Frame", {Name = "FailureCountdown", Position = UDim2.fromOffset(49, 56),
		Size = UDim2.fromOffset(134, 3), BackgroundColor3 = WHITE, BorderSizePixel = 0}, self.failure)
	make("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 172, 135),
		Color3.fromRGB(228, 72, 75))}, self.failureLine)
	stroke(self.failureLine, Color3.fromRGB(16, 23, 34), 1)
	self.badgeScale = make("UIScale", {Scale = 1}, self.badge)
	self.updateLayout = require(script.Parent:WaitForChild("QuestHudPlacement")).bind(self.root,self.screen.Parent,264)
	if game:GetService("UserInputService").TouchEnabled then
		self.help = make("TextButton", {Name="HintTouchTarget", BackgroundTransparency=1, Text="",
			Position=UDim2.fromOffset(-10,-10),Size=UDim2.fromOffset(48,48),ZIndex=8},self.helpWrap)
	end
	return self
end

function Presentation:SetGiver(q)
	local portrait = q.giverPortrait
	local userId = tonumber(q.giverUserId) or self.player.UserId
	local key = portrait or tostring(userId)
	if self.giverKey == key then return end
	self.giverKey = key
	self.giverPortrait.Image = portrait or headshots[userId] or ""
	self.giverPlaceholder.Visible = self.giverPortrait.Image == ""
	if portrait or headshots[userId] then return end
	task.spawn(function()
		for attempt = 1, 3 do
			local ok, url, ready = pcall(Players.GetUserThumbnailAsync, Players, userId,
				Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			if ok and ready and url ~= "" then
				headshots[userId] = url
				if self.giverKey == key and self.giverPortrait.Parent then
					self.giverPortrait.Image = url
					self.giverPlaceholder.Visible = false
				end
				return
			end
			if self.giverKey ~= key then return end
			if attempt < 3 then task.wait(1) end
		end
	end)
end

function Presentation:SetHints(on)
	self.help:SetAttribute("HintsEnabled", on == true)
	self.helpGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, on and Color3.fromRGB(134, 220, 255) or Color3.fromRGB(152, 162, 173)),
		ColorSequenceKeypoint.new(0.55, on and Color3.fromRGB(56, 158, 239) or Color3.fromRGB(100, 111, 126)),
		ColorSequenceKeypoint.new(1, on and Color3.fromRGB(36, 106, 200) or Color3.fromRGB(72, 83, 98))})
	self.glow.Visible = on == true
end

function Presentation:StopIntro()
	self.introSerial += 1
	if self.introCleanup then self.introCleanup(); self.introCleanup = nil end
	if self.introGui then self.introGui:Destroy(); self.introGui = nil end
	if self.effect then self.effect:Destroy(); self.effect = nil end
	if self.cameraBinding then RunService:UnbindFromRenderStep(self.cameraBinding); self.cameraBinding = nil end
	self.root.Visible = true
end

function Presentation:Intro(q)
	self:StopIntro()
	--[[ ⚠️ ТРЕКЕР ПРЯЧЕМ, КОГДА ЗАСТАВКА РЕАЛЬНО ПОШЛА, А НЕ КОГДА ВСТАЛА В ОЧЕРЕДЬ.
	     Заставка ждёт конца диалога (до минуты), а трекер прятался сразу: после
	     «Первого дерева» мысль «тут тесно» висела на экране, и карточки
	     «Расширение плота» не было вовсе — игрок не знал, что делать
	     (прогон на телефоне, 2026-11-24). ]]
	local serial = self.introSerial
	task.spawn(function()
		local placement=require(script.Parent:WaitForChild("QuestHudPlacement"))
		-- Let story cutscenes finish before showing a second introduction.
		local deadline = os.clock() + 60
		repeat
			task.wait(0.1)
			if serial ~= self.introSerial or self.questId ~= q.id then return end
		until (not cutscene() and not self.screen.Parent:GetAttribute("RewardRevealBusy")
			and not placement.dialogueActive(self.screen.Parent))
			or (os.clock() > deadline and not placement.dialogueActive(self.screen.Parent))
		if cutscene() or self.screen.Parent:GetAttribute("RewardRevealBusy") then
			self.root.Visible = true
			return
		end
		local Intro = require(script.Parent:WaitForChild("QuestIntro"))
		self.root.Visible = false
		self.introCleanup, self.introGui = Intro.play(self.player, q, function(retry)
			if serial ~= self.introSerial then return end
			if retry then self:Intro(q) else self:StopIntro() end
		end)
	end)
end

function Presentation:Render(q)
	local changed = self.questId ~= (q and q.id)
	if changed then
		self.failureSerial += 1
		if self.failureCountdown then self.failureCountdown:Cancel() end
		self.progress.Visible = true
		self.failure.Visible = false
		self.content.Visible = true
		fadeGroup(self.content, 0, 0)
		self:StopIntro()
	end
	self.questId = q and q.id
	if not q then return end
	self.heading.Text = q.title or q.id
	self:SetGiver(q)
	local rw = q.reward or {}
	local half = rw.originalCount ~= nil
	self.penalty.Visible = half
	self.penalty.Text = half and "Награда ×½" or ""
	self.penaltyIcon.Image = rw.icon or ""
	self.penaltyValue.Text = half and string.format("<s>%s</s> → %s", rw.originalCount, rw.count) or ""
	self.timer.Position = UDim2.fromOffset(0, half and 88 or 67)
	local timed = q.kind == "challenge" and q.startedAt and q.secondsRemaining and not q.rewardPending
	self.root.Size = UDim2.fromOffset(264, (half and 100 or 72) + (timed and 24 or 0))
	self.screen:SetAttribute("TrackerHeight", (half and 104 or 76) + (timed and 24 or 0))
	if not self.seen[q.id] then
		self.seen[q.id] = true
		if not q.completed and not q.rewardPending and not half and not Presentation.NO_INTRO[q.id] then
			self:Intro(q)
		end
	end
end

function Presentation:Failure(reason)
	self:StopIntro()
	self.failureSerial += 1
	local serial = self.failureSerial
	if self.failureCountdown then self.failureCountdown:Cancel() end
	self.failureLine.Size = UDim2.fromOffset(134, 3)
	self.reason.Text = reason or "Вас заметили"
	-- Приглушённый удар и две ноты вниз: награда урезана, но квест продолжается.
	require(script.Parent:WaitForChild("QuestSounds")).play("Quest_Detected", 1)
	fadeGroup(self.content, 1, 0.15)
	fadeGroup(self.failure, 1, 0)
	task.delay(0.15, function()
		if self.failureSerial ~= serial then return end
		self.content.Visible = false
		self.progress.Visible = false
		self.failure.Visible = true
		fadeGroup(self.failure, 0, 0.18)
		self.failure.Position = UDim2.fromOffset(0, 8)
		tween(self.failure, 0.32, {Position = UDim2.fromOffset(0, 0)})
		self.badgeScale.Scale = 0.65
		self.badge.Rotation = -14
		tween(self.badgeScale, 0.3, {Scale = 1.12}, Enum.EasingStyle.Back)
		tween(self.badge, 0.3, {Rotation = 5})
		self.failureCountdown = TweenService:Create(self.failureLine,
			TweenInfo.new(3.35, Enum.EasingStyle.Linear), {Size = UDim2.fromOffset(0, 3)})
		self.failureCountdown:Play()
		task.delay(0.3, function()
			if self.failureSerial ~= serial then return end
			tween(self.badgeScale, 0.18, {Scale = 1})
			tween(self.badge, 0.18, {Rotation = 0})
		end)
	end)
	task.delay(3.5, function()
		if self.failureSerial ~= serial then return end
		fadeGroup(self.failure, 1, 0.18)
		task.delay(0.18, function()
			if self.failureSerial ~= serial then return end
			self.failure.Visible = false
			self.content.Visible = true
			self.progress.Visible = true
			fadeGroup(self.content, 0, 0.2)
			self.content.Position = UDim2.fromOffset(8, 9)
			tween(self.content, 0.2, {Position = UDim2.fromOffset(8, 4)})
		end)
	end)
end

return Presentation
