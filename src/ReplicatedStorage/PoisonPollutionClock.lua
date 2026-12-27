-- One atomic replicated snapshot. Elapsed operating time survives respawns and LOD unloads.
local HttpService = game:GetService("HttpService")
local Clock = {}
Clock.__index = Clock
local KEY = "PoisonPollutionClock"
local function validNumber(n) return type(n) == "number" and n == n and math.abs(n) < 1e12 end

function Clock.read(model)
	local raw = model:GetAttribute(KEY)
	if type(raw) == "string" then
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(data) == "table" and validNumber(data.seconds) and validNumber(data.startedAt) then
			return { seconds = math.max(0, data.seconds), startedAt = data.startedAt, running = data.running == true }
		end
	end
	return { seconds = 0, startedAt = 0, running = false }
end

function Clock.seconds(snapshot, now)
	return snapshot.seconds + (snapshot.running and math.max(0, now - snapshot.startedAt) or 0)
end

function Clock.new(model, now)
	local snapshot = Clock.read(model)
	-- A new server must not add wall-clock/offline time from a saved running snapshot.
	local self = setmetatable({ model = model, total = snapshot.seconds, startedAt = now, running = false }, Clock)
	self:publish()
	return self
end

function Clock:publish()
	self.model:SetAttribute(KEY, HttpService:JSONEncode({ seconds = self.total, startedAt = self.startedAt, running = self.running }))
end

function Clock:update(running, now)
	running = running and self.model:GetAttribute("PoisonPollutionEnabled") ~= false
	if running == self.running then return end
	if self.running then self.total += math.max(0, now - self.startedAt) end
	self.startedAt, self.running = now, running
	self:publish()
end

return Clock
