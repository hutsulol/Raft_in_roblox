-- Хранилище отдаёт копии. Конфликт повторяет callback с новой версией.
local serde = require("@lune/serde")
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Mock = {}
local function copy(t)
	if t ~= nil then return serde.decode("json", serde.encode("json", t)) end
end

function Mock.store()
	local db = { values = {}, versions = {}, writes = {}, fail = {}, conflict = {}, calls = {} }
	function db:info(key)
		if self.values[key] ~= nil then return { Version = tostring(self.versions[key] or 1) } end
	end
	function db:GetAsync(key)
		if self.readHook then self.readHook(key) end
		if self.fail[key] then error("GetAsync: сбой") end
		return copy(self.values[key]), self:info(key)
	end
	local function commit(self, key, value, expected)
		local size = #serde.encode("json", value)
		if size > 4194304 then error("слишком большая запись") end
		local snapshot = copy(value)
		if self.writeHook then self.writeHook(key, snapshot) end
		if expected and expected ~= (self.versions[key] or 1) then return false end
		self.values[key] = snapshot
		self.versions[key] = (self.versions[key] or 1) + 1
		self.writes[key] = (self.writes[key] or 0) + 1
		return true
	end
	function db:SetAsync(key, value)
		commit(self, key, value)
	end
	function db:UpdateAsync(key, transform)
		repeat
			local version = self.versions[key] or 1
			self.calls[key] = (self.calls[key] or 0) + 1
			local data = transform(copy(self.values[key]), self:info(key))
			if data == nil then return nil end
			if self.conflict[key] then
				self:SetAsync(key, self.conflict[key])
				self.conflict[key] = nil
			elseif commit(self, key, data, version) then
				return copy(data), self:info(key)
			end
		until false
	end
	return db
end

function Mock.signal()
	local list = {}
	function list:Connect(fn) table.insert(self, fn) end
	function list:fire(...)
		for _, fn in ipairs(self) do fn(...) end
	end
	return list
end

-- Пропускаем время вручную, в том числе внутри GetAsync и UpdateAsync.
function Mock.clock()
	local task = { now = 0, queue = {} }
	local function resume(thread, ...)
		local ok, delay = coroutine.resume(thread, ...)
		assert(ok, if ok then "" else debug.traceback(thread, tostring(delay)))
		if coroutine.status(thread) ~= "dead" then
			table.insert(task.queue, { time = task.now + (delay or 0.01), thread = thread })
		end
	end
	function task.spawn(fn, ...) resume(coroutine.create(fn), ...) end
	function task.wait(t) return coroutine.yield(t) end
	function task.delay(t, fn, ...)
		local args = table.pack(...)
		task.spawn(function() task.wait(t) fn(table.unpack(args, 1, args.n)) end)
	end
	function task.defer(fn, ...) task.delay(0, fn, ...) end
	function task.step(t)
		local stop = task.now + t
		while true do
			local i, time = nil, math.huge
			for n, job in ipairs(task.queue) do
				if job.time < time then i, time = n, job.time end
			end
			if time > stop then break end
			task.now = time
			resume(table.remove(task.queue, i).thread)
		end
		task.now = stop
	end
	return task
end

function Mock.section(name, first, last)
	local src = fs.readFile("src/ServerScriptService/" .. name .. ".server.lua")
	local start = first and assert(src:find(first, 1, true), first) or 1
	return src:sub(start, last and assert(src:find(last, start + 1, true), last) - 1 or -1)
end

function Mock.run(env, src)
	return luau.load(src, { environment = env })()
end

function Mock.environment(db)
	local task, globals = Mock.clock(), {}
	local players = { PlayerAdded = Mock.signal(), PlayerRemoving = Mock.signal(), list = {} }
	function players:GetPlayers() return table.clone(self.list) end
	function players:GetPlayerByUserId(id)
		for _, p in self.list do if p.UserId == id then return p end end
	end
	function players:add(p)
		p.Parent = self
		table.insert(self.list, p)
		for _, fn in ipairs(self.PlayerAdded) do task.spawn(fn, p) end
	end
	function players:remove(p)
		for _, fn in ipairs(self.PlayerRemoving) do task.spawn(fn, p) end
		table.remove(self.list, assert(table.find(self.list, p)))
		p.Parent = nil
	end
	local folder = { WaitForChild = function(_, k) return k end }
	local serial = 0
	local game = {
		Players = players, DataStoreService = { GetDataStore = function() return db end },
		RunService = { IsStudio = function() return globals.__studio == true end },
		ServerScriptService = folder, ReplicatedStorage = table.clone(folder), JobId = "job",
		HttpService = { GenerateGUID = function() serial += 1 return "session" .. serial end,
			JSONEncode = function(_, t) return serde.encode("json", t) end },
	}
	function game:GetService(k) return self[k] end
	local closing = {}
	function game:BindToClose(fn) table.insert(closing, fn) end
	function game.close()
		local remaining = #closing
		for _, fn in closing do
			task.spawn(function() fn() remaining -= 1 end)
		end
		while remaining > 0 do task.wait() end
	end
	local env = { game = game, script = { Parent = folder }, task = task, _G = globals,
		os = { time = os.time, clock = function() return task.now end },
		print = function() end, warnings = {} }
	function env.warn(...) table.insert(env.warnings, table.concat({...}, " ")) end
	return env
end

function Mock.player(id, td)
	local p = { Name = "P" .. id, UserId = id, attrs = {}, ChildAdded = Mock.signal(), CharacterAdded = Mock.signal() }
	function p:GetAttribute(k) return self.attrs[k] end
	function p:SetAttribute(k, v) self.attrs[k] = v end
	function p:GetAttributeChangedSignal() return Mock.signal() end
	function p:GetJoinData() return { TeleportData = td } end
	return p
end
return Mock
