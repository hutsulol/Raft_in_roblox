local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local D = require(RS:WaitForChild("RebirthDefs"))
local Guard = require(script.Parent:WaitForChild("RaftSaveGuard"))
local L = require(script.Parent:WaitForChild("RebirthLedger"))(D)
local event = Instance.new("RemoteEvent")
event.Name, event.Parent = "Rebirth", RS

local Service = {}
local run, store, fresh, captain
local present, accounts, roster, results = {}, {}, {}, {}
local sessions, busy = {}, {}
local saving, settling, conflict = false, false, false
local confirmation, finaleOffer, reviving
local function guid() return Http:GenerateGUID(false) end
local function uid(p) return tostring(p.UserId) end
local function now() return workspace:GetServerTimeNow() end
local function day() return _G.GetDayCount and _G.GetDayCount() or 1 end

local function message(p, body)
	if p.Parent == Players and _G.NotifyPlayer then
		_G.NotifyPlayer(p, {type="warn", title="Ребёрты", body=body})
	end
end

function Service.ending()
	return run and (run.closed or run.pending ~= nil or settling or reviving)
end

-- До восстановления мира проверяем и ручной слот, и АВТО по одному ключу.
function Service.inspect(db, data, key)
	local id = data.runId or ("old_"..key.."_"..tostring(data.savedAt or 0))
	local saved = L.read(db, id, now())
	if saved and saved.pending and not run then
		task.wait(math.clamp(saved.pending-now()+.5,0,70))
		saved = L.read(db,id,now())
	end
	if saved and saved.closed then return true end
	assert(not (saved and saved.pending), "Команда ещё может возродиться")
	data.runId = id
	if not run then
		run, store, fresh = saved or L.new(id,true), db, false
		if not saved then
			run.last = math.max(0, ((data.extra and data.extra.dayCount) or 1)-1)
		end
	end
	assert(run.id == id, "Другой забег")
	return false
end

local function commit()
	while saving do task.wait() end
	if conflict then return false end
	saving = true
	local token = guid()
	-- Снимок не должен меняться между повторами преобразования.
	local snapshot = Guard.copy(run)
	local success = false
	for i=1,3 do
		local ok, wrote = pcall(L.write, store, snapshot, token)
		if ok then
			if wrote then
				run.rev, run.token, success = snapshot.rev, token, true
			else
				conflict = true
				warn("[Ребёрты] Другая версия забега "..run.id)
			end
			break
		end
		warn("[Ребёрты] "..tostring(wrote))
		if i < 3 then task.wait(i) end
	end
	saving = false
	return success
end

local function publish()
	workspace:SetAttribute("RebirthStorm", run.storm)
	workspace:SetAttribute("RebirthHull", D.mult("hull",run.hull))
	if _G.RecomputeRaftHP then _G.RecomputeRaftHP() end
end

local function captainHere(p)
	return captain == p and _G.IsRaftOwner(p)
end

local function dayOne()
	return fresh and day() == 1 and run.days == 1 and run.last == 0
end

local function push(p, mode)
	local a, s = accounts[p], sessions[p]
	if not a or not s or p.Parent ~= Players then return end
	local owner = captainHere(p)
	event:FireClient(p, mode or "state", {
		balance=a.balance, levels=a.levels, unlocked=a.unlocked, storm=run.storm,
		choose=owner and dayOne() and not run.locked, captain=owner,
		buy=results[p] ~= nil or dayOne() and not Service.ending(),
		restart=owner and run.days >= D.restartDay and not Service.ending(),
		finale=run.finale, result=results[p], deadline=s.deadline,
		confirm=confirmation, offer=finaleOffer, intro=not a.first,
	})
end

local function broadcast(mode)
	for p in accounts do push(p,mode) end
end

