local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local rs = game:GetService("ReplicatedStorage")

local AssetFind = require(rs:WaitForChild("AssetFind"))

local gear = rs:WaitForChild("OceanGear")
local raft = require(script.Parent.OceanBootstrap)
local gearRemote = gear.Trade
local cargo = require(gear.Cargo)
local flow = require(rs.Current)
local drift = Instance.new("Folder")
drift.Name = "Flotsam"
drift.Parent = workspace

local COLLECT_RANGE = 60
rs:SetAttribute("ResourceCollectRange", COLLECT_RANGE)
local collectEvent = rs:FindFirstChild("CollectResource")
if not collectEvent then
	collectEvent = Instance.new("RemoteEvent")
	collectEvent.Name = "CollectResource"
	collectEvent.Parent = rs
end

local collectNotify = rs:FindFirstChild("CollectNotify")
if not collectNotify then
	collectNotify = Instance.new("RemoteEvent")
	collectNotify.Name = "CollectNotify"
	collectNotify.Parent = rs
end

local function user(p)
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 and not hum.Sit then return char:FindFirstChild("HumanoidRootPart") end
end
local function message(p, text)
	gearRemote:FireClient(p, "Notice", text)
end

-- Keep the combat remote for live octopuses only. No flotsam can take click damage.
local function getResourceFromPart(part)
	-- ПИЯВКА — НЕ РЕСУРС. Она сидит внутри модели заражённого бревна, у которой
	-- стоит тег Resource, поэтому клик по пиявке засчитывался как добыча бревна.
	-- Её нужно убивать оружием (топор/револьвер бьют по Humanoid), а не мышкой.
	if part:FindFirstAncestor("leech_rigged") then
		return nil
	end

	if CollectionService:HasTag(part, "Resource") then
		return part
	end

	local model = part:FindFirstAncestorOfClass("Model")
	if model and CollectionService:HasTag(model, "Resource") then
		return model
	end

	return nil
end
local function damageResource(resource, amount)
	local hp = resource:GetAttribute("ResourceHP")
	local maxHP = resource:GetAttribute("ResourceMaxHP")
	if not hp or not maxHP or hp <= 0 then return 0 end

	hp = math.max(0, hp - amount)
	resource:SetAttribute("ResourceHP", hp)

	-- Notify all clients so everyone's progress bar updates
	local totalDamage = maxHP - hp
	collectNotify:FireAllClients("progress", resource, totalDamage, maxHP)

	return hp
end
local CLICK_MIN_INTERVAL = 0.08
local lastCollectClick = setmetatable({}, { __mode = "k" })

collectEvent.OnServerEvent:Connect(function(player, targetPart, hitPos)

	if typeof(targetPart) ~= "Instance" or not targetPart:IsA("BasePart") or not targetPart:IsDescendantOf(workspace) then return end
	local resource = getResourceFromPart(targetPart)
	if not resource or resource:GetAttribute("OctopusClickable") ~= true then return end
	local root = user(player)
	if not root or (targetPart.Position - root.Position).Magnitude > COLLECT_RANGE then return end
	local now = os.clock()
	if now - (lastCollectClick[player] or -1) < CLICK_MIN_INTERVAL then return end
	if (resource:GetAttribute("ResourceHP") or 0) <= 0 then return end
	lastCollectClick[player] = now
	local hp = damageResource(resource, _G.GetHitPower and _G.GetHitPower(player) or 1)
	if _G.AddStrengthXP then _G.AddStrengthXP(player, 1) end
	if hp == 0 then
		collectNotify:FireAllClients("broke", resource, resource:GetAttribute("ResourceType") or "Meat")
		if _G.OctopusKilled then _G.OctopusKilled(player, resource) end
	end
end)

local floating, nets = {}, {}
local floors = {}
local flat = Vector3.new(1,0,1)
local NET_CAPACITY, NET_RANGE = 6, 9
local function track(tile)
	if tile.Name == "Net_Part" or tile:GetAttribute("TileKind") == "net" then
		nets[tile] = {slots = {}}
	elseif tile.Name == "Raft_part" then floors[tile] = true end
