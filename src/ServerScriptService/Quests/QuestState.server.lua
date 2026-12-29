-- QuestState.server.lua
-- Per-player quest state. Built up across C6 → C10:
--
--   C6 (this commit): DataStore + state cache + load / save / auto-save
--                     + read-only globals for the rest of the system.
--   C7: daily-roll on join.
--   C8: _G.OnQuestEvent generic objective hook.
--   C9: RemoteEvent (getState / track / untrack / startChallenge /
--       claimReward) handlers.
--   C10: _G.OnQuestResource shim so existing ResourceSpawner /
--        ShovelSystem / PickAxeSystem / FurnaceCraft callers still
--        feed the quest progress path.
--
-- State shape per player (extensible — every flow type the catalog
-- defines today fits this shape):
--   {
--     active = {
--       [questId] = {
--         progress = { N1, N2, ... }    -- one slot per objective; same
--                                       -- order as catalog.objectives
--         startedAt = os.time(),         -- challenges only; nil otherwise
--         tracked   = bool,              -- true when the player tracked
--                                       -- this quest in the menu (Phase H
--                                       -- shows the corner card for it).
--       }
--     },
--     permanentlyCompleted = { [questId] = true, ... },
--     pendingRewards       = { [questId] = true, ... }, -- waiting for claim
--     lastDailyDate        = N,                          -- os.date("*t").yday
--                                                         -- of the last roll
--     dailySelection       = { questId, questId, ... }, -- the 4 dailies
--                                                         -- chosen for today
--     historyLog           = { { id, completedAt }, ... }, -- newest first
--   }

local Players           = game:GetService("Players")
local DataStoreService  = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Plan = require(script.Parent:WaitForChild("QuestPlan"))
local Radio = require(script.Parent:WaitForChild("PlanRadio"))
local QuestRun = require(script.Parent:WaitForChild("QuestRun"))
local Rewards = require(script.Parent:WaitForChild("QuestRewards"))
local Director = require(script.Parent:WaitForChild("QuestDirector"))
local QuestGraph = require(ReplicatedStorage:WaitForChild("QuestGraph"))
local radioReady = {}

-- Старые награды и история доступны без регистрации заданий в каталоге.
local archivedQuests = require(game:GetService("ServerStorage").MechanicArchive.Quests)

-- Русские названия ресурсов — общий справочник на всю игру. Через pcall, потому
-- что квесты грузятся рано: без модуля награда просто покажет служебный ключ, а
-- не свалит выдачу целиком.
local ResourceNamesRu
do
	local ok, mod = pcall(function()
		return require(ReplicatedStorage:WaitForChild("ResourceNamesRu", 10))
	end)
	if ok then ResourceNamesRu = mod end
	if not ResourceNamesRu then
		warn("[QuestState] ResourceNamesRu не загрузился — награды покажут английские ключи")
	end
end

-- ═══ Studio: сбрасывать онбординг-квест при каждом входе ═══
-- Сейв разработчика уже держит onboarding_logs выполненным навсегда — список
-- квестов в Studio был бы вечно пуст. Со сбросом каждый заход в Studio показывает
-- полный цикл (трекер через 10с → 3 бревна → Claim → reveal). На игроков вне
-- Studio не влияет.
local RESET_ONBOARDING_IN_STUDIO = true

local AUTO_SAVE_INTERVAL = 120  -- seconds; matches DNAResearch / OnboardingState

-- ─── DataStore (defensive — Studio Play Solo without API access
-- still leaves us with a working in-memory cache, just no persistence).
local store
pcall(function()
	store = DataStoreService:GetDataStore("QuestState_v1")
end)

-- ─── State cache + dirty tracking ────────────────────────────────────
local states = {}    -- [player] = state table
local initialized = {}
local dirty = {} -- [player] = версия несохранённых изменений

-- Forward-declared so onQuestEvent (defined further down) can push
-- a snapshot to the client whenever progress changes. The actual
-- function body lives further down next to buildSnapshot — this
-- declaration is just a placeholder so the upvalue resolves.
local fireSnapshot

-- Определены ниже, нужны слушателям из initPlayerQuestState.
local refreshPlan, canUpgrade

-- Coalesces multiple onQuestEvent calls in the same frame into a
-- single snapshot push. Without this, chopping 10 logs would push
-- 10 separate state events.
local snapshotPending = {}
-- Назначение на единственное место не повторится для догружающегося напарника.
local pendingFisher = {}
local function schedulePush(player)
	if snapshotPending[player] then return end
	snapshotPending[player] = true
	task.defer(function()
		snapshotPending[player] = nil
		if player.Parent and states[player] and fireSnapshot then
			fireSnapshot(player)
		end
	end)
end

local function freshState()
	return {
		active               = {},   -- [questId] = { progress, startedAt, tracked }
		permanentlyCompleted = {},
		pendingRewards       = {},
		radioDay             = 0,
		lastDailyDate        = 0,
		dailySelection       = {},
		historyLog           = {},
		-- ⚠️ КВЕСТЫ ПО СОБЫТИЮ ЖДУТ СВОЕГО ЧАСА, А НЕ ЛЕЖАТ В СПИСКЕ СРАЗУ.
		-- Задания с флагом gated ждут своего события.
		unlocked             = {},   -- [questId] = true
	}
end

-- ── ЦЕПОЧКА ОНБОРДИНГА ──
-- Закрыл этот квест → сразу открывается следующий, а игрок слышит мысль о том,
-- зачем он ему. Держим одной таблицей: цепочку видно целиком, а не по кускам,
-- разбросанным вместе с триггерами. Объявлена ЗДЕСЬ, а не рядом с обработчиком
-- событий: сброс онбординга ниже берёт список звеньев из неё.
local CHAIN = {
	onboarding_logs = "onboarding_raft",
	onboarding_raft = "onboarding_beet",
	-- СТАРТОВЫЙ ОСТРОВ. Первое звено открывает не эта таблица, а
	-- StartIsleStory.server.lua в момент появления острова: до него квеста
	-- «дойди до острова» просто не существует. Дальше — обычная цепочка.
	startisle_scout = "startisle_cow",
	startisle_cow   = "startisle_meat",
	startisle_meat  = "startisle_paddle",
	-- ОСТРОВ-АВАНПОСТ. Первое звено открывает OutpostIsleStory в момент
	-- появления острова, последнее (архипелаг) — разговор с повстанцем: оба
	-- выдаются не по закрытию предыдущего, поэтому в таблице их нет.
	outpost_clear   = "outpost_burn",
}

-- ⚠️ ЗВЕНЬЯ, КОТОРЫЕ НЕ ВЫДАЮТСЯ, ЕСЛИ ДЕЛО УЖЕ СДЕЛАНО.
-- Обычное звено, открытое с уже выполненными целями, просто висит заполненным:
-- события в прошлом не переиграть, а закрыть квест некому. Для «Чем грести» это
-- частый случай — весло могли собрать задолго до острова. Такое звено лучше не
-- выдавать вовсе: цепочка на нём и заканчивается, а игрок не получает задания
-- сделать то, что у него в рюкзаке. Разбор — в openNextInChain.
local SKIP_IF_ALREADY_DONE = {
	startisle_paddle = true,
}
local CHAIN_THOUGHT = {
	onboarding_logs = "RaftExpandThought",
	onboarding_raft = "BeetThought",
	-- сошёл на берег → увидел корову; убил корову → мясо сырое, нужен огонь;
	-- поел → пора отчаливать, а грести нечем
	startisle_scout = "StartIsleCowThought",
	startisle_cow   = "StartIsleMeatThought",
	startisle_meat  = "StartIsleFeastThought",
	outpost_clear   = "OutpostVirusThought",
}
-- ⚠️ КВЕСТЫ ЖИВОЙ СЦЕНЫ. У НИХ ДВА ОТЛИЧИЯ ОТ ОСТАЛЬНЫХ.
-- Их выдаёт мировое событие по своему расписанию, а не игрок своими действиями,
-- и цель у них стоит в мире — конкретный остров, конкретная корова. Отсюда:
--   1) пока сцена ИДЁТ, эксклюзив онбординга пускает такой квест рядом с собой
--      (спрятать его значило бы спрятать то, что прямо сейчас на экране);
--   2) пока сцены НЕТ — квест не показываем вовсе, даже открытым.
-- Второе не придирка: в старых сейвах самолечение цепочки ВЫВОДИТ
-- его из сохранённого «предыдущее звено закрыто»: игрок, добравшийся вчера до
-- острова, на первом же снапшоте нового сервера получал открытую «Дикую корову»
-- — в мире, где нет ни острова, ни коровы, и событие kill:Cow неоткуда взяться.
-- Карточка висела невыполнимой весь забег.
-- Идёт ли сцена, знает флаг на Workspace: его ставит StartIsleStory, когда
-- остров уже стоит в мире, и живёт он ровно одну сессию сервера.
-- ⚠️ ЗНАЧЕНИЕ — ИМЯ ФЛАГА СВОЕЙ СЦЕНЫ, А НЕ ПРОСТО true.
-- Сцен стало две (стартовый остров и аванпост), и общий признак «какая-то сцена
-- идёт» пускал бы карточки стартового острова в мир, где стоит аванпост, — с
-- целями, которых там нет. Каждый квест спрашивает про СВОЙ остров.
-- Обещанное при выдаче лежит в записи квеста (entry.reward). Его нет только у
-- наград из старых сейвов — тем платим по строке каталога, как обещали тогда.
-- Провал части миссии урезает награду: флаг QuestRewardHalf_<id> на игроке (PoisonCovePirate).
local function rewardFor(player, def, entry)
	local bundle = entry and entry.reward or Rewards.fromLegacy(def.reward)
	if bundle and player:GetAttribute("QuestRewardHalf_" .. def.id) then return Rewards.half(bundle) end
	return bundle
end

local SCENE_QUESTS = {
	poisoncove_pirate = "PoisonCoveScene",
	startisle_scout  = "StartIsleScene",
	startisle_cow    = "StartIsleScene",
	startisle_meat   = "StartIsleScene",
	outpost_clear    = "OutpostIsleScene",
	outpost_burn     = "OutpostIsleScene",
	outpost_islands  = "OutpostIsleScene",
}

-- идёт ли сцена этого квеста (без аргумента — идёт ли хоть какая-нибудь)
local function sceneRunning(questId)
	if questId then
		local flag = SCENE_QUESTS[questId]
		return flag ~= nil and workspace:GetAttribute(flag) == true
	end
	for _, flag in pairs(SCENE_QUESTS) do
		if workspace:GetAttribute(flag) == true then return true end
	end
	return false
end

-- «Квест сцены открыт»: выдан и не закрыт, либо закрыт, но награда не забрана —
-- иначе карточка «забери награду» за последнее звено исчезала бы в ту же
-- секунду, когда цепочка закрылась.
local function sceneQuestOpen(s, questId)
	-- квест чужой идущей сцены на экран не пускаем: его цели стоят на другом
	-- острове, и здесь их выполнить нечем
	if not sceneRunning(questId) then return false end
	return s.pendingRewards[questId] == true
		or (s.unlocked[questId] == true and not s.permanentlyCompleted[questId])
end

-- ⚠️ ЗВЕНЬЯ, КОТОРЫЕ ЖДУТ НАГРАДУ ЗА ПРЕДЫДУЩИЙ КВЕСТ.
-- Обычно следующий квест открывается сразу по закрытию целей — награда его не
-- держит и держать не должна. Но «Свой огород» — исключение по существу: сажать
-- нужно ту самую свёклу, которую дают в награду за расширение плота. Пока её не
-- забрали, у игрока её НЕТ, и мысль «Свёкла… съесть — и всё» звучала о предмете,
-- которого он в глаза не видел. Такие звенья открываются в момент клейма.
local CHAIN_AFTER_REWARD = {
	onboarding_raft = true,
}
-- ⚠️ КВЕСТ, К КОТОРОМУ ВОЗВРАЩАЕМСЯ, ЗАКРЫВ ВКЛИНИВШИЙСЯ.
-- «Пресную воду» открывает установка грядки (PlanterService): поливать посадки
-- нечем, пока нет очистителя. Это не звено цепочки, а отступление посреди неё —
-- закрыв его, игрок оставался с пустым трекером и стоящей сухой грядкой, хотя
-- вода у него теперь как раз есть. Возвращаем прерванный квест и объясняем, зачем
-- она была нужна.
local RESUME_AFTER = {
	onboarding_purifier = "onboarding_beet",
}
local RESUME_THOUGHT = {
	onboarding_purifier = "GardenWaterThought",
}

