-- AxeClient.client.lua
-- Клиентская часть боевого топора (Tool "Axe"): отправка замаха на сервер.
-- Стойку, бег и удары рисует WeaponMotion.client, урон считает AxeCombat.server.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local swingRemote = ReplicatedStorage:WaitForChild("AxeSwing")

-- Локальный кулдаун (сервер дополнительно валидирует). 0.8 = AxeCombat.COOLDOWN:
-- при 0.55 быстрые клики перезапускали анимацию замаха, не дав ей доиграть.
local COOLDOWN = 0.8
local COMBO = { "AxeSlash", "AxeBack", "AxeChop" }
local hooked = setmetatable({}, { __mode = "k" })

local function hookAxe(tool)
	if hooked[tool] or not (tool:IsA("Tool") and tool.Name:match("^Axe")) then return end
	hooked[tool] = true

	local lastSwing, lastHit, step = 0, 0, 0

	tool.Activated:Connect(function()
		local now = os.clock()
		if now - lastSwing < COOLDOWN then return end
		lastSwing = now
		-- замах общий с каменным топором: три разных удара по очереди (WeaponMotion)
		step = now - lastHit < 1.6 and step % #COMBO + 1 or 1
		lastHit = now
		if _G.PlayWeaponMotion then _G.PlayWeaponMotion(COMBO[step]) end
		swingRemote:FireServer(COMBO[step])
	end)
end

-- ловим топор в руках и в рюкзаке (выдача в любой момент)
local function watch(container)
	if not container then return end
	for _, c in ipairs(container:GetChildren()) do hookAxe(c) end
	container.ChildAdded:Connect(hookAxe)
end

watch(player:FindFirstChildOfClass("Backpack"))
player.ChildAdded:Connect(function(c)
	if c:IsA("Backpack") then watch(c) end
end)
if player.Character then watch(player.Character) end
player.CharacterAdded:Connect(watch)
