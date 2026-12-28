local Theme = {}
local hex = Color3.fromHex
Theme.white = hex("ffffff")
Theme.night = hex("0f0a28")
Theme.panelTop = hex("0c2038")
Theme.panelBottom = hex("0a1a30")
Theme.rim = hex("55e8ff")
Theme.title = hex("2ed3ee")
Theme.titleInk = hex("0e6d85")
Theme.card = hex("132d43")
Theme.selected = hex("194560")
Theme.cardEdge = hex("38576d")
Theme.secondary = hex("b4ccdb")
Theme.success = hex("5aff2e")
Theme.gold = hex("ffe14a")
Theme.error = hex("ff9696")
Theme.actionInk = hex("0a4a05")
Theme.action = ColorSequence.new({
	ColorSequenceKeypoint.new(0, hex("a5f05f")),
	ColorSequenceKeypoint.new(0.55, hex("4ec31e")),
	ColorSequenceKeypoint.new(1, hex("3aa815")),
})
Theme.inactive = ColorSequence.new(hex("587080"), hex("354a58"))
local family = "rbxasset://fonts/families/Nunito.json"
Theme.headingFont = Font.new(family, Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
Theme.numberFont = Font.new(family, Enum.FontWeight.Heavy)
Theme.bodyFont = Font.new(family, Enum.FontWeight.ExtraBold)

local function stroke(parent, thickness, color, mode)
	local line = Instance.new("UIStroke")
	line.Color = color
	line.Thickness = thickness
	line.ApplyStrokeMode = mode
	line.Parent = parent
end

local function gradient(parent, colors)
	parent.BackgroundColor3 = Theme.white
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = colors
	grad.Parent = parent
	return grad
end

function Theme.panel(panel)
	panel.BackgroundTransparency = 1
	local glow = Instance.new("ImageLabel")
	glow.Name = "Glow"
	glow.BackgroundTransparency = 1
	glow.Position = UDim2.fromOffset(-18, -18)
	glow.Size = UDim2.new(1, 36, 1, 36)
	glow.Image = "rbxassetid://93380967136677"
	glow.ImageColor3 = Theme.rim
	glow.ImageTransparency = 0.65
	glow.ScaleType = Enum.ScaleType.Slice
	glow.SliceCenter = Rect.new(255, 255, 257, 257)
	glow.SliceScale = 18 / 255
	glow.ZIndex = 0
	glow.Parent = panel
	local face = Instance.new("Frame")
	face.Name = "Surface"
	face.Size = UDim2.fromScale(1, 1)
	face.BorderSizePixel = 0
	face.ZIndex = 1
	face.Parent = panel
	gradient(face, ColorSequence.new(Theme.panelTop, Theme.panelBottom))
	stroke(face, 3, Theme.rim, Enum.ApplyStrokeMode.Border)
end

function Theme.heading(parent, text, size, position, box, color)
	local main = Instance.new("TextLabel")
	main.Name = "Heading"
	main.BackgroundTransparency = 1
	main.Position = position
	main.Size = box
	main.FontFace = Theme.headingFont
	main.TextScaled = true
	main.Text = text
	main.TextColor3 = color or Theme.title
	main.ZIndex = 5
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = size
	cap.Parent = main
	stroke(main, 2, Theme.titleInk, Enum.ApplyStrokeMode.Contextual)
	local shadow = main:Clone()
	shadow.Name = "TitleShadow"
	shadow.Position = position + UDim2.fromOffset(0, 3)
	shadow.TextColor3 = Theme.titleInk
	shadow.ZIndex = 4
	shadow.Parent = parent
	main.Parent = parent
	main:GetPropertyChangedSignal("Text"):Connect(function() shadow.Text = main.Text end)
	return main
end

function Theme.artTile(tile, accent)
	tile.ClipsDescendants = true
	tile.BackgroundColor3 = accent:Lerp(Theme.panelBottom, 0.55)
	stroke(tile, 2, accent, Enum.ApplyStrokeMode.Border)
	local rays = Instance.new("ImageLabel")
	rays.Name = "Rays"
	rays.BackgroundTransparency = 1
	rays.Size = UDim2.fromScale(1, 1)
	rays.ScaleType = Enum.ScaleType.Crop
	rays.Image = "rbxassetid://140041847826482"
	rays.ImageColor3 = accent
	rays.ImageTransparency = 0.55
	rays.ZIndex = 1
	rays.Parent = tile
end

function Theme.actionButton(button)
	stroke(button, 3, Theme.white, Enum.ApplyStrokeMode.Border)
	return gradient(button, Theme.action)
end

return Theme
