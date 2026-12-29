-- Загружаем весь серверный скрипт. Сигналы, часы и шаблоны заменены, CFrame настоящий.
local Mock = require("./save_mock")
local R = require("@lune/roblox")
local CFrame, Vector3 = R.CFrame, R.Vector3
local shared = require("../src/ReplicatedStorage/RaftSaveShared")
local toolSave = require("../src/ServerScriptService/ToolSave")
local source = Mock.section("RaftSaveSystem")

local function node(kind, name, parent)
	local n = { ClassName = kind, Name = name, children = {}, attrs = {}, ChildAdded = Mock.signal(),
		ChildRemoved = Mock.signal(), CFrame = CFrame.identity, Size = Vector3.one }
	setmetatable(n, {
		__newindex = function(t, k, v)
			if k == "Parent" and v then table.insert(v.children, t) end
			rawset(t, k, v)
		end,
		__index = function(t, k)
			if k == "Position" then return t.CFrame.Position end
			if k == "AssemblyRootPart" then return t.Parent.PrimaryPart end
		end,
	})
	n.Parent = parent
	function n:IsA(k) return k == kind or (k == "BasePart" and kind == "Part") end
	function n:GetChildren() return self.children end
	function n:IsDescendantOf(root)
		local parent = self.Parent
		while parent do
			if parent == root then return true end
			parent = parent.Parent
		end
		return false
	end
	function n:GetDescendants()
		local list = {}
		for _, c in self.children do
			table.insert(list, c)
			for _, d in c:GetDescendants() do table.insert(list, d) end
		end
		return list
	end
	function n:GetAttribute(k) return self.attrs[k] end
	function n:GetAttributes() return table.clone(self.attrs) end
	function n:SetAttribute(k, v) self.attrs[k] = v end
	function n:HasTag() return false end
	function n:FindFirstChild(k) for _, c in self.children do if c.Name == k then return c end end end
	function n:FindFirstChildWhichIsA(k) for _, c in self.children do if c:IsA(k) then return c end end end
	n.WaitForChild = n.FindFirstChild
	function n:GetPivot() return self.PrimaryPart and self.PrimaryPart.CFrame or self.CFrame end
	function n:PivotTo(cf) (self.PrimaryPart or self).CFrame = cf end
	function n:Clone() return node(kind, self.Name) end
	return n
end

local lockSource = Mock.section("RoomLock")
local partySource = require("@lune/fs").readFile("src/ServerScriptService/RoomParty.lua")
local function server(db, early, lock, rebirth, extraModules)
	local e = Mock.environment(db)
	local game, g = e.game, e._G
	local ws = node("Workspace", "World")
	local raft = node("Model", "Raft", ws)
	raft.PrimaryPart = node("Part", "Root", raft)
	raft.PrimaryPart.CFrame = CFrame.new(5, 6, 8) * CFrame.Angles(math.pi/2, 0, 0)
	e.workspace, e.raft, e.CFrame, e.Vector3 = ws, raft, CFrame, Vector3
	game.ReplicatedStorage.children = {}
	e.Instance = { new = function(kind)
		local n = node(kind, kind)
		if kind == "RemoteEvent" then
			n.OnServerEvent = Mock.signal()
			function n:FireClient(p, ok, data, token)
				if ok == "restore" then p.layout, p.token = data, token else p.reply = ok end
			end
		end
		return n
	end }
	local modules = {
		RebirthService = rebirth or {inspect = function() return false end, ending = function() return false end, join = function() end},
		RoomParty = Mock.run(e, partySource),
		HammerTabs = require("../src/ReplicatedStorage/HammerTabs"),
		OceanBootstrap = {}, RaftSaveShared = shared, ToolSave = toolSave, RaftReinforce = { KIND = "iron" },
		RaftWallDefs = { EdgeWalls = {}, heightOf = function() return 0 end },
		RaftNetFit = { TEMPLATE_NAMES = {"Net_Part"}, PLACED_NAME = "Net_Part", rotFix = function() return CFrame.identity end },
		AssetFind = { find = function(name)
			if name == "Gone" then return nil end
			return node(name == "Harpoon" and "Tool" or "Part", name)
		end },
	}
	for name, mod in extraModules or {} do modules[name] = mod end
	e.require = function(k)
		if k == "RaftSaveGuard" then return require("../src/ServerScriptService/RaftSaveGuard") end
		if k == "OilCanister" then return nil end
		return assert(modules[k], k)
	end
	g.GetInventory = function(p) return p.inv end
	g.RestoreRunQuests = function(p, data) p.quests = data and data.quests or {} return true end
	g.ExportRunQuests = function(p) return p.quests end
	g.GetRunDays = function(p) return p.days end
	g.SetRunDaysBase = function(p, days) p.days = days end
	g.GetStrengthSave = function(p) return p.strength end
	g.ApplyStrengthSave = function(p, s) p.strength = s end
	g.GetMonolith = function() return true end
	g.GetHunger = function(p) return p.hunger end
	g.SetHunger = function(p, n) p.hunger = n end
	g.SurvivorCrewExport = function(p) return p.crew end
	g.SurvivorCrewRestore = function(p, c) p.crew = c end
	g.ListMapIslands = function() return e.islands or {} end
	g.SpawnIsland = function(rec)
		local m = node("Part", rec.name)
		m.CFrame, m.attrs.Cleared = rec.cframe, rec.cleared
		e.islands = {m}
		return true, nil, m
	end
	function e:arrive(id, td)
		local p = Mock.player(id, td)
		function p:Kick() self.kicked = true end
		p.Character, p.bp, p.inv = node("Model", "Character", ws), node("Backpack", "Backpack"), { Log = 0 }
		function p:FindFirstChild(k) if k == "Backpack" then return self.bp end end
		game.Players:add(p)
		return p
	end
	function e:join(id, slot, load, ownerId)
		return self:arrive(id, { raftOwnerId = ownerId or 1, saveOwnerId = load ~= false and (ownerId or 1) or nil,
			saveSlot = slot or 1, loadSave = load ~= false })
	end
	function e:manual(p)
		p.reply = nil
		self.task.spawn(function() game.ReplicatedStorage.children[2].OnServerEvent:fire(p) end)
	end
	function e:close()
		self.task.spawn(function() game.close() self.closed = true end)
	end
	if early then e.early = e:join(1) end
	-- Чужих отправляет RoomLock, запуск раньше или позже сохранений.
	game.Workspace, game.PlaceId, game.PrivateServerId, e.sent = ws, 10, "", {}
	game.TeleportService = {
		ReserveServer = function() if e.noReserve then error("нет резерва") end e.codes = (e.codes or 0) + 1 return "code" .. e.codes end,
		TeleportAsync = function(_, place, list, options)
			table.insert(e.sent, { place = place, player = list[1], options = options })
		end,
	}
	local make = e.Instance.new
	e.Instance = { new = function(kind)
		if kind ~= "TeleportOptions" then return make(kind) end
		return { SetTeleportData = function(self, d) self.data = d end }
	end }
	if lock == "before" then Mock.run(e, lockSource) end
	e.sessions = Mock.run(e, source .. "\nreturn sessions")
	if lock == "after" then Mock.run(e, lockSource) end
	return e
end

local key, index, guest = "player_1", "raftindex_1", "guest_2_1_1"
local cf = { CFrame.new(3, 5, -2):GetComponents() }
local function seeded()
	local db = Mock.store()
	db.values[key] = { raft = { placed = { {name = "Garden", cf = cf} } }, inventory = { Log = 37 } }
	return db, server(db)
end

return { server = server, seeded = seeded, node = node, key = key, index = index, guest = guest, cf = cf }
