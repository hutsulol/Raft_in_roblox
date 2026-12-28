-- Отдельная запись на аккаунт. Лобби подтверждает только оплату.
local Grant = {}

function Grant.record(store, product, userId, receipt)
	if product <= 0 or receipt.ProductId ~= product or receipt.PlayerId ~= userId
		or type(receipt.PurchaseId) ~= "string" or receipt.PurchaseId == "" then return false end
	local saved = store:UpdateAsync("u" .. userId, function(old)
		if not old then return { purchase = receipt.PurchaseId } end
		if old.purchase ~= receipt.PurchaseId then
			-- Отдельная оплата, а не повтор доставки. Оставляем след для поддержки.
			old.extra = old.extra or {}
			old.extra[receipt.PurchaseId] = true
		end
		return old
	end)
	if not saved or not saved.purchase then return false end
	if saved.purchase ~= receipt.PurchaseId then
		warn("[Набор] Повторная оплата", userId, receipt.PurchaseId, saved.purchase)
	end
	return true
end

-- Сначала готовим ОБА инструмента. Крюк из BackPackPickUp тоже занимает место.
function Grant.space(hasBag, needsHook)
	return 2 + (not hasBag and needsHook and 1 or 0)
end

-- Метка и вещи попадают в один снимок. После сбоя между двумя записями
-- проверяем предыдущий слот, прежде чем передать право выдачи другому серверу.
function Grant.reserve(store, key, slot, writer, now, readSlot)
	local old = store:GetAsync(key)
	if not old or old.delivered then return end
	local found = false
	if old.writer then
		if old.untilTime > now then return "wait" end
		local data = readSlot(old.slot)
		found = data and data.starterPurchase == old.purchase
	end
	local saved = store:UpdateAsync(key, function(cur)
		if not cur or cur.delivered or cur.writer ~= old.writer or cur.purchase ~= old.purchase
			or cur.untilTime ~= old.untilTime then return nil end
		if found then
			cur.delivered = true
		else
			cur.writer, cur.slot, cur.untilTime = writer, slot, now + 180
		end
		return cur
	end)
	if not saved then return "wait" end
	if not saved.delivered then return "give", saved.purchase end
end

function Grant.renew(store, key, writer, now)
	return store:UpdateAsync(key, function(cur)
		if not cur or cur.writer ~= writer or cur.delivered then return nil end
		cur.untilTime = now + 180
		return cur
	end)
end

function Grant.finish(store, key, writer, delivered)
	return store:UpdateAsync(key, function(cur)
		if not cur or cur.writer ~= writer or cur.delivered then return nil end
		cur.delivered = delivered
		cur.writer, cur.untilTime = nil, nil
		if not delivered then cur.slot = nil end
		return cur
	end)
end

return Grant
