local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Layout = {}

-- Coordinates are local to a DeviceSafeInsets ScreenGui. TV controls also
-- stay inside a margin for displays configured with overscan.
function Layout.metrics(size, television)
	local w, h = math.max(1, size.X), math.max(1, size.Y)
	if television == nil then television = GuiService:IsTenFootInterface() end
	local pad = television and math.min(w, h) * 0.045 or 0
	local width, height = w - 2 * pad, h - 2 * pad
	local portrait = width < height
	local scale = math.min(width / (portrait and 790 or 1450), height / 800)
	local navBottom = pad + 20 * scale
	return {
		pad = pad, width = width, height = height, portrait = portrait,
		scale = scale, axis = w / 2, navBottom = navBottom,
		-- Includes the top overhang of the illustrated navigation icons.
		navTop = h - navBottom - 130 * scale,
	}
end

function Layout.showcase(size, arsenal)
	local m = Layout.metrics(size)
	local s, axis = m.scale, m.axis
	local leftW, rightW = arsenal and 354 or 312, arsenal and 304 or 370
	local panelH = arsenal and 438 or 370
	local panelScale = arsenal and s or 1.16 * s
	local top = m.pad + 48 * s
	local actionY = m.navTop - 12 * s
	local panelY = m.pad + m.height * 0.46
	local leftX, rightX, detailsY, halfPreview
	if m.portrait then
		local gap = 16 * s
		local room = math.min((m.width - 32 * s) / (leftW + rightW + 16), m.height * 0.36 / panelH)
		panelScale = room
		leftX = axis - (leftW + rightW + 16) * room / 2
		rightX = size.X - leftX
		panelY = actionY - panelH * room / 2
		detailsY = arsenal and panelY - (panelH - 190) * room / 2 or panelY
		actionY = panelY - panelH * room / 2 - gap
		top = m.pad + math.max(50, 32 * s)
		halfPreview = m.width * (arsenal and 0.44 or 0.48)
	elseif arsenal then
		axis -= 40 * s
		leftX = m.axis - 712 * s
		rightX = m.axis + 664 * s
		detailsY = m.pad + 186 * s
		halfPreview = math.min(axis - leftX - leftW * s, rightX - rightW * s - axis) - 16 * s
	else
		halfPreview = 247 * s
		leftX = axis - halfPreview - leftW * panelScale - 8 * s
		rightX = axis + halfPreview + rightW * panelScale + 8 * s
		detailsY = panelY
	end
	local previewTop = top + 110 * s
	local previewBottom = actionY - 74 * s
	return {
		scale = s, panelScale = panelScale, axis = axis, titleY = top,
		left = Vector2.new(leftX, panelY), right = Vector2.new(rightX, detailsY),
		actionY = actionY, closeInset = m.pad + 10 * s,
		closeSize = math.max(32, 62 * s),
		previewCenter = Vector2.new(axis, (previewTop + previewBottom) / 2),
		previewSize = Vector2.new(2 * halfPreview, math.max(1, previewBottom - previewTop)),
	}
end

function Layout.modal(size, width, height, above)
	local m = Layout.metrics(size)
	local gap = 16 * m.scale
	local top = m.pad + gap
	local available = math.max(1, m.navTop - gap - top)
	local scale = math.min(m.width * 0.96 / width, available / (height + above), m.portrait and m.width / 560 or m.scale)
	return scale, UDim2.fromOffset(m.axis, top + (available + above * scale) / 2)
end

-- Camera perspective covers the full display, including areas excluded from GUI.
function Layout.projection(center)
	local full = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local safe = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
	return full.Max - full.Min, center + safe.Min - full.Min
end

function Layout.gamepad(root, first, close, menuKey)
	local action = "LobbyBack_" .. root:FindFirstAncestorOfClass("ScreenGui").Name
	local previous
	local function focus()
		if root.Visible and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			local button = first()
			if button and button.Visible and button.Selectable then GuiService.SelectedObject = button end
		end
	end
	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if root.Visible then
			previous = GuiService.SelectedObject
			task.defer(focus)
			ContextActionService:BindActionAtPriority(action, function(_, state)
				if state == Enum.UserInputState.Begin then task.defer(close) end
				return Enum.ContextActionResult.Sink
			end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
		else
			ContextActionService:UnbindAction(action)
			local current = GuiService.SelectedObject
			if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and (not current or current:IsDescendantOf(root)) then
				local playerGui = root:FindFirstAncestorOfClass("PlayerGui")
				local bar = playerGui and playerGui:FindFirstChild("LobbyMenuBar")
				local opener = bar and bar:FindFirstChild(menuKey, true)
				if previous and bar and previous:IsDescendantOf(bar) then opener = previous end
				if opener and bar.Enabled then GuiService.SelectedObject = opener end
			end
			previous = nil
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(focus)
end

return Layout
