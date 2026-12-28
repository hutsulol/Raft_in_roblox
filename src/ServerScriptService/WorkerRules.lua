-- Данные рабочих принадлежат личной команде забега. Места общие для всего сервера.
local Rules = {
	version = 1, limit = 12, places = 2, cap = 30, consolation = 5,
	trades = {
		loader = { name = "Грузчик", coins = 10 },
		mechanic = { name = "Механик", coins = 5, rig = 15 },
	},
	names = {"Лев", "Марк", "Ян", "Макар", "Глеб", "Даня", "Семён", "Роман", "Федя", "Тимур", "Артём", "Иван", "Вадим", "Стас", "Денис", "Антон"},
}

local function valid(s)
	return type(s) == "string" and #s <= 64 and s:match("^[%w_%-]+$") ~= nil
end

function Rules.clean(data)
	local out, seen = {}, {}
	if type(data) ~= "table" or data.version ~= Rules.version or type(data.list) ~= "table" then return out end
	for _, w in ipairs(data.list) do
		if type(w) == "table" and valid(w.uid) and not seen[w.uid] and Rules.trades[w.trade] then
			seen[w.uid] = true
			table.insert(out, {uid = w.uid, trade = w.trade, name = table.find(Rules.names, w.name) and w.name or Rules.names[1],
				site = valid(w.site) and w.site or nil})
			if #out == Rules.limit then break end
		end
	end
	return out
end

function Rules.add(list, trade, uid, index)
	if not Rules.trades[trade] or not valid(uid) then return nil end
	for _, w in list do if w.uid == uid then return nil end end
	if #list >= Rules.limit then return nil, Rules.consolation end
	local w = {uid = uid, trade = trade, name = Rules.names[index]}
	table.insert(list, w)
	return w
end

function Rules.rate(trade, kind)
	if kind == "business" then return 0, 0 end
	local t = Rules.trades[trade]
	if kind == "rig" and t.rig then return t.rig, t.rig end
	return t.coins, 0
end

function Rules.bonus(site, owner)
	local coins, oil = 0, 0
	for _, job in ipairs(site.jobs) do
		if not owner or owner == job.owner then
			local c, o = Rules.rate(job.worker.trade, site.kind)
			coins += c
			oil += o
		end
	end
	return math.min(coins, Rules.cap), math.min(oil, Rules.cap)
end

function Rules.assign(list, owner, sites, uid, id)
	local worker
	for _, w in ipairs(list) do if w.uid == uid then worker = w break end end
	if not worker then return false, "Нет такого рабочего" end
	local target = sites[id]
	if id ~= nil then
		if not target or (target.owner and target.owner ~= owner) then return false, "Постройка недоступна" end
		if worker.site == id then return true end
		if worker.def and not target.post then return false, "Не тот пост" end
		if #target.jobs >= (target.cap or Rules.places) then return false, "Все места заняты" end
	end
	worker.site = id
	return true
end

-- Повторная сборка не удваивает выплаты. Исчезнувшие здания забываем только после загрузки мира.
function Rules.reconcile(sites, teams, ready)
	for _, site in sites do site.jobs = {} end
	for _, team in ipairs(teams) do
		local count = 0
		local function place(w)
			local site = sites[w.site]
			if site and (not w.def or site.post) and (not site.owner or site.owner == team.owner) and #site.jobs < (site.cap or Rules.places) then
				table.insert(site.jobs, {owner = team.owner, worker = w})
			else
				if ready then w.site = nil end
				if not w.def then count += 1 end
			end
		end
		for _, w in ipairs(team.list) do place(w) end
		for _, w in ipairs(team.residents or {}) do if w.site then place(w) end end
		team.free = count
	end
end

return Rules
