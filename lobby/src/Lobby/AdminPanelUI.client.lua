--------------------------------------------------------------------
-- AdminPanelUI.client.lua (лобби)
-- Панель админа: сброс баланса «Pirate» и сброс уровней прокачки.
-- Видна только админам (Config.ADMIN_USER_IDS или владелец плейса);
-- права дополнительно проверяет сервер (AdminService).
--------------------------------------------------------------------

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")

local Config      = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local adminRemote = ReplicatedStorage:WaitForChild("AdminAction")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local isAdmin = table.find(Config.ADMIN_USER_IDS or {}, player.UserId) ~= nil
	or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
if not isAdmin then
	return
end

local FONT = Font.fromEnum(Enum.Font.GothamBlack)
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)

local function stroke(inst, thickness, color)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or BLACK
	s.ApplyStrokeMode = inst:IsA("TextLabel") and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local gui = Instance.new("ScreenGui")
gui.Name = "AdminPanelGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 200
gui.Parent = playerGui

-- панель
local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(240, 540)   -- +58: строка сброса рекорда дней, +58: ежедневка +1 день
panel.AnchorPoint = Vector2.new(1, 1)
panel.Position = UDim2.new(1, -24, 1, -80)
panel.BackgroundColor3 = Color3.fromHex("141414")
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
stroke(panel, 3, BLACK)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.FontFace = FONT
title.Text = "АДМИН-ПАНЕЛЬ"
title.TextSize = 18
title.TextColor3 = WHITE
title.Size = UDim2.new(1, 0, 0, 40)
title.Parent = panel

