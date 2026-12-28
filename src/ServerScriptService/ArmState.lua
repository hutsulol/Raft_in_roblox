-- Один экземпляр на одно надевание. В Tool переживают смену рук только остатки и КД.
-- Время, дефиниция и начальный боезапас всегда приходят с сервера.
local State = {}
State.__index = State

function State.new(def, ammo, reserve, nextShot)
	return setmetatable({ def=def, ammo=ammo, reserve=reserve, nextShot=nextShot or 0 }, State)
end

local function transfer(s, n)
	s.ammo += n
	s.reserve -= n
end

function State:advance(now)
	local r = self.reload
	if not r then return end
	local t = self.def.timings
	if t.shell then
		-- Даже после длинного кадра считаем только завершённые вставки.
		while r.done < r.count and now >= r.start + t.enter + (r.done + 1) * t.shell do
			transfer(self, 1)
			r.done += 1
		end
	end
	if now >= r.finish then
		if not t.shell then transfer(self, r.count) end
		self.reload = nil
	end
end

function State:command(now, action)
	self:advance(now)
	local d = self.def
	if action == "cancel" then
		if not self.reload then return end
		self.reload = nil
		return "cancel"
	elseif action == "reload" then
		local count = math.min(d.size - self.ammo, self.reserve)
		if self.reload or count <= 0 then return end
		local t = d.timings
		local duration = t.shell and t.enter + count * t.shell + t.pump or d.reload
		self.reload = { start=now, finish=now + duration, count=count, done=0 }
		return "reload"
	elseif action == "fire" then
		if now < self.nextShot then return end
		if self.reload then
			if not d.timings.shell or self.ammo == 0 then return end
			self.reload = nil
		end
		if self.ammo == 0 then
			self.nextShot = now + .25
			return "click"
		end
		self.nextShot = now + 1 / d.rate
		self.ammo -= 1
		return "fire"
	elseif action == "inspect" and not self.reload and now >= self.nextShot then
		return "inspect"
	end
end

return State