end
for _, child in raft:GetChildren() do track(child) end
raft.ChildAdded:Connect(track)
raft.ChildRemoved:Connect(function(child)
	local state = nets[child]
	if state and state.prompt then state.prompt:Destroy() end
	nets[child], floors[child] = nil, nil
end)

-- Pack the full-size models on the 8.24 x 9.1 cloth, only when its contents
-- change. Try both orientations and settle on the lowest available support.
local function arrangeNet(slots)
	-- Broad, loose bundles settle together in the sag of the mesh. They
	-- should not form a rigid shelf on top of a bottle or a barrel.
	local bed = 0
	for index = 1, NET_CAPACITY do
		local m = slots[index]
		if not m or (m.Name ~= "Leaves" and m.Name ~= "Compost") then continue end
		local spec = cargo.types[m.Name]
		local yaw = index*2.4
		local offset = CFrame.new(.29*math.cos(yaw),bed+spec.height*.5+.12,.44*math.sin(yaw))
			*CFrame.Angles(.055*math.sin(yaw),yaw,0)
		if m.Name=="Leaves" then offset *= CFrame.new(-.18,0,.74) end
		m:SetAttribute("NetOffset",offset)
		bed += spec.height*.36
	end
	local pile = {}
	for index = 1, NET_CAPACITY do
		local m = slots[index]
		if not m or m.Name=="Leaves" or m.Name=="Compost" then continue end
		local spec = cargo.types[m.Name]
		local best, cost = nil, math.huge
		for turn = 0, 1 do
			local w, d = spec.width*.5, spec.depth*.5
			if turn == 1 then w,d = d,w end
			for ix = -2, 2 do
				for iz = -2, 2 do
					local x, z = ix*(4.05-w)*.5, iz*(4.45-d)*.5
					local rim = math.max((math.abs(x)+w)/4.12,(math.abs(z)+d)/4.55)
					local floor = math.max(-.35 + .65*rim*rim,bed)
					for _,other in pile do
						if math.abs(x-other.x)<w+other.w and math.abs(z-other.z)<d+other.d then
							floor = math.max(floor,other.top)
						end
					end
					local score = floor + .018*(x*x+z*z)
					if score < cost then
						cost = score
						best = {x=x,z=z,w=w,d=d,turn=turn,floor=floor}
					end
				end
			end
		end
		best.top = best.floor + spec.height*.97
		table.insert(pile,best)
		local yaw = best.turn*math.pi*.5 + math.sin(index*2.4)*.045
		local offset = CFrame.new(best.x,best.floor+spec.height*.5,best.z)*CFrame.Angles(0,yaw,0)
		m:SetAttribute("NetOffset",offset)
	end
end
local function refreshNet(state)
	if not state.prompt then return end
	arrangeNet(state.slots)
	local count = 0
	for _ in state.slots do count += 1 end
	state.prompt.ObjectText = ("Сеть  ·  %d/%d"):format(count, NET_CAPACITY)
	state.prompt.Enabled = count > 0
end
local function freeSlot(m,d)
	local state = nets[d.net]
	if state and state.slots[d.slot] == m then
		state.slots[d.slot] = nil
		if not state.busy then refreshNet(state) end
	end
end

local function forget(m, d)
	freeSlot(m,d)
	floating[m] = nil
	if d.button.Parent then d.button:Destroy() end
end
local function release(m, d, now)
	freeSlot(m,d)
	d.net, d.slot, d.prev, d.berth, d.born = nil, nil, nil, nil, now
	d.button.Enabled = true
	m:SetAttribute("NetOffset", nil)
	local link = m:FindFirstChild("CaughtNet")
	if link then link:Destroy() end
	m:SetAttribute("Origin", m.PrimaryPart.Position * flat)
	m:SetAttribute("Born", now)
	m:SetAttribute("NetSlot", nil)
	m:SetAttribute("CaughtInNet", nil)
	m:SetAttribute("Moored", nil)
