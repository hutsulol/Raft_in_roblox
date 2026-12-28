-- Единственный обработчик лобби. PirateShop в WeaponUpgradeService пока отключён.
-- Следующие продукты лобби добавлять сюда. В океане реестр ведёт WoodBoostProducts.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(RS:WaitForChild("StarterPackConfig"))
local Receipts = require(game:GetService("ServerScriptService"):WaitForChild("StarterReceipts"))
local Arms = require(RS:WaitForChild("ArmDefs"))
RS:SetAttribute("StarterPackReady", Arms.ARMS_ENABLED or Arms.studio or false)
if Config.ProductId > 0 then
	game:GetService("MarketplaceService").ProcessReceipt = function(receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if player and receipt.ProductId == Config.ProductId then
			local ok, granted = pcall(Receipts.handle, player, receipt)
			if ok and granted then return Enum.ProductPurchaseDecision.PurchaseGranted end
			if not ok then warn("[Набор] Чек не записан", granted) end
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end
Receipts.watch()
