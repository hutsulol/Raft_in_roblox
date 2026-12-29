--------------------------------------------------------------------
-- ClassPurchase (лобби, клиент): купить или выбрать класс одним вызовом.
-- Зовут и меню классов, и персонаж на поляне, поэтому правила здесь одни.
-- За Robux класс выдаёт только сервер по чеку (LobbyProducts), клиент лишь
-- открывает окно оплаты Roblox. Нет товара или эффектов — состояние "soon".
--------------------------------------------------------------------
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("WeaponUpgradeConfig"))
local M = {}

-- "mine" выбран | "select" куплен | "robux" можно купить | "coins" за пиратов | "soon"
function M.state(player, class)
	if Config.selectedClassOf(player) == class.id then return "mine" end
	if Config.classLevelOf(player, class.id) > 0 then return "select" end
	if class.soon then return "soon" end
	if class.robux then return class.productId > 0 and "robux" or "soon" end
	return "coins"
end

-- ok, ошибка; у покупки за Robux ok = «окно открылось», класс придёт атрибутом
function M.act(player, class)
	local state = M.state(player, class)
	if state == "robux" then
		return pcall(function()
			game:GetService("MarketplaceService"):PromptProductPurchase(player, class.productId)
		end)
	elseif state == "select" or state == "coins" then
		local remote = ReplicatedStorage:WaitForChild("ClassAction")
		local ok, res = pcall(remote.InvokeServer, remote, state == "select" and "select" or "buy", class.id)
		if ok and type(res) == "table" then return res.ok == true, res.err end
		return false, "ОШИБКА"
	end
	return false, state == "soon" and "СКОРО" or nil
end

return M