local function adminButton(text, y, action, ...)
	local args = table.pack(...)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -32, 0, 44)
	btn.Position = UDim2.fromOffset(16, y)
	btn.BackgroundColor3 = Color3.fromHex("d43535")
	btn.BorderSizePixel = 0
	btn.FontFace = FONT
	btn.Text = text
	btn.TextSize = 17
	btn.TextColor3 = WHITE
	btn.AutoButtonColor = false
	btn.Parent = panel
	stroke(btn, 3, BLACK)

	btn.MouseEnter:Connect(function() btn.BackgroundColor3 = Color3.fromHex("e84a4a") end)
	btn.MouseLeave:Connect(function() btn.BackgroundColor3 = Color3.fromHex("d43535") end)

	local invoking = false
	btn.Activated:Connect(function()
		if invoking then return end
		invoking = true
		task.spawn(function()
			local ok, res = pcall(function()
				return adminRemote:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			local success = ok and type(res) == "table" and res.ok
			btn.Text = success and "ГОТОВО" or "ОШИБКА"
			if not success then
				warn("[AdminPanel] " .. action .. ": "
					.. tostring(ok and type(res) == "table" and res.err or res))
			end
			task.wait(1)
			btn.Text = text
			invoking = false
		end)
	end)
	return btn
end

adminButton("СБРОС БАЛАНСА", 48, "resetBalance")
adminButton("СБРОС УРОВНЕЙ", 106, "resetUpgrades")
adminButton("СБРОС ЕЖЕДНЕВКИ", 164, "resetDaily")
adminButton("СБРОС КЛАССОВ", 222, "resetClasses")
-- рекорд выживания: единственное место в игре, где он идёт ВНИЗ
-- (в океане он пишется только через math.max, см. DaysRecord.server.lua)
adminButton("СБРОС РЕКОРДА ДНЕЙ", 280, "resetDaysRecord")
-- тест ежедневки: «прошли сутки» — открывается следующий день
adminButton("ЕЖЕДНЕВКА +1 ДЕНЬ", 338, "dailyNextDay")
-- тест анимаций получения: открыты все 7 дней, ни один не забран —
-- забирай подряд и смотри каждую анимацию (dailySet: день 7, забрано 0)
adminButton("НАГРАДЫ: ВСЕ 7 ДНЕЙ", 396, "dailySet", 7, 0)

-- ── тумблер звука прокачки: Level Up Sound ⟷ старый «дзынь» ──
-- пишет клиентский атрибут UpgradeSoundVariant, его читает
-- WeaponUpgradeUI при проигрывании эффекта прокачки
local SOUND_ATTR = "UpgradeSoundVariant" -- nil/"levelup" | "chime"

local previewLevelUp = Instance.new("Sound")
previewLevelUp.SoundId = "rbxassetid://6079105785"
previewLevelUp.Volume = 0.6
previewLevelUp.Parent = gui

local previewChime = Instance.new("Sound")
previewChime.SoundId = "rbxasset://sounds/electronicpingshort.wav"
previewChime.Volume = 0.25
previewChime.PlaybackSpeed = 0.7
previewChime.Parent = gui
local previewChime2 = previewChime:Clone()
previewChime2.Volume = 0.3
previewChime2.PlaybackSpeed = 0.95
previewChime2.Parent = gui

local soundTitle = Instance.new("TextLabel")
soundTitle.BackgroundTransparency = 1
soundTitle.FontFace = FONT
soundTitle.Text = "ЗВУК ПРОКАЧКИ:"
soundTitle.TextSize = 14
soundTitle.TextColor3 = WHITE
soundTitle.TextXAlignment = Enum.TextXAlignment.Left
soundTitle.Size = UDim2.new(1, -32, 0, 20)
soundTitle.Position = UDim2.fromOffset(16, 456)
soundTitle.Parent = panel

local soundBtn = Instance.new("TextButton")
soundBtn.Size = UDim2.new(1, -32, 0, 40)
soundBtn.Position = UDim2.fromOffset(16, 482)
soundBtn.BackgroundColor3 = Color3.fromHex("3fa7e8")
soundBtn.BorderSizePixel = 0
soundBtn.FontFace = FONT
soundBtn.TextSize = 15
soundBtn.TextColor3 = WHITE
soundBtn.AutoButtonColor = false
soundBtn.Parent = panel
stroke(soundBtn, 3, BLACK)
soundBtn.MouseEnter:Connect(function() soundBtn.BackgroundColor3 = Color3.fromHex("55b8f0") end)
soundBtn.MouseLeave:Connect(function() soundBtn.BackgroundColor3 = Color3.fromHex("3fa7e8") end)

local function refreshSoundBtn()
	local isChime = player:GetAttribute(SOUND_ATTR) == "chime"
	soundBtn.Text = isChime and "ЗВУК: ДЗЫНЬ (СТАРЫЙ)" or "ЗВУК: LEVEL UP"
end
refreshSoundBtn()

soundBtn.Activated:Connect(function()
	local toChime = player:GetAttribute(SOUND_ATTR) ~= "chime"
	player:SetAttribute(SOUND_ATTR, toChime and "chime" or "levelup")
	refreshSoundBtn()
	-- превью выбранного
	if toChime then
		previewChime:Play()
		task.delay(0.11, function() previewChime2:Play() end)
	else
		previewLevelUp:Play()
	end
end)

--[[ ⚠️ ВХОД В ПАНЕЛЬ — ГОРЯЧАЯ КЛАВИША, А НЕ КНОПКА НА ЭКРАНЕ.
     Кнопка «АДМИН» висела в правом нижнем углу и лезла в кадр на любом
     скриншоте. Просто выкинуть её было нельзя: панель — единственный способ
     сбросить баланс и уровни, и без входа скрипт стал бы мёртвым грузом.
     Ctrl+Shift+A случайно не нажать, а до этой строки доходят только админы
     (выше стоит ранний выход). ]]
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode ~= Enum.KeyCode.A then return end
	if not (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then return end
	if not (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)) then return end
	panel.Visible = not panel.Visible
end)

print("[AdminPanelUI] started (admin, открыть панель — Ctrl+Shift+A)")
