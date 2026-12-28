-- Кнопки оружия на телефоне: огонь над прыжком, слева прицел (включается и
-- выключается касанием) и перезарядка. Целится точка в центре экрана.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Hud = require(RS:WaitForChild("HudScale"))
local Layout = require(RS:WaitForChild("HudTopLayout"))
local Glyph = require(RS:WaitForChild("HudGlyph"))
local Pad = {}
Pad.__index = Pad
local GOLD, WHITE = Color3.fromHex("FFD166"), Color3.new(1, 1, 1)

local function button(self, name, rect)
	local b = Instance.new("TextButton")
	b.Name, b.Text, b.AutoButtonColor, b.BackgroundTransparency = name, "", false, 1
	b.Size = UDim2.fromOffset(64, 64)
	b.Parent = self.gui
	Hud.actionSlot(b, { rect = rect })
	local disc, rim
	local function draw()
		if disc then disc:Destroy() end
		disc, rim = Glyph.disc(b, name, b.Size.X.Offset, .94)
		if self.hot[name] then rim.Color = GOLD end
	end
	draw()
	b:GetPropertyChangedSignal("Size"):Connect(draw)
	return b, function(on)
		self.hot[name] = on
		rim.Color = on and GOLD or WHITE
	end
end

function Pad.new(on)
	if not Hud.isPhone() then return nil end
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "ArmPad", false, true, 30
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local self = setmetatable({ gui = gui, on = on, hot = {} }, Pad)
	local dot = Instance.new("Frame")
	dot.Name, dot.AnchorPoint, dot.Position = "Dot", Vector2.new(.5, .5), UDim2.fromScale(.5, .5)
	dot.Size, dot.BackgroundColor3, dot.BorderSizePixel = UDim2.fromOffset(5, 5), WHITE, 0
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
	local edge = Instance.new("UIStroke", dot)
	edge.Transparency = .5
	dot.Parent = gui

	local fire, fireHot = button(self, "fire")
	local held
	fire.InputBegan:Connect(function(k)
		if k.UserInputType ~= Enum.UserInputType.Touch or held then return end
		held = k
		fireHot(true)
		on.press()
	end)
	self.letGo = function()
		held = nil
		fireHot(false)
		on.release()
	end
	-- Палец может съехать с кнопки: отпускание ловим по самому касанию.
	self.ended = game:GetService("UserInputService").InputEnded:Connect(function(k)
		if k == held then self.letGo() end
	end)
	local function at(key)
		return function(center, size)
			local r = Layout.arm(center, size)[key]
			return Vector2.new(r.x, r.y), r.size
		end
	end
	local aim, aimHot = button(self, "aim", at("aim"))
	self.aimHot = aimHot
	aim.Activated:Connect(function()
		self.aiming = not self.aiming
		aimHot(self.aiming)
		on.aim(self.aiming)
	end)
	button(self, "reload", at("reload")).Activated:Connect(on.reload)
	return self
end

-- Точка мира под центром экрана.
function Pad:point(char)
	local cam = workspace.CurrentCamera
	local view = cam.ViewportSize
	local ray = cam:ViewportPointToRay(view.X / 2, view.Y / 2)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	return hit and hit.Position or ray.Origin + ray.Direction * 1000
end

function Pad:reset()
	self.aiming = false
	self.aimHot(false)
	self.letGo()
end

function Pad:destroy()
	self.ended:Disconnect()
	self.gui:Destroy()
end

return Pad