-- Полный сброс онбординг-квестов на новый цикл (Studio-тест).
-- ⚠️ ОТКАТЫВАЕМ ВСЮ ЦЕПОЧКУ, А НЕ ПАРУ ИМЁН СПИСКОМ.
-- Здесь перечислялись только «Первая древесина» и «Пресная вода», а «Расширение
-- плота» со «Своим огородом» оставались пройденными. После сброса игрок заново
-- добывал брёвна — и следующий квест не приходил вообще: цепочка видела, что он
-- уже открыт, и молчала. Когда добавилось самолечение цепочки, дыра поменяла вид
-- на «после брёвен сразу грядка»: пройденное «Расширение плота» открывало огород
-- через себя. Список звеньев берём из CHAIN, чтобы он больше не разъезжался с ней.
local ONBOARDING_CYCLE = { "onboarding_purifier" }   -- вне цепочки, но в том же цикле
for prevId, nextId in pairs(CHAIN) do
	table.insert(ONBOARDING_CYCLE, prevId)
	table.insert(ONBOARDING_CYCLE, nextId)
end

local function resetOnboarding(s)
	for _, id in ipairs(ONBOARDING_CYCLE) do
		s.permanentlyCompleted[id] = nil
		s.pendingRewards[id]       = nil
		-- запись прогресса не пересоздаём вручную: её длину знает только каталог,
		-- а вернут её самолечения в снапшоте
		s.active[id]               = nil
	end
	-- ⚠️ ЗАКРЫТОСТЬ СНИМАЕМ ТОЛЬКО У ЗВЕНЬЕВ ЦЕПОЧКИ.
	-- Их откроет заново закрытие предыдущего квеста. У ПЕРВОГО квеста unlocked
	-- трогать нельзя: его выдаёт разовая задача на 10-й секунде входа, второй раз
	-- она не сработает — список остался бы пустым навсегда. Очиститель открывает
	-- первая жажда, а она тоже одна на сессию.
	for _, nextId in pairs(CHAIN) do
		s.unlocked[nextId] = nil
	end
end
local STUDIO_RESET = RESET_ONBOARDING_IN_STUDIO and RunService:IsStudio()

-- Первый квест забега. Выдаётся сразу при входе (владелец: «сразу активен квест
-- по добыче дерева в океане»), без паузы и без заставки «Новое задание».
local FIRST_QUEST_ID    = "onboarding_logs"

-- ⚠️ КВЕСТ НАБИРАЕТ ПРОГРЕСС ТОЛЬКО ПОСЛЕ ВЫДАЧИ. ПРАВИЛО ОБЩЕЕ ДЛЯ ВСЕХ.
-- Активные записи создаются заранее — и дневным, и сюжетным, — а событий в игре
-- много и летят они постоянно. Из-за этого квест успевал ВЫПОЛНИТЬСЯ до того,
-- как его показали: «Первая древесина» закрывалась восстановленными при входе
-- брёвнами, «Ночлег» пришёл бы уже с готовым верстаком, «Пресная вода» — с
-- кружкой, скрафченной за час до первой жажды. Игрок открывает список и видит
-- задание, которое «уже сделано», хотя он его и не получал.
--
-- Считаем выданным:
--   • первый квест — после его паузы (unlocked ставит выдача);
--   • gated-квест  — когда открыл свой триггер;
--   • всё остальное (дневные, испытания) — сразу: их и выдают сразу.
local function isIssued(s, questId, def)
	if questId == FIRST_QUEST_ID then return s.unlocked[FIRST_QUEST_ID] == true end
	if def.gated then return s.unlocked[questId] == true end
	return true
end

-- Идёт ли прямо сейчас GetAsync по этому игроку.
local loading = {}
local leaving = setmetatable({}, { __mode = "k" })

local writable = setmetatable({}, { __mode = "k" })
local function loadState(player, record, key)
	if leaving[player] then return nil end
	if states[player] then return states[player] end

	-- ⚠️ ЗАГРУЗКА ОДНА НА ИГРОКА, И РЕЗУЛЬТАТ ПЕРВОЙ — ГЛАВНЫЙ.
	-- GetAsync ЖДЁТ, а проверка выше стоит до него: за время ожидания сюда успевал
	-- войти второй вызывающий (снапшот по запросу клиента приходит раньше, чем
	-- заканчивается загрузка на входе). Обе ветки доходили до конца, и ВТОРАЯ
	-- затирала состояние первой — вместе со сбросом «новой игры», уже к нему
	-- применённым. Прошлый забег возвращался целиком: в списке висел квест из
	-- старой игры, а «Первая древесина» значилась пройденной, пока её через десять
	-- секунд не выдавали силой.
	if loading[player] then
		while loading[player] and not leaving[player] do task.wait(0.05) end
		if leaving[player] then return nil end
		if states[player] then return states[player] end
	end
	loading[player] = true

	local loaded = freshState()

	if store then
		local ok, data, first
		for attempt = 1, 3 do
		ok, data, first = pcall(function()
			local profileKey = "Player_" .. player.UserId
			local old = store:GetAsync(profileKey)
			if old ~= nil and type(old) ~= "table" then error("Повреждён профиль квестов") end
			local profile = QuestRun.profile(old or {}, nil, _G.QuestCatalog, archivedQuests)
			if record and not record.quests and profile.legacyQuests and not profile.legacyRun then
				profile = store:UpdateAsync(profileKey, function(latest)
					local current = QuestRun.profile(latest or {}, nil, _G.QuestCatalog, archivedQuests)
					current.legacyRun = current.legacyRun or key
					return current
				end)
			end
			return QuestRun.combine(profile, record, key), old == nil
		end)
		-- Без квестов вход останавливается целиком, поэтому разовый сбой переспрашиваем.
		if ok or leaving[player] or _G.__RaftSaveDisabled or RunService:IsStudio() then break end
		if attempt < 3 then task.wait(attempt) end
		end
		-- До сброса квестов новой игры. Ошибка чтения не означает первый вход.
		if _G.OceanAnalytics then pcall(_G.OceanAnalytics, player, "NewQuests", ok and first) end
		-- Пустое состояние после сбоя чтения остаётся только в памяти.
		if ok and (data == nil or type(data) == "table") then
			writable[loaded] = { key = key, migrated = record and record.quests ~= nil }
		else
			warn("[QuestState] Не удалось прочитать данные, запись отключена: " .. player.Name)
		end
		if ok and type(data) == "table" then
			-- Sanitise every field so a malformed blob (older schema,
			-- corrupt write) can't propagate bad types into the rest
			-- of the system.
			if type(data.active) == "table" then
				for id, entry in pairs(data.active) do
				if type(id) == "string" and not archivedQuests[id] and type(entry) == "table" then
						local progress = {}
						if type(entry.progress) == "table" then
							for i, n in ipairs(entry.progress) do
								progress[i] = tonumber(n) or 0
							end
						end
						loaded.active[id] = {
							progress  = progress,
							startedAt = tonumber(entry.startedAt),  -- may be nil
							tracked   = entry.tracked == true,
							reward    = entry.reward and Rewards.clean(entry.reward),
						}
					end
				end
			end
			if type(data.permanentlyCompleted) == "table" then
				for id, v in pairs(data.permanentlyCompleted) do
					if type(id) == "string" and v == true then
						loaded.permanentlyCompleted[id] = true
					end
				end
			end
			if type(data.pendingRewards) == "table" then
				for id, v in pairs(data.pendingRewards) do
					if type(id) == "string" and v == true then
						loaded.pendingRewards[id] = true
					end
				end
			end
			if type(data.unlocked) == "table" then
				for id, v in pairs(data.unlocked) do
					if type(id) == "string" and v == true then loaded.unlocked[id] = true end
				end
			end
			local cove = loaded.active.poisoncove_pirate
			if cove and not loaded.permanentlyCompleted.poisoncove_pirate
				and ((type(data.unlocked) == "table" and data.unlocked.poisoncove_pirate == true)
					or (cove.progress[1] or 0) > 0 or (cove.progress[2] or 0) > 0) then
				loaded.unlocked.poisoncove_pirate = true
			end
			loaded.radioDay = tonumber(data.radioDay) or 0
			if data.radioReply == "yes" or data.radioReply == "no" then loaded.radioReply = data.radioReply end
			loaded.untrackedByUser = data.untrackedByUser == true
			loaded.orderDay = tonumber(data.orderDay)
			loaded.orderId = type(data.orderId) == "string" and data.orderId or nil
			loaded.joinDay = tonumber(data.joinDay)
			if type(data.chosenQuest) == "string" and loaded.active[data.chosenQuest]
				and not loaded.permanentlyCompleted[data.chosenQuest] and not loaded.untrackedByUser then
				loaded.chosenQuest = data.chosenQuest
			end
			loaded.lastDailyDate = tonumber(data.lastDailyDate) or 0
			if type(data.dailySelection) == "table" then
				for i, id in ipairs(data.dailySelection) do
					if type(id) == "string" then
						loaded.dailySelection[i] = id
					end
				end
			end
			if type(data.historyLog) == "table" then
				for i, entry in ipairs(data.historyLog) do
					if type(entry) == "table"
						and type(entry.id) == "string"
						and type(entry.completedAt) == "number"
					then
						table.insert(loaded.historyLog, {
							id          = entry.id,
							completedAt = entry.completedAt,
						})
					end
				end
			end
		end
	end

	loading[player] = nil
	if leaving[player] then return nil end
	states[player] = loaded
	return loaded
end

local saving = {}
local function saveState(player)
	if not store or not writable[states[player]] then return end
	-- Напарник может закрыть общий шаг во время записи. На выходе ждём
	-- старый запрос и сохраняем более свежую версию следом за ним.
	while saving[player] do task.wait(0.05) end
	local version = dirty[player]
	if not version then return end
	local s = states[player]
	if not s then return end

	saving[player] = true
	local ok = pcall(function()
		store:UpdateAsync("Player_" .. player.UserId, function(old)
			local profile = QuestRun.profile(old or {}, s, _G.QuestCatalog, archivedQuests)
			local source = writable[s]
			if source.migrated and profile.legacyRun == source.key then profile.legacyQuests = nil end
			return profile
		end)
	end)
	saving[player] = nil
	if ok and dirty[player] == version then dirty[player] = nil end
end

local function markDirty(player)
	if states[player] then
		dirty[player] = (dirty[player] or 0) + 1
	end
end

