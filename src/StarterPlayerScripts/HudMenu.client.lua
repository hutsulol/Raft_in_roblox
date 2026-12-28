--[[ МЕНЮ НА КОМПЬЮТЕРЕ (владелец, 2026-12-28): значки спрятаны в одну маленькую
     кнопку рядом с кнопками Roblox. Навёл или нажал — выезжают вправо, увёл
     мышь — убираются. Сам наружу выглядывает только значок, где есть новое.
     Кнопки живут в своих слоях, их двигает HudScale.menuStep. ]]
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hud = require(ReplicatedStorage:WaitForChild("HudScale"))
if not Hud.topLayout or Hud.phoneLayout then return end
local Glyph = require(ReplicatedStorage:WaitForChild("HudGlyph"))
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "HudMenuGui", false, 9
gui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
gui.Parent = playerGui

local r = Hud.topLayout.deskMenu(0)
local button = Instance.new("TextButton")
button.Name, button.Text, button.AutoButtonColor = "HudMenuButton", "", false
button.BackgroundTransparency = 1
button.Position, button.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
button.Parent = gui
Glyph.disc(button, "menu", r.w)

local LEAVE = .45     -- сколько ждём после ухода мыши
local pinned, left = false, 0
button.MouseEnter:Connect(function() Hud.setMenuOpen(true) end)
button.Activated:Connect(function()
	pinned = not pinned
	Hud.setMenuOpen(pinned)
end)

game:GetService("RunService").Heartbeat:Connect(function(dt)
	-- под полноэкранными окнами прячемся вместе с остальными значками
	local shop = playerGui:FindFirstChild("ShopButtonGui")
	local show = (not shop or shop.Enabled) and player:GetAttribute("HudMenuAway") ~= true
	if gui.Enabled ~= show then gui.Enabled = show end
	if not show then pinned = false Hud.setMenuOpen(false) end
	if Hud.menuOpen() and not pinned then
		local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset() - gui.AbsolutePosition
		local inside = mouse.X >= r.x - 12 and mouse.X <= Hud.menuRight() + 14 and mouse.Y <= r.y + r.h + 26
		left = if inside then 0 else left + dt
		if left > LEAVE then left = 0 Hud.setMenuOpen(false) end
	else
		left = 0
	end
	Hud.menuStep(dt)
end)
