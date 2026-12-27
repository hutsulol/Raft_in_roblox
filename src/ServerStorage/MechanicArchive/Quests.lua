local archived = {}
local function addQuest(def)
	archived[def.id] = def
end

-- ─── ОНБОРДИНГ-квест #3 — Водолаз ───────────────────────────────────
-- Появляется через два дня после того, как игрок растолкал механика, и только
-- если монолит ещё не починен: DiverQuestWatcher.server следит за обоими
-- условиями и сам ставит квест на трекер.
--
-- ⚠️ ЦЕЛЬ ОДНА, И ОНА НЕ «ПОДОЙДИ», А «ПОЧИНИ».
-- Разбудить водолаза можно ровно одним способом — восстановить его монолит
-- (MonolithRepair). Событие monolith:repaired шлётся оттуда же, где списываются
-- брёвна с листьями, чтобы засчитывалось именно завершение, а не подход к окну.
-- Кнопка «?» на трекере подсвечивает сам монолит (DiverQuestHint.client).
addQuest({
	id    = "onboarding_diver",
	kind  = "story",
	title = "Водолаз",
	body  = "Он лежит у монолита и не встаёт. Почини монолит — и водолаз придёт в себя.",
	icon  = "rbxassetid://90221080738714",
	objectives = {
		{ eventType = "monolith:repaired", goal = 1, label = "Почини монолит водолаза", shared = true },
	},
	reward = { kind = "resource", name = "Plastic", count = 8, icon = "rbxassetid://132919988751848" },
	permanent = true,
	-- открывает DiverQuestWatcher: два дня после механика и монолит ещё цел
	gated = true,
})

addQuest({
	id    = "outpost_flamer",
	kind  = "story",
	title = "Огнемёт",
	body  = "Красная трава за частоколом — это зараза, и рубить её бесполезно. Собери огнемёт: 2 бревна, 3 мусора и пластиковая канистра.",
	icon  = "rbxassetid://115269318677272",   -- иконка огнемёта из крафта
	objectives = {
		-- общий хук крафта: crafted:<имя рецепта> шлёт InventoryCrafting
		{ eventType = "crafted:Flamethrower", goal = 1, label = "Скрафти огнемёт" },
	},
	reward = { kind = "resource", name = "Stone", count = 8, icon = "rbxassetid://96450657403376" },
	permanent = true,
	gated = true,
})

return archived