end
local function moor(m,d,offset)
	d.owner, d.berth, d.offset = nil, workspace:GetServerTimeNow()+35, offset
	m:SetAttribute("HookedBy", nil)
	m:SetAttribute("Moored", true)
	d.button.Enabled = true
end
-- Roll once on the server. An unopened or partly emptied barrel keeps its
-- contents if the line is cancelled, the net moves, or the backpack fills up.
local extras = {"Compost", "Stone", "Potato", "Beet", "Rubbish"}
local function barrelContents()
	return {
		{kind = "Log", amount = math.random(3, 4)},
		{kind = "Plastic", amount = math.random(2, 3)},
		{kind = "Leaves", amount = math.random(2, 3)},
		{kind = extras[math.random(#extras)], amount = math.random(1, 2)},
	}
end

local function collect(player, m, owner, net)
	local d = floating[m]
	local root = user(player)
	if not d or d.claiming or d.owner ~= owner or d.net ~= net or not root or not m.PrimaryPart or not m.Parent then return false end
	-- A net is claimed at its centre, including the far side of the tray.
	if not net and (root.Position - m.PrimaryPart.Position).Magnitude > (owner and 12 or 10) then return false end
	if not _G.GetInventoryCapacity or not _G.AddResourceToInventory then return false end

	-- Reserve this haul before inventory callbacks. Recheck space per type:
	-- two different resources cannot both claim the same last empty slot.
	d.claiming = true
	local kind, pos = m.Name, m.PrimaryPart.Position
	local contents = d.contents or {{kind = kind, amount = m:GetAttribute("ResourceAmount")}}
	local given, total, remaining = {}, 0, 0
	for _, item in contents do
		if item.amount <= 0 then continue end
		local space = _G.GetInventoryCapacity(player, item.kind)
		-- Loose flotsam stays whole. Barrels and nets can be emptied in stages.
		local take = if d.contents or net then math.min(space, item.amount) elseif space >= item.amount then item.amount else 0
		if take > 0 then
			local added = _G.AddResourceToInventory(player, item.kind, take, pos)
			if added and added > 0 then
				item.amount -= added
				if owner and _G.RebirthExtra then
					local extra = _G.RebirthExtra(player,"hook",added)
					if extra > 0 then added += _G.AddResourceToInventory(player,item.kind,extra,pos) end
				end
				total += added
				table.insert(given, {kind = item.kind, amount = added})
			end
		end
		remaining += item.amount
	end

	local handled = remaining == 0
	if handled then
		forget(m, d)
		m:Destroy()
	else
		if d.contents then
			d.button.ActionText = "Забрать ресурсы · осталось " .. remaining
		elseif net and total > 0 then
			m:SetAttribute("ResourceAmount", remaining)
			d.button.ActionText = "Подобрать +" .. remaining
		end
		if not net then message(player, "Освободи место в рюкзаке") end
		-- Preserve any unclaimed cargo on deck for the existing pickup window.
		if owner and ((root.Position - raft.OceanDeck.Position)*flat).Magnitude < 23 then
			local deck = raft.OceanDeck
			local q = deck.CFrame:PointToObjectSpace(pos)
			local height = deck.Size.Y*.5 + cargo.types[kind].height*.5
			moor(m,d,CFrame.new(q.X,height,q.Z))
			handled = true
		end
		d.claiming = nil
	end
	if total > 0 then
		-- Один объект на крюке, даже если бочку разбирают за несколько раз.
		if owner and not d.questCaught and _G.OnQuestEvent then
			d.questCaught = true
			pcall(_G.OnQuestEvent, player, "hook:landed", 1)
		end
		gearRemote:FireClient(player, "Pickup", kind, pos, total, d.slot ~= nil, d.contents and given)
		if remaining == 0 and _G.AddStrengthXP then _G.AddStrengthXP(player, 1) end
		if _G.OnQuestResource then
			for _, item in given do _G.OnQuestResource(player, item.kind, item.amount) end
		end
	end
	-- При полном рюкзаке груз может остаться на палубе без выдачи игроку.
	return handled, total > 0
end
local function takeNet(player,net,state)
	local root = user(player)
	if not root or nets[net] ~= state or net.Parent ~= raft or net:GetAttribute("Sinking") then return end
	if state.busy or not state.prompt or not state.prompt.Enabled or cargo.netAnchor(net) ~= state.anchor then return end
	if (root.Position - state.anchor.Position).Magnitude > NET_RANGE + 1 then return end
	local now = os.clock()
	if now < (state.nextTry or 0) then return end
	state.nextTry = now + .25
	state.busy = true
	local full = false
	for i = 1, NET_CAPACITY do
		local m = state.slots[i]
		if m and not collect(player,m,nil,net) then full = true end
	end
	state.busy = false
	refreshNet(state)
	if full then message(player, "Освободи место в рюкзаке") end
end

local function attachPrompt(net,state,anchor)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectNet"
	prompt.KeyboardKeyCode = Enum.KeyCode.R
	prompt.ActionText = "Забрать всё"
	prompt.MaxActivationDistance = NET_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player) takeNet(player,net,state) end)
	state.prompt = prompt
	refreshNet(state)
	prompt.Parent = anchor
end
-- Anchored flotsam moves by PivotTo. Sweep in the moving grid's coordinates
-- so a turn or a slow frame can't carry a plank straight through the raft.
local deckFrame = raft.OceanDeck.CFrame
local previousDeck = deckFrame
local boards, mouths = {}, {}
local extent = 0
local function centerOf(part)
	local center = deckFrame:PointToObjectSpace(part.Position)
	extent = math.max(extent, math.abs(center.X), math.abs(center.Z))
	return center
end
local function sampleDeck()
	previousDeck, deckFrame = deckFrame, raft.OceanDeck.CFrame
	extent = 0
	table.clear(boards)
	table.clear(mouths)
	for tile in floors do
		local part = if tile:IsA("Model") then tile:FindFirstChild("raft_floor",true) or tile.PrimaryPart else tile
		if part and part:IsA("BasePart") and not tile:GetAttribute("Sinking") then
			table.insert(boards,centerOf(part))
		end
	end
	for net,state in nets do
		local part = cargo.netAnchor(net)
		if part and not net:GetAttribute("Sinking") then
			if part ~= state.anchor then
				if state.prompt then state.prompt:Destroy() end
				state.anchor = part
				attachPrompt(net,state,part)
			end
			mouths[net] = centerOf(part)
		elseif state.anchor then
			state.prompt:Destroy()
			state.anchor, state.prompt = nil, nil
		end
	end
end
-- Segment vs. square: reject on either grid axis or the segment normal.
local function crosses(mid,half,center,radius)
	local p = mid-center
	if math.abs(p.Y)>5+math.abs(half.Y) or math.abs(p.X)>radius+math.abs(half.X)
		or math.abs(p.Z)>radius+math.abs(half.Z) then return false end
	return math.abs(p.X*half.Z-p.Z*half.X) <= radius*(math.abs(half.X)+math.abs(half.Z))
end
local function catch(m, d, pos)
	local q = deckFrame:PointToObjectSpace(pos)
	local prev = if d.prev then previousDeck:PointToObjectSpace(d.prev) else q
	local mid, half = (q+prev)*.5, (q-prev)*.5
	local radius = 5 + math.clamp(cargo.types[m.Name].width*.18,.45,1.3)
	d.prev = pos
	if math.abs(mid.X)>extent+radius+math.abs(half.X) or math.abs(mid.Z)>extent+radius+math.abs(half.Z) then return end
	local target, slot, nearest = nil, nil, math.huge
	local hit = false
	for net, center in mouths do
		if not crosses(mid,half,center,radius) then continue end
		hit = true
		local distance = (center-prev).Magnitude
		if distance >= nearest then continue end
		for i = 1, NET_CAPACITY do
			if not nets[net].slots[i] then
				target, slot, nearest = net, i, distance
				break
			end
		end
	end
	if target then
		local state = nets[target]
		d.net, d.slot, state.slots[slot] = target, slot, m
		d.button.Enabled = false
		local link = Instance.new("ObjectValue")
		link.Name, link.Value, link.Parent = "CaughtNet", target, m
		refreshNet(state)
		m:SetAttribute("NetSlot",slot)
		m:SetAttribute("CaughtInNet",true)
		m:PivotTo(cargo.netPose(state.anchor,deckFrame,m:GetAttribute("NetOffset")))
		gearRemote:FireAllClients("NetHit", m.Name, state.anchor)
		return
	end
	-- Полная сеть занимает клетку палубы, но в boards её нет.
	if not hit then
		for _, center in boards do
			if crosses(mid,half,center,radius) then hit = true break end
		end
	end
	if hit then
		forget(m,d)
		m:SetAttribute("ResourceHP",0)
		m:Destroy()
	end
end
local params = RaycastParams.new()
params.FilterDescendantsInstances = {raft, drift}
params.IgnoreWater = true
params.RespectCanCollide = true
local function onShore(pos)
	local hit = workspace:Raycast(pos + Vector3.yAxis*3, -Vector3.yAxis*3.1, params)
	return hit and (hit.Instance == workspace.Terrain or hit.Instance.Anchored)
end
local haul = require(script.Parent.Salvage.Tether)(user, floating, collect, onShore, message)
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	local now = workspace:GetServerTimeNow()
	haul(now, dt)
	elapsed += dt
	if elapsed < 1/15 then return end
	elapsed %= 1/15
	sampleDeck()
	for m,d in floating do
		if not m.Parent or not m.PrimaryPart then forget(m,d)
		elseif d.owner or d.claiming then continue
		elseif d.berth then
			if now >= d.berth then release(m,d,now) else m:PivotTo(raft.OceanDeck.CFrame*d.offset) end
		elseif d.slot then
			local state = nets[d.net]
			if not state or not state.anchor or state.slots[d.slot] ~= m then release(m,d,now)
			else m:PivotTo(cargo.netPose(state.anchor,deckFrame,m:GetAttribute("NetOffset"))) end
		elseif now - d.born > 120 then
			forget(m,d)
			m:Destroy()
		else
			local cf = cargo.float(m,now)
			m:PivotTo(cf)
			catch(m,d,cf.Position)
		end
	end
end)

