local C = if script then require(script.Parent.ShopConfig) else require("./ShopConfig")
local Rules = {}
local total = 0
for _, g in C.groups do total += g.weight end

-- Целочисленные билеты, включая последний слот. Таблица шансов и розыгрыш общие.
local function tickets(g, last)
	local bonus = last and C.pack.voucherChance or 0
	return if g.weight == 0 then bonus*total else g.weight*(100-bonus)
end

function Rules.odds(g, last)
	return tickets(g,last) / total / #g.items
end

function Rules.draw(integer)
	local cards = {}
	local n = integer(2,3)
	for i=1,n do
		local ticket = integer(1,100*total)
		for _, g in C.groups do
			ticket -= tickets(g,i == n)
			if ticket <= 0 then
				local id = g.items[integer(1,#g.items)][1]
				table.insert(cards,{id=id, amount=integer(1,g.max)})
				break
			end
		end
	end
	return cards
end

-- Сутки по UTC, неделя с понедельника.
local function period(item, now)
	local day = now // 86400
	return item.weekly and (day+3)//7 or day
end

function Rules.remaining(shop, item, now)
	if not item.limit then return math.huge end
	local entry = shop.limits and shop.limits[item.id or "swap7"]
	return item.limit - (entry and entry.period == period(item,now) and entry.count or 0)
end

local function count(shop, item, now)
	if not item.limit then return end
	local used = item.limit - Rules.remaining(shop,item,now)
	shop.limits = shop.limits or {}
	shop.limits[item.id or "swap7"] = {period=period(item,now),count=used+1}
end

-- Ни одна из операций ниже не вызывает внешнюю выдачу внутри UpdateAsync.
local function collect(data, id, amount)
	local shop = data.shop
	if id == "Pirate" then
		data.pirate += amount
	else
		shop.cards = shop.cards or {}
		shop.cards[id] = (shop.cards[id] or 0) + amount
	end
end

function Rules.pack(data, now, token, cards)
	local shop = data.shop or {}
	if shop.pending then
		if shop.pending.token == token then return true end
		return false, "Сначала открой купленный пак"
	end
	if Rules.remaining(shop,C.pack,now) <= 0 then return false, "Лимит на сегодня" end
	if not (data.pirate >= C.pack.price) then return false, "Не хватает монет" end
	data.shop = shop
	data.pirate -= C.pack.price
	count(shop,C.pack,now)
	shop.pending = {token=token, cards=cards}
	return true
end

function Rules.open(data, token)
	local shop = data.shop
	if not shop or type(token) ~= "string" then return false end
	if shop.lastOpened == token then return true end
	if not shop.pending or shop.pending.token ~= token then return false, "Пак уже открыт" end
	for _, card in shop.pending.cards do collect(data,card.id,card.amount) end
	shop.pending, shop.lastOpened = nil, token
	return true
end

function Rules.free(data, now, token)
	local shop = data.shop or {}
	if shop.freeToken == token then return true end
	if (shop.nextFree or 0) > now then return false, "Награда ещё не готова" end
	data.shop = shop
	shop.nextFree, shop.freeToken = now+C.free.cooldown, token
	collect(data,"Pirate",C.free.amount)
	return true
end

function Rules.receipt(data, now, item, purchaseId)
	if type(purchaseId) ~= "string" or purchaseId == "" or not C.ready(item) or not item.productId then return false end
	local shop = data.shop or {}
	local receipts = shop.receipts or {}
	if receipts[purchaseId] then return receipts[purchaseId] == item.id end
	if Rules.remaining(shop,item,now) <= 0 then return false, "Лимит исчерпан" end
	data.shop = shop
	receipts[purchaseId] = item.id
	shop.receipts = receipts
	count(shop,item,now)
	collect(data,"Pirate",(item.coins or 0)+(item.pirate or 0))
	if item.card then collect(data,item.card,1) end
	return true
end

function Rules.activate(data, now)
	data.shop = data.shop or {}
	-- Владение Game Pass остаётся навсегда. Повторный вход не продлевает срок.
	data.shop.freeAdUntil = data.shop.freeAdUntil or now+C.pass.duration
	return true
end

return Rules