local function pay(p, ended)
	local key = type(p) == "number" and tostring(p) or uid(p)
	if not ended.members[key] then return end
	local a = _G.UpdateRebirth(p, function(raw)
		local account = L.account(raw)
		L.pay(account,ended,key)
		return account
	end)
	if not a then return end
	for _, receipt in a.paid do
		if receipt.id == ended.id then return a, receipt.result end
	end
end

local function benefits(p, m, before)
	local levels = m.levels
	for id in D.rate do p:SetAttribute("Rebirth_"..id,D.mult(id,levels[id])) end
	publish()
	if not before then return end
	local stock = levels.stock - (before.stock or 0)
	if stock > 0 then
		for kind, amount in D.stock do _G.AddResourceToInventory(p,kind,amount*stock) end
	end
	if levels.harp > (before.harp or 0) then
		local bp = p:WaitForChild("Backpack",10)
		local tool = RS:WaitForChild("Harpoon",10)
		if bp and tool and tool:IsA("Tool") then tool:Clone().Parent = bp end
	end
	local count = levels.worker - (before.worker or 0)
	if count > 0 and _G.GrantStartWorkers then _G.GrantStartWorkers(p,count) end
end

local function enroll(p, m, previous)
	local before = m.levels
	local grant = fresh and not before
	local token = guid()
	local account = _G.UpdateRebirth(p, function(raw)
		local latest = L.account(raw)
		if previous and previous.members[uid(p)] and previous.members[uid(p)].unlockTo then
			L.unlock(latest,previous,uid(p))
		end
		latest.current = run.id
		return latest, grant and L.start(latest,run.id,latest.levels.cash,token) or 0
	end,token)
	if not account then return end
	L.apply(run,m,before or account.levels)
	if not commit() then return end
	accounts[p] = account
	if p.Parent == Players then
		benefits(p,m,grant and {} or nil)
		push(p,"state")
	end
end

function Service.join(db,p,id,newGame,owner,data)
	if not db or _G.__RaftSaveDisabled then return end
	if not run then run, store, fresh = L.new(id,not newGame), db, newGame end
	if run.id ~= id or run.closed then return end
	if owner and not captain then captain = p end
	local key = uid(p)
	local m = L.member(run,key,owner and data and data.daysSurvived)
	roster[key], present[key], sessions[p] = p, true, {}
	publish()
	while p.Parent == Players and not (_G.RebirthProfile and _G.RebirthProfile(p)) do task.wait(.25) end
	if p.Parent ~= Players then return end
	local a = L.account(_G.RebirthProfile(p))
	local previous = run
	if a.current and a.current ~= id then
		local ok
		ok, previous = pcall(L.read,db,a.current,now())
		if not ok then message(p,"Не удалось проверить прошлый забег") return end
		if previous and previous.pending then
			task.wait(math.max(0,previous.pending-now())+.5)
			ok, previous = pcall(L.read,db,a.current,now())
			if not ok or previous and previous.pending then return end
		end
		if previous and previous.closed then
			local restored, receipt = pay(p,previous)
			if not restored then return end
			if receipt and receipt.total > 0 then message(p,"Прошлый забег  +"..receipt.total.." ребёртов") end
		end
	end
	if run.closed then pay(p,run) return end
	enroll(p,m,previous)
end

_G.RebirthDawn = function(night, beaten)
	if not run or reviving or not L.dawn(run,night,present,beaten) then return end
	local finale = run.finale and night == D.finale
	if finale then
		finaleOffer = true
		for p,a in accounts do run.members[uid(p)].unlockTo = math.min(a.unlocked+1,D.storm.max) end
	end
	publish()
	broadcast(finaleOffer and "finale" or "state")
	task.spawn(function()
		if not commit() or not finale then return end
		for p in accounts do
			local key = uid(p)
			if not run.members[key].unlockTo then continue end
			task.spawn(function()
				local a = _G.UpdateRebirth(p,function(raw)
					local latest = L.account(raw)
					L.unlock(latest,run,key)
					return latest
				end)
				if a and accounts[p] then accounts[p] = a push(p) end
			end)
		end
	end)