local SPAWN_AHEAD_MIN, SPAWN_AHEAD_MAX = 300, 450
local SPAWN_SIDE = 75   -- ± студов ПОПЕРЁК курса

-- ПЕРВЫЕ НЕСКОЛЬКО РЕСУРСОВ — БЛИЖЕ, дальше дистанция обычная.
-- Только ради старта: на общей дистанции первой добычи ждать почти минуту, и море
-- в начале игры выглядит пустым. Счётчик живёт от запуска сервера и не сбрасывается.
local FIRST_CLOSE_COUNT = 3
local CLOSE_AHEAD_MIN, CLOSE_AHEAD_MAX = 170, 260
local CLOSE_SIDE = 45
local spawnedTotal = 0
local INFECTED_FIRST_DAY  = 10
local INFECTED_LOG_CHANCE = 0.02
local INFECTED_PER_DAY    = 2

local infectedDay    = 0     -- день, для которого считаем лимит
local infectedToday  = 0

-- Номер игрового дня из DayNightCircle (IntValue в ReplicatedStorage).
local function currentDay()
	local dc = rs:FindFirstChild("DayCount")
	return (dc and tonumber(dc.Value)) or 1
end

-- Можно ли выпустить ещё одну пиявку прямо сейчас.
local function infectedAllowed()
	local day = currentDay()
	if day < INFECTED_FIRST_DAY then return false end
	if day ~= infectedDay then       -- новый день — счётчик с нуля
		infectedDay = day
		infectedToday = 0
	end
	if infectedToday >= INFECTED_PER_DAY then return false end
	return math.random() < INFECTED_LOG_CHANCE
