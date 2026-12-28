-- Баланс plan30. Номер ночи — день до рассвета.
local D = {
	min = 1, first = 3, minDay = 3, restartDay = 10, finale = 30,
	night = {{to=4,p=0}, {to=9,p=1}, {to=19,p=2}, {to=30,p=3}},
	boss = { [10]=5, [20]=10, [30]=20 },
	storm = { k=.15, pts=.25, max=10 },
	stock = {Log=25, Leaves=20, Plastic=15},
	cash = 75, wind = .30,
	rate = {hull=.06, dmg=.04, hook=.05, trade=.04, food=-.08},
	up = {
		{id="stock", n="Запасливый", e="Брёвна, листья и пластик на старте", cost={3,6,10}},
		{id="hull", n="Крепкий корпус", e="Прочность плота", cost={3,6,11,18,26}},
		{id="dmg", n="Меткая рука", e="Урон своего оружия", cost={3,6,11,18,26}},
		{id="hook", n="Цепкий крюк", e="Улов крюка", cost={3,6,11,18,26}},
		{id="trade", n="Деловая жилка", e="Монеты от построек и пресса", cost={3,6,11,18,26}},
		{id="cash", n="Подъёмные", e="Монеты на старте", cost={3,6,10}},
		{id="food", n="Закалка", e="Расход сытости и воды", cost={3,6,10}},
		{id="harp", n="Старая острога", e="Острога в рюкзаке со старта", cost={8}},
		{id="worker", n="Верный рабочий", e="Рабочие в команде со старта", cost={15,30}},
		{id="wind", n="Второе дыхание", e="Спасение плота раз за игру", cost={40}},
	},
}
D.byId = {}
for _, u in D.up do D.byId[u.id] = u end

function D.mult(id, level)
	return 1 + D.rate[id] * (level or 0)
end

function D.effect(id, level)
	if id == "stock" then
		return ("%d / %d / %d"):format(D.stock.Log*level, D.stock.Leaves*level, D.stock.Plastic*level)
	elseif id == "cash" then return tostring(D.cash*level)
	elseif id == "harp" then return level == 0 and "нет" or "есть"
	elseif id == "worker" then return tostring(level)
	elseif id == "wind" then return level == 0 and "нет" or ("%d%% прочности"):format(D.wind*100) end
	return ("%+d%%"):format(math.round(D.rate[id]*level*100))
end

function D.enemy(level, day)
	if day <= 3 then return 1 end
	return 1 + D.storm.k * math.clamp(level, 0, D.storm.max)
end

function D.result(member, storm, first)
	local r = {days=member.days, nights=0, bosses=0, minimum=0, storm=0, first=0, total=0}
	if r.days < D.minDay then return r end
	for key, beaten in member.nights do
		local n = tonumber(key)
		for _, band in D.night do
			if n <= band.to then r.nights += band.p break end
		end
		if beaten then r.bosses += D.boss[n] or 0 end
	end
	local base = r.nights + r.bosses
	r.minimum = math.max(0, D.min - base)
	base += r.minimum
	r.storm = math.round(base * (1 + D.storm.pts * storm)) - base
	r.first = first and D.first or 0
	r.total = base + r.storm + r.first
	return r
end

return D
