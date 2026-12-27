-- Загружаем весь серверный скрипт. Сигналы, часы и шаблоны заменены, CFrame настоящий.
local Mock = require("./save_mock")
local R, serde = require("@lune/roblox"), require("@lune/serde")
local CFrame, Vector3 = R.CFrame, R.Vector3
local shared = require("../src/ReplicatedStorage/RaftSaveShared")
local toolSave = require("../src/ServerScriptService/ToolSave")
local source = Mock.section("RaftSaveSystem")
local lockSource = Mock.section("RoomLock")
local partySource = require("@lune/fs").readFile("src/ServerScriptService/RoomParty.lua")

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

local function server(db, lockFirst, mode)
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
			function n:FireClient(p, ok) p.reply = ok end
		end
		return n
	end }
	local modules = {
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
	e.require = function(k)
		if k == "RaftSaveGuard" then return require("../src/ServerScriptService/RaftSaveGuard") end
		if k == "OilCanister" then return nil end
		return assert(modules[k], k)
	end
	g.GetInventory = function(p) return p.inv end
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
	game.Workspace, game.PlaceId, game.PrivateServerId = ws, 10, mode == "private" and "reserved" or ""
	game.RunService = { IsStudio = function() return mode == "studio" end }
	g.TeleportPlayersToLobby = function(list)
		list[1].destination = 20
		e.task.wait(90)
		return true
	end
	if lockFirst then Mock.run(e, lockSource) end
	e.sessions = Mock.run(e, source .. "\nreturn sessions")
	if not lockFirst then Mock.run(e, lockSource) end
	function e:arrive(id, td)
		local p = Mock.player(id, td)
		function p:Kick() self.kicked = true end
		p.Character, p.bp, p.inv = node("Model", "Character", ws), node("Backpack", "Backpack"), { Log = 0 }
		function p:FindFirstChild(k) if k == "Backpack" then return self.bp end end
		game.Players:add(p)
		return p
	end
	function e:join(id, slot, load)
		return self:arrive(id, { raftOwnerId = 1, saveOwnerId = load ~= false and 1 or nil,
			saveSlot = slot or 1, loadSave = load ~= false, playerCount = 2 })
	end
	function e:manual(p)
		p.reply = nil
		self.task.spawn(function() game.ReplicatedStorage.children[2].OnServerEvent:fire(p) end)
	end
	function e:close()
		self.task.spawn(function() game.close() self.closed = true end)
	end
	return e
end

local key, index, guest = "player_1", "raftindex_1", "guest_2_1_1"
local cf = { CFrame.new(3, 5, -2):GetComponents() }
local function seeded()
	local db = Mock.store()
	db.values[key] = { raft = { placed = { {name = "Garden", cf = cf} } }, inventory = { Log = 37 } }
	return db, server(db)
end

-- Чужой капитан успевает выйти, пока TeleportAsync ещё не вернул управление.
for _, lockFirst in {true, false} do
	for _, full in {false, true} do
		local db = Mock.store()
		local e = server(db, lockFirst)
		local owner, friend = e:join(1, 1, false), e:join(2, 1, false)
		if not full then e.game.Players:remove(friend) end
		local reads = 0
		db.readHook = function() reads += 1 end
		local stranger = e:arrive(3, {raftOwnerId = 3, saveSlot = 1, playerCount = 2, loadSave = false})
		assert(stranger.destination == 20 and not e._G.IsRaftOwner(stranger) and not e.sessions[stranger])
		assert(reads == 0 and not stranger.attrs.RaftSaveApplied and e._G.IsRaftOwner(owner))
		e:manual(stranger)
		assert(stranger.reply == false)
		if full then
			e.task.step(61)
			assert(stranger.kicked)
			e:close()
		end
		e.game.Players:remove(stranger)
		assert(not db.writes.player_3_s3 and not db.writes.player_3 and not db.writes.raftindex_3 and not db.writes.exitlog_3)
	end

	local db = Mock.store()
	local e = server(db, lockFirst, "private")
	local friend = e:join(2, 2)
	local other = e:join(1, 1)
	assert(not e.sessions[other] and not e._G.IsRaftOwner(other) and other.destination == 20)
	e.game.Players:remove(other)
	local owner = e:join(1, 2)
	assert(e._G.IsRaftOwner(owner) and e.workspace.attrs.RoomCapacity == 2)
	e.game.Players:remove(friend)
	local back = e:arrive(2, nil)
	assert(e.sessions[back] and not e._G.IsRaftOwner(back) and not back.destination)
	e.task.step(5)
	assert(back.attrs.RaftSaveApplied)
	e:close()
	assert(db.writes.guest_2_1_2 and db.writes.player_1_s2 and not db.writes.player_1)
end

for _, mode in {"studio", "private"} do
	local e = server(Mock.store(), true, mode)
	for id = 1, 2 do
		local p = e:arrive(id, nil)
		assert(e._G.IsRaftOwner(p) and p.attrs.RaftSaveApplied and not p.destination)
	end
end

do
	local e = server(Mock.store())
	e._G.TeleportPlayersToLobby = function() return false end
	local p = e:arrive(3, {raftOwnerId = 3, saveOwnerId = 1, loadSave = true, saveSlot = 2, playerCount = 1})
	assert(p.kicked and not e.sessions[p] and not e._G.IsRaftOwner(p))
	assert(e._G.IsRaftOwner(e:join(1)))
end
do
	local e = server(Mock.store())
	local send = e._G.TeleportPlayersToLobby
	e._G.TeleportPlayersToLobby = nil
	e:join(1)
	local p = e:arrive(4, nil)
	e._G.TeleportPlayersToLobby = send
	e.task.step(1)
	assert(not e.sessions[p] and p.destination == 20 and not p.kicked)
end
print("OK RoomLock и сохранения")

do
	local db, e = seeded()
	db.fail[key] = true
	local p = e:join(1)
	e.task.step(61)
	assert(not p.attrs.RaftSaveApplied and not e._G.RaftEconomyReady())
	e:manual(p)
	e:close()
	e.game.Players:remove(p)
	assert(not db.writes[key] and not db.writes[index] and db.values[key].inventory.Log == 37 and p.reply == false,
		"ошибка GetAsync затёрла слот или UI подтвердил запись")
end

do
	local db, e = seeded()
	db.readHook = function(k) if k == key then e.task.wait(5) end end
	local p = e:join(1)
	e:manual(p)
	e.game.Players:remove(p)
	e.task.step(10)
	assert(not db.writes[key] and not e.raft:FindFirstChild("Garden") and p.inv.Log == 0)
end

do
	local db, e = seeded()
	local p = e:join(1)
	e.task.step(0.5) -- плот уже стоит, вещи ещё не применены
	e.game.Players:remove(p)
	e.task.step(5)
	assert(not db.writes[key] and p.inv.Log == 0)
end

do
	local db, e = seeded()
	db.values[key].world = {islands = {{name = "Island", cf = cf}}}
	e._G.SpawnIsland = nil
	local p = e:join(1)
	e.task.step(5)
	assert(p.attrs.RaftSaveApplied and not e._G.RaftEconomyReady())
	e.task.step(30)
	e:manual(p)
	e:close()
	assert(not p.attrs.RaftSaveApplied and not e._G.RaftEconomyReady() and p.reply == false)
	assert(not db.writes[key] and not db.writes[index])
end

do
	local db, e = seeded()
	db.values[key].extra = {survival = {hunger = 71}}
	local p = e:join(1)
	e.task.step(1.2) -- инвентарь применён, отложенное восстановление ещё идёт
	e:manual(p)
	e:close()
	assert(p.inv.Log == 37 and p.reply == false and not db.writes[key])
end

do
	local db, e = seeded()
	local p = e:join(1)
	e.task.step(6)
	assert(p.inv.Log == 37 and e.raft:FindFirstChild("Garden"))
	p.strength, p.days, p.crew, p.hunger = {level = 4, xp = 11}, 21, {{id = "rose"}}, 44
	p.attrs.HasBackpack, p.attrs.StarterHookDurability = true, 16
	e.workspace.attrs.TeamLivesSpent, e.workspace.attrs.GuestsCanDemolish = 2, false
	e.islands = {node("Part", "Island")}
	e.islands[1].attrs.Cleared = true
	e.islands[1].CFrame = CFrame.new(101, 2, 98)
	local net = node("Part", "Net_Part", e.raft)
	net.attrs = {BuildType = "raft", GridX = 1, GridZ = 2, TileKind = "net"}
	net.CFrame = e.raft.PrimaryPart.CFrame * CFrame.new(10, -20, 1)
	local tool = node("Tool", "Harpoon", p.bp)
	tool.attrs = {Durability = 13, Out = true}
	node("IntValue", "Ammo", node("Folder", "Configs", tool)).Value = 5
	e.game.ReplicatedStorage.children[1].OnServerEvent:fire(p, {["7"] = {name = "Harpoon", type = "tool"}})
	e:manual(p)
	assert(p.reply and db.values[index].activeSlot == 1 and #db.values[key].raft.placed == 2)
	local other = server(db)
	local q = other:join(1)
	other.task.step(7)
	other:close()
	other.task.step(1)
	local s = db.values[key]
	assert(other.closed and db.writes[key] == 2 and q.inv.Log == 37 and q.strength.xp == 11)
	assert(s.daysSurvived == 21 and s.extra.crew[1].id == "rose" and s.extra.survival.hunger == 44)
	assert(s.extra.wsFlags.TeamLivesSpent == 2 and s.guestsCanDemolish == false and s.starterHookDurability == 16)
	assert(s.tools[1] == "Harpoon" and s.toolsState[1].cfg.Ammo == 5 and s.toolsState[1].attrs.Durability == 13)
	assert(s.slotLayout["7"].name == "Harpoon" and s.hasBackpack and not s.toolsState[1].attrs.Out)
	assert(s.world.islands[1].cleared and s.world.islands[1].cf[1] == 101)
	assert(#s.raft.placed == 2 and s.raft.floors[1].kind == "net")
	assert((other.raft:FindFirstChild("Net_Part").Position - net.Position).Magnitude < 0.001)
end

do
	local db, e = seeded()
	db.values[key] = { raft = { floors = {{gx = 2, gz = 3}},
		objects = {{name = "Raft_repair_station"}, {name = "OilBarrel_SCENE", cf = cf}} } }
	local p = e:join(1)
	e.task.step(6)
	e:manual(p)
	assert(p.reply and db.values[key].raft.floors[1].gz == 3 and #db.values[key].tools == 0)
	assert(#db.values[key].raft.placed == 1)
end

do
	local db, e = seeded()
	local s = db.values[key]
	s.tools, s.toolsState = {"Gone", "Machete"}, {{name = "Machete", attrs = {Durability = 8, Out = true}}}
	s.slotLayout = {["2"] = {type = "tool", name = "Machete", toolName = "Machete"}}
	s.inventory.Gone = 100
	for _, name in {"Raft_repair_station", "OilBarrel_SCENE", "Gone"} do
		table.insert(s.raft.placed, { name = name, cf = cf })
	end
	local p = e:join(1)
	e.task.step(6)
	assert(#p.bp.children == 1 and p.bp.children[1].Name == "Harpoon" and p.bp.children[1].attrs.Durability == 8)
	assert(not p.inv.Gone and #e.raft.children == 2 and e._G.GetClientSlotLayout(p)["2"].toolName == "Harpoon")
end

for _, bad in {"битый", false, {raft = 5}, {tools = "Axe"}, {toolsState = {false}},
	{inventory = {Log = "много"}}, {hasBackpack = "false"}, {toolsState = {{name = "Axe", cfg = 2}}},
	{raft = {placed = {{name = "Garden", cf = {1, "x"}}}}}, {raft = {floors = {{gx = "3"}}}},
	{slotLayout = 7}, {extra = {survival = "нет"}}, {world = {islands = true}}, {inventory = true}} do
	local db, e = seeded()
	db.values[key] = bad
	local p = e:join(1)
	e.task.step(6)
	e:manual(p)
	e:close()
	assert(not db.writes[key] and not db.writes[index] and p.reply == false)
end

do
	local db, e = seeded()
	local p = e:join(1)
	e.task.step(6)
	db.conflict[key] = { raft = {}, inventory = {Log = 90} }
	e:manual(p)
	e:close()
	assert(p.reply == false and db.calls[key] >= 2 and db.values[key].inventory.Log == 90 and not db.writes[index])
end

do
	local db, e = seeded()
	local p = e:join(1, 2) -- при чтении слот был пуст
	db:SetAsync("player_1_s2", {raft = {}, inventory = {Log = 48}})
	e:manual(p)
	assert(p.reply == false and db.values.player_1_s2.inventory.Log == 48 and not db.writes[index])
end

do
	local db, e = seeded()
	local p = e:join(1)
	e.task.step(6)
	db.conflict[index] = { slots = {["2"] = { name = "Запас" }}, access = "friends" }
	db.writeHook = function(k, data) if k == key and data.inventory.Log == 37 then e.task.wait(2) end end
	e:manual(p)
	p.inv.Log = 52
	e.game.Players:remove(p)
	p.inv.Log = 0 -- другой PlayerRemoving уже очистил данные
	e:close()
	assert(not e.closed)
	e.task.step(5)
	assert(e.closed and db.writes[key] == 2 and db.values[key].inventory.Log == 52)
	local idx = shared.normalizeIndex(db.values[index])
	assert(idx.slots[2].name == "Запас" and idx.access == "friends")
end

do
	local db, e = seeded()
	local p = e:join(1)
	e.task.step(6)
	e.raft.PrimaryPart = nil
	e:manual(p)
	assert(p.reply == false and not db.writes[key])
end

-- Пустой ключ — успешное чтение. Ручная запись и выход должны идти
-- в тот же гостевой ключ, даже у новой игры с активным слотом 1.
for _, load in {true, false} do
	local db, e = seeded()
	local target = if load then guest else "guest_2_1_3"
	local owner = e:join(1, 1, load)
	db.readHook = function(k) if k == target then e.task.wait(3) end end
	local p = e:join(2, 1, load)
	e.task.step(2)
	assert(p.attrs.LoadingGuestItems and not p.attrs.RaftSaveApplied and not e._G.RaftEconomyReady())
	e:manual(p)
	assert(p.reply == false and not db.writes[target] and not db.writes[guest])
	e.task.step(4)
	assert(not p.attrs.LoadingGuestItems and p.attrs.RaftSaveApplied and e._G.RaftEconomyReady())
	p.inv.Log = 8
	e:manual(p)
	assert(p.reply and db.writes[target] == 1 and db.values[target].inventory.Log == 8)
	e.game.Players:remove(p)
	assert(db.writes[target] == 2 and (load or not db.writes[guest]))
	if not load then
		local back = e:join(2, 1, false)
		e.task.step(7)
		assert(back.inv.Log == 8)
		back.inv.Log = 11
		e:manual(owner)
		assert(owner.reply and db.values[guest].inventory.Log == 11 and db.values[target].inventory.Log == 8)
	end
end

do
	local db, e = seeded()
	db.values[key].world = {islands = {{name = "Island", cf = cf}}, villagers = 13}
	db.values[key].raft.hammerTabs = {buildings = true}
	db.values[key].guestsCanDemolish = false
	db.values[key].strength = {level = 5}
	db.values[key].extra = {crew = {{id = "captain"}}}
	db.values[guest] = {inventory = {Log = 17}, slotLayout = {["2"] = {type = "tool", name = "Harpoon"}},
		extra = {crew = {{id = "friend"}}, survival = {hunger = 68}}}
	local reads = 0
	db.readHook = function(k)
		if k ~= key then return end
		reads += 1
		if reads == 1 then e.task.wait(3) end
	end
	local owner, friend = e:join(1), e:join(2)
	e.task.step(1.2)
	assert(reads == 2 and e.raft:FindFirstChild("Garden") and e.workspace.attrs.HammerBuildingsUnlocked)
	assert(friend.inv.Log == 17 and friend.attrs.LoadingGuestItems and not friend.attrs.RaftSaveApplied)
	e.task.step(1)
	assert(friend.attrs.RaftSaveApplied and not friend.attrs.LoadingGuestItems and friend.crew[1].id == "friend")
	assert(owner.attrs.Villagers == 13 and not friend.attrs.Villagers and not friend.strength)
	assert(not owner.attrs.RaftSaveApplied and not e._G.RaftEconomyReady())
	e.task.step(2)
	assert(owner.attrs.RaftSaveApplied and not e._G.RaftEconomyReady())
	e.task.step(4)
	assert(e._G.RaftEconomyReady() and #e.raft.children == 2 and owner.strength.level == 5)
	assert(e.workspace.attrs.GuestsCanDemolish == false and owner.crew[1].id == "captain" and friend.hunger == 68)
	e:close()
	assert(db.values[guest].extra.crew[1].id == "friend" and db.values[key].raft.hammerTabs.buildings)
end

-- Гость успел поднять мир, пока чтение капитана ждало ответа.
-- Поздний сбой или другая версия не разрешают писать смешанный снимок.
for _, conflict in {true, false} do
	local db, e = seeded()
	local reads = 0
	db.readHook = function(k)
		if k ~= key then return end
		reads += 1
		local n = reads
		if n == 1 then e.task.wait(2) end
		-- Второе чтение — гостя. Все попытки капитана неудачны.
		if not conflict and n ~= 2 then error("сбой запроса капитана") end
	end
	local owner, friend = e:join(1), e:join(2)
	assert(e.raft:FindFirstChild("Garden"))
	if conflict then db:SetAsync(key, {inventory = {Log = 88}, raft = {}}) end
	e.task.step(12)
	assert(not owner.attrs.RaftSaveApplied and friend.attrs.RaftSaveApplied)
	friend.inv.Log = 23
	e:close()
	assert(db.values[key].inventory.Log == (if conflict then 88 else 37) and not db.writes[index])
	assert(db.values[guest].inventory.Log == 23)
end

do
	local db, e = seeded()
	e:join(1)
	local friend = e:join(2)
	e.task.step(4)
	db.conflict[guest] = {inventory = {Log = 61}}
	e:manual(friend)
	e:close()
	assert(friend.reply == false and db.calls[guest] >= 2 and db.values[guest].inventory.Log == 61)
end

for _, fail in {true, false} do
	local db, e = seeded()
	e:join(1)
	db.values[guest] = {inventory = {Log = 77}}
	db.fail[guest] = fail
	db.readHook = function(k) if k == guest then e.task.wait(3) end end
	local p = e:join(2)
	e.task.step(fail and 6 or 2)
	assert(p.attrs.LoadingGuestItems and not p.attrs.RaftSaveApplied)
	e.game.Players:remove(p)
	e.task.step(6)
	assert(not db.writes[guest] and not db.writes.player_2 and db.values[guest].inventory.Log == 77)
end

do
	local db, e = seeded()
	db.values[key].world = {islands = {{name = "Island", cf = cf}}}
	db.values[guest] = {inventory = {Log = 16}}
	local friend = e:join(2)
	e.task.step(5)
	assert(not e.raft:FindFirstChild("Garden") and friend.inv.Log == 16)
	local owner = e:join(1)
	e.task.step(6)
	assert(e.raft:FindFirstChild("Garden") and e.islands[1].Name == "Island" and owner.inv.Log == 37)
	e:close()
	assert(db.values[key].world.islands[1].name == "Island" and db.values[guest].inventory.Log == 16)
end

do
	local db, e = seeded()
	db.values.guest_2_1_3 = {session = "прошлая игра", inventory = {Log = 100}}
	e:join(1, 1, false)
	local friend = e:join(2, 1, false)
	e.task.step(5)
	assert(friend.inv.Log == 0)
	friend.inv.Log = 9
	e.game.Players:remove(friend)
	local back = e:join(2, 1, false)
	e.task.step(5)
	assert(back.inv.Log == 9)
	e:close()
	assert(db.values.player_1_s3 and not db.writes[key] and not db.writes[guest])
end

do
	local db, e = seeded()
	local owner, friend = e:join(1, 2), e:join(2, 2)
	e.task.step(6)
	owner.inv.Log = 13
	e.game.Players:remove(owner)
	friend.inv.Log = 42
	e.task.step(61)
	e:close()
	assert(db.writes.player_1_s2 == 1 and db.values.player_1_s2.inventory.Log == 13)
	assert(db.values.guest_2_1_2.inventory.Log == 42 and not db.writes.player_2 and not db.writes[key])
end

do
	local db, e = seeded()
	local p = e:join(1)
	e.task.step(6)
	local garden = e.raft:FindFirstChild("Garden")
	garden.attrs.Contents = string.rep("я", 2095000)
	e:manual(p)
	local bytes = #serde.encode("json", db.values[key])
	assert(p.reply and bytes > 4190000 and bytes <= 4194304)
	e.task.step(4)
	garden.attrs.Contents ..= string.rep("я", 4096)
	e:manual(p)
	assert(p.reply == false and db.writes[key] == 1 and db.writes[index] == 1 and #serde.encode("json", db.values[key]) == bytes)
	print("JSON около лимита, байт", bytes)
end
print("OK RaftSaveSystem")

-- Одиночный сбой чтения повторяется, старый слот цел и продолжает записываться.
do
	local db, e = seeded()
	local reads = 0
	db.readHook = function(k)
		if k ~= key then return end
		reads += 1
		if reads == 1 then error("одиночный сбой") end
	end
	local owner = e:join(1)
	e.task.step(15)
	assert(reads == 2 and owner.attrs.RaftSaveApplied and owner.inv.Log == 37)
	owner.inv.Log = 41
	e:close()
	assert(db.values[key].inventory.Log == 41)
end

-- Запись прошла, а ответ потерян. Следующая запись той же сессии не чужая.
do
	local Guard = require("../src/ServerScriptService/RaftSaveGuard")
	local Mock = require("./save_mock")
	local db = Mock.store()
	local mine, other = { writer = "A", slot = false }, { writer = "B", slot = false }
	local update = db.UpdateAsync
	db.UpdateAsync = function(self, k, f) update(self, k, f) error("ответ потерян") end
	assert(not pcall(Guard.write, db, mine, "slot", { n = 1 }))
	db.UpdateAsync = update
	Guard.write(db, mine, "slot", { n = 2 })
	assert(db.values.slot.n == 2)
	assert(not pcall(Guard.write, db, other, "slot", { n = 3 }) and db.values.slot.n == 2)
end
print("OK повтор чтения и потерянный ответ записи")
