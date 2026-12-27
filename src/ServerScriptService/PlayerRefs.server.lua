-- Инвентарь, монеты, сытость и дни лежат в таблицах со слабыми ключами
-- (__mode = "k"), чтобы сейв успел прочитать их после PlayerRemoving.
-- Слабый ключ не держит сам объект игрока: без другой ссылки из Lua сборщик
-- мусора вправе убрать запись посреди игры. Одна сильная ссылка здесь держит
-- игрока для всех этих таблиц, пока он в игре и пока дописывается его сейв.
local Players = game:GetService("Players")
local AFTER_LEAVE = 180

local held = {}
local function hold(player) held[player] = true end

Players.PlayerAdded:Connect(hold)
for _, player in ipairs(Players:GetPlayers()) do hold(player) end
Players.PlayerRemoving:Connect(function(player)
	hold(player)
	task.delay(AFTER_LEAVE, function() held[player] = nil end)
end)
