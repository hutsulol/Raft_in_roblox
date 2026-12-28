--------------------------------------------------------------------
-- ArsenalKeeper.server.lua (лобби): оружейник арсенала, серверная часть.
-- Покупку и отказ пересылает только тому, кто покупал. Что играть,
-- решает у каждого игрока свой ArsenalKeeperClient: лобби общее, а
-- оружейник реагирует на своего покупателя.
-- Магазин зовёт kit.React:Fire("Purchase" / "Decline", player).
--------------------------------------------------------------------
local kit = game:GetService("ReplicatedStorage"):WaitForChild("MerchantKit")
local shopSignal = kit:WaitForChild("ShopSignal")

kit:WaitForChild("React").Event:Connect(function(kind, player)
	if (kind == "Purchase" or kind == "Decline") and typeof(player) == "Instance" and player:IsA("Player") and player.Parent then
		shopSignal:FireClient(player, kind)
	end
end)