end

local function spawnResource(kind)
	local root = raft.PrimaryPart
	if not root then return end
	local speed = root.AssemblyLinearVelocity * flat
	-- A spawn location or a sideways cylinder may point straight down.
	local bow = raft.OceanDeck.CFrame.LookVector * flat
	local forward = if speed.Magnitude > .5 then speed.Unit elseif bow.Magnitude > .01 then bow.Unit else -Vector3.zAxis
	local close = spawnedTotal < FIRST_CLOSE_COUNT
	local width = if close then CLOSE_SIDE else SPAWN_SIDE
	local right = Vector3.new(forward.Z,0,-forward.X)
	local now = workspace:GetServerTimeNow()
	local origin
	for _ = 1, 10 do
		local ahead = if close then math.random(CLOSE_AHEAD_MIN,CLOSE_AHEAD_MAX) else math.random(SPAWN_AHEAD_MIN,SPAWN_AHEAD_MAX)
		local side = (math.random()*2-1)*width
		local pos = root.Position*flat + forward*ahead + right*side
		local clear = true
		for _, island in _G.IslandPositions or {} do
			if ((pos-island.center)*flat).Magnitude < (island.radius or 100)+20 then clear=false break end
		end
		for m in floating do
			if m.PrimaryPart and ((pos-m.PrimaryPart.Position)*flat).Magnitude < 12 then clear=false break end
		end
		if clear then origin=pos break end
	end
	if not origin then return end
	local m = cargo.model(kind)
	if kind == "Log" and infectedAllowed() then
		local infected = AssetFind.find("Infected_Log")
		if infected and infected:IsA("Model") and infected.PrimaryPart then
			m:Destroy()
			m = infected:Clone()
			m.Name = kind
			m:SetAttribute("Infected",true)
			infectedToday += 1
		end
	end
	for _, part in m:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		end
	end
	local spec = cargo.types[kind]
	m:SetAttribute("ResourceType",kind)
	m:SetAttribute("ResourceAmount",spec.units)
	m:SetAttribute("Origin",origin)
	m:SetAttribute("Phase",math.random()*math.pi*2)
	m:SetAttribute("Velocity",flow.at(origin)*spec.drag + right*(math.random()-.5)*.28)
	m:SetAttribute("Born",now)
	m:PivotTo(cargo.float(m,now))
	local button = Instance.new("ProximityPrompt")
	button.KeyboardKeyCode = Enum.KeyCode.R
	button.MaxActivationDistance = 8
	button.RequiresLineOfSight = false
	button.ObjectText = spec.name
	button.ActionText = if kind=="Barrel" then "Забрать ресурсы" else "Подобрать +"..spec.units
	button.Parent = m.PrimaryPart
	button.Triggered:Connect(function(p) collect(p,m,nil) end)
	floating[m] = {born=now, button=button, contents=if kind=="Barrel" then barrelContents() else nil}
	m.Parent = drift
	CollectionService:AddTag(m,"Resource")
	spawnedTotal += 1
end

while not workspace:GetAttribute("WaterY") do task.wait(.1) end
-- Front-load a usable recipe, then about one barrel per minute.
for _, kind in {"Log","Plastic","Leaves"} do spawnResource(kind) end
local cycle = 0
while task.wait(5) do
	cycle += 1
	spawnResource("Log")
	if cycle%2 == 0 then spawnResource("Leaves") end
	if cycle%3 == 1 then spawnResource("Plastic") end
	if cycle%4 == 3 then spawnResource("Compost") end
	if math.random() < 1/12 then spawnResource("Barrel") end
end
