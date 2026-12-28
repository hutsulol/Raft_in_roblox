--[[
	МОРСКАЯ ПЕХОТА ПИРАТОВ: 5 званий по 3 разных человека (папка MarineModels).
	Скелет обычный R6: невидимые детали держат попадания и анимации, поверх
	приварены модели Skin_* (атрибут Skin) и накладка лица FacePlate.
	Здесь — выбор шаблона и мимика; если моделей в плейсе нет, pick отдаёт nil
	и вызывающий код ставит прежних пиратов.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Face = require(ReplicatedStorage:WaitForChild("CharacterFace"))

local Crew = {}
-- у абордажа рядовые чаще старших
Crew.Boarders = { "Private", "Private", "Private", "Rifleman", "Rifleman", "Corporal", "Corporal", "Sergeant" }

local last = {}   -- [звание] = номер, чтобы двое подряд не были близнецами

function Crew.pick(rank)
	local folder = ReplicatedStorage:FindFirstChild("MarineModels")
	if not folder then return nil end
	if type(rank) == "table" then rank = rank[math.random(#rank)] end
	local list = {}
	for i = 1, 3 do
		local model = folder:FindFirstChild(("Marine_%s_%d"):format(rank, i))
		if model and i ~= last[rank] then table.insert(list, i) end
	end
	local i = #list > 0 and list[math.random(#list)] or last[rank]
	last[rank] = i
	return i and folder:FindFirstChild(("Marine_%s_%d"):format(rank, i)) or nil
end

-- Боль и смерть перебивают остальное, потом лицо возвращается к прежнему.
function Crew.mood(model, name)
	if not Face.Has(model) then return end
	model:SetAttribute("Mood", name)
	if (model:GetAttribute("FaceHurtUntil") or 0) <= os.clock() then Face.Ensure(model, name) end
end

function Crew.wire(model, hum, name)
	if not Face.Has(model) then return end
	if hum.Health <= 0 then
		model:SetAttribute("FaceHurtUntil", math.huge)
		Face.Ensure(model, "Dead")
		return
	end
	Crew.mood(model, name or "Idle")
	if model:GetAttribute("MoodWired") then return end
	model:SetAttribute("MoodWired", true)
	local was = hum.Health
	hum.HealthChanged:Connect(function(h)
		local hurt = h < was - .01
		was = h
		if h <= 0 then
			model:SetAttribute("FaceHurtUntil", math.huge)
			Face.Ensure(model, "Dead")
		elseif hurt then
			local untilT = os.clock() + .45
			model:SetAttribute("FaceHurtUntil", untilT)
			Face.Set(model, "Hit")
			task.delay(.5, function()
				if hum.Health > 0 and model:GetAttribute("FaceHurtUntil") == untilT then
					Face.Ensure(model, model:GetAttribute("Mood") or "Idle")
				end
			end)
		end
	end)
end

return Crew
