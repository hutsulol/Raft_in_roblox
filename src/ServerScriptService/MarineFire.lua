-- Общая линия огня катеров и абордажников. Место занято с начала прицеливания.
local Fire = {}
Fire.grace = setmetatable({}, { __mode = "k" })
Fire.DAMAGE = 2
local AIM, PERIOD, BURST, PAUSE = .8, .15, 3, 3.5
local slots = setmetatable({}, { __mode = "k" })

function Fire.isRifle(name)
	local n = name:lower()
	return n:find("riff?le") ~= nil and not n:find("riff?leman")
		or n:find("carbine") ~= nil or n == "ak47" or n == "ak-47"
end

function Fire.claim(s, id, now)
	if not id then return false end
	local count = 0
	for other, slot in slots do
		if other ~= s and slot.id == id and slot.expires > now then count += 1 end
	end
	if count >= 2 then return false end
	-- Обновляем каждый тик. Удалённая извне модель не удержит место.
	local slot = slots[s] or {}
	slot.id, slot.expires = id, now + .5
	slots[s] = slot
	return true
end

function Fire.cancel(s)
	slots[s], s.burst = nil, nil
end

function Fire.deckPart(raft, part)
	while part.Parent and part.Parent ~= raft do part = part.Parent end
	local name = part.Name:lower()
	if name == "raft_part" or name == "net_part" or name == "raft_floor_upper" or part == raft.PrimaryPart then
		return part
	end
end

function Fire.chance(distance, speed)
	return (.58 - .01 * (distance - 9)) * (1 - .7 * math.clamp(speed / 16, 0, 1))
end

-- nil возвращает управление погоне и ударам. Цель заново проверяет BoarderBrain.choose.
function Fire.step(s, now, target, visible)
	local burst = s.burst
	local d = target and (target.pos - s.pos).Magnitude
	if not s.rifle or s.phase ~= "deck" or not s.landed or s.pending or not d or d < 9 or d > 45
		or (burst and burst.id ~= target.id) or (not burst and now < (s.ready or 0))
		or not visible() or not Fire.claim(s, target.id, now) then
		Fire.cancel(s)
		return nil
	end
	s.probe = nil
	if now < s.landed + 2 - AIM then return "ready" end
	if not burst then
		s.burst = { id = target.id, at = now + AIM, left = BURST }
		return "aim"
	end
	if now < burst.at then return if burst.left == BURST then "aim" else "burst" end
	burst.left -= 1
	burst.at = now + PERIOD
	-- Перезарядка занимает и руки: нельзя тут же добавить удар прикладом.
	s.ready = now + PAUSE
	if burst.left == 0 then Fire.cancel(s) end
	return "shot", d
end

return Fire
