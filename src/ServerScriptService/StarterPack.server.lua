local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("StarterPackConfig"))
local Receipts = require(script.Parent:WaitForChild("StarterReceipts"))
if Config.ProductId <= 0 then
	if Config.Enabled.Ocean then Receipts.watch() end
	return
end
local Grant = require(script.Parent:WaitForChild("StarterGrant"))

-- Повтор чека может прийти уже после телепорта. Подключаемся к WoodBoostProducts.
task.spawn(function()
	while not _G.RegisterProductHandler do task.wait(.25) end
	_G.RegisterProductHandler(Config.ProductId, Receipts.handle)
end)

local ArmTool = require(script.Parent:WaitForChild("ArmTool"))
if Config.Enabled.Ocean then
	RS:SetAttribute("StarterPackReady", ArmTool.model(Config.Weapon) ~= nil)
end
local Shared = require(RS:WaitForChild("RaftSaveShared"))
local function readSlot(key)
	local options = Instance.new("DataStoreGetOptions")
	options.UseCache = false
	return game:GetService("DataStoreService"):GetDataStore(Shared.STORE_NAME):GetAsync(key, options)
end

local function notice(p, body)
	if _G.NotifyPlayer then
		_G.NotifyPlayer(p, { type = "info", title = "Стартовый набор", body = body })
	end
end

local function ready(p)
	if not p.Parent or not p.Character or not p.Character.Parent or workspace:GetAttribute("RebirthEnding")
		or not _G.GetEmptySlotCount or not _G.MakeRewardWeapon then return end
	local bag = p:FindFirstChildOfClass("Backpack")
	local need = Grant.space(p:GetAttribute("HasBackpack"), not p:GetAttribute("StarterHookIssued"))
	if bag and _G.GetEmptySlotCount(p) >= need then return bag end
end

local function deliver(p)
	local run, slot, save = _G.StarterPackRun(p)
	if not run then return "wait" end
	local store, key = Receipts.store(), "u" .. p.UserId
	local record = store:GetAsync(key)
	if not record then return "wait" end
	if record.delivered then return end
	if run.starterPurchase == record.purchase then
		if run.onStarterSaved then
			if record.writer ~= run.versions.writer then return "wait" end
			if record.untilTime < os.time() + 90 and not Grant.renew(store, key, record.writer, os.time()) then
				return "wait"
			end
			save()
			if run.onStarterSaved then return "Не удалось сохранить набор. Повторяем запись." end
		elseif record.writer then Grant.finish(store, key, record.writer, true) end
		return
	end
	if not ready(p) then return "Освободи место в рюкзаке. Набор ждёт выдачи." end
	local weapon = ArmTool.create(Config.Weapon)
	local building = _G.MakeRewardWeapon(Config.Building)
	if not weapon or not building then
		return "Предметы временно недоступны. Покупка сохранена."
	end

	local writer = run.versions.writer
	local action, purchase = Grant.reserve(store, key, slot, writer, os.time(), readSlot)
	if action ~= "give" then return action end
	-- Пока шёл запрос, игрок мог выйти или заполнить рюкзак.
	local bag = ready(p)
	if not bag or _G.StarterPackRun(p) ~= run then
		Grant.finish(store, key, writer, false)
		return "wait"
	end
	run.starterPurchase = purchase
	run.onStarterSaved = function()
		Grant.finish(store, key, writer, true)
	end
	p:SetAttribute("HasBackpack", true)
	weapon.Parent, building.Parent = bag, bag
	if _G.RefreshToolSnapshot then _G.RefreshToolSnapshot(p) end
	if _G.SendInventory then _G.SendInventory(p) end
	if _G.GrantWeaponObtained then _G.GrantWeaponObtained(p, Config.Building) end
	save()
	if run.onStarterSaved then return "Не удалось сохранить набор. Повторяем запись." end
	notice(p, "Рюкзак открыт. ППШ и большая магма-пушка добавлены.")
end

local function watch(p)
	local started = false
	local function check()
		if started or not p:GetAttribute("StarterPackOwned") or not p:GetAttribute("RaftSaveApplied") then return end
		started = true
		local last
		while p.Parent and p:GetAttribute("RaftSaveApplied") do
			local ok, reason = pcall(deliver, p)
			if ok and not reason then return end
			if not ok then
				warn("[Набор] Ошибка выдачи", reason)
			elseif reason ~= "wait" and reason ~= last then
				notice(p, reason)
				last = reason
			end
			task.wait(10)
		end
	end
	p:GetAttributeChangedSignal("StarterPackOwned"):Connect(check)
	p:GetAttributeChangedSignal("RaftSaveApplied"):Connect(check)
	check()
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do task.spawn(watch, p) end
Receipts.watch()
