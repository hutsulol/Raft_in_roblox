local G = require(script.Parent.PoisonStationVFX.Geometry)
local State = require(script.Parent.PoisonStationState)
local Mechanics = {}
Mechanics.__index = Mechanics

local function scaledCFrame(cf, scale)
	return CFrame.new(cf.Position * scale) * cf.Rotation
end

function Mechanics.new(model, refs)
	local rig = model:FindFirstChild("Mechanics")
	local lid = G.findPart(model, "HopperLid")
	local wheel = G.findPart(model, "ValveWheel")
	if not rig or not lid or not wheel then return nil end
	local overlay = rig:FindFirstChild("GaugeOverlay")
	local face = overlay and overlay:FindFirstChild("GaugeAnimation")
	local needle = face and face:FindFirstChild("NeedlePivot")
	if not needle then return nil end
	return setmetatable({ model = model, refs = refs, rig = rig, lid = lid, wheel = wheel,
		overlay = overlay, needle = needle, label = rig:FindFirstChild("StateLabel", true),
		power = nil, wheelClosed = model:GetAttribute("PoisonStationDisabled") == true and 1 or 0 }, Mechanics)
end

function Mechanics:step(dt, now)
	local model, rig = self.model, self.rig
	if not model:IsDescendantOf(workspace) or not self.lid:IsDescendantOf(model) then return false end
	local frame, scale = G.frame(self.refs)
	if not frame then return false end
	local hinge = rig:GetAttribute("LidHinge") * scale
	local close = State.sampleLid(model, now)
	self.lid.CFrame = frame * CFrame.new(hinge)
		* CFrame.Angles(rig:GetAttribute("LidClosedAngle") * close, 0, 0)
		* CFrame.new(-hinge) * scaledCFrame(rig:GetAttribute("LidOpenLocal"), scale)
	local state = model:GetAttribute("PoisonState")
	local cooking = state == "Cooking" and State.hasContents(model)
	local target = cooking and 1 or 0
	if self.power == nil then
		local elapsed = math.max(0, now - (model:GetAttribute("PoisonStateStartedAt") or now))
		self.power = cooking and (1 - math.exp(-elapsed * 2)) or 0
	end
	self.power += (target - self.power) * (1 - math.exp(-math.max(0, dt) * 2))
	local flutter = math.sin(now * 2.1) * 4 + math.sin(now * 8.7) * 1.2
	self.needle.Rotation = -130 + 205 * self.power + flutter * self.power
	local disabled = model:GetAttribute("PoisonStationDisabled") == true
	self.wheelClosed += ((disabled and 1 or 0) - self.wheelClosed) * (1 - math.exp(-dt * 5))
	self.wheel.CFrame = frame * scaledCFrame(rig:GetAttribute("WheelOpenLocal"), scale)
		* CFrame.Angles(0, 0, -math.rad(95) * self.wheelClosed)
	self.overlay.CFrame = frame * scaledCFrame(rig:GetAttribute("GaugeOverlayLocal"), scale)
	if self.label then
		self.label.Enabled = state == "Stopping" or state == "Disabled"
		local text = self.label:FindFirstChild("Text")
		if text then
			text.Text = state == "Stopping" and "Останавливается…" or "Станция отключена"
			text.TextColor3 = state == "Stopping" and Color3.fromRGB(255, 204, 110) or Color3.fromRGB(210, 229, 220)
		end
	end
	return true
end

return Mechanics
