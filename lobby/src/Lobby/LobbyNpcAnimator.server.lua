--------------------------------------------------------------------
-- LobbyNpcAnimator.server.lua (лобби)
-- Оживляет декоративных NPC на острове лобби: у каждого внутри модели
-- лежит свой объект Animation (survivor_NPC и такие же соседи), и всё,
-- чего им не хватало, — чтобы её кто-то включил.
--
-- Работает по признаку, а не по списку имён: модель с Humanoid, внутри
-- которой есть Animation с непустым id. Поставишь в лобби ещё одного —
-- он заиграет сам, без правки этого файла.
--------------------------------------------------------------------

local Players   = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LOG = "[ЛоббиNPC]"

local FADE  = 0.2    -- плавность включения клипа
local PAUSE = 0.35   -- пауза между клипами, когда их несколько
local RESCAN = 10    -- как часто искать новых NPC (их ставят руками в Studio)

-- ⚠️ ПРИОРИТЕТ ВЫШЕ IDLE, И ЭТО НЕ ПРИДИРКА.
-- У части моделей внутри лежит штатный скрипт Animate, и он крутит СВОЙ простой
-- с приоритетом Idle. При равных приоритетах побеждает тот, кто включился
-- последним, — то есть результат зависел бы от порядка загрузки: один и тот же
-- NPC то шевелится, то стоит столбом. Action снимает этот вопрос, а стоячему
-- NPC перебивать всё равно нечего: ходить он никуда не собирается.
local PRIORITY = Enum.AnimationPriority.Action

local driven = {}   -- [model] = true, чтобы не завести второй проигрыватель

--[[ ⚠️ БЕРЁМ ТОЛЬКО «СВОИ» АНИМАЦИИ, А НЕ ВСЁ, ЧТО НАЙДЁТСЯ ВНУТРИ.
     В штатном скрипте Animate лежат Animation ходьбы, бега и прыжка. Схвати мы
     их заодно — стоящий на песке человек побежал бы на месте. Признак простой:
     нужная анимация лежит в САМОЙ модели, а не внутри скрипта. ]]
local function ownAnimations(model)
	local found = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Animation") and d.AnimationId ~= "" then
			local inScript = false
			local p = d.Parent
			while p and p ~= model do
				if p:IsA("BaseScript") then inScript = true break end
				p = p.Parent
			end
			if not inScript then table.insert(found, d) end
		end
	end
	return found
end

local function ensureAnimator(hum)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	return animator
end

local function drive(model, hum, anims)
	local animator = ensureAnimator(hum)

	local tracks = {}
	for _, anim in ipairs(anims) do
		local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
		if ok and track then
			track.Priority = PRIORITY
			table.insert(tracks, track)
		else
			warn(("%s %s: не загрузилась анимация %s — %s")
				:format(LOG, model.Name, anim.AnimationId, tostring(track)))
		end
	end
	if #tracks == 0 then return false end

	if #tracks == 1 then
		tracks[1].Looped = true
		tracks[1]:Play(FADE)
		return true
	end

	--[[ Анимаций несколько — крутим их по очереди, а не включаем разом.
	     Одновременно они смешались бы в одну кашу: движок складывает треки
	     одного приоритета по весу, и вместо двух поз получилась бы средняя. ]]
	task.spawn(function()
		local i = 0
		while model.Parent and hum.Health > 0 do
			i = i % #tracks + 1
			local track = tracks[i]
			track.Looped = false
			track:Play(FADE)

			-- ждём конца по событию, а не по track.Length: длина у только что
			-- загруженного трека какое-то время равна нулю, и цикл на ней
			-- крутился бы вхолостую. Верхняя отсечка — на случай, если клип
			-- не отдаст Stopped вовсе.
			local done = false
			track.Stopped:Once(function() done = true end)
			local waited = 0
			while not done and waited < 30 and model.Parent do
				task.wait(0.2)
				waited += 0.2
			end
			task.wait(PAUSE)
		end
	end)
	return true
end

local function tryNpc(model)
	if driven[model] then return end
	if not model:IsA("Model") then return end
	-- игрок — не декорация: у его персонажа тоже Humanoid и свои анимации
	if Players:GetPlayerFromCharacter(model) then return end

	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	local anims = ownAnimations(model)
	if #anims == 0 then return end

	driven[model] = true
	if drive(model, hum, anims) then
		print(("%s %s: играет анимаций — %d"):format(LOG, model.Name, #anims))
	else
		driven[model] = nil   -- не вышло: пусть следующий проход попробует снова
	end
end

local function scan()
	for _, inst in ipairs(Workspace:GetChildren()) do
		if inst:IsA("Model") then
			tryNpc(inst)
			-- NPC могут лежать и в папке-группе (например, «Жители»): смотрим на
			-- уровень глубже, целиком дерево обходить незачем
			for _, child in ipairs(inst:GetChildren()) do
				if child:IsA("Model") then tryNpc(child) end
			end
		elseif inst:IsA("Folder") then
			for _, child in ipairs(inst:GetChildren()) do
				if child:IsA("Model") then tryNpc(child) end
			end
		end
	end
end

Workspace.ChildAdded:Connect(function(inst)
	if inst:IsA("Model") then
		task.wait(0.3)   -- Humanoid и Animation попадают в модель не первым кадром
		tryNpc(inst)
	end
end)

-- ⚠️ ПОВТОРНЫЙ ОБХОД НУЖЕН, И ДЕЛО НЕ В ЛЕНИ.
-- Часть моделей лобби собрана вручную и приходит в мир не одним куском:
-- Humanoid или Animation могут появиться позже самой модели. Одного прохода на
-- старте хватило бы не всем, а уже заведённых мы пропускаем по driven — обход
-- дешёвый и ничего не переигрывает.
task.spawn(function()
	while true do
		scan()
		task.wait(RESCAN)
	end
end)

-- убираем из памяти тех, кого больше нет в мире
task.spawn(function()
	while true do
		task.wait(30)
		for model in pairs(driven) do
			if not model.Parent then driven[model] = nil end
		end
	end
end)

print(LOG .. " готов: ищет модели с Humanoid и собственной Animation внутри")
