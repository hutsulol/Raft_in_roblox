-- Одна запись от нажатия до возврата. Старый таймер не отменяет новый бросок.
local State = { active = {} }

function State.begin(player, char, tool, now)
	if State.active[player] then return nil end
	local s = { player = player, char = char, tool = tool, started = now, phase = "draw" }
	State.active[player] = s
	return s
end

function State.current(s)
	return s ~= nil and State.active[s.player] == s
end

-- Пакеты могут прийти вместе при пинге 300 мс. Недостающее время
-- дожидаемся на сервере, не доверяя часам и типу устройства клиента.
function State.release(s, char, tool, now, draw, ping)
	if not State.current(s) or s.phase ~= "draw" or char ~= s.char or tool ~= s.tool then return nil end
	local remaining = math.max(0, draw - (now - s.started))
	-- Двойная задержка в одну сторону и запас на сетевые кадры.
	if remaining > 2 * ping + 0.06 then return nil end
	s.phase = "pending"
	return remaining
end

function State.finish(s)
	if not State.current(s) then return false end
	State.active[s.player] = nil
	return true
end

return State
