local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("StarterPackConfig"))
local Grant = require(script.Parent:WaitForChild("StarterGrant"))
local Receipts = {}

function Receipts.store()
	return game:GetService("DataStoreService"):GetDataStore("StarterPack_v1")
end

function Receipts.handle(player, receipt)
	if not Grant.record(Receipts.store(), Config.ProductId, player.UserId, receipt) then return false end
	player:SetAttribute("StarterPackOwned", true)
	return true
end

-- nil значит «проверка не окончена». Позднее чтение не отменяет оплату.
function Receipts.watch()
	local function load(player)
		if Config.ProductId == 0 then
			player:SetAttribute("StarterPackOwned", false)
			return
		end
		while player.Parent and player:GetAttribute("StarterPackOwned") == nil do
			local ok, data = pcall(function() return Receipts.store():GetAsync("u" .. player.UserId) end)
			if ok then
				if not player:GetAttribute("StarterPackOwned") then
					player:SetAttribute("StarterPackOwned", data ~= nil)
				end
				return
			end
			warn("[Набор] Ошибка чтения", data)
			task.wait(10)
		end
	end
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do task.spawn(load, player) end
end

return Receipts
