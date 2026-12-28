local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Rules = require(script.Parent.HourShopRules)
local Stock = require(script.Parent.HourShopStock)
local Pool = require(RS:WaitForChild("RewardRollPool"))
local remote = Instance.new("RemoteFunction")
remote.Name = "HourShop"
local busy, limits = {}, {}
local function hour()
	return math.floor((workspace:GetServerTimeNow() + (workspace:GetAttribute("ShopOffset") or 0))/3600)
end

local function seed(h)
	return workspace:GetAttribute("ShopFilmHour") == h and workspace:GetAttribute("ShopSeed") or h
end

local function offers(p, run)
	local h = hour()
	local profile = _G.HourShopProfile(p)
	local ids = Stock.roll(p, run, seed(h))
	local out = {}
	for i = 1, 3 do
		local bought = Rules.receipt(profile, h, i)
		local offer = Stock.describe(p, profile, bought and bought.id or ids[i], bought)
		if offer then
			offer.bought = bought ~= nil
		end
		out[i] = offer or {name="Нет модели", locked="Недоступно", stars=1}
	end
	return {hour=h, offers=out}
end

-- В снимок забега уезжает чек вместе с инструментом, даже если его уже потратили.
local function deliver(p, run, runId)
	local shop = _G.HourShopProfile(p).hourShop
	local waiting = false
	for _, item in shop and shop.pending or {} do
		if item.run ~= runId or run.delivered[item.token] or item.owner ~= p:GetAttribute("PirateSessionId") then continue end
		if not _G.HourShopRun(p) or not Stock.give(p,item.id) then
			waiting = true
		else
			run.delivered[item.token] = true
		end
	end
	return waiting
end

local function buy(p, run, runId, h, slot, id, price)
	if h ~= hour() then return false, Rules.expired end
	if not (slot == 1 or slot == 2 or slot == 3) or type(id) ~= "string" then return false, Rules.changed end
	local o = offers(p, run).offers[slot]
	if o.bought then return false, Rules.sold end
	if o.id ~= id or price ~= o.price or o.locked then return false, Rules.changed end
	if not Stock.room(p, id) then return false, "Освободи место в рюкзаке" end
	local order = {hour=h, slot=slot, id=id, price=price, run=runId, token=Http:GenerateGUID(false)}
	local ok, why = _G.UpdateHourShop(p, price, function(data, owner)
		local receipt = Rules.receipt(data,h,slot)
		if receipt and receipt.token == order.token then return true end
		if h ~= hour() then return false, Rules.expired end
		if not p.Parent or _G.HourShopRun(p) ~= run or workspace:GetAttribute("RebirthEnding") then
			return false, "Забег завершается"
		end
		local current = offers(p,run).offers[slot]
		if current.locked or not Stock.room(p,id) then return false, Rules.changed end
		order.owner, order.time = owner, os.time()
		return Rules.buy(data, hour(), order, current)
	end)
	if ok and p.Parent then
		if o.kind == "resident" then
			local level = _G.HourShopProfile(p).residents[id]
			_G.RefreshResidents(p)
			RS.SurvivorUnlocked:FireClient(p,id,{level=level})
		elseif deliver(p,run,runId) then
			why = "Покупка ждёт свободного места"
		end
	end
	return ok, why
end

local function invoke(p, action, ...)
	local run, runId = _G.HourShopRun(p)
	if not run or not _G.HourShopProfile(p) or not p:GetAttribute("DecorPacksLoaded") then
		return {why="Данные ещё загружаются"}
	end
	local ok, why
	if action == "buy" then ok, why = buy(p,run,runId,...) end
	local result = offers(p,run)
	result.ok, result.why = ok, why
	return result
end

remote.OnServerInvoke = function(p, action, ...)
	if action ~= "state" and action ~= "buy" then return end
	local t = os.clock()
	limits[p] = limits[p] or {}
	if busy[p] or t < (limits[p][action] or 0) then return {why="Подожди секунду"} end
	limits[p][action], busy[p] = t + (action == "buy" and .85 or .4), true
	local ok, result = pcall(invoke,p,action,...)
	busy[p] = nil
	if ok then return result end
	warn("[Лавка часа] "..tostring(result))
	return {why="Не удалось обновить лавку"}
end
remote.Parent = RS

local function start(p)
	while p.Parent and not (_G.HourShopRun and _G.HourShopRun(p) and _G.HourShopProfile and _G.HourShopProfile(p)) do
		task.wait(.5)
	end
	if not p.Parent then return end
	local run, runId = _G.HourShopRun(p)
	local function found(tool)
		if tool:IsA("Tool") and Pool.byName(tool.Name) then
			run.found[tool.Name] = true
			if _G.GrantWeaponObtained then _G.GrantWeaponObtained(p,tool.Name) end
		end
	end
	local function watch(bag)
		if not bag then return end
		bag.ChildAdded:Connect(found)
		for _, child in bag:GetChildren() do found(child) end
	end
	for id in run.found do
		if _G.GrantWeaponObtained then _G.GrantWeaponObtained(p,id) end
	end
	watch(p.Character)
	watch(p:FindFirstChildOfClass("Backpack"))
	p.CharacterAdded:Connect(watch)
	p.ChildAdded:Connect(function(c) if c:IsA("Backpack") then watch(c) end end)
	if _G.RefreshResidents then _G.RefreshResidents(p) end
	while p.Parent and _G.HourShopRun(p) == run do
		local shop = _G.HourShopProfile(p).hourShop
		for _, item in shop and shop.pending or {} do
			if item.run ~= runId or run.delivered[item.token] or busy[p] then continue end
			if item.owner ~= p:GetAttribute("PirateSessionId") then
				-- Активный сервер продлевает доставку автосейвом раз в 120 с.
				if os.time() - item.at < 180 then continue end
				_G.UpdateHourShop(p,0,function(data, owner)
					for _, fresh in data.hourShop and data.hourShop.pending or {} do
						if fresh.token == item.token and os.time()-fresh.at >= 180 then
							fresh.owner, fresh.at = owner, os.time()
							return true
						end
					end
					return false
				end)
			end
			deliver(p,run,runId)
			break
		end
		task.wait(3)
	end
end

Players.PlayerAdded:Connect(function(p) task.spawn(start,p) end)
for _, p in Players:GetPlayers() do task.spawn(start,p) end
Players.PlayerRemoving:Connect(function(p) limits[p] = nil end)

if game:GetService("RunService"):IsStudio() then
	_G.HourShopFilm = function(id, seconds)
		local p = assert(Players:GetPlayers()[1], "Нужен игрок")
		local run = assert(_G.HourShopRun(p), "Дождись загрузки плота")
		local profile = assert(_G.HourShopProfile(p), "Дождись загрузки аккаунта")
		local h = math.max(hour(), profile.hourShop and profile.hourShop.hour or 0)+1
		local sample = h
		if id then
			assert(_G.SurvivorTemplate(id), "Нет модели жителя")
			while sample < h+10000 and Stock.roll(p,run,sample)[3] ~= id do sample += 1 end
			assert(sample < h+10000, "Нет такого жителя или модели")
		end
		workspace:SetAttribute("ShopSeed",sample)
		workspace:SetAttribute("ShopFilmHour",h)
		workspace:SetAttribute("ShopOffset",(h+1)*3600-workspace:GetServerTimeNow()-math.clamp(seconds or 90,1,3599))
		return offers(p,run)
	end
end
