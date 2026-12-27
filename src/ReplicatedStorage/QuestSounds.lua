-- Звуки квестов: кинематографичный HUD (удар, стеклянные синт-тона, мягкий хвост). Только для клиента.
-- Источник: Seed Audio 1.0 (sounds/quest_seed, варианты v1..v3; в игре — копии в sounds/quest).
--
-- Все используемые звуки загружены в Roblox; доступ выдан игре 10046970904.
local SoundService = game:GetService("SoundService")

local M = {}
M.IDS = {
	Quest_New = 83760450012340,           -- новое задание: взмах + две восходящие ноты
	Quest_RewardPop = 140077083111156,     -- иконка награды отскочила
	Quest_Progress = 128175651424316,      -- +1 к цели
	Quest_ObjectiveDone = 73868404908473, -- цель выполнена
	Quest_Detected = 114812095818687,      -- вас заметили, награда уменьшена (квест идёт дальше)
	Quest_HintOn = 122503596637767,        -- подсказки включены
	Quest_HintOff = 123188800843033,       -- подсказки выключены
	Quest_Complete = 130055910861277,      -- квест выполнен
}
-- Громкость между звуками уже выставлена в самих файлах (по LUFS: щелчки −21,
-- итог квеста −16 — см. sounds/quest_seed/extend_tails.js), поэтому Volume у всех один.
local VOLUME = {}
local DEFAULT_VOLUME = 0.7

function M.id(name)
	local id = assert(M.IDS[name], "Unknown quest sound: " .. tostring(name))
	return "rbxassetid://" .. id
end

-- Один экземпляр на звук: повтор перезапускает его с начала, а не плодит копии
-- (частые щелчки прогресса не накладываются друг на друга кашей).
local cache = {}
local lastAt = {}

--[[ ⚠️ ГЛУШИМ КВЕСТОВЫЙ ЗВУК, ЕСЛИ ТО ЖЕ ДЕЙСТВИЕ УЖЕ ОЗВУЧЕНО.
     Крафт молотка закрывает цель «Скрафти молоток»: звук крафта играет на клике,
     а «цель выполнена» приходит со снапшотом через долю секунды — два похожих
     звонка подряд складывались в кашу (владелец). Кто озвучил действие сам,
     глушит квестовые звуки на короткое окно: M.muteFor({"Quest_ObjectiveDone"}, 1.5). ]]
local mutedUntil = {}
function M.muteFor(names, seconds)
	local untilAt = os.clock() + seconds
	for _, name in ipairs(names) do
		mutedUntil[name] = math.max(mutedUntil[name] or 0, untilAt)
	end
end

function M.play(name, minGap)
	local now = os.clock()
	if mutedUntil[name] and now < mutedUntil[name] then return end
	if minGap and lastAt[name] and now - lastAt[name] < minGap then return end
	lastAt[name] = now
	local s = cache[name]
	if not (s and s.Parent) then
		s = Instance.new("Sound")
		s.Name = "QuestSfx_" .. name
		s.SoundId = M.id(name)
		s.Volume = VOLUME[name] or DEFAULT_VOLUME
		s.Parent = SoundService
		cache[name] = s
	end
	s.TimePosition = 0
	pcall(function() s:Play() end)
end

return M
