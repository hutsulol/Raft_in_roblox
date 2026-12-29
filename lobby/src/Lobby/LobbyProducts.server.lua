-- Единственный обработчик лобби. PirateShop в WeaponUpgradeService пока отключён.
-- Следующие продукты лобби добавлять сюда. В океане реестр ведёт WoodBoostProducts.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(RS:WaitForChild("StarterPackConfig"))
local Receipts = require(game:GetService("ServerScriptService"):WaitForChild("StarterReceipts"))
local Classes = require(RS:WaitForChild("WeaponUpgradeConfig")).ClassByProduct
local Arms = require(RS:WaitForChild("ArmDefs"))
RS:SetAttribute("StarterPackReady", Arms.ARMS_ENABLED or Arms.studio or false)
if Config.ProductId > 0 or next(Classes) then
	game:GetService("MarketplaceService").ProcessReceipt = function(receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local class = Classes[receipt.ProductId]
		if player and class then
			-- класс пишет в базу WeaponUpgradeService; повтор того же чека ничего не портит
			local grant = script.Parent:WaitForChild("GrantClass", 10)
			local ok, granted = pcall(function() return grant:Invoke(player, class.id) end)
			if ok and granted == true then return Enum.ProductPurchaseDecision.PurchaseGranted end
			warn("[Классы] Чек не записан", class.id, granted)
		elseif player and Config.ProductId > 0 and receipt.ProductId == Config.ProductId then
			local ok, granted = pcall(Receipts.handle, player, receipt)
			if ok and granted then return Enum.ProductPurchaseDecision.PurchaseGranted end
			if not ok then warn("[Набор] Чек не записан", granted) end
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end
Receipts.watch()
