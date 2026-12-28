local Players = game:GetService("Players")
local Rules = require(script.Parent.WorkerRules)
local Sites = require(script.Parent.WorkerSites)
local Team = {}
local labels = {farm = "Ферма", rig = "Вышка", light = "Маяк"}

function Team.start(crews, changed, unlocked)
	local function refresh()
		local teams = {}
		for _, player in Players:GetPlayers() do
			local crew = crews[player]
			if crew and crew.workers then
				table.insert(teams, {owner = player.UserId, player = player, list = crew.workers, residents = crew.list})
			end
		end
		for id, site in Sites.all do if not Sites.live(site) then Sites.all[id] = nil end end
		Rules.reconcile(Sites.all, teams, _G.RaftEconomyReady and _G.RaftEconomyReady())
		for _, team in teams do
			local p = team.player
			if _G.DefenseBusy then
				for _,w in team.list do
					if not w.site and _G.DefenseBusy(p,w.uid) then team.free-=1 end
				end
			end
			if p:GetAttribute("FreeWorkers") ~= team.free then
				p:SetAttribute("FreeWorkers", team.free)
			end
		end
	end

	_G.GrantBoatWorker = function(player, trade)
		local crew = crews[player]
		if not crew or not player.Parent or not player:GetAttribute("RaftSaveApplied") then return false end
		local w, coins = Rules.add(crew.workers, trade, game:GetService("HttpService"):GenerateGUID(false), math.random(#Rules.names))
		if coins and _G.AddPirate then
			_G.AddPirate(player, coins)
		elseif w then
			player:SetAttribute("TeamUnlocked", true)
			player:SetAttribute("FreeWorkers", (player:GetAttribute("FreeWorkers") or 0) + 1)
		else
			return false
		end
		changed:FireClient(player)
		unlocked:FireClient(player, "worker", {trade = trade, title = Rules.trades[trade].name, name = w and w.name, coins = coins})
		return true
	end

	Team.refresh = refresh
	function Team.assign(player, uid, id, resident)
		if not crews[player] or (id ~= nil and type(id) ~= "string") then return {ok = false, why = "Неверное назначение"} end
		if _G.DefenseBusy and _G.DefenseBusy(player,uid) then return {ok=false,why="Занят в защите"} end
		refresh()
		local list = resident and crews[player].list or crews[player].workers
		local ok, why = Rules.assign(list, player.UserId, Sites.all, uid, id)
		if ok then
			refresh()
			for _, other in Players:GetPlayers() do if other ~= player then changed:FireClient(other) end end
		end
		return {ok = ok, why = why}
	end

	function Team.state(player)
		refresh()
		local members, buildings = {}, {}
		for _, site in Sites.all do
			if site.owner and site.owner ~= player.UserId then continue end
			local base, oil, reason = site.rate()
			local c, o = Rules.bonus(site, player.UserId)
			local name = site.island:GetAttribute("MapName") or "Остров"
			table.insert(buildings, {id = site.id, name = site.post or name .. " · " .. labels[site.kind], kind = site.kind,
				used = #site.jobs, cap = site.cap or Rules.places, base = base, oil = oil, reason = reason,
				coinsNow = base * (1 + c / 100), oilNow = oil * (1 + o / 100)})
		end
		table.sort(buildings, function(a, b) return a.id < b.id end)
		for _, w in ipairs(crews[player] and crews[player].workers or {}) do
			local info = table.clone(w)
			info.title = Rules.trades[w.trade].name
			info.rates = {}
			for _, b in buildings do
				local c, o = Rules.rate(w.trade, b.kind)
				info.rates[b.id] = {coins = b.base * c / 100, oil = b.oil * o / 100}
			end
			table.insert(members, info)
		end
		return {list = members, sites = buildings, limit = Rules.limit}
	end

	task.spawn(function()
		local visuals = require(script.Parent.WorkerDisplay)
		local previous
		while true do
			task.wait(2)
			refresh()
			local status = {}
			for id, site in Sites.all do
				local base = site.rate()
				table.insert(status, id .. ":" .. base .. ":" .. #site.jobs)
			end
			table.sort(status)
			local key = table.concat(status, "|")
			if previous ~= key then
				previous = key
				changed:FireAllClients()
			end
			local ok, err = pcall(visuals.sync, Sites.all)
			if not ok then warn("[Рабочие] " .. tostring(err)) end
		end
	end)
end

return Team
