--------------------------------------------------------------------
-- LobbyWindows (лобби): переход между окнами.
-- Каждое меню само выставляет _G.OpenLobbyMenu_<ключ> и _G.CloseLobbyMenu_<ключ>.
-- Все входы (нижняя панель, лавки, персонажи классов) открывают окно здесь,
-- поэтому на экране всегда ровно одно.
--------------------------------------------------------------------
local M = {}
M.KEYS = { "Weapons", "Classes", "Rewards", "Load", "Pirates", "Shop", "Party" }

function M.open(key, ...)
	local fn = _G["OpenLobbyMenu_" .. key]
	if type(fn) ~= "function" then
		warn("[ЛоббиUI] меню " .. key .. " ещё не готово: нет _G.OpenLobbyMenu_" .. key)
		return false
	end
	for _, other in ipairs(M.KEYS) do
		local close = other ~= key and _G["CloseLobbyMenu_" .. other]
		if type(close) == "function" then
			-- true = переход: закрыться сразу, без прощальной анимации
			local ok, err = pcall(close, true)
			if not ok then warn("[ЛоббиUI] меню " .. other .. " не закрылось: " .. tostring(err)) end
		end
	end
	fn(...)
	return true
end

return M
