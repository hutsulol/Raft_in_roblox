local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Policy = game:GetService("PolicyService")
local Market = game:GetService("MarketplaceService")
local C = require(RS:WaitForChild("ShopConfig"))
local Rules = require(RS:WaitForChild("ShopRules"))
local preview = game:GetService("RunService"):IsStudio() and C.previewInStudio
local remote = Instance.new("RemoteFunction")
local changed = Instance.new("RemoteEvent")
remote.Name, changed.Name = "ShopRequest", "ShopChanged"
changed.Parent = RS

local sessions = {}
local function profile(p)
	local account = _G.HourShopProfile and _G.HourShopProfile(p)
	return account and account.shop
end

local function allowed(p)
	local ok, policy = pcall(Policy.GetPolicyInfoForPlayerAsync,Policy,p)
	return ok and policy and policy.ArePaidRandomItemsRestricted == false or false
end

local function state(p, session)
	local shop = profile(p)
	if not shop then return {why="Аккаунт ещё загружается"} end
	local now, sold = os.time(), {}
	for id, item in C.products do sold[id] = Rules.remaining(shop,item,now) <= 0 end
	return {
		preview=preview, packAllowed=session.allowed, pending=shop.pending,
		left=Rules.remaining(shop,C.pack,now), resetAt=(now//86400+1)*86400,
		nextFree=shop.nextFree or 0, freeAdUntil=shop.freeAdUntil or 0,
		sold=sold, cards=shop.cards or {},
	}
end

local function buyPack(p, session, nonce)
	local quote = session.quote
	session.quote = nil
	if not quote or quote.token ~= nonce or quote.expires <= os.time() or not C.ready(C.pack) then
		return false, "Проверь шансы ещё раз"
	end
	session.allowed = allowed(p)
	if not session.allowed then return false, "Пак недоступен" end
	-- При повторе записи сохраняем тот же результат, клиент передаёт лишь подтверждение.
	local rng = Random.new()
	local cards = Rules.draw(function(a,b) return rng:NextInteger(a,b) end)
	local token = Http:GenerateGUID(false)
	return _G.UpdateHourShop(p,C.pack.price,function(data)
		return Rules.pack(data,os.time(),token,cards)
	end)
end

local function prompt(p, session, id)
	local item = id == C.pass.id and C.pass or C.products[id]
	if not C.ready(item) then return false, "Предложение недоступно" end
	local shop = profile(p)
	if session.prompt and session.prompt.untilTime > os.time() then return false, "Дождись завершения покупки" end
	if (item == C.pass and shop.freeAdUntil) or Rules.remaining(shop,item,os.time()) <= 0 then
		return false, "Уже куплено"
	end
	session.prompt = {id=id, untilTime=os.time()+120}
	if item == C.pass then
		Market:PromptGamePassPurchase(p,item.passId)
	else
		Market:PromptProductPurchase(p,item.productId)
	end
	return true
end

local function invoke(p, session, action, arg)
	if not profile(p) or not p:GetAttribute("RaftSaveApplied") then return {why="Данные ещё загружаются"} end
	local ok, why
	if action == "state" then
		if session.allowed == nil or os.clock() >= session.checkAt then
			session.allowed = (preview or C.ready(C.pack)) and allowed(p)
			session.checkAt = os.clock()+60
		end
	elseif action == "odds" and session.allowed and C.ready(C.pack) then
		session.quote = {token=Http:GenerateGUID(false),expires=os.time()+120}
		return {quote=session.quote.token}
	elseif action == "pack" and session.allowed then
		ok, why = buyPack(p,session,arg)
	elseif action == "open" and profile(p).pending and profile(p).pending.token == arg then
		ok, why = _G.UpdateHourShop(p,0,function(data) return Rules.open(data,arg) end)
	elseif action == "free" and C.ready(C.free) then
		local token = Http:GenerateGUID(false)
		ok, why = _G.UpdateHourShop(p,0,function(data) return Rules.free(data,os.time(),token) end)
	elseif action == "prompt" and type(arg) == "string" then
		ok, why = prompt(p,session,arg)
	else
		return {why="Предложение недоступно"}
	end
	local result = state(p,session)
	result.ok, result.why = ok, why
	return result
end

remote.OnServerInvoke = function(p, action, arg)
	local session = sessions[p] or {}
	sessions[p] = session
	if session.busy or os.clock() < (session.nextAt or 0) then return {why="Подожди секунду"} end
	session.nextAt, session.busy = os.clock()+.35, true
	local ok, result = pcall(invoke,p,session,action,arg)
	session.busy = false
	if ok then return result end
	warn("[Магазин] "..tostring(result))
	return {why="Не удалось обновить магазин"}
end
remote.Parent = RS
Players.PlayerRemoving:Connect(function(p) sessions[p] = nil end)

local function notify(p, item)
	if sessions[p] then sessions[p].prompt = nil end
	if p.Parent then changed:FireClient(p,item.id) end
end

-- Продукты идут через единый ProcessReceipt в TreeFarm/WoodBoostProducts.
task.spawn(function()
	while not _G.RegisterProductHandler do task.wait(.2) end
	for _, item in C.products do
		if not C.ready(item) then continue end
		_G.RegisterProductHandler(item.productId,function(p,receipt)
			if not profile(p) or receipt.ProductId ~= item.productId then return false end
			local before = profile(p).receipts
			local fresh = not (before and before[receipt.PurchaseId])
			local ok = _G.UpdateHourShop(p,0,function(data)
				return Rules.receipt(data,os.time(),item,receipt.PurchaseId)
			end)
			if ok and fresh then notify(p,item) end
			return ok
		end)
	end
end)

Market.PromptProductPurchaseFinished:Connect(function(userId,id,purchased)
	local session = sessions[Players:GetPlayerByUserId(userId)]
	if not purchased and session and session.prompt then
		local item = C.products[session.prompt.id]
		if item and item.productId == id then session.prompt = nil end
	end
end)

if C.ready(C.pass) then
	local function sync(p)
		while p.Parent and not profile(p) do task.wait(1) end
		if not p.Parent or profile(p).freeAdUntil then return end
		local ok, owned = pcall(Market.UserOwnsGamePassAsync,Market,p.UserId,C.pass.passId)
		if not ok then
			task.delay(30,sync,p)
		elseif owned then
			if _G.UpdateHourShop(p,0,function(data) return Rules.activate(data,os.time()) end) then
				notify(p,C.pass)
			else
				task.delay(30,sync,p)
			end
		end
	end
	Players.PlayerAdded:Connect(sync)
	for _, p in Players:GetPlayers() do task.spawn(sync,p) end
	Market.PromptGamePassPurchaseFinished:Connect(function(p,id,purchased)
		if id ~= C.pass.passId then return end
		if sessions[p] then sessions[p].prompt = nil end
		if purchased then sync(p) end
	end)
end