end

-- Для съёмки в Studio проводим несколько рассветов с одной записью журнала.
if game:GetService("RunService"):IsStudio() then
	_G.RebirthTestNights = function(last)
		assert(run and next(accounts) and not Service.ending(), "Дождись загрузки забега")
		assert(last % 1 == 0 and last > run.last and last <= D.finale, "Нужен номер следующей или более поздней ночи до финала")
		for n=run.last+1,last-1 do L.dawn(run,n,present) end
		RS.DayCount:SetAttribute("Skipped",true)
		_G.SetDayCount(last+1)
		_G.RebirthDawn(last)
	end
end

-- Целые монеты и предметы. Остаток не теряется на коротких циклах пресса.
_G.RebirthExtra = function(p, kind, amount)
	local m = run and run.members[uid(p)]
	if not m or not m.levels then return 0 end
	local key = kind.."Fraction"
	local value = (m[key] or 0) + amount*D.rate[kind]*m.levels[kind]
	local extra = math.floor(value+1e-6)
	m[key] = value-extra
	return extra
end

_G.RebirthDamage = function(p) return p:GetAttribute("Rebirth_dmg") or 1 end

_G.RebirthEnemy = function()
	return run and D.enemy(run.storm,day()) or 1
end

_G.RebirthWind = function()
	if not run or not L.wind(run) then return end
	task.spawn(commit)
	event:FireAllClients("wind")
	return D.wind
end

_G.RebirthOffer = function(timeout)
	if not run or reviving or not L.offer(run,now()+timeout+5) then return false end
	confirmation, finaleOffer = nil, nil
	workspace:SetAttribute("RebirthEnding",true)
	event:FireAllClients("hide")
	if not commit() then warn("[Ребёрты] Не записан выбор возрождения") end
	return true
end

_G.RebirthRevive = function()
	if not run then return true end
	if settling or reviving or not L.revive(run) then return false end
	reviving = true
	local ok = commit()
	reviving = false
	if not ok then
		run.pending = now()+5
		return false
	end
	workspace:SetAttribute("RebirthEnding",nil)
	return true
end

local function leave(p)
	local s = sessions[p]
	if not s or s.leaving or p.Parent ~= Players then return end
	s.leaving = true
	if not _G.TeleportPlayersToLobby({p}) then
		s.leaving = false
		event:FireClient(p,"failed")
	end
end

game:GetService("TeleportService").TeleportInitFailed:Connect(function(p)
	local s = sessions[p]
	if s and s.leaving then
		s.leaving = false
		event:FireClient(p,"failed")
	end
end)

local function showResult(p, receipt)
	local s = sessions[p]
	if not s or p.Parent ~= Players then return end
	results[p] = receipt
	s.deadline, s.limit = now()+12, now()+180
	push(p,"results")
	task.spawn(function()
		while p.Parent == Players and (now() < s.deadline or busy[p]) do task.wait(.5) end
		leave(p)
	end)
end

local paying = 0

local function finish()
	if not run then return false end
	if reviving then
		while reviving do task.wait() end
		if not run.pending then return true end
	end
	if settling or run.closed then return true end
	settling = true
	local pending, offer = run.pending, finaleOffer
	confirmation, finaleOffer = nil, nil
	workspace:SetAttribute("RebirthEnding",true)
	L.close(run)
	if not commit() then
		warn("[Ребёрты] Не подтверждено завершение "..run.id)
		event:FireAllClients("error")
		settling = false
		if not conflict then
			run.closed, run.pending = nil, pending
			if not pending then
				finaleOffer = offer
				workspace:SetAttribute("RebirthEnding",nil)
				broadcast("state")
			end
		end
		return false
	end
	for key in run.members do
		local p = roster[key]
		if p and not (_G.RebirthProfile and _G.RebirthProfile(p)) then
			if p.Parent == Players then task.delay(2,leave,p) end
			continue
		end
		paying += 1
		task.spawn(function()
			local ok, a, receipt = pcall(pay,p or tonumber(key),run)
			paying -= 1
			if not ok then warn("[Ребёрты] "..tostring(a)) end
			if not p then return end
			if ok and a then
				accounts[p] = a
				showResult(p,receipt)
			elseif p.Parent == Players then
				event:FireClient(p,"error")
				task.delay(4,leave,p)
			end
		end)
	end
	settling = false
	return true