-- ─── Daily roll (C7) ────────────────────────────────────────────────
-- Called on player join. Compares os.date('*t').yday against the
-- player's saved lastDailyDate; if they differ, picks 4 fresh daily
-- ids from the catalog filtered against permanentlyCompleted (so
-- single-use crafting gates don't reappear) and clears any active
-- entries for the OLD daily ids so the new selection is the only
-- visible set on the Quests tab.
--
-- Story + challenge entries are unaffected — story is permanent, and
-- challenges are explicitly Started/Expired by the player so they
-- never spend a "daily slot".
local DAILIES_PER_DAY = 3
-- The catalog lives on _G.QuestCatalog (set by QuestCatalog.server.lua,
-- a sibling .server.lua so they should parse before this script for
-- alphabetical-folder-order reasons). Wait briefly + warn-fallback for
-- the rare load-order quirk.
local function waitForCatalog(timeoutSec)
	local deadline = os.clock() + (timeoutSec or 5)
	while os.clock() < deadline do
		if _G.QuestCatalog and _G.QuestCatalog.getByKind then
			return _G.QuestCatalog
		end
		task.wait(0.1)
	end
	return nil
end

local function rollDailiesIfNeeded(player)
	local s = states[player]
	if not s then return end

	local today = os.date("*t").yday
	if s.lastDailyDate == today and #s.dailySelection > 0 then
		-- Already rolled today; keep the same selection so progress
		-- across a relog mid-day doesn't reset.
		return
	end

	local catalog = waitForCatalog(5)
	if not catalog then
		warn("[QuestState] _G.QuestCatalog never appeared; skipping daily roll for "
			.. tostring(player.Name))
		return
	end

	-- Build the eligibility pool: every daily entry whose id isn't
	-- already in permanentlyCompleted. Workbench gate + future single-
	-- use crafting dailies fall out here automatically.
	local pool = {}
	for _, q in ipairs(catalog.getByKind("daily")) do
		if not s.permanentlyCompleted[q.id] and not s.pendingRewards[q.id] then
			table.insert(pool, q.id)
		end
	end

	-- Shuffle (Fisher-Yates) so the same 4 don't cluster on
	-- consecutive days, then take the first N.
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	-- Drop any active entries from the previous day's daily set so
	-- only the new picks show on the Quests tab. Story + challenge
	-- active entries survive the swap.
	for _, oldId in ipairs(s.dailySelection) do
		s.active[oldId] = nil
	end

	s.dailySelection = {}
	for i = 1, math.min(DAILIES_PER_DAY, #pool) do
		local id = pool[i]
		table.insert(s.dailySelection, id)
		-- Seed an active entry with zero-filled progress per
		-- objective slot so the event hook in C8 has a target to
		-- increment without re-checking the catalog every tick.
		local def = catalog.get(id)
		if def then
			local progress = {}
			for objIdx = 1, #def.objectives do
				progress[objIdx] = 0
			end
			s.active[id] = {
				progress  = progress,
				startedAt = nil,
				tracked   = false,
			}
		end
	end

	s.lastDailyDate = today
	markDirty(player)
end

-- Пересоздать активные записи для УЖЕ ВЫБРАННЫХ на сегодня дневных.
-- Нужно после сброса под новую игру: набор дневных мы сохраняем (он
-- календарный), а обнулённые активные записи надо вернуть — иначе
-- rollDailiesIfNeeded увидит «сегодня уже роллили» и выйдет, а вкладка
-- квестов останется без дневных до следующих суток.
local function seedDailyActiveEntries(player)
	local s = states[player]
	if not s or #s.dailySelection == 0 then return end
	local catalog = waitForCatalog(5)
	if not catalog then return end

	for _, id in ipairs(s.dailySelection) do
		if not s.active[id] and not s.permanentlyCompleted[id] then
			local def = catalog.get(id)
			if def then
				local progress = {}
				for objIdx = 1, #def.objectives do
					progress[objIdx] = 0
				end
				s.active[id] = { progress = progress, startedAt = nil, tracked = false }
			end
		end
	end
	markDirty(player)
end

-- Story quests aren't part of the daily roll, but they DO need an
-- active entry on first sight so the event hook (C8) can match
-- objectives. This runs after the daily roll on first join + every
-- relog as a no-op.
local function ensureStoryActiveEntries(player)
	local s = states[player]
	if not s then return end
	local catalog = waitForCatalog(5)
	if not catalog then return end

	for _, q in ipairs(catalog.getByKind("story")) do
		if not s.permanentlyCompleted[q.id] and not s.active[q.id] then
			local progress = {}
			for objIdx = 1, #q.objectives do
				progress[objIdx] = 0
			end
			s.active[q.id] = {
				progress  = progress,
				startedAt = nil,
				tracked   = false,
			}
			markDirty(player)
		end
	end
end

-- Снимок выбирает RaftSaveSystem после сверки владельца, слота и забега.
local function initPlayerQuestState(player, record, key)
	if not waitForCatalog(15) then return false end
	local state = loadState(player, record, key)
	if not state then return false end
	if not writable[state] and not _G.__RaftSaveDisabled then
		if record or not RunService:IsStudio() then return false end
		_G.__RaftSaveDisabled = true
	end
	if STUDIO_RESET and not record then
		resetOnboarding(states[player])
		markDirty(player)
		print("[QuestState] Studio: онбординг-квест сброшен для " .. player.Name)
	end
	rollDailiesIfNeeded(player)
	seedDailyActiveEntries(player)
	ensureStoryActiveEntries(player)

	-- ⚠️ ПЕРВЫЙ КВЕСТ ВЫДАЁТСЯ СРАЗУ ПРИ ВХОДЕ (2026-11-24, решение владельца).
	-- Раньше стояла пауза в 10 с: игрок не успевал прочесть задание, а
	-- восстановленные брёвна прилетали в квест как «добытые». Второе больше не
	-- грозит: прогресс «resource:Log» шлёт только настоящая добыча
	-- (_G.OnQuestResource из ResourceSpawner и прочих), восстановление
	-- инвентаря его не вызывает.
	-- Заставку «Новое задание» для первого квеста клиент не показывает
	-- — квест просто активен с первой секунды.
	task.spawn(function()
		-- ⚠️ КАТАЛОГ ЖДЁМ, А НЕ СДАЁМСЯ ПРИ ЕГО ОТСУТСТВИИ.
		-- Здесь стоял `if not def then return end`: не успел загрузиться каталог —
		-- и игрок оставался БЕЗ ЕДИНОГО квеста до конца сессии, список пуст навсегда,
		-- второй попытки нет. Молчаливый отказ на пустом месте.
		local catalog = waitForCatalog(15)
		local s = states[player]
		if not s or not player.Parent then return end
		local def = catalog and catalog.get(FIRST_QUEST_ID)
		if not def then
			warn("[QuestState] каталог не поднялся — первый квест не выдан: " .. player.Name)
			return
		end
		-- Новую игру уже обнулили выше. При продолжении сохраняем число брёвен,
		-- закрытые задания и ручной выбор. Сюжеты сцен ждут своего мира.
		s.unlocked[FIRST_QUEST_ID] = true
		-- Гость, прыгающий по чужим плотам, получает «дело плота» со следующего рассвета.
		local clock = ReplicatedStorage:FindFirstChild("DayCount")
		s.joinDay = s.joinDay or (clock and clock.Value) or 1
		-- Этап мог загрузиться раньше личных квестов. Обратный порядок покрывает resumeStage.
		if _G.MerchantStoryExport then
			local orders = Plan.purchases(_G.MerchantStoryExport().stage)
			if orders.Raft_farm_block then s.unlocked.story_farm_build = true end
			if orders.IslandHall then s.unlocked.story_tavern_build = true end
		end
		for id, entry in pairs(s.active) do
			local q = catalog.get(id)
			if id == s.chosenQuest and q and not q.planDay and not SCENE_QUESTS[id] then
				s.unlocked[id] = true
			end
			entry.tracked = id == s.chosenQuest and s.unlocked[id] == true
		end
		initialized[player] = true
		player:GetAttributeChangedSignal("RaftSaveApplied"):Connect(function() schedulePush(player) end)
		-- Просьба «улучши» приходит в тот момент, когда на неё накопили. Снимок
		-- на каждую монету не шлём: только когда меняется сам ответ «хватает».
		local could
		player:GetAttributeChangedSignal("Pirate"):Connect(function()
			local can = canUpgrade(player)
			if can ~= could then
				could = can
				refreshPlan()
			end
		end)
		markDirty(player)
		schedulePush(player)
	end)
	return true
end

-- ─── Lifecycle hooks ─────────────────────────────────────────────────
local departed = setmetatable({}, { __mode = "k" })
local function exportRunQuests(player)
	local s = states[player]
	if not s then return departed[player] end
	return (QuestRun.split(s, _G.QuestCatalog, archivedQuests))
end

Players.PlayerRemoving:Connect(function(player)
	leaving[player] = true
	-- PlayerRemoving может сработать раньше сбора вещей.
	departed[player] = exportRunQuests(player)
	initialized[player] = nil
	radioReady[player] = nil
	saveState(player)
	pendingFisher[player] = nil
	states[player]  = nil
	dirty[player]   = nil
	loading[player] = nil   -- иначе ожидающая ветка зависла бы на вышедшем игроке
end)

task.spawn(function()
	while true do
		task.wait(AUTO_SAVE_INTERVAL)
		for player in pairs(states) do
			saveState(player)
		end
	end
end)

game:BindToClose(function()
	for player in pairs(states) do
		saveState(player)
	end
end)

-- ─── Generic event hook (C8) ────────────────────────────────────────
-- _G.OnQuestEvent(player, eventType, count) is the single entry point
-- for every gameplay system that wants to credit quest progress.
-- Each gameplay subsystem fires its own eventType string:
--   "resource:Log", "resource:Plastic", "resource:Stone", "resource:Leaves"
--   "pirate:kill", "pirate:bloodTaken"
--   "merc:hired", "dna:analyzed"
--   "crafted:Workbench", "crafted:WallPanel"
--   "planted:BerryBush"
-- The catalog declares which eventType each objective listens to;
-- this hook walks the player's active entries and bumps any matching
-- objective slot, marking permanentlyCompleted on quests that flip
-- all objectives to goal.
-- (CHAIN и CHAIN_THOUGHT объявлены выше, рядом со сбросом онбординга — он берёт
-- список звеньев из них.)

-- Что за плот и чего на нём не хватает: всё, что нужно QuestRewards для расчёта.
local function isCaptain(player)
	return typeof(_G.IsRaftOwner) ~= "function" or _G.IsRaftOwner(player)
end
local function pirates(player) return tonumber(player:GetAttribute("Pirate")) or 0 end

local function rewardContext(player)
	local clock = ReplicatedStorage:FindFirstChild("DayCount")
	local ctx = { day = clock and clock.Value or 1, owner = isCaptain(player), coins = pirates(player),
		stage = _G.MerchantStoryExport and _G.MerchantStoryExport().stage,
		stock = _G.GetInventory and _G.GetInventory(player) or {}, has = {}, levels = {} }
	local function own(name)
		ctx.has[name] = true
		if name:find("Garden") then ctx.has.Garden = true end
		if name == "Purifier" or name:find("Destitalor") then ctx.has.Water = true end
		if name:find("Container") then ctx.has.Box = true end
	end
	for _, where in pairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		for _, tool in ipairs(where:GetChildren()) do
			if tool:IsA("Tool") then own(tool.Name) end
		end
	end
	local raft = workspace:FindFirstChild("Raft")
	for _, m in ipairs(raft and raft:GetChildren() or {}) do
		if m:GetAttribute("PlacementGhost") then continue end
		own(m.Name)
		for _, b in ipairs(Rewards.BUILDINGS) do
			if m.Name == b[1] and m:IsA("Model") then
				ctx.levels[b[1]] = math.min(ctx.levels[b[1]] or 99, tonumber(m:GetAttribute("Level")) or 0)
				if m:GetAttribute("Building") then ctx.building = true end
			end
		end
	end
	return ctx
end

function canUpgrade(player)
	if not isCaptain(player) then return nil end
	local _, ready = Rewards.upgrade(rewardContext(player))
	return ready and ready.building
end

-- Фиксируем награду в записи квеста один раз: обещанное на карточке и
-- выплаченное — одно и то же число, что бы ни изменилось между ними.
local function fixReward(player, s, def, entry, force)
	if entry.reward or def.kind ~= "story" then return end
	-- До восстановления вещей расчёт решил бы, что у игрока ничего нет.
	if not force and not player:GetAttribute("RaftSaveApplied") then return end
	local ctx = rewardContext(player)
	-- Опоздавшему платим за сюжет по дню самого сюжета, а не по дню чужого плота.
	if def.planDay then ctx.day = math.min(ctx.day, def.planDay + 2) end
	if def.id:match("^onboarding_") then ctx.day = math.min(ctx.day, 3) end
	ctx.taken = {}
	for id, other in pairs(s.active) do
		if other ~= entry and other.reward and other.reward.key and s.unlocked[id] and not s.permanentlyCompleted[id] then
			ctx.taken[other.reward.key] = true
		end
	end
	entry.reward = Rewards.predict(def, ctx)
	entry.reward.find = Rewards.makeFind(ctx, math.random(1, 100))
	markDirty(player)
end

-- Мысль + карточка «Новый квест». Обе идут игроку, который его закрыл.
local function announceNext(player, def, thoughtKey)
	if def.id == "outpost_burn" and (workspace:GetAttribute("PlanOutpostBurns") or 0) >= def.objectives[1].goal then
		return
	end
	if thoughtKey and _G.StartDialogue then
		pcall(_G.StartDialogue, player, thoughtKey)
	end
	if _G.NotifyPlayer then
		_G.NotifyPlayer(player, {
			type = "info", icon = "📜",
			title = "Новый квест: " .. (def.title or ""),
			body = def.body,
		})
	end
end

-- Открыть следующее звено цепочки за закрывшимся квестом: поставить на трекер и
-- объявить. Одно место на оба вызова — по закрытию целей и по клейму награды
-- (см. CHAIN_AFTER_REWARD), чтобы они не разошлись поведением.
-- Возвращает true, если звено действительно открылось.
-- ⚠️ СОБЫТИЕ МОГЛО СЛУЧИТЬСЯ ДО ТОГО, КАК КВЕСТ ВЫДАЛИ.
-- События засчитываются только выданным квестам — иначе прогресс копился бы по
-- всему каталогу заранее. Но в туториале это давало тупик: игрок собирал молоток
-- раньше, чем открывался квест «Расширение плота», в логе появлялось
-- «crafted:Hammer НЕ засчитано никому», а потом задание вечно висело 0/1 с
-- молотком в руках. Переигрывать событие нельзя — его уже нет; зато можно
-- посмотреть на МИР: у крафта вещи доказательство — сама вещь в рюкзаке.
-- Поэтому при выдаче квеста цели вида crafted:<Предмет> проверяются по факту.
local function alreadyDone(player, eventType)
	local toolName = typeof(eventType) == "string" and eventType:match("^crafted:(.+)$")
	if not toolName then return 0 end
	for _, where in pairs({ player.Character,
		player:FindFirstChildOfClass("Backpack"),
		player:FindFirstChild("StarterGear") }) do
		if where then
			for _, t in ipairs(where:GetChildren()) do
				if t:IsA("Tool") and t.Name == toolName then return 1 end
			end
		end
	end
	return 0
end

-- Стартовый прогресс квеста: нули плюс то, что игрок уже сделал до его выдачи.
local function freshProgress(player, def)
	local progress = {}
	for i, obj in ipairs(def.objectives) do
		progress[i] = math.min(alreadyDone(player, obj.eventType), obj.goal or 1)
	end
	return progress
end

-- Выдача сюжетом или подсказкой не отменяет выбор из меню, в том числе
-- «снять с отслеживания». После закрытия выбранного задания снова можно
-- автоматически вести игрока по цепочке.
local function autoTrack(s, id)
	if s.untrackedByUser or (s.chosenQuest and s.chosenQuest ~= id) then return end
	for otherId, entry in pairs(s.active) do entry.tracked = otherId == id end
end

local function openNextInChain(player, s, questId)
	local nextId = CHAIN[questId]
	if not nextId or s.unlocked[nextId] then return false end
	local catalog = _G.QuestCatalog
	local nextDef = catalog and catalog.get(nextId)
	if not nextDef then return false end

	local progress = freshProgress(player, nextDef)

	-- ⚠️ ЗВЕНО, ЧЬИ ЦЕЛИ УЖЕ ВЫПОЛНЕНЫ, НЕ ВЫДАЁМ ВОВСЕ (см. SKIP_IF_ALREADY_DONE).
	-- freshProgress выше уже посмотрел на мир и мог заполнить цели целиком — так
	-- бывает, когда предмет собрали задолго до квеста. Выдать такой квест значит
	-- повесить игроку задание 1/1, которое некому закрыть: события в прошлом не
	-- переиграть. Пропускаем и сразу помечаем пройденным, иначе самолечение
	-- цепочки в снапшоте будет открывать его заново на каждом кадре.
	-- Мысль при этом ВСЁ РАВНО играем: она закрывает предыдущий квест, а не
	-- открывает этот, и без неё сцена оборвалась бы на полуслове.
	local allDone = true
	for i, obj in ipairs(nextDef.objectives) do
		if (progress[i] or 0) < (obj.goal or 1) then allDone = false break end
	end

	if SKIP_IF_ALREADY_DONE[nextId] then
		if allDone then
			s.permanentlyCompleted[nextId] = true
			markDirty(player)
			local thoughtKey = CHAIN_THOUGHT[questId]
			if thoughtKey and _G.StartDialogue then
				pcall(_G.StartDialogue, player, thoughtKey)
			end
			print(("[QuestState] %s: «%s» пропущен — цели уже выполнены")
				:format(player.Name, nextId))
			return false
		end
	end

	--[[ ⚠️ ЦЕЛИ ВЫПОЛНЕНЫ ЕЩЁ ДО ВЫДАЧИ — ЗАКРЫВАЕМ СРАЗУ, А НЕ ВЕШАЕМ 1/1.
     Прогресс копится только у ВЫДАННОГО квеста, а прибавка идёт лишь пока
     current < goal. Значит звено, открытое уже заполненным, закрыть нечем:
     повторный крафт не поможет, награда не станет доступной, следующее звено
     не откроется. Ровно так вставал «Огнемёт»: рецепт доступен с первого дня,
     а квест приходит только на третий — собравший огнемёт заранее получал
     карточку «1/1» навсегда.
     Пропускать звено (SKIP_IF_ALREADY_DONE) тут не годится: игрок ДЕЙСТВИТЕЛЬНО
     сделал работу и должен получить награду. Поэтому выдаём его сразу закрытым —
     карточка приходит в состоянии «забери награду», как при обычном выполнении. ]]
	if allDone then
		s.unlocked[nextId] = true
		s.active[nextId] = { progress = progress, startedAt = nil, tracked = false }
		fixReward(player, s, nextDef, s.active[nextId], true)
		s.pendingRewards[nextId] = true
		if nextDef.permanent then s.permanentlyCompleted[nextId] = true end
		markDirty(player)
		announceNext(player, nextDef, CHAIN_THOUGHT[questId])
		schedulePush(player)
		print(("[QuestState] %s: «%s» выдан сразу закрытым — цели были выполнены заранее")
			:format(player.Name, nextId))
		return true
	end

	s.unlocked[nextId] = true
	-- ⚠️ ОТСЛЕЖИВАЕМЫЙ КВЕСТ РОВНО ОДИН.
	-- Здесь новая запись просто получала tracked = true, а с остальных флаг никто
	-- не снимал. Клиент берёт ПЕРВЫЙ tracked из списка — и это мог оказаться старый
	-- квест, а не только что выданный: трекер показывал одно, подсказка вела другое,
	-- баннеры двух подсказок налезали друг на друга. _G.TrackQuest снимает флаг со
	-- всех и делает это правильно — делаем так же.
	s.active[nextId] = { progress = progress, startedAt = nil, tracked = false }
	autoTrack(s, nextId)
	announceNext(player, nextDef, CHAIN_THOUGHT[questId])
	return true
end

--[[ ⚠️ ОБЩИЕ ШАГИ: МИР ОДИН НА ВСЕХ, ЗНАЧИТ И ЗАСЧИТЫВАТЬ НАДО ВСЕМ.
     Прогресс всегда считался ТОЛЬКО тому, кто вызвал событие. Для «собери 3
     бревна» это верно — брёвна лежат в его рюкзаке. А для гарнизона аванпоста
     это тупик: пиратов двое, одного убил хозяин, второго друг — у каждого 1 из
     2, и квест не закрывается НИКОГДА. Убить больше некого: гарнизон кончился.
     То же самое со всем, что существует в единственном экземпляре на весь
     плот — корова стартового острова, монолит, очиститель, поле заразы.
     Поэтому у шага появился признак shared. Стоит он ровно там, где цель —
     объект мира, а не содержимое рюкзака: крафт и сбор ресурсов остаются
     личными, иначе друг скрафтил кружку, а квест закрылся у обоих, и пить
     второму не из чего.
     ⚠️ РАЗДАЁМ ТОЛЬКО ОБЩИЕ ШАГИ, А НЕ ВСЁ ПОДРЯД. Соседу засчитывается
     исключительно то, что он сам пометил общим: иначе событие «убей корову»
     закрыло бы у него же личный шаг другого квеста, слушающий то же имя. ]]
local function creditPlayer(player, eventType, count, onlyShared)
	if not player or typeof(eventType) ~= "string" or eventType == "" then return end
	count = (type(count) == "number" and count > 0) and count or 1

	local s = states[player]
	if not s then
		warn(("[QuestState] событие %s пришло, но состояния игрока %s нет")
			:format(eventType, player.Name))
		return
	end
	local catalog = _G.QuestCatalog
	if not catalog then
		warn("[QuestState] событие " .. eventType .. " пришло до загрузки каталога")
		return
	end

	local stateChanged = false
	-- ДИАГНОСТИКА: событие пришло, но ни один квест его не ждал. Молчаливый
	-- пропуск — самый частый способ «квест не засчитался»: причин ровно три, и
	-- увидеть их можно только отсюда. Убрать, когда цепочка отстоится.
	local credited = false

	for questId, entry in pairs(s.active) do
		local def = catalog.get(questId)
		if def and isIssued(s, questId, def) and not s.permanentlyCompleted[questId] then
			local allDone = true
			local touched = false
			for objIdx, obj in ipairs(def.objectives) do
				local current = entry.progress[objIdx] or 0
				-- соседу — только помеченные общими шаги (см. комментарий выше)
				local mine = not obj.live and (obj.eventType == eventType)
					and (not onlyShared or obj.shared == true)
				if mine and current < obj.goal then
					-- Challenge expiry guard — if this is a timed
					-- quest and the timer has already elapsed,
					-- silently drop the increment (the player just
					-- ran out of time on a kill / chop swing). The
					-- expiry sweep elsewhere clears the entry; we
					-- just don't credit progress past it here.
					if def.kind == "challenge" and entry.startedAt
						and (os.time() - entry.startedAt) > (def.durationSec or 0)
					then
						-- expired
					else
						local new = math.min(obj.goal, current + count)
						if new ~= current then
							entry.progress[objIdx] = new
							touched = true
							credited = true
							print(("[QuestState] %s: %s → %s %d/%d")
								:format(player.Name, eventType, questId, new, obj.goal))
						end
					end
				end
				if (entry.progress[objIdx] or 0) < obj.goal then
					allDone = false
				end
			end

			if touched then
				stateChanged = true
				if allDone then
					-- Mark the reward as claimable. Permanent quests
					-- (story + single-use dailies like the workbench
					-- gate) also flip permanentlyCompleted so the
					-- daily roll never reissues them. Non-permanent
					-- dailies stay claimable until the next roll
					-- swaps them out anyway.
					fixReward(player, s, def, entry, true)
					s.pendingRewards[questId] = true
					if def.permanent then
						s.permanentlyCompleted[questId] = true
						if questId == "startisle_cow" then workspace:SetAttribute("StartIsleHuntDone", true) end
					end
					-- Auto-untrack on completion (T10) so the corner
					-- tracker card slides out cleanly. The menu's
					-- card flips to "Claim Reward" off rewardPending,
					-- which doesn't depend on tracked, so claiming
					-- still works from any tab.
					entry.tracked = false
					if s.chosenQuest == questId then s.chosenQuest = nil end

					-- ⚠️ ЦЕПОЧКА ОНБОРДИНГА СВЯЗЫВАЕТСЯ ЗДЕСЬ, А НЕ ТАЙМЕРОМ.
					-- Следующий квест выдаётся ровно в момент закрытия
					-- предыдущего: игрок дочитывает мысль и сразу видит, что
					-- делать дальше. Отдельный наблюдатель за «выполнен ли
					-- первый» был бы вторым источником правды о цепочке.
					-- Звенья с пометкой CHAIN_AFTER_REWARD ждут клейма: их квест
					-- требует предмет, который выдаётся наградой (свёкла).
					if not CHAIN_AFTER_REWARD[questId] then
						openNextInChain(player, s, questId)
					end

					-- Возврат к прерванному квесту (см. RESUME_AFTER): вода добыта —
					-- значит грядку теперь есть чем полить.
					local resumeId = RESUME_AFTER[questId]
					local resumeEntry = resumeId and s.active[resumeId]
					if resumeEntry and s.unlocked[resumeId]
						and not s.permanentlyCompleted[resumeId] then
						autoTrack(s, resumeId)
						if RESUME_THOUGHT[questId] and _G.StartDialogue then
							pcall(_G.StartDialogue, player, RESUME_THOUGHT[questId])
						end
					end
				end
			end
		end
	end

	-- ⚠️ СОБЫТИЕ, КОТОРОЕ НИКУДА НЕ ПОПАЛО, — НЕ НОРМА, А СИМПТОМ.
	-- «Квест не засчитался» выглядит одинаково при трёх разных причинах: квест не
	-- открыт (gated без unlocked), у него нет активной записи, или цель ждёт другую
	-- строку события. Раньше все три молчали. Печатаем только для сюжетных строк —
	-- ресурсы летят постоянно и засорили бы вывод.
	if not credited and (eventType:match("^built:") or eventType:match("^crafted:")
		or eventType:match("^planted:") or eventType:match("^purifier:")) then
		local waiting = {}
		local catalogRef = catalog
		for questId, entry in pairs(s.active) do
			local def = catalogRef.get(questId)
			if def and not s.permanentlyCompleted[questId] then
				for i, obj in ipairs(def.objectives) do
					if obj.eventType == eventType then
						table.insert(waiting, ("%s[выдан=%s %d/%d]"):format(
							questId, tostring(isIssued(s, questId, def)),
							entry.progress[i] or 0, obj.goal))
					end
				end
			end
		end
		print(("[QuestState] %s: событие %s НЕ засчитано никому. Ждали его: %s")
			:format(player.Name, eventType,
				(#waiting > 0) and table.concat(waiting, ", ") or "никто"))
	end

	if stateChanged then
		markDirty(player)
		-- Push the new state to the client so the menu's progress bars
		-- update live. schedulePush coalesces multiple events in the
		-- same frame into one snapshot.
		schedulePush(player)
	end
end

--[[ Есть ли вообще в каталоге общий шаг с таким событием. Ответ не меняется за
     сессию, поэтому считаем один раз на имя события: раздача по всем игрокам
     стоит дороже самой проверки, и делать её вслепую на каждое бревно незачем. ]]
local sharedEventCache = {}
local function isSharedEvent(eventType)
	local hit = sharedEventCache[eventType]
	if hit ~= nil then return hit end

	local catalog = _G.QuestCatalog
	if not (catalog and catalog.all) then return false end   -- каталог ещё не поднялся: не кэшируем

	local found = false
	for _, def in pairs(catalog.all()) do
		for _, obj in ipairs(def.objectives or {}) do
			if obj.shared == true and obj.eventType == eventType then
				found = true
				break
			end
		end
		if found then break end
	end
	sharedEventCache[eventType] = found
	return found
end

--[[ ⚠️ ЕДИНСТВЕННЫЙ ВХОД ДЛЯ ВСЕХ СИСТЕМ — И ОН ЖЕ РАЗДАЁТ ОБЩЕЕ.
     Тому, кто событие вызвал, засчитывается всё как раньше. Остальным на плоту
     — только шаги с пометкой shared. Списка «кто на плоту» здесь нет намеренно:
     сервер поднимается под одну компанию (лобби резервирует его на пати), так
     что все игроки сервера и есть эта компания. ]]
local function onQuestEvent(player, eventType, count)
	-- Только личное действие, до раздачи общих целей напарникам.
	if _G.OceanAnalytics then pcall(_G.OceanAnalytics, player, "Quest", eventType, count) end
	local fisherStage = eventType == "assigned:Fisher" and _G.MerchantStoryExport and _G.MerchantStoryExport().stage
	local function credit(p, onlyShared)
		if leaving[p] then return end
		if fisherStage == "fisher" or fisherStage == "fisher_wait" then
			local s = states[p]
			if not s or not s.active.story_assign_fisher then
				if not (s and s.permanentlyCompleted.story_assign_fisher) then pendingFisher[p] = true end
				return
			end
			s.unlocked.story_assign_fisher = true
		end
		creditPlayer(p, eventType, count, onlyShared)
	end
	credit(player, false)
	if not isSharedEvent(eventType) then return end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then credit(other, true) end
	end
end

_G.OnQuestEvent = onQuestEvent

-- ─── _G.OnQuestResource shim (C10) ──────────────────────────────────
-- Existing gameplay systems (ResourceSpawner, ShovelSystem,
-- PickAxeSystem, FurnaceCraft) already call _G.OnQuestResource on
-- every harvest. DailyQuests + ChopTreesFlow have prior claims on
-- the same global, so we chain instead of overwrite — capture the
-- previous hook inside task.defer (which fires after every
-- ServerScriptService script's top-level body has parsed regardless
-- of folder order), then route every call through both the previous
-- chain and our generic _G.OnQuestEvent("resource:"..resType) hook.
task.defer(function()
	local previous = _G.OnQuestResource
	_G.OnQuestResource = function(player, resType, amount)
		if typeof(previous) == "function" then
			-- pcall isolates a buggy peer (DailyQuests' progress
			-- table corruption, ChopTreesFlow's onboarding bookkeeping)
			-- so a downstream error doesn't break our own credit path.
			pcall(previous, player, resType, amount)
		end
		if typeof(resType) == "string" and resType ~= "" then
			pcall(onQuestEvent, player, "resource:" .. resType, amount or 1)
		end
	end
end)

-- ─── RemoteEvent + handlers (C9) ────────────────────────────────────
-- One channel for every menu/tracker → server quest action. Server
-- replies with snapshots that bake in the catalog data the client
-- needs to render (titles, body, icon, reward) so the client never
-- has to require the catalog itself — keeps quest content swappable
-- without a client redeploy.
local event = ReplicatedStorage:FindFirstChild("QuestState")
if not event then
	event = Instance.new("RemoteEvent")
	event.Name = "QuestState"
	event.Parent = ReplicatedStorage
end

-- ─── Challenge expiry sweep (F1) ────────────────────────────────────
-- Called before each snapshot so the client never sees a stale
-- "still running" challenge whose timer has actually run out. If the
-- elapsed time exceeds durationSec AND the goal isn't hit, we reset
-- the entry (clear startedAt, zero progress, drop tracked) so the
-- card flips back to its "Start" state. Completed challenges leave
-- startedAt set so the player can claim — the daily-roll handler
-- below cleans them up on the next day.
local function sweepExpiredChallenges(player)
	local s = states[player]
	if not s then return end
	local catalog = _G.QuestCatalog
	if not catalog then return end

	local now = os.time()
	for id, entry in pairs(s.active) do
		local def = catalog.get(id)
		if def and def.kind == "challenge" and entry.startedAt then
			local elapsed = now - entry.startedAt
			if elapsed > (def.durationSec or 0) then
				-- Did the player hit every goal before the timer expired?
				local allDone = true
				for i, obj in ipairs(def.objectives) do
					if (entry.progress[i] or 0) < obj.goal then
						allDone = false
						break
					end
				end
				if not allDone and not s.pendingRewards[id] then
					-- Expired without a win → reset for retry.
					entry.startedAt = nil
					entry.tracked   = false
					if s.chosenQuest == id then s.chosenQuest = nil end
					for i = 1, #def.objectives do
						entry.progress[i] = 0
					end
					markDirty(player)
				end
			end
		end
	end
end

-- На входе и на смене дня заново выводим доступность из тех же permanent,
-- что и для остальных историй. События до открытия не выдаём за личные.
local function syncPlan(player, s, catalog)
	local clock = ReplicatedStorage:FindFirstChild("DayCount")
	local day = clock and clock.Value or 1
	local cleared = workspace:GetAttribute("PlanOutpostCleared") or workspace:GetAttribute("PlanOutpostMissing")
	local station = workspace:GetAttribute("PlanStationReady")
	local totals = {
		["disabled:PoisonStation"] = workspace:GetAttribute("PlanStationDone") and 1 or 0,
		["killed:OutpostPirate"] = cleared and math.huge or workspace:GetAttribute("PlanOutpostKills"),
		["burned:VirusCrop"] = cleared and math.huge or workspace:GetAttribute("PlanOutpostBurns"),
		["looted:Convoy"] = workspace:GetAttribute("PlanConvoyDone") and 1 or 0,
		["reinforced:RaftFloor"] = workspace:GetAttribute("PlanIronTiles"),
		["burned:Plantation"] = workspace:GetAttribute("PlanPlantationDone") and 1 or 0,
	}
	while true do
		local id = Plan.nextId(catalog.plan, day, s.permanentlyCompleted, cleared)
		if not id then return end
		local def, entry = catalog.get(id), s.active[id]
		if not entry then return end
		-- Инструменты гостя могут восстановиться позже часов плота.
		if id == "plan_harpoon" and (entry.progress[1] or 0) == 0
			and alreadyDone(player, "crafted:Harpoon") == 1 then
			entry.progress[1] = 1
			markDirty(player)
		end
		local done, changed = Plan.restoreShared(def, entry.progress, totals)
		if changed then markDirty(player) end
		if done or (id == "plan_station" and station == false)
			or (id == "plan_convoy" and workspace:GetAttribute("PlanConvoyMissing"))
			or (id == "plan_plantation" and workspace:GetAttribute("PlanPlantationMissing")) then
			-- Живой счётчик завершает выданный квест здесь, без прибавки
			-- через OnQuestEvent. Проводим его через обычную запись в историю.
			-- Сделанное до выдачи и пропуск недоступной цели не оплачиваем.
			if done and s.unlocked[id] and def.objectives[1].live then
				fixReward(player, s, def, entry, true)
				s.pendingRewards[id] = true
			end
			s.permanentlyCompleted[id] = true
			entry.tracked = false
			if s.chosenQuest == id then s.chosenQuest = nil end
			markDirty(player)
			continue
		end
		if (id == "plan_station" and not station)
			or (SCENE_QUESTS[id] and not workspace:GetAttribute("PlanOutpostReady")) then
			s.unlocked[id], entry.tracked = nil, false
			return
		end
		if not s.unlocked[id] then
			s.unlocked[id] = true
			markDirty(player)
		end
		-- План подхватываем только при свободном трекере. Первый приоритет
		-- при старте — подсказка о брёвнах.
		if s.chosenQuest ~= id then
			if not s.permanentlyCompleted[FIRST_QUEST_ID] then return end
			for _, other in pairs(s.active) do if other.tracked then return end end
		end
		autoTrack(s, id)
		return
	end
end

-- Событие могло пройти до выдачи или пока загружался личный прогресс.
local function syncStory(player, s, catalog)
	local function restore(id, totals)
		local entry = s.active[id]
		if not entry or s.permanentlyCompleted[id] then return end
		local done, changed = Plan.restoreShared(catalog.get(id), entry.progress, totals)
		if done then
			fixReward(player, s, catalog.get(id), entry, true)
			s.pendingRewards[id], s.permanentlyCompleted[id] = true, true
			entry.tracked = false
			if s.chosenQuest == id then s.chosenQuest = nil end
		end
		if done or changed then markDirty(player) end
	end

	local farm = s.unlocked.story_farm_build and not s.permanentlyCompleted.story_farm_build
	local hall = s.unlocked.story_tavern_build and not s.permanentlyCompleted.story_tavern_build
	local raft = (farm or hall) and workspace:FindFirstChild("Raft")
	if raft then
		local built = Plan.buildings(raft)
		if farm then
			restore("story_farm_build", {
				["built:FarmBlock"] = built.Raft_farm_block, ["built:FarmerHut"] = built.Raft_farmer_hut,
			})
		end
		if hall then restore("story_tavern_build", { ["built:IslandHall"] = built.IslandHall }) end
	end

	local id = "poisoncove_pirate"
	if not s.unlocked[id] or s.permanentlyCompleted[id] or not sceneRunning(id) then return end
	local island = workspace:FindFirstChild("StartIsle_SCENE")
	local actors = island and island:FindFirstChild("StartCoveActors")
	local pirate = actors and actors:FindFirstChild("Pirate_StationKeeper")
	local captive = actors and actors:FindFirstChild("Captive_Prisoner")
	local freed = captive and captive:GetAttribute("Freed") or workspace:GetAttribute("CoveCaptiveFreed")
	local dead = freed or workspace:GetAttribute("CovePirateDead") or (pirate and pirate:GetAttribute("PirateState") == "Dead")
	restore(id, { ["kill:CovePirate"] = dead and 1 or 0, ["freed:CoveCaptive"] = freed and 1 or 0 })
	player:SetAttribute("PoisonCoveMissionActive", not s.permanentlyCompleted[id])
end

--[[ «ДЕЛО ПЛОТА»: одно на день, с четвёртого дня. Плюс просьба улучшить постройку,
     когда у капитана хватает монет. Записи повторяются, поэтому живут на unlocked,
     а не на permanentlyCompleted; от повторной выдачи в тот же день держит
     orderDay из сейва забега, так что перезаход нового дела не даёт. ]]
local function resetOrder(s, id, catalog)
	s.unlocked[id] = nil
	local progress = {}
	for i in ipairs(catalog.get(id).objectives) do progress[i] = 0 end
	s.active[id] = { progress = progress, tracked = false }
	if s.chosenQuest == id then s.chosenQuest = nil end
end

local function syncOrders(player, s, catalog)
	if not player:GetAttribute("RaftSaveApplied") or not s.permanentlyCompleted[FIRST_QUEST_ID] then return end
	local ctx = rewardContext(player)
	local day = ctx.day
	if day < Director.ORDERS_FROM then return end
	local wallet = ctx.coins
	if not ctx.owner then
		for _, p in ipairs(Players:GetPlayers()) do
			if isCaptain(p) then wallet = pirates(p) end
		end
	end
	local _, ready = Rewards.upgrade({ levels = ctx.levels, coins = wallet })
	for _, b in ipairs(Rewards.BUILDINGS) do
		local id = "order_up_" .. b[1]
		local open, want = s.unlocked[id] == true, ready ~= nil and ready.building == b[1]
		-- Монеты списаны, детали ещё летят: просьбу не отзываем до конца стройки.
		if want ~= open and not s.pendingRewards[id] and not (open and ctx.building) then
			resetOrder(s, id, catalog)
			if want then s.unlocked[id] = true end
			markDirty(player)
		end
	end

	if not ctx.owner and day <= (s.joinDay or 0) then return end
	local id, stuck = s.orderId, false
	if id and not catalog.get(id) then id = nil end
	if id and s.unlocked[id] then
		if s.pendingRewards[id] or (s.orderDay or 0) >= day then return end
		-- Начатое не отбираем. Нетронутое за сутки меняем на то, что можно
		-- сделать прямо на плоту: остров уплыл, катера не пришли.
		for _, n in ipairs(s.active[id].progress) do if n > 0 then return end end
		resetOrder(s, id, catalog)
		stuck = true
	elseif (s.orderDay or 0) >= day then
		return
	end
	local loot = false
	for _, m in ipairs(workspace:GetChildren()) do
		if m:GetAttribute("MapIsland") and m:FindFirstChild("Searchables") then loot = true break end
	end
	local asked, busy = {}, {}
	for questId in pairs(s.active) do
		local def = s.unlocked[questId] and not s.permanentlyCompleted[questId] and catalog.get(questId)
		for _, obj in ipairs(def and def.objectives or {}) do asked[obj.eventType] = true end
	end
	for _, o in ipairs(Director.ORDERS) do busy[o.id] = asked[catalog.get(o.id).objectives[1].eventType] end
	local nextId = Director.order(day, { loot = loot, boats = true,
		fisher = ctx.levels.Raft_fishing_spot ~= nil and s.permanentlyCompleted.story_assign_fisher == true }, id, stuck, busy)
	if not nextId then return end
	resetOrder(s, nextId, catalog)
	s.unlocked[nextId], s.orderId, s.orderDay = true, nextId, day
	markDirty(player)
end

-- Открытые и ещё не сделанные квесты, в порядке показа (QuestDirector).
local function openQuests(s, catalog)
	local open = {}
	for _, def in ipairs(catalog.getByKind("story")) do
		local id, entry = def.id, s.active[def.id]
		if entry and s.unlocked[id] and not s.permanentlyCompleted[id] and not s.pendingRewards[id]
			and (not SCENE_QUESTS[id] or sceneRunning(id)) then
			table.insert(open, { id = id, order = def.order, upgrade = def.upgrade,
				waiting = def.waitAfter ~= nil and (entry.progress[def.waitAfter] or 0) >= def.objectives[def.waitAfter].goal })
		end
	end
	return Director.sort(open)
end

-- Трекер свободен или показывает «ждём урожая» — берём самое нужное сейчас.
local function autoPick(player, s, open)
	if s.untrackedByUser or s.chosenQuest or not open[1] then return end
	for _, q in ipairs(open) do
		if s.active[q.id].tracked and not (q.waiting and not open[1].waiting) then return end
	end
	autoTrack(s, open[1].id)
	markDirty(player)
end

-- Что впереди: следующий квест и улучшение, на которое копит капитан.
local function lookAhead(player, s, catalog, open)
	local tracked, nextDef
	for _, q in ipairs(open) do if s.active[q.id].tracked then tracked = q.id end end
	for _, q in ipairs(open) do
		if q.id ~= tracked then nextDef = catalog.get(q.id) break end
	end
	nextDef = nextDef or (tracked and CHAIN[tracked] and catalog.get(CHAIN[tracked]))
	local nextUp = nextDef and { title = nextDef.title, icon = nextDef.icon, model = nextDef.model }
		or { title = "Новое дело на рассвете", icon = "" }
	local ctx = rewardContext(player)
	local step, _, have = Rewards.upgrade(ctx)
	if not ctx.owner or not step or not player:GetAttribute("RaftSaveApplied") then return nextUp end
	return nextUp, { model = step.building, why = step.why, level = step.level + 1, have = have, need = step.coins }
end

-- Сеть заданий (QuestGraph): сделанное и подписи ещё не открытых узлов.
local function doneList(s)
	local list = {}
	for id in pairs(QuestGraph.byId) do
		if s.permanentlyCompleted[id] and not s.pendingRewards[id] then table.insert(list, id) end
	end
	return list
end
-- Тексты не меняются, поэтому едут только в ответ на getState.
local function graphBook(catalog)
	local book = {}
	for id in pairs(QuestGraph.byId) do
		local def = catalog.get(id)
		if def then book[id] = { title = def.title, body = def.body, icon = def.icon, model = def.model } end
	end
	return book
end

local function buildSnapshot(player)
	sweepExpiredChallenges(player)
	local s = states[player]
	if not s then return nil end
	local catalog = _G.QuestCatalog
	if not catalog then
		return { quests = {}, pendingRewards = {}, historyLog = {} }
	end

	-- ⚠️ САМОЛЕЧЕНИЕ ЦЕПОЧКИ ОНБОРДИНГА.
	-- Следующее звено открывается ОДНИМ событием — в момент закрытия предыдущего
	-- (см. CHAIN в onQuestEvent). Стоит этот момент пропустить, и звено теряется
	-- НАВСЕГДА: gated-квест без unlocked скрыт, а «закрой предыдущий» второй раз уже
	-- не случится. В старых сейвах флаг выдачи мог отсутствовать.
	-- Именно так пропадало «Расширение плота».
	-- Здесь то же правило выводится ИЗ СОСТОЯНИЯ: предыдущий закрыт → следующий
	-- открыт. Событие продолжает работать как было — оно просто перестало быть
	-- единственным носителем этого знания.
	for prevId, nextId in pairs(CHAIN) do
		-- Звено с пометкой CHAIN_AFTER_REWARD считается «созревшим» только когда
		-- награда за предыдущий квест ЗАБРАНА: иначе лечение открыло бы его сразу
		-- по выполнению целей и обошло бы саму отсрочку.
		local prevDone = s.permanentlyCompleted[prevId]
			and not (CHAIN_AFTER_REWARD[prevId] and s.pendingRewards[prevId])
		-- ⚠️ ТУ ЖЕ ПРОВЕРКУ «УЖЕ СДЕЛАНО», ЧТО И В openNextInChain.
		-- Лечение открывает звено по состоянию, а не по событию, и без этой
		-- проверки оно возвращало бы пропущенный квест на каждом снапшоте: игрок
		-- с веслом в рюкзаке получал «сделай весло» 1/1, которое некому закрыть.
		local skipDone = false
		if prevDone and SKIP_IF_ALREADY_DONE[nextId] then
			local nextDef = catalog.get(nextId)
			if nextDef then
				skipDone = true
				for _, obj in ipairs(nextDef.objectives) do
					if alreadyDone(player, obj.eventType) < (obj.goal or 1) then
						skipDone = false
						break
					end
				end
				if skipDone then
					s.permanentlyCompleted[nextId] = true
					markDirty(player)
				end
			end
		end
		local linked = catalog.get(nextId)
		if prevDone and not (linked and linked.planDay) and not skipDone and not s.unlocked[nextId]
			and not s.permanentlyCompleted[nextId] and not s.pendingRewards[nextId] then
			s.unlocked[nextId] = true
			-- Запись прогресса нужна, чтобы событийный хук вообще увидел квест:
			-- он ходит по s.active. На входе её создаёт ensureStoryActiveEntries,
			-- но лечение может случиться и посреди сессии.
			if not s.active[nextId] then
				local nextDef = catalog.get(nextId)
				if nextDef then
					s.active[nextId] = { progress = freshProgress(player, nextDef),
						startedAt = nil, tracked = false }
				end
			end
			markDirty(player)
		end
	end

	syncStory(player, s, catalog)
	syncPlan(player, s, catalog)
	syncOrders(player, s, catalog)
	local open = openQuests(s, catalog)
	if s.permanentlyCompleted[FIRST_QUEST_ID] then autoPick(player, s, open) end
	for _, q in ipairs(open) do fixReward(player, s, catalog.get(q.id), s.active[q.id]) end
	local quests = {}

	local function pushQuest(def, activeEntry)
		local objectives = {}
		for i, obj in ipairs(def.objectives) do
			objectives[i] = {
				eventType = obj.eventType,
				goal      = obj.goal,
				label     = obj.label,
				progress  = (activeEntry and activeEntry.progress[i]) or 0,
			}
		end
		local secondsRemaining
		if def.kind == "challenge" and activeEntry and activeEntry.startedAt then
			local elapsed = os.time() - activeEntry.startedAt
			secondsRemaining = math.max(0, (def.durationSec or 0) - elapsed)
		end
		-- До восстановления вещей награда ещё не посчитана — старую строку не показываем.
		local bundle = (s.pendingRewards[def.id] or (activeEntry and activeEntry.reward))
			and rewardFor(player, def, activeEntry)
		table.insert(quests, {
			id               = def.id,
			kind             = def.kind,
			title            = def.title,
			giverPortrait    = def.giverPortrait,
			giverUserId      = def.giverUserId,
			body             = if s.pendingRewards[def.id] then "Освободи место в рюкзаке: награда ждёт." else def.body,
			icon             = def.icon,
			model            = def.model,
			order            = def.order,
			reward           = bundle and Rewards.view(bundle, ResourceNamesRu),
			durationSec      = def.durationSec,
			objectives       = objectives,
			tracked          = (activeEntry and activeEntry.tracked) == true,
			startedAt        = activeEntry and activeEntry.startedAt,
			secondsRemaining = secondsRemaining,
			completed        = s.permanentlyCompleted[def.id] == true,
			rewardPending    = s.pendingRewards[def.id] == true,
		})
	end

	-- ── ОНБОРДИНГ: пока первый квест (3 бревна из океана) не закрыт, список состоит
	-- ТОЛЬКО из него, и он ПРИНУДИТЕЛЬНО отслеживается — карточка в меню и HUD-трекер
	-- подсвечены с первой секунды, игроку сразу видно, что квест выполняется.
	-- (Даже если клиент пришлёт untrack, следующий снапшот вернёт отслеживание.)
	--
	-- ⚠️ ЗДЕСЬ БОЛЬШЕ НЕТ STUDIO-СБРОСА ПОСРЕДИ СЕССИИ, И ЭТО НАРОЧНО.
	-- Он стоял ровно тут: «оба онбординг-квеста закрыты и награды забраны → начать
	-- цикл заново, чтобы тестировать без перезапуска». Условие достижимо обычной
	-- игрой — и в ту же секунду, когда игрок забирал награду за воду, весь онбординг
	-- обнулялся у него на руках: пройденные квесты слетали, «Первая древесина»
	-- снова становилась невыполненной. Пока цепочка была из двух квестов, это
	-- выглядело безобидно; теперь их пятеро, и сброс сносит живой прогресс.
	-- Сброс остался ТОЛЬКО на входе (initPlayerQuestState) — каждый запуск Studio и
	-- так начинает онбординг заново, а посреди забега его трогать нечем.
	local obDef = catalog.get("onboarding_logs")
	local ob_completed = obDef and s.permanentlyCompleted["onboarding_logs"] == true
		local ob_pending   = obDef and s.pendingRewards["onboarding_logs"] == true
		-- ⚠️ ЭКСКЛЮЗИВ ОТСТУПАЕТ ПЕРЕД КВЕСТОМ ОТ МИРОВОГО СОБЫТИЯ.
		-- Пока «Первая древесина» не закрыта, список показывает ТОЛЬКО её — чтобы
		-- новичок не тонул в заданиях. Но сцену со стартовым островом выдаёт не
		-- игрок, а расписание: остров всплывает на второй день независимо от того,
		-- выловил ли игрок три бревна. Под эксклюзивом происходило вот что —
		-- катсцена играет, мысль звучит, квест на сервере выдан и КОПИТ прогресс,
		-- а в меню и на трекере по-прежнему «Собери брёвна». Сцена шла вслепую.
		-- Особенно наглядно в Studio: там онбординг сбрасывается на каждом входе,
		-- то есть при тесте кнопкой остров всегда попадал в этот случай.
		-- Отступаем только перед перечисленными: остальным гейтам эксклюзив нужен.
		-- ⚠️ СНАЧАЛА СПРАШИВАЕМ МИР, И ТОЛЬКО ПОТОМ АНКЕТУ ИГРОКА.
		-- Отступать эксклюзиву есть смысл ровно тогда, когда сцена ИДЁТ на этом
		-- сервере. По одному состоянию квестов это не определить, и вот почему:
		-- в старых сейвах самолечение цепочки выше ВЫВОДИТ его из
		-- сохранённого permanentlyCompleted предыдущего звена. То есть игрок,
		-- закрывший «Землю по курсу» вчера, на первом же снапшоте нового сервера
		-- получал открытую «Дикую корову» — и эксклюзив выключался у него с нуля
		-- секунды, в мире, где остров всплывёт только минут через десять, а то и
		-- вовсе не всплывёт. Флаг на Workspace живёт одну сессию сервера и
		-- поднимается ровно в момент подъёма острова (StartIsleStory), поэтому
		-- перетечь из прошлого забега он не может.
		--
		-- Незабранная награда тоже держит эксклюзив отступившим: permanent-квест
		-- попадает в permanentlyCompleted СРАЗУ по выполнению целей, и без этой
		-- половины условия карточка «забери награду» за последнее звено исчезала
		-- бы в ту же секунду, когда цепочка закрылась.
		local worldQuestOpen = false
		if sceneRunning() then
			for questId in pairs(SCENE_QUESTS) do
				if sceneQuestOpen(s, questId) then
					worldQuestOpen = true
					break
				end
			end
		end
		-- показываем, пока квест НЕ завершён-и-заклеймлен: свежий / в процессе / ждёт
		-- награды. Раньше гейт был только `not completed`, и застрявшее состояние
		-- «выполнен + ждёт награды» прятало квест НАСОВСЕМ (список в бете был пуст).
		-- ⚠️ ДО ВЫДАЧИ ПЕРВОГО КВЕСТА СПИСОК ПУСТ, И ЭТО НАРОЧНО.
		-- Выдача идёт сразу при входе, как только поднялся каталог (см.
		-- initPlayerQuestState); до неё квест не показываем и не считаем.
		if obDef and not s.unlocked["onboarding_logs"]
			and not ob_completed and not ob_pending then
			-- ещё не выдан: ничего не показываем
		elseif obDef and not ob_completed and not ob_pending then
		-- ⚠️ ЭКСКЛЮЗИВ ДЕРЖИТСЯ ТОЛЬКО ПОКА ЦЕЛИ НЕ ЗАКРЫТЫ, А НЕ ДО КЛЕЙМА НАГРАДЫ.
		-- Раньше сюда попадало и состояние «выполнен, но награда не забрана»
		-- (ob_pending), и список схлопывался до одного квеста. Цепочка при этом уже
		-- открыла следующий на сервере — а снапшот его не отдавал, и выглядело так,
		-- будто новый квест ждёт, когда заберут награду за старый. Связи между ними
		-- нет и не должно быть: как только цели закрыты, ветка ниже отдаёт и карточку
		-- «забери награду», и новый квест разом.
		--
		-- самолечение: если активной записи нет — создаём тут же, чтобы квест ВСЕГДА
		-- рисовался (не зависим от тайминга ensureStoryActiveEntries)
		local entry = s.active["onboarding_logs"]
		if not entry then
			entry = { progress = { 0 }, startedAt = nil, tracked = false }
			s.active["onboarding_logs"] = entry
		end
		-- ⚠️ ЭКСКЛЮЗИВ НЕ ОТМЕНЯЕТСЯ, А ПУСКАЕТ РЯДОМ ОДНУ КАРТОЧКУ.
		-- Первый заход был другим: при живой сцене условие ветки становилось
		-- ложным и игрок проваливался в обычный режим целиком — вместе с ним
		-- вылезали «Ночлег» и «Пресная вода», которые эксклюзив прячет намеренно
		-- (их триггеры срабатывают как раз к этому времени: первая ночь уже
		-- прошла). Список у новичка прыгал с одной карточки на три. Правильно —
		-- пустить рядом ТОЛЬКО квест идущей сцены: её выдал не игрок, а мир, и
		-- спрятать её значит спрятать то, что прямо сейчас на экране.
		--[[ СЮЖЕТ ТОРГОВЦА — ТОЖЕ «ВЫДАЛ МИР». Торговец приплывает на 3-й день, и к
		     этому времени «Первое дерево» может быть ещё не закрыто (особенно после
		     перемотки дня): квест «поставь подарок» прятался за эксклюзивом, хотя
		     уже засчитывался. Пускаем открытые сюжетные квесты рядом, как сцену. ]]
		local storyTracked = false
		for _, d in ipairs(catalog.getByKind("story")) do
			local id = d.id
			local visible = d.planDay or id:match("^story_") or id == s.chosenQuest
			if SCENE_QUESTS[id] then visible = s.pendingRewards[id] or (worldQuestOpen and sceneQuestOpen(s, id)) end
			if id ~= FIRST_QUEST_ID and visible and (s.pendingRewards[id]
				or (s.unlocked[id] and not s.permanentlyCompleted[id])) then
				pushQuest(d, s.active[id])
				if s.active[id] and s.active[id].tracked then storyTracked = true end
			end
		end
		if not storyTracked then autoTrack(s, FIRST_QUEST_ID) end
		pushQuest(obDef, entry)
	else
		-- обычный режим (онбординг закрыт): сюжет + ежедневные + испытания

		-- ── ОНБОРДИНГ #2 (Fresh Water): самолечение активной записи +
		-- автотрекинг.
		-- ⚠️ ТОЛЬКО ПОСЛЕ ПЕРВОЙ ЖАЖДЫ.
		-- Раньше квест вставал на трекер сразу, как закрывался First Timber, — и
		-- игрок с полной шкалой воды получал задание про очиститель ни с того ни с
		-- сего. Открывает его ThirstThought, когда пить действительно хочется.
		local purDef = catalog.get("onboarding_purifier")
		if purDef and s.unlocked["onboarding_purifier"]
			and (not s.permanentlyCompleted["onboarding_purifier"]
			or s.pendingRewards["onboarding_purifier"]) then
			local entry = s.active["onboarding_purifier"]
			if not entry then
				local progress = {}
				for i = 1, #purDef.objectives do progress[i] = 0 end
				entry = { progress = progress, startedAt = nil, tracked = false }
				s.active["onboarding_purifier"] = entry
			end
			if not s.pendingRewards["onboarding_purifier"] then
				local anyTracked = false
				for _, e in pairs(s.active) do
					if e.tracked then anyTracked = true; break end
				end
				if not anyTracked and not s.untrackedByUser then
					entry.tracked = true
				end
			end
		end

		-- Story quests are visible until permanently completed AND claimed.
		-- Гейт `or pendingRewards` — тот же фикс, что у онбординга выше:
		-- permanent-квест попадает в permanentlyCompleted СРАЗУ по выполнению
		-- целей, и без этого условия карточка «забери награду» исчезала бы.
		for _, def in ipairs(catalog.getByKind("story")) do
			-- ⚠️ КВЕСТ ПО СОБЫТИЮ ПОКАЗЫВАЕМ ТОЛЬКО ПОСЛЕ ЕГО СОБЫТИЯ.
			local hidden = def.gated and not s.unlocked[def.id]
				and not s.permanentlyCompleted[def.id] and not s.pendingRewards[def.id]
			-- ⚠️ КВЕСТ СЦЕНЫ БЕЗ САМОЙ СЦЕНЫ НЕ ПОКАЗЫВАЕМ.
			-- Открытым он может оказаться и на сервере, где острова нет и не было:
			-- самолечение цепочки выводит открытость из сохранённого «предыдущее
			-- звено закрыто». Цель такого квеста стоит в мире, которого здесь нет,
			-- — карточка была бы невыполнимой (см. SCENE_QUESTS).
			if SCENE_QUESTS[def.id] and not sceneRunning(def.id) and not s.pendingRewards[def.id] then hidden = true end
			if not hidden
				and (not s.permanentlyCompleted[def.id] or s.pendingRewards[def.id]) then
				pushQuest(def, s.active[def.id])
			end
		end
		-- Today's daily picks (the C7 selection).
		for _, id in ipairs(s.dailySelection) do
			local def = catalog.get(id)
			if def and not s.permanentlyCompleted[def.id] then
				pushQuest(def, s.active[def.id])
			end
		end
		-- Every challenge is always visible (Phase F handles Start/expire).
		for _, def in ipairs(catalog.getByKind("challenge")) do
			pushQuest(def, s.active[def.id])
		end
	end

	-- History payload: copy ids + completedAt only. Client maps the
	-- ids against the same catalog field info if it wants display
	-- titles for past quests — for now the server includes them.
	local history = {}
	for i, entry in ipairs(s.historyLog) do
		local def = catalog.get(entry.id) or archivedQuests[entry.id]
		history[i] = {
			id          = entry.id,
			completedAt = entry.completedAt,
			title       = def and def.title,
			icon        = def and def.icon,
			reward      = def and def.reward,
		}
	end

	-- ДИАГНОСТИКА (бета): что реально уходит клиенту. Если quests=0 — квест не
	-- построился (проверь onboarding-флаги / каталог). Убрать после проверки.
	if not _G.__questSnapDbgOff then
		local ob = catalog.get("onboarding_logs")
		print(("[QuestState] snapshot → quests=%d | onboarding: def=%s completed=%s pending=%s active=%s")
			:format(#quests, tostring(ob ~= nil),
				tostring(s.permanentlyCompleted["onboarding_logs"] == true),
				tostring(s.pendingRewards["onboarding_logs"] == true),
				tostring(s.active["onboarding_logs"] ~= nil)))
	end

	local nextUp, goal = lookAhead(player, s, catalog, open)
	return {
		quests         = quests,
		nextUp         = nextUp,
		goal           = goal,
		pendingRewards = s.pendingRewards,
		historyLog     = history,
		done           = doneList(s),
	}
end

local function grantPendingReward(player, questId)
	local s = states[player]
	if not s or s.granting or not s.pendingRewards[questId] then return end
	local catalog = _G.QuestCatalog
	local def = archivedQuests[questId] or (catalog and (catalog.get(questId) or catalog.retired[questId]))
	if not def then return end

	local entry = s.active and s.active[questId]
	local bundle = rewardFor(player, def, entry)
	if bundle then
		if not player:GetAttribute("RaftSaveApplied") then return false end
		local add = _G.AddResourceToInventory
		if not add or not _G.GetInventoryCapacity then return false end
		--[[ ⚠️ ОТМЕТКА «ВЫПЛАЧЕНО» — НА КАЖДОЙ ЧАСТИ. Видов в награде бывает два, и
		     второй может не влезть. Без отметки следующая попытка выдала бы первый
		     ещё раз. Одну часть не дробим: излишек обычной выдачи упал бы на палубу.
		     Тост «+N» молчит: награду показывает сам трекер. ]]
		local saved = entry and entry.reward
		s.granting = true
		for i, it in ipairs(bundle.items) do
			if it.paid then continue end
			local ok, added = pcall(function()
				if _G.GetInventoryCapacity(player, it.name) < it.count then return 0 end
				return add(player, it.name, it.count, nil, true)
			end)
			if not ok then warn("[QuestState] Ошибка выдачи: " .. tostring(added)) end
			if not ok or added ~= it.count then
				s.granting = nil
				return false
			end
			if saved then saved.items[i].paid = true end
			markDirty(player)
		end
		if bundle.coins > 0 and not bundle.paidCoins then
			local ok, balance = false, "нет _G.AddPirate"
			if _G.AddPirate then ok, balance = pcall(_G.AddPirate, player, bundle.coins) end
			if not ok then
				s.granting = nil
				warn("[QuestState] Монеты не выданы: " .. tostring(balance))
				return false
			end
			if saved then saved.paidCoins = true end
		end
		-- Находка: та же проверка места, что у вещей, и своя отметка «выплачено».
		local found = bundle.find and Rewards.openFind(bundle.find)
		if found and not bundle.find.paid then
			local ok, got = pcall(function()
				if found.coins then return _G.AddPirate(player, found.coins) ~= nil end
				if _G.GetInventoryCapacity(player, found.name) < found.count then return false end
				return add(player, found.name, found.count, nil, true) == found.count
			end)
			if not ok or not got then
				s.granting = nil
				if not ok then warn("[QuestState] Находка не выдана: " .. tostring(got)) end
				return false
			end
			bundle.find.paid = true
			markDirty(player)
		end
		s.granting = nil
		s.pendingRewards[questId] = nil
		local shown = Rewards.view(bundle, ResourceNamesRu)
		shown.quest, shown.title = questId, def.title
		if found then
			shown.found = { name = found.name or "Coins", count = found.count or found.coins, tier = found.tier, art = found.art,
				label = found.name and ResourceNamesRu(found.name) or "Монеты", icon = Rewards.ICONS[found.name or "Coins"] }
		end
		event:FireClient(player, "reward", shown)
	end

	-- Bookkeeping: remove from pending, append to history,
	-- clear the active slot for daily quests so the card flips
	-- to "claimed" and clears on next roll. Story / single-use
	-- dailies stay in permanentlyCompleted from the C8 hook.
	s.pendingRewards[questId] = nil

	-- Награда в руках — теперь можно открывать звено, которое её ждало.
	-- Именно здесь появляется «Свой огород»: свёклу, которую он просит
	-- посадить, игрок получил секунду назад.
	if CHAIN_AFTER_REWARD[questId] then
		openNextInChain(player, s, questId)
	end

	-- Повторяемое дело снова чистое. Следующее выдаст syncOrders.
	if def.order or def.upgrade then resetOrder(s, questId, catalog) end

	table.insert(s.historyLog, 1, { id = questId, completedAt = os.time() })
	if _G.StarQuest then _G.StarQuest(player,questId) end
	-- Cap the history at 50 entries so the DataStore blob stays
	-- small over a long-running save file.
	while #s.historyLog > 50 do
		table.remove(s.historyLog)
	end
	if def.kind == "daily" then
		s.active[questId] = nil
		-- Drop the slot from today's selection too so the card
		-- actually disappears for the rest of the day instead of
		-- re-appearing with 0/N progress on the next snapshot.
		-- The remaining 1-3 dailies stay visible; the slot is not
		-- back-filled — players can grind out the others or wait
		-- for tomorrow's roll.
		for i = #s.dailySelection, 1, -1 do
			if s.dailySelection[i] == questId then
				table.remove(s.dailySelection, i)
			end
		end
	end
	markDirty(player)
	saveState(player)
	return true
end

-- Окно диалогов подписалось, часы восстановлены. При позднем входе
-- передаём только сегодняшний эфир, без очереди за все пропущенные дни.
local function playRadio(player, s)
	local session = radioReady[player]
	if not session or not _G.StartCustomDialogue or not player:GetAttribute("RaftSaveApplied") then return end
	local clock = ReplicatedStorage:FindFirstChild("DayCount")
	if not clock then return end
	local day = clock.Value
	local offer = day == 11 and not s.radioReply and not session.offered
	if day <= s.radioDay and not offer then return end
	if _G.QuestCatalog and Radio.held(day, _G.QuestCatalog.plan[day]) then return end
	local data = Radio.forDay(day, s.radioReply, workspace:GetAttribute("PlanPlantationDone"))
	if data and _G.StartCustomDialogue(player, data) then
		s.radioDay = day
		if offer then session.offered = true end
		markDirty(player)
	end
end

function fireSnapshot(player)
	if not player.Parent or leaving[player] then return end
	if not initialized[player] then return end
	local state = states[player]
	if pendingFisher[player] and state and state.active.story_assign_fisher then
		pendingFisher[player] = nil
		state.unlocked.story_assign_fisher = true
		creditPlayer(player, "assigned:Fisher", 1, true)
	end
	playRadio(player, state)
	local snapshot = buildSnapshot(player)
	local s = states[player]
	-- Includes pending rewards from older saves and completion during chain catch-up.
	for _ = 1, 32 do
		local ids = {}
		for id in pairs(s and s.pendingRewards or {}) do table.insert(ids, id) end
		table.sort(ids)
		local granted = false
		for _, id in ipairs(ids) do
			if grantPendingReward(player, id) then granted = true end
		end
		if not granted then break end
		if not player.Parent or states[player] ~= s then return end
		snapshot = buildSnapshot(player)
	end
	if player.Parent and snapshot then event:FireClient(player, "state", snapshot) end
end

-- Helper used by track / untrack / startChallenge / claimReward.
-- ⚠️ ТРЕКЕР МОЖНО СТАВИТЬ И С СЕРВЕРА.
-- Действие "track" приходит от клиента, и серверным системам (например,
-- DiverQuestWatcher, который сам решает, когда выдать квест про водолаза)
-- пользоваться им было нечем: послать клиенту его же запрос — значит ничего не
-- сделать. Ручка делает ровно то же, что обработчик события.
-- ⚠️ ВЗЯТЬ НА ТРЕКЕР = ОТКРЫТЬ.
-- Оба триггера (мысль про кровать, наблюдатель за водолазом) именно этим и
-- сообщают «пора». Отдельного «unlock» заводить незачем: квест, который начали
-- отслеживать, по определению уже показан игроку.
_G.TrackQuest = function(player, questId)
	local s = states[player]
	if not s or typeof(questId) ~= "string" then return false end
	local def = _G.QuestCatalog and _G.QuestCatalog.get(questId)
	if not def or s.permanentlyCompleted[questId] then return false end
	if def.planDay then
		syncPlan(player, s, _G.QuestCatalog)
		if not s.unlocked[questId] or s.permanentlyCompleted[questId] then return false end
	end
	s.unlocked[questId] = true
	local entry = s.active[questId]
	if not entry then
		-- записи прогресса нет (квест добавлен в каталог позже, чем игрок зашёл, или
		-- её не создали на входе) — заводим, иначе квест молча не появлялся на трекере
		entry = { progress = freshProgress(player, def), startedAt = nil, tracked = false }
		s.active[questId] = entry
	end
	autoTrack(s, questId)
	markDirty(player)
	fireSnapshot(player)
	return true
end

local function getActiveEntry(player, questId)
	local s = states[player]
	if not s then return nil, nil end
	local entry = s.active[questId]
	local def   = _G.QuestCatalog and _G.QuestCatalog.get(questId)
	return entry, def, s
end

-- Квесты, которые КЛИЕНТ вправе открыть сам (его триггер — мысль персонажа):
-- BedThought.client → onboarding_bed, ThirstThought.client → onboarding_purifier.
-- Новый клиентский триггер — сюда же, иначе его "track" сервер отклонит.
local CLIENT_UNLOCKABLE = {
	onboarding_bed      = true,
	onboarding_purifier = true,
}

event.OnServerEvent:Connect(function(player, action, ...)
	if typeof(action) ~= "string" then return end

	if action == "radioReady" then
		if radioReady[player] then return end
		radioReady[player] = {}
		schedulePush(player)
	elseif action == "radioReply" then
		-- Ответ меняет только две реплики финала. Ни цели, ни награды
		-- клиент этим сообщением подтвердить не может.
		local s, session, reply = states[player], radioReady[player], ...
		if s and session and session.offered and not s.radioReply and (reply == "yes" or reply == "no") then
			s.radioReply = reply
			markDirty(player)
		end
	elseif action == "getState" then
		-- Self-heal: if the player's state never recorded a successful
		-- roll for today (lastDailyDate stuck on a previous day, or 0
		-- because the catalog-load race meant the first PlayerAdded
		-- roll silently dropped), retry now. We DON'T re-roll just
		-- because dailySelection is empty same-day — that's the legit
		-- "claimed all 4 dailies, wait for tomorrow" state and we
		-- don't want infinite quest farming.
		local s = states[player]
		if s and s.lastDailyDate ~= os.date("*t").yday
			and #s.dailySelection == 0
		then
			rollDailiesIfNeeded(player)
		end
		-- Same self-heal for story quests: if the catalog-load race
		-- meant the first ensureStoryActiveEntries silently skipped,
		-- the story entries never got seeded, and gameplay hooks
		-- like crafted:WorkBench / crafted:WallPanel had nothing to
		-- credit progress against. Calling it again here is a no-op
		-- once the entries already exist (T11).
		ensureStoryActiveEntries(player)
		if _G.QuestCatalog then event:FireClient(player, "book", graphBook(_G.QuestCatalog)) end
		fireSnapshot(player)

	elseif action == "suggest" then
		local id = select(1, ...)
		if CLIENT_UNLOCKABLE[id] then _G.TrackQuest(player, id) end
	elseif action == "track" then
		-- One quest tracked at a time — clear any previous tracked
		-- flag, then flip the new one. Phase H's tracker card subscribes
		-- to the snapshot to know which quest to display.
		local questId = (select(1, ...))
		if typeof(questId) ~= "string" then return end
		local entry, def, s = getActiveEntry(player, questId)
		if not entry or not def or s.permanentlyCompleted[questId] or s.pendingRewards[questId] then return end
		-- Ручной выбор из меню не открывает закрытые задания.
		if not isIssued(s, questId, def) then
			warn(("[QuestState] %s: track закрытого квеста %s — отказ"):format(player.Name, questId))
			return
		end
		s.untrackedByUser = nil
		s.chosenQuest = questId
		for _, other in pairs(s.active) do other.tracked = false end
		entry.tracked = true
		markDirty(player)
		fireSnapshot(player)

	elseif action == "untrack" then
		local s = states[player]
		if not s then return end
		s.chosenQuest = nil
		s.untrackedByUser = true   -- см. снапшот: принудительный трекинг онбординга выключен
		for _, other in pairs(s.active) do other.tracked = false end
		markDirty(player)
		fireSnapshot(player)

	elseif action == "startChallenge" then
		local questId = (select(1, ...))
		if typeof(questId) ~= "string" then return end
		local s = states[player]
		if not s then return end
		local def = _G.QuestCatalog and _G.QuestCatalog.get(questId)
		if not def or def.kind ~= "challenge" then return end

		-- Challenges aren't seeded at init time the way story / dailies
		-- are — the player picks which one to engage with by clicking
		-- Start. If there's no active entry yet, create one here so
		-- the rest of the handler has somewhere to write progress.
		local entry = s.active[questId]
		if not entry then
			local progress = {}
			for i = 1, #def.objectives do progress[i] = 0 end
			entry = { progress = progress, startedAt = nil, tracked = false }
			s.active[questId] = entry
		end

		if entry.startedAt then return end -- already running

		entry.startedAt = os.time()
		s.chosenQuest, s.untrackedByUser = questId, nil
		-- Reset progress so a relogged challenge starts clean.
		for i = 1, #def.objectives do
			entry.progress[i] = 0
		end
		-- Auto-track started challenges so the corner card shows up
		-- immediately (per the spec: timed quests jump to tracking).
		for _, other in pairs(s.active) do other.tracked = false end
		entry.tracked = true
		markDirty(player)
		fireSnapshot(player)

	elseif action == "claimReward" then
		local questId = (select(1, ...))
		if typeof(questId) ~= "string" then return end
		grantPendingReward(player, questId)
		fireSnapshot(player)
	end
end)

-- ─── Read-only globals ───────────────────────────────────────────────
-- Other server scripts can read state via these accessors. Mutations
-- always go through helpers (added in C7-C9) so the dirty flag stays
-- accurate.
_G.GetQuestState     = function(player) return states[player] end
_G.ExportRunQuests   = exportRunQuests
_G.RestoreRunQuests  = initPlayerQuestState
_G.MarkQuestDirty    = markDirty
_G.SaveQuestState    = saveState
_G.QuestStateEvent   = event
_G.SnapshotQuestState = buildSnapshot

-- Спавнеры дают повторную встречу, пока хотя бы один игрок ждёт цель.
_G.IsPlanQuestOpen = function(id)
	for player in pairs(initialized) do
		local s = states[player]
		if s and s.unlocked[id] and not s.permanentlyCompleted[id] then return true end
	end
	return false
end

-- Часы и сцены могут восстановиться из сейва позже игрока.
function refreshPlan()
	for player in pairs(initialized) do schedulePush(player) end
end
for _, attr in ipairs({
	"PlanStationReady", "PlanStationDone", "PlanOutpostReady", "PlanOutpostCleared", "PlanOutpostMissing",
	"PlanConvoyDone", "PlanConvoyMissing", "PlanIronTiles", "PlanPlantationDone", "PlanPlantationMissing",
	"PoisonCoveScene", "CovePirateDead", "CoveCaptiveFreed",
}) do
	workspace:GetAttributeChangedSignal(attr):Connect(refreshPlan)
end
task.spawn(function()
	local day = ReplicatedStorage:WaitForChild("DayCount")
	day.Changed:Connect(refreshPlan)
	refreshPlan()
end)
