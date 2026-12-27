-- Server-owned process states; shared interpolation keeps late-joining clients in sync.
local State = {}
State.__index = State
State.CloseSeconds = 1.2
State.CoastSeconds = 2.2
State.OpenSeconds = 1.25

function State.hasContents(model)
	local level = model:GetAttribute("PoisonTankLevel")
	return model:GetAttribute("PoisonHasSubstance") ~= false
		and (type(level) ~= "number" or (level == level and level > 0.01))
end

function State.sampleLid(model, now)
	local from = model:GetAttribute("PoisonLidFrom") or 0
	local target = model:GetAttribute("PoisonLidTarget") or 0
	local start = model:GetAttribute("PoisonLidStartedAt") or now
	local duration = model:GetAttribute("PoisonLidDuration") or 0
	local t = duration > 0 and math.clamp((now - start) / duration, 0, 1) or 1
	t = t * t * (3 - 2 * t)
	return from + (target - from) * t
end

function State:lid(target, duration, now)
	local model = self.model
	local current = State.sampleLid(model, now)
	model:SetAttribute("PoisonLidFrom", current)
	model:SetAttribute("PoisonLidDuration", duration)
	model:SetAttribute("PoisonLidStartedAt", now)
	model:SetAttribute("PoisonLidTarget", target)
end

function State:enter(name, now)
	if self.name == name then return end
	self.name, self.started = name, now
	local model = self.model
	model:SetAttribute("PoisonState", name)
	model:SetAttribute("PoisonStateStartedAt", now)
	model:SetAttribute("PoisonFlowEnabled", name == "Cooking")
	if name == "Closing" then self:lid(1, State.CloseSeconds, now)
	elseif name == "Empty" or name == "Disabled" then self:lid(0, State.OpenSeconds, now) end
end

function State.new(model, now)
	local self = setmetatable({ model = model }, State)
	if model:GetAttribute("PoisonHasSubstance") == nil then model:SetAttribute("PoisonHasSubstance", true) end
	if model:GetAttribute("PoisonStationDisabled") == true then self:enter("Disabled", now)
	elseif State.hasContents(model) then self:enter("Closing", now)
	else self:enter("Empty", now) end
	return self
end

function State:disable(userId, now)
	if self.model:GetAttribute("PoisonStationDisabled") == true then return false end
	if self.name ~= "Cooking" and self.name ~= "Closing" then return false end
	self.model:SetAttribute("PoisonStationDisabled", true)
	self.model:SetAttribute("PoisonDisabledByUserId", userId)
	self:enter("Stopping", now)
	return true
end

function State:step(now)
	local disabled = self.model:GetAttribute("PoisonStationDisabled") == true
	if disabled then
		if self.name ~= "Stopping" and self.name ~= "Disabled" then self:enter("Stopping", now) end
		if self.name == "Stopping" and now - self.started >= State.CoastSeconds then self:enter("Disabled", now) end
	elseif not State.hasContents(self.model) then
		self:enter("Empty", now)
	elseif self.name == "Empty" or self.name == "Disabled" or self.name == "Stopping" then
		self:enter("Closing", now)
	elseif self.name == "Closing" and now - self.started >= State.CloseSeconds then
		self:enter("Cooking", now)
	end
	return self.name
end

return State