end
_G.RebirthFinish = finish

local function act(p, action, id, expected)
	local a, s = accounts[p], sessions[p]
	if not s or not a then return end
	if action == "ready" then
		-- Само окно на старте не открываем (решение владельца): бонусы — в настройках.
		push(p,results[p] and "results" or "state")
		return
	end
	if action == "lobby" and run.closed then leave(p) return end
	if action == "shop" and results[p] and now() < s.deadline then
		s.deadline = math.min(s.limit,now()+30)
		event:FireClient(p,"deadline",s.deadline)
		return
	end
	if action == "buy" and (results[p] and now() < s.deadline or dayOne() and not Service.ending()) then
		if type(id) ~= "string" or not D.byId[id] or expected ~= a.levels[id] then return end
		local cost = D.byId[id].cost[expected+1]
		if not cost or a.balance < cost then return end
		if results[p] then s.deadline = math.min(s.limit,now()+30) end
		local m = run.members[uid(p)]
		local active = not run.closed
		local token = guid()
		local bought = _G.UpdateRebirth(p,function(raw)
			local latest = L.account(raw)
			if latest.purchase == token then return latest end
			if not L.buy(latest,id,expected) then return nil end
			latest.purchase = token
			return latest, active and id == "cash" and L.start(latest,run.id,latest.levels.cash,token) or 0
		end,token)
		if not bought then event:FireClient(p,"denied") return end
		accounts[p] = bought
		if active and not Service.ending() then
			local before = m.levels
			L.apply(run,m,bought.levels)
			if commit() then benefits(p,m,before) end
		end
		push(p)
		return
	end
	if Service.ending() or not captainHere(p) then return end
	if action == "storm" and dayOne() and L.choose(run,id,a.unlocked) then
		if commit() then publish() broadcast() end
	elseif action == "restart" and run.days >= D.restartDay and not confirmation then
		confirmation = guid()
		local token = confirmation
		broadcast("confirm")
		task.delay(20,function()
			if confirmation == token then confirmation = nil broadcast("hide") end
		end)
	elseif action == "confirm" and confirmation and confirmation == id then
		finish()
	elseif action == "cancel" then
		confirmation, finaleOffer = nil, nil
		broadcast("hide")
	elseif action == "finish" and run.finale and finaleOffer then
		finish()
	end
end

event.OnServerEvent:Connect(function(p, action, id, expected)
	local s = sessions[p]
	if not s or busy[p] or s.leaving then return end
	local limit = action == "shop" and "ping" or "next"
	if os.clock() < (s[limit] or 0) then return end
	s[limit] = os.clock()+.18
	busy[p] = true
	local ok, err = pcall(act,p,action,id,expected)
	busy[p] = nil
	if not ok then warn("[Ребёрты] "..tostring(err)) end
end)

Players.PlayerRemoving:Connect(function(p)
	local key = uid(p)
	if roster[key] ~= p then return end
	if p == captain then
		captain = nil
		if confirmation then confirmation = nil broadcast("hide") end
	end
	present[key], sessions[p], accounts[p], results[p] = nil,nil,nil,nil
	if run.pending and not next(present) then finish() end
end)

game:BindToClose(function()
	if run and run.pending then finish() end
	while settling or reviving or saving or paying > 0 or next(busy) do task.wait() end
end)

return Service
