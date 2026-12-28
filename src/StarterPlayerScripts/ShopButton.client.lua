local print, warn = (function() local RS = game:GetService("RunService") if RS:IsServer() then return print, warn end local P, W, Pl = print, warn, game:GetService("Players") local function ok() local p = Pl.LocalPlayer return p ~= nil and p:GetAttribute("DevLogs") == true end return function(...) if ok() then P(...) end end, function(...) if ok() then W(...) end end end)() -- DevLogs: клиентские логи видят только админы (флаг ставит DevLogFlag.server)
--[[
	КНОПКА «МАГАЗИН» в левом столбике HUD.

	Стоит на бывшем месте карты — верхняя строка правой колонки, вплотную к
	«Квестам»; сама карта опустилась на строку ниже (см. ROW_STEP в MapButton).

	⚠️ ЧИСЛА БЕРУТСЯ ОТ КНОПКИ КВЕСТОВ, И ТЕМИ ЖЕ ВЫЗОВАМИ HudScale.
	Кнопки столбика отсчитываются друг от друга. Сожми одну другим множителем —
	и они наедут: на телефоне это уже случалось. Поэтому здесь ровно те же
	gap/px/step, что в QuestEntryButton и MapButton, и менять их нужно всем разом.
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Hud = require(ReplicatedStorage:WaitForChild("HudScale"))

-- те же числа, что у «Квестов» и «Карты»
local QUEST_X, QUEST_SIZE, QUEST_Y = Hud.gap(19), Hud.px(78), -Hud.step(128)
local GAP  = Hud.gap(10)
local SIZE = QUEST_SIZE

local SHOP_ICON = "rbxassetid://102918660786025"

local gui = Instance.new("ScreenGui")
gui.Name = "ShopButtonGui"
gui.ResetOnSpawn = false
-- ⚠️ false, как было: флаг действует и на компьютере, где раскладка выверена
-- (подробный разбор — в QuestEntryButton).
gui.IgnoreGuiInset = false
gui.DisplayOrder = 90
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local button = Instance.new("ImageButton")
button.Name = "ShopButton"
button.AnchorPoint = Vector2.new(0, 0.5)
button.Position = UDim2.new(0, QUEST_X + QUEST_SIZE + GAP, 0.5, QUEST_Y)
button.Size = UDim2.fromOffset(SIZE, SIZE)
button.BackgroundTransparency = 1
button.BorderSizePixel = 0
button.AutoButtonColor = false
button.Image = SHOP_ICON
button.ScaleType = Enum.ScaleType.Fit   -- Fit, а не Stretch: иконка не плющится
button.Parent = gui

local scale = Instance.new("UIScale")
scale.Parent = button

-- подпись — копия «Карты»: тот же шрифт, кегль и посадка внутри кнопки
local label = Instance.new("TextLabel")
label.Name = "CaptionLabel"
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.new(0.5, 0, 1, -6)
label.Size = UDim2.new(1, Hud.px(6), 0, Hud.px(20))
label.TextScaled = true
Instance.new("UITextSizeConstraint", label).MaxTextSize = Hud.text(16)
--[[ ⚠️ ПОДПИСЬ НЕ ДОЛЖНА БЫТЬ ШИРЕ ШАГА МЕЖДУ КНОПКАМИ.
     120 пикселей задумывались под монитор, где иконки крупные и стоят просторно.
     На телефоне иконка ужимается сильно (px), а зазор между колонками — ещё
     сильнее (gap, это воздух), и подпись оказывалась заметно шире собственной
     кнопки: «Квесты» налезали на «Магазин», «Инвентарь» на «Карту».
     Привязываем ширину к самой кнопке и разрешаем шрифту ужиматься: слово
     останется целым, а за свою колонку не вылезет. ]]
label.BackgroundTransparency = 1
label.BorderSizePixel = 0
label.Font = Enum.Font.GothamBold
label.TextSize = Hud.text(16)
label.Text = "Магазин"
label.AutoLocalize = true
label.TextColor3 = Color3.new(1, 1, 1)
label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
label.TextStrokeTransparency = 0.3
label.ZIndex = 4
label.Parent = button

-- место и масштаб в колонке ведёт док (HudScale.dock), наведение — множитель поверх
Hud.dock(button, { scale = scale })
button.MouseEnter:Connect(function() Hud.dockHover(button, 1.07) end)
button.MouseLeave:Connect(function() Hud.dockHover(button, 1) end)

local dot = Instance.new("Frame")
dot.Size = UDim2.fromScale(.16,.16)
dot.Position = UDim2.fromScale(.78,.06)
dot.BackgroundColor3, dot.ZIndex = Color3.fromHex("FFD95A"), 5
Instance.new("UICorner",dot).CornerRadius = UDim.new(.5,0)
local edge = Instance.new("UIStroke",dot)
edge.ApplyStrokeMode, edge.Thickness, edge.Color = Enum.ApplyStrokeMode.Border, 2, Color3.fromHex("1C4F8F")
dot.Parent = button
local Glyph = Hud.topLayout and require(ReplicatedStorage:WaitForChild("HudGlyph"))
task.spawn(function()
	while true do
		local now = workspace:GetServerTimeNow() + (workspace:GetAttribute("ShopOffset") or 0)
		local hour = math.floor(now / 3600)
		local fresh = _G.ShopSeenHour ~= hour and player:GetAttribute("ShopSoldHour") ~= hour
		if Glyph then Glyph.setAlert("ShopButtonGui", fresh) end
		dot.Visible = fresh and not Glyph
		task.wait(.5)
	end
end)
button.Activated:Connect(function()
	if _G.OpenShop then _G.OpenShop() end
end)

-- ── прячемся под полноэкранными меню, ровно как «Квесты» и «Карта» ──
-- Список окон держать ОДИНАКОВЫМ с MapButton: разъедутся — одна кнопка столбика
-- останется висеть поверх открытого меню, и это сразу видно.
local function isOverlayOpen()
	for _, key in ipairs({ "PhoneScreenGui", "QuestMenuScreenGui", "BuildingScreenGui", "DeathScreenGui",
		"MapMenuScreenGui", "CutsceneScreenGui", "MerchantShopScreenGui", "HourShopGui" }) do
		local g = _G[key]
		if g and g:IsA("ScreenGui") and g.Enabled then return true end
	end
	return false
end

game:GetService("RunService").Heartbeat:Connect(function()
	gui.Enabled = not isOverlayOpen()
end)

print("[Магазин] кнопка готова (на месте карты, карта — строкой ниже)")
