local Shop = {}
Shop.config = if script then require(game:GetService("ReplicatedStorage"):WaitForChild("ShopConfig")) else require("../ReplicatedStorage/ShopConfig")
Shop.prices = Shop.config.residents
Shop.expired = "Час сменился. Выбери товар из новой подборки"
Shop.changed = "Предложение изменилось. Проверь подборку"
Shop.sold = "Уже куплено"

-- Отдельные потоки: смена содержимого рюкзака не меняет розыгрыш жителя.
local function roll(hour, stream)
	local x = bit32.bxor(hour, 0x52A73CDF, stream * 0x9E3779B9)
	for _ = 1, 3 do
		x = bit32.bxor(x, bit32.rshift(x, 16))
		x = bit32.band(x * 0x45D9 + bit32.lshift(x * 0xF3B, 16), 0xFFFFFFFF)
	end
	return bit32.bxor(x, bit32.rshift(x, 16)) / 4294967296
end

-- Последний естественный успех обнуляет счётчик на всех серверах.
function Shop.resident(hour)
	local last = hour
	while roll(last, 0) >= .35 do last -= 1 end
	return (hour - last) % 4 == 0, last == hour
end

function Shop.pool(catalog, available)
	local groups = {}
	for id, def in catalog do
		if available(id) then
			groups[def.stars] = groups[def.stars] or {}
			table.insert(groups[def.stars], id)
		end
	end
	local list, total = {}, 0
	for stars, weight in {46, 29, 16, 7, 2} do
		local ids = groups[stars]
		if ids then
			table.sort(ids)
			total += weight
			table.insert(list, {ids=ids, limit=total})
		end
	end
	return {list=list, total=total}
end

local function pick(list, r, skip)
	local n = #list - (skip and 1 or 0)
	if n < 1 then return nil end
	local index = 1 + math.floor(r * n)
	if skip and index >= skip then index += 1 end
	return list[index], index
end

function Shop.offers(hour, decor, goods, pool, shared)
	local first, index = pick(decor, roll(hour, 1))
	shared = shared or goods
	local third
	if Shop.resident(hour) and pool.total > 0 then
		local r = roll(hour, 3) * pool.total
		for _, group in pool.list do
			if r < group.limit then
				third = pick(group.ids, roll(hour, 4))
				break
			end
		end
	elseif #decor > 1 and (roll(hour, 5) < .5 or #shared < 2) then
		third = pick(decor, roll(hour, 6), index)
	else
		third = pick(shared, roll(hour, 7))
	end
	local second = pick(goods, roll(hour, 2), third and table.find(goods,third))
	return {first, second, third}
end

function Shop.receipt(data, hour, slot)
	local shop = data.hourShop
	return shop and shop.hour == hour and shop.slots[tostring(slot)] or nil
end

-- Только внутри UpdateAsync, после применения дельты PirateSessions.
function Shop.buy(data, now, order, offer)
	local hour, slot = order.hour, order.slot
	local shop = data.hourShop or {}
	if hour ~= now or (shop.hour or 0) > hour then return false, Shop.expired end
	if not offer or offer.id ~= order.id or offer.price ~= order.price then return false, Shop.changed end
	if Shop.receipt(data, hour, slot) then return false, Shop.sold end
	local levels = data.residents or {}
	local decor = data.decorPieces or {}
	local id = offer.id
	local level = levels[id] or 0
	if offer.kind == "resident" and level >= 5 then return false, "Уже пятый уровень" end
	if offer.kind == "decor" and decor[id] then return false, "Рецепт уже открыт" end
	if not (data.pirate >= offer.price) then return false, "Не хватает монет" end
	if offer.kind == "resident" then
		levels[id] = level + 1
		data.residents = levels
	elseif offer.kind == "decor" then
		decor[id] = true
		data.decorPieces = decor
	else
		shop.pending = shop.pending or {}
		if #shop.pending >= 64 then return false, "Сначала сохрани плот" end
		table.insert(shop.pending, {run=order.run, id=id, token=order.token, owner=order.owner, at=order.time})
	end
	if shop.hour ~= hour then shop.hour, shop.slots = hour, {} end
	shop.slots[tostring(slot)] = {id=id, token=order.token}
	data.hourShop = shop
	data.pirate -= offer.price
	return true
end

return Shop
