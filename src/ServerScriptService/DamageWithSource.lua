-- Died может сработать внутри TakeDamage или позже, после ожидания спасения.
-- После успешного спасения DeathPenalty сам снимает DeathSource.
local Players = game:GetService("Players")
local rs = game:GetService("ReplicatedStorage")

return function(hum, amount, source)
	local before = hum.Health
	if before <= 0 then return end
	local lethal = before <= amount
	if lethal then hum:SetAttribute("DeathSource", source) end
	hum:TakeDamage(amount)
	if hum.Health <= 0 then return end
	if lethal then hum:SetAttribute("DeathSource", nil) end
	if hum.Health >= before then return end -- например, защитил ForceField

	local player = Players:GetPlayerFromCharacter(hum.Parent)
	local event = rs:FindFirstChild("HazardWarning")
	if player and event then event:FireClient(player, "damage", source, hum) end
end
