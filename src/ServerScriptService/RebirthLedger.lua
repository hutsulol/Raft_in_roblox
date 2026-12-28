-- Один журнал на runId для всех слотов. Счёт и квитанции живут в ключе игрока.
return function(D)
	local L = {}
	local function bounded(n, max)
		return math.clamp(math.floor(tonumber(n) or 0), 0, max)
	end

	function L.account(raw)
		local a = raw or {}
		a.balance = bounded(a.balance, 2^53-1)
		a.unlocked = bounded(a.unlocked, D.storm.max)
		a.levels = a.levels or {}
		for _, u in D.up do a.levels[u.id] = bounded(a.levels[u.id], #u.cost) end
		a.paid = a.paid or {}
		return a
	end

	function L.buy(a, id, expected)
		local u = D.byId[id]
		if not u or expected ~= a.levels[id] then return false end
		local cost = u.cost[expected+1]
		if not cost or a.balance < cost then return false end
		a.balance -= cost
		a.levels[id] += 1
		return true
	end

	function L.new(id, saved)
		return {id=id, rev=0, members={}, storm=0, hull=0, wind=0, days=1, last=0, locked=saved or false}
	end

	function L.member(run, uid, carried)
		if not run.members[uid] then
			local days = bounded(carried, D.finale+1)
			local m = {days=math.max(1,days), nights={}}
			for i=1,days-1 do m.nights[tostring(i)] = true end
			run.members[uid] = m
			run.days = math.max(run.days, m.days)
			run.last = math.max(run.last, m.days-1)
		end
		return run.members[uid]
	end

	function L.choose(run, level, unlocked)
		if run.locked or run.days ~= 1 or type(level) ~= "number" or level%1 ~= 0
			or level < 0 or level > math.min(unlocked,D.storm.max) then return false end
		run.locked, run.storm = true, level
		return true
	end

	function L.dawn(run, night, present, bossBeaten)
		if run.pending or run.closed or night <= run.last then return false end
		run.last, run.locked = night, true
		run.days += 1
		for uid in present do
			local m = run.members[uid]
			if m then
				m.days += 1
				-- nil — капитана в этой волне нет. false — ушёл живым.
				if night <= D.finale then m.nights[tostring(night)] = bossBeaten ~= false end
			end
		end
		if night == D.finale and run.days > D.finale then run.finale = true end
		return true
	end

	function L.apply(run, m, levels)
		m.levels = table.clone(levels)
		run.hull = math.max(run.hull, levels.hull)
		run.wind = math.max(run.wind, levels.wind)
	end

	function L.wind(run)
		if run.closed or run.pending or run.used or run.wind == 0 then return false end
		run.used = true
		return true
	end

	-- Подъёмные вновь доступны только после зачётного завершения. При покупке
	-- ещё одного уровня в первый день выдаём только разницу.
	function L.start(a, id, level, token)
		if level == 0 or a.cashLock and a.cashLock ~= id then return 0 end
		local paid = a.cashLock == id and a.cashLevel or 0
		if level <= paid then return 0 end
		a.cashLock, a.cashLevel, a.cashToken = id, level, token
		a.cashAmount = (level-paid)*D.cash
		return a.cashAmount
	end

	function L.offer(run, deadline)
		if run.pending or run.closed then return false end
		run.pending = deadline
		return true
	end

	function L.revive(run)
		if run.closed or not run.pending then return false end
		run.pending = nil
		return true
	end

	function L.close(run)
		if run.closed then return false end
		run.pending, run.closed = nil, true
		return true
	end

	function L.unlock(a, run, uid)
		local m = run.members[uid]
		if run.finale and m and m.days >= D.minDay and m.nights[tostring(D.finale)] ~= nil then
			-- Та же цель при продолжении после финала и при окончательном расчёте.
			a.unlocked = math.min(math.max(a.unlocked,m.unlockTo or a.unlocked+1),D.storm.max)
		end
	end

	function L.pay(a, run, uid)
		if not run.closed or not run.members[uid] then return end
		for _, receipt in a.paid do
			if receipt.id == run.id then return receipt.result end
		end
		local result = D.result(run.members[uid], run.storm, not a.first)
		a.balance += result.total
		if result.total > 0 then
			a.first, a.cashLock = true, nil
			L.unlock(a,run,uid)
		end
		if a.current == run.id then a.current = nil end
		table.insert(a.paid, {id=run.id, result=result})
		if #a.paid > 32 then table.remove(a.paid,1) end
		return result
	end

	-- При потере ответа повтор с той же меткой возвращает зафиксированную версию.
	function L.write(store, run, token)
		local result = store:UpdateAsync("reb_"..run.id, function(old)
			if old and old.token == token then return old end
			if (old and old.rev or 0) ~= run.rev or old and old.closed then return nil end
			local nextRun = table.clone(run)
			nextRun.rev, nextRun.token = run.rev+1, token
			return nextRun
		end)
		if result then run.rev, run.token = result.rev, result.token end
		return result ~= nil
	end

	function L.read(store, id, now)
		local run = store:GetAsync("reb_"..id)
		if not run then return nil end
		assert(run.id == id and type(run.members) == "table" and type(run.rev) == "number")
		if run.pending and now >= run.pending then
			L.close(run)
			assert(L.write(store, run, "timeout_"..run.rev), "Итог изменился")
		end
		return run
	end

	return L
end
