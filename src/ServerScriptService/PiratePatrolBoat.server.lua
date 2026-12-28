-- PiratePatrolBoat.server.lua
-- ПИРАТСКИЕ КАТЕРА: патрульный (угроза) и грузовой (награда).
--
-- Машинерия у обоих одна — риг, слежка, автомат состояний, ход; различаются только
-- спецификации в TYPES: шаблоны, геометрия корпуса, посты, оружие и повадки.
--   Patrol  три пирата с автоматами, цепляется за плот и курсирует вокруг него.
--   Cargo   один охранник с пистолетом, полная палуба груза. НЕ гоняется: подходит,
--           глушит мотор и стоит под обыск — по движущейся заякоренной палубе игрок
--           ходить не может, его стряхнёт за борт. Каждый груз обыскивается своим
--           ProximityPrompt и исчезает.
--
-- Расписание: раз в двое суток, в 40% дня (до грозового тумана волны, он встаёт на
-- 0.6 дня). Первые пять дней приходят только одиночки — грузовой; патрульный с тремя
-- пиратами добавляется в ротацию с шестого дня.
--
-- Катер появляется В СЕКТОРЕ ПЕРЕД ПЛОТОМ (как острова в WorldEventSpawner). Дальше
-- фазы хода:
--   APPROACH  единственная цель — дойти до плота. Курс пересчитывается каждый кадр,
--             так что уплывающий плот катер ведёт на упреждение и не теряет.
--   ESCORT    экипаж кого-то заметил или по нему открыли огонь → катер цепляется:
--             курсирует ВОКРУГ плота по кругу радиуса passOffset, который едет
--             вместе с плотом. Плот всё время на траверзе, то есть под секторами
--             экипажа. Далеко отойти он уже не может.
--   LEAVE     прошёл мимо незамеченным / потерял цель на AGGRO_FORGET / выбит
--             экипаж / вышло ESCORT_MAX → уходит за горизонт и удаляется.
-- На катере ТРИ пирата на своих постах, у каждого свой сектор наблюдения, своя
-- задержка реакции и своя цепочка анимаций:
--
--   Bow      бак, левый борт    105° вперёд,     120 м  IdleLook → Suspicious → Spotted1 → Shoot1 стоя
--   Cockpit  сидит на ящике      95° левая раков., 90 м  IdleSit → StandUp → Suspicious → Spotted3 → Shoot2 с колена
--   Roof     крыша у прожектора 100° правый борт, 130 м  IdleLook → Suspicious → Spotted2 → Shoot1 стоя
--
-- Состояния: WATCH → SUSPECT → REACT → MOVE → FIRE → RETURN → WATCH.
-- Кто первым увидел — поднимает остальных, но каждый отрабатывает СВОЮ задержку
-- (крыша 0с, бак 0.55с, кокпит 1.35с), поэтому вскидываются они вразнобой.
--
-- ── ТРИГГЕРНЫЕ ТОЧКИ ──
-- Берутся ИЗ САМОЙ МОДЕЛИ катера — меши-маркеры Pt_* из PirateBoat_SCENE:
--   Pt_Spawn_Bow / Pt_Spawn_Roof      где стоят наблюдатели (пивот = место ног)
--   Pt_Spawn_Cockpit                  где сидит подвахтенный
--   Pt_Stand_Cockpit                  куда он встаёт с ящика
--   Pt_Fire_<пост>_Port / _Stbd       огневые точки на левый и правый борт
--   Pt_Fire_Roof                      крыша стреляет с места
-- Маркеры читаются один раз при спавне и удаляются с копии (в мире они не нужны).
-- Направления взгляда и секторы берутся из crew.json — числа ниже в POSTS.
-- Если какого-то маркера нет, пост встаёт по координатам из crew.json, так что
-- катер без точек тоже работает.
--
-- ── АНИМАЦИЯ ──
-- Клипы НЕ грузятся ассетами: Roblox не импортирует R6-анимацию из FBX, а публиковать
-- 14 KeyframeSequence руками ради трёх NPC — лишний шаг. Поза берётся прямо из
-- ServerStorage.PirateCrewClips (те же Motor6D-трансформы, из которых BuildAnimations
-- собирает KeyframeSequence) и раскладывается по костям вручную:
--   Torso = HRP * C0 * поза * C1⁻¹,  конечность = Torso * C0 * поза * C1⁻¹
-- Это ровно то, что делает аниматор Roblox, но без ассетов и без Humanoid.Animate.
-- Поэтому весь риг ЗАЯКОРЕН: CFrame каждой части мы ставим сами.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage     = game:GetService("ServerStorage")
local RunService        = game:GetService("RunService")
local Debris            = game:GetService("Debris")
local Lighting          = game:GetService("Lighting")
local Workspace         = game:GetService("Workspace")

-- ═══════════════════════ конфиг ═══════════════════════
local Logic = require(script.Parent:WaitForChild("PatrolLogic"))
local RaidRules = require(script.Parent:WaitForChild("RaidRules"))
local Combat = require(script.Parent:WaitForChild("CombatBoat"))
local Civilian = require(script.Parent:WaitForChild("BoatCivilian"))
local Fire = require(script.Parent:WaitForChild("MarineFire"))
local damageWithSource = require(script.Parent:WaitForChild("DamageWithSource"))
local RaiderCombat = require(game.ReplicatedStorage:WaitForChild("RaiderCombat"))
_G.BoatHarpoonPass = RaiderCombat.flyBy
local BoatWreck    = require(script.Parent:WaitForChild("BoatWreck"))
local DEBUG       = true    -- печатать, что нашлось и куда встал катер
local DEBUG_ZONES = false   -- true → видимые маркеры постов/секторов/огневых точек

-- Имена шаблонов. Пусто = автопоиск по списку кандидатов ниже.
local PIRATE_TEMPLATE = ""  -- напр. "Pirate" — если автопоиск возьмёт не ту модель
local BOAT_TEMPLATE   = ""

local FRONT_MARKER = "Front" -- деталь-указатель носа внутри модели катера
local LIGHT_NAMES  = { "Searchlight", "Boat_searchlight" }

-- спавн
local MAX_ACTIVE   = 1      -- на каждый ТИП катера
local SPAWN_DIST   = 300    -- студов от плота: уже виден, но ещё не вплотную
local TEST_SPAWN_DIST = 150 -- кнопка в настройках: сразу в зоне наблюдения экипажа

-- ── расписание появления ──
-- Катер приходит РАЗ В ДВОЕ СУТОК и всегда в 40% дня: светло, и грозовой туман
-- волны встаёт только на 0.6 дня (FOG_AT в WaveDirector) — то есть встреча целиком
-- укладывается в светлое время, до тумана.
-- До шестого дня выходят только ОДИНОЧНЫЕ катера (грузовой с одним охранником);
-- с шестого в ротацию добавляется патрульный с тремя пиратами.
-- ⚠️ ПЕРВЫЙ КАТЕР — НА ВТОРОЙ ДЕНЬ.
-- Раньше отсчёт шёл от первого ((day-1) % 2), и катер приходил в самый первый
-- день, когда у игрока нет ещё ни оружия, ни понимания, что происходит. Со
-- второго: день на обжиться, потом первая встреча — и с неё же первый ящик с
-- пушками, потому что ночные волны до пятого дня выключены.
local SPAWN_FIRST_DAY       = 2
local SPAWN_EVERY_DAYS      = 2
local SPAWN_AT_DAY_FRACTION = 0.40
local PATROL_FROM_DAY       = 6
local PATROL_CHANCE         = 0.5   -- доля выходов патрульного, начиная с этого дня
local FRONT_ARC    = math.rad(75)  -- ± от носа плота → появляется впереди
local HULL_HALF = 14
local DESPAWN_DIST = 520

-- ── НОЧНОЙ НАЛЁТ (волны WaveDirector) ──
-- Катер налёта сразу идёт к плоту, не теряет его до рассвета и бьёт по самому
-- плоту: каждый живой стрелок раз в RAID_SHOT_EVERY снимает RAID_SHOT_DAMAGE.
local RAID_SHOT_EVERY  = 3.5
local RAID_SHOT_DAMAGE = 1
local RAID_FIRE_GAP    = 60   -- дальше этого от своей орбиты по плоту ещё не стреляют
local RUN_TIMEOUT  = 600    -- страховка: катер живёт не дольше этого

-- преследование
local AGGRO_SHOT_RANGE = 300 -- на кого вскидываются, когда по экипажу попали (было 600: стреляли с горизонта)
local LIGHT_RPS  = 0.18     -- оборотов прожектора в секунду

-- экипаж (HP и дроп — у каждого типа свои, см. TYPES)
local BLEND          = 0.18 -- секунд на переход между клипами
local SHOT_DAMAGE = Logic.damage
local SPREAD_BASE    = math.rad(1.4)   -- разброс у ствола (визуальный, для трассы)
local SPREAD_PER_100 = math.rad(0.9)   -- + на каждые 100 студов дистанции
local GIB_SPEED      = 30   -- с какой силой труп отбрасывает пулей
local GIB_UP         = 12

-- брошенный катер: экипаж выбит → встал и через это время тонет
local DERELICT_SINK = 80
local SINK_TIME     = 9     -- секунд на само погружение
local SINK_DEPTH    = 45    -- на сколько студов уходит под воду перед удалением

-- ПОДБИТЫЙ КАТЕР (патрульный / грузовой). Прочность корпуса снимают снаряды
-- Bullet_Cannon (их ловит RaiderCombat): ядро — HULL_CANNON_DMG × DmgMult,
-- пуля (NoExplode, револьвер) — HULL_BULLET_DMG × DmgMult. DmgMult оружия:
-- пушка на плоту 1, большая магма-пушка 2, ручная пушка 1/3, револьвер 1/5.
-- Итого грузовой (200): пушка 2 выстрела, ручная пушка 6, револьвер 20;
--       патрульный (260): пушка 3, ручная пушка 8, револьвер 26.
-- Корпус пробит → взрыв в ближайшем узле (топливо/бочки/мотор, см. BoatWreck),
-- экипаж гибнет, катер горит WRECK_SINK_DELAY на плаву и за WRECK_SINK_TIME
-- с креном уходит под воду. Огонь/дым/обломки/звуки рисуют клиенты.
local HULL_HP          = { Patrol = 260, Cargo = 200 }
local HULL_CANNON_DMG  = 100
local HULL_BULLET_DMG  = 50
local WRECK_SINK_DELAY = 1.2
local WRECK_SINK_TIME  = 7

-- геометрия импорта (boat.json). Смещение от пивота корпуса до «настоящего» начала
-- координат катера: ватерлиния, диаметральная плоскость, миделевое сечение.
local DEFAULT_SCALE  = 3    -- 1 м = 3 студа (импорт World Scale ×3)

-- ═══════════════════════ добыча с грузового ═══════════════════════
-- Ключи — реальные ресурсы инвентаря (RESOURCE_NAMES в InventoryManager);
-- "Ammo" и "Pirate" идут своими путями, как в BarrelSystem.
local CARGO_LOOT = {
	Cargo_Crate_A  = { { "Log", 6, 10 }, { "Plank", 2, 4 } },
	Cargo_Crate_B  = { { "Plank", 3, 6 }, { "Iron_Ore", 2, 4 } },
	Cargo_Crate_C  = { { "Stone", 5, 9 }, { "Iron_Ingot", 1, 2 } },
	Cargo_Barrel_A = { { "Plastic", 4, 8 }, { "Iron_Ore", 2, 4 } },
	Cargo_Barrel_B = { { "Ammo", 1, 1 }, { "Iron_Ingot", 1, 2 } },   -- «порох» = патроны
	Cargo_Sacks    = { { "Meat", 1, 3 }, { "Potato", 2, 4 } },
	-- Cargo_Fuel из добычи УБРАН: теперь это канистра с топливом, из которой
	-- наливают свою (OilCanisterSystem). Обыск уничтожал деталь, а она должна
	-- стоять, пока топливо в ней не кончится.
	Cargo_Rope     = { { "Rope", 3, 7 }, { "Pirate", 1, 3 } },
}
local SEAT_DROP_M = Logic.seatDrop

-- Грузовой: ОДИН охранник (cargo.json). Сектор шире, чем у любого поста
-- патрульного, потому что он один, — но это НЕ круг: к одинокому охраннику можно
-- подойти сзади, и в этом смысл грузового как более лёгкой цели.
local CARGO_POSTS = {
	{
		name = "Guard", ru = "охранник",
		stand = { -0.02, -1.05, 0.647 }, face = { 0, 1 },
		fire = { { -0.62, -1.15, 0.644 }, { 0.66, -1.15, 0.644 } },
		fireFace = { { -0.96, 0.28 }, { 0.96, 0.28 } },
		halfAngle = 150, range = 85, react = 0.0, suspect = 1.4,
		idle = "PistolIdle", spotted = "PistolSpotted", shoot = "PistolShoot", hold = "PistolAim",
		-- у пистолетного набора свои имена общих клипов
		clips = { Walk = "PistolWalk", Run = "PistolWalk", Suspicious = "PistolSuspicious" },
		mSpawn = "Pt_Spawn_Guard", mPort = "Pt_Fire_Port", mStbd = "Pt_Fire_Stbd",
	},
}

-- ═══════════════════════ типы катеров ═══════════════════════
-- Машинерия (риг, слежка, автомат состояний, ход) у обоих одна; различаются
-- шаблоны, геометрия корпуса, посты, оружие и повадки.
local TYPES = {
 RaiderL0 = {
  id="RaiderL0",ru="пиратский L0",boatNames={"PirateRaiderL0"},
  crewNames={"Marine_Riffleman","Marine_Sergant","RaiderMarineR6"},
  weaponNames={"Riffle_Hero","Rifle_pcash","RaiderRifle"},posts=Logic.posts.RaiderL0,
  lenM=10,hullToOrigin=Vector3.zero,gripPitch=-78,fidelity=Enum.CollisionFidelity.Hull,
  speed=14,chase=21,orbit=11,hp=120,drop=2,hunts=true,ownHullBlocks=true,
  civilian = { model = "Crew_mechanic", anchor = "Stern", offsetM = Vector3.new(.15, -.465, 2) },
 },
	Patrol = {
		id = "Patrol", ru = "патрульный",
		boatNames = { "PirateBoat_SCENE", "Pirate_boat", "PiratePatrolBoat", "Patrol_boat" },
		crewNames = { "PirateR6", "Pirate_crew", "Pirate_patrol", "Pirate", "Pirate lvl1", "Pirate_2", "Corsair" },
		weaponNames = { "Rifle_pcash", "PirateRifle" },
		posts = Logic.posts.Patrol,
		civilian = { model = "Crew_mechanic", anchor = "Cockpit", offsetM = Vector3.new(.8, 0, 1.35) },
		lenM = 10.151,                                  -- габарит корпуса по длине
		hullToOrigin = Vector3.new(0, -1.476, -0.345),  -- метры, оси Roblox
		gripPitch = -78,
		fidelity = Enum.CollisionFidelity.Hull,
		speed = 12, chase = 20, orbit = 9,
		hp = 120, drop = 2,
		hunts = true,                                   -- цепляется за плот и висит у борта
	},
	Cargo = {
		id = "Cargo", ru = "грузовой",
		boatNames = { "CargoBoat_SCENE", "CargoBoat", "Cargo_boat", "CargoBoat_scene" },
		crewNames = { "Security Guard", "Security_Guard", "SecurityGuard", "Guard" },
		weaponNames = { "Pistol_pcash", "Pistol" },
		posts = CARGO_POSTS,
		civilian = { model = "Crew_loader", anchor = "Guard", offsetM = Vector3.new(0, 0, -1.65) },
		lenM = 6.4,
		hullToOrigin = Vector3.new(0, -1.197, -0.300),
		gripPitch = -70,
		-- по грузовому ХОДЯТ (обыскивают груз), поэтому корпусу нужна честная
		-- коллизия, а не выпуклая оболочка: с Hull палуба проваливается
		fidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
		speed = 9, chase = 14, orbit = 7,
		hp = 100, drop = 3,
		hunts = false,      -- не гоняется: подходит, глушит мотор и стоит под обыск
		linger = 240,       -- сколько стоит рядом с плотом, прежде чем уйти
		loot = CARGO_LOOT,
	},
}

-- ═══════════════════════ ЭКИПАЖ: КТО НА КАКОМ ПОСТУ ═══════════════════════
-- Имена — модели в ReplicatedStorage. Ключ — имя поста (см. PATROL_POSTS/CARGO_POSTS).
-- Список вместо строки = выбор случайного при спавне.
local MARINES = {
 RaiderL0 = {Bow="Marine_Sergant",Stern="Marine_Riffleman"},
	Patrol = {
		Bow     = "Marine_Sergant",     -- старший, впереди на баке
		Cockpit = "Marine_Private",
		Roof    = "Marine_Riffleman",
	},
	Cargo = {
		Guard = { "Marine_Private", "Marine_Corporal" },   -- один из двух
	},
}

-- Чем вооружён каждый. Оружие обычно уже лежит Tool'ом внутри самой модели (его
-- забирает Pirate.new вместе с авторским хватом); эта таблица — на случай, если
-- Tool'а в модели нет, и заодно из неё берётся звук выстрела.
local MARINE_WEAPON = {
	Marine_Corporal  = "Hero_Revolver",
	Marine_Private   = "Hero_Revolver",
	Marine_Riffleman = "Riffle_Hero",
	Marine_Sergant   = "Riffle_Hero",
	Marine_Officer   = "Riffle_Hero",
}

-- Револьвер звучит не как винтовка: одиночный тяжёлый хлопок против сухого треска.
local WEAPON_SOUND = {
	Hero_Revolver = "pistolShot",
	Riffle_Hero   = "mgShot",
}
local DEFAULT_SHOT_SOUND = "mgShot"

-- Новые морпехи (MarineModels): звание по посту. Охранник грузового остаётся
-- прежним: у него пистолетные позы, автомат в них лежит неправильно.
local MarineCrew = require(ReplicatedStorage:WaitForChild("MarineCrew"))
local RANKS = {
	RaiderL0 = { Bow = { "Sergeant", "Officer" }, Stern = { "Rifleman", "Corporal" } },
	Patrol = { Bow = { "Sergeant", "Officer" }, Cockpit = { "Private", "Corporal" }, Roof = "Rifleman" },
}

for level = 1, 3 do
	local spec = Combat.spec(level, TYPES.Patrol)
	TYPES[spec.id] = spec
	MARINES[spec.id], RANKS[spec.id] = MARINES.Patrol, RANKS.Patrol
	HULL_HP[spec.id] = spec.hull
end

local function marineFor(specId, postName)
	local roster = MARINES[specId]
	local entry = roster and roster[postName]
	if type(entry) == "table" then return entry[math.random(#entry)] end
	return entry
end

local BODY = { "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local IS_BODY = { Torso = true, Head = true, ["Left Arm"] = true, ["Right Arm"] = true,
	["Left Leg"] = true, ["Right Leg"] = true }

-- ═══════════════════════ общее ═══════════════════════
local warned = {}
local function warnOnce(key, msg)
	if warned[key] then return end
	warned[key] = true
	warn("[Патруль] " .. msg)
end

local function dbg(...)
	if DEBUG then print("[Патруль]", ...) end
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function rotateY(dir, angle)
	local c, s = math.cos(angle), math.sin(angle)
	return Vector3.new(dir.X * c + dir.Z * s, 0, -dir.X * s + dir.Z * c)
end

-- рекурсивный поиск по точному имени (регистр не важен)
local function findByName(root, name)
	local want = name:lower()
	for _, d in ipairs(root:GetDescendants()) do
		if d.Name:lower() == want and (d:IsA("Model") or d:IsA("BasePart")) then
			return d
		end
	end
	return nil
end

-- Найденное кешируем: ReplicatedStorage в этом проекте большой, а перебирать его
-- заново на каждый спавн незачем. Промахи НЕ кешируем — модель могут доложить позже.
local templateCache = {}
local function findTemplate(forced, names, what, roots)
	local cached = templateCache[what]
	if cached and cached.Parent then return cached end
	roots = roots or { ReplicatedStorage, ServerStorage }
	local function take(inst)
		templateCache[what] = inst
		return inst
	end
	if forced and forced ~= "" then
		for _, r in ipairs(roots) do
			local f = findByName(r, forced)
			if f then return take(f) end
		end
		warnOnce("forced_" .. what, ("шаблон «%s» (%s) не найден — пробую автопоиск"):format(forced, what))
	end
	for _, n in ipairs(names) do
		for _, r in ipairs(roots) do
			local f = findByName(r, n)
			if f then return take(f) end
		end
	end
	return nil
end

-- Катер ищем ещё и в Workspace: 3D Importer кладёт модель именно туда. Найденный в
-- мире шаблон переносим в ReplicatedStorage — иначе он так и будет стоять на воде.
local function findBoatTemplate(spec)
	if spec.level then return Combat.template(ServerStorage, spec) end
	local key = "катер_" .. spec.id
	local tpl = findTemplate(BOAT_TEMPLATE, spec.boatNames, key)
	if tpl then return tpl end
	tpl = findTemplate(BOAT_TEMPLATE, spec.boatNames, key, { Workspace })
	if tpl then
		tpl.Parent = ReplicatedStorage
		dbg(("шаблон катера «%s» перенесён из Workspace в ReplicatedStorage"):format(tpl.Name))
	end
	return tpl
end

-- Экипаж 3D-импортом тоже часто оказывается в Workspace — забираем оттуда так же.
local function findCrewTemplate(spec)
	local key = "экипаж_" .. spec.id
	local tpl = findTemplate(PIRATE_TEMPLATE, spec.crewNames, key)
	if tpl then return tpl end
	tpl = findTemplate(PIRATE_TEMPLATE, spec.crewNames, key, { Workspace })
	if tpl then
		tpl.Parent = ReplicatedStorage
		dbg(("модель экипажа «%s» перенесена из Workspace в ReplicatedStorage"):format(tpl.Name))
	end
	return tpl
end

-- самая крупная деталь модели
local function biggestPart(inst)
	if inst:IsA("BasePart") then return inst end
	local best, bestV = nil, -1
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > bestV then best, bestV = d, v end
		end
	end
	return best
end

local function raftModel()
	local raft = Workspace:FindFirstChild("Raft")
	return (raft and raft.PrimaryPart) and raft or nil
end

local function raftCenter(raft)
	if _G.GetRaftCenter then
		local c = _G.GetRaftCenter()
		if c then return c end
	end
	return raft.PrimaryPart.Position
end

-- курс плота: BoatMovement пишет RestYaw каждый кадр
local function raftFront(raft)
	local yaw = raft.PrimaryPart:GetAttribute("RestYaw")
	if yaw then return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) end
	local lv = flat(raft.PrimaryPart.CFrame.LookVector)
	return (lv.Magnitude > 0.01) and lv.Unit or Vector3.new(0, 0, -1)
end

local function waterSurfaceAt(x, z, fallbackY, ignore)
	local params = RaycastParams.new()
	params.IgnoreWater = false
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local res = Workspace:Raycast(Vector3.new(x, fallbackY + 120, z), Vector3.new(0, -600, 0), params)
	if res and res.Material == Enum.Material.Water then return res.Position.Y end
	return fallbackY
end

-- ═══════════════════════ клипы ═══════════════════════
-- PirateCrewClips хранит по 12 чисел на сустав: позиция + матрица поворота построчно.
local CLIPS = nil
do
	local mod = ReplicatedStorage:FindFirstChild("PirateCrewClips") or ServerStorage:FindFirstChild("PirateCrewClips")
	if not mod then
		-- ограниченное ожидание: Rojo мог ещё не досинхронить. Вешать весь скрипт на
		-- бесконечный WaitForChild нельзя — он молча не запустится вообще.
		local t0 = os.clock()
		while not mod and os.clock() - t0 < 10 do
			task.wait(0.25)
			mod = ReplicatedStorage:FindFirstChild("PirateCrewClips") or ServerStorage:FindFirstChild("PirateCrewClips")
		end
	end
	if mod and mod:IsA("ModuleScript") then
		local ok, data = pcall(require, mod)
		if ok and type(data) == "table" and type(data.clips) == "table" then
			CLIPS = {}
			local n = 0
			for name, clip in pairs(data.clips) do
				local keys = {}
				for _, k in ipairs(clip.keys) do
					local p = {}
					for joint, v in pairs(k.p) do
						p[joint] = CFrame.new(v[1], v[2], v[3],
							v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12])
					end
					table.insert(keys, { t = k.t, p = p })
				end
				table.sort(keys, function(a, b) return a.t < b.t end)
				CLIPS[name] = { loop = clip.loop, length = clip.length, keys = keys }
				n += 1
			end
			dbg(("клипов загружено: %d"):format(n))
		else
			warnOnce("clips_bad", "ServerStorage.PirateCrewClips не отдал данные — экипаж будет без анимации")
		end
	else
		warnOnce("clips_missing", "ServerStorage.PirateCrewClips не найден — экипаж будет без анимации")
	end
end

local function sampleClip(clip, t)
	local keys = clip.keys
	local last = keys[#keys]
	if clip.loop and clip.length > 0 then
		t = t % clip.length
	elseif t >= last.t then
		return last.p
	elseif t < 0 then
		t = 0
	end
	local a, b = keys[1], last
	for i = 1, #keys - 1 do
		if t >= keys[i].t and t <= keys[i + 1].t then
			a, b = keys[i], keys[i + 1]
			break
		end
	end
	local span = b.t - a.t
	local alpha = (span > 1e-5) and ((t - a.t) / span) or 0
	local out = {}
	for joint, cf in pairs(a.p) do
		out[joint] = cf:Lerp(b.p[joint] or cf, alpha)
	end
	return out
end

-- ═══════════════════════ риг: ручная FK-раскладка R6 ═══════════════════════
local Rig = {}
Rig.__index = Rig

-- Ящик может быть ближе к торсу, чем к руке. Учитываем и цепочки сварок.
local function weldHosts(model)
	local hosts, links = {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("WeldConstraint") or d:IsA("Weld") then
			local a, b = d.Part0, d.Part1
			if a and b then
				links[a] = links[a] or {}
				links[b] = links[b] or {}
				table.insert(links[a], b)
				table.insert(links[b], a)
			end
		end
	end
	local function bind(part, name)
		if hosts[part] then return end
		hosts[part] = name
		for _, other in ipairs(links[part] or {}) do bind(other, name) end
	end
	for name in pairs(IS_BODY) do
		local part = model:FindFirstChild(name)
		if part then bind(part, name) end
	end
	return hosts
end

function Rig.new(model, hosts)
	local hrp = model:FindFirstChild("HumanoidRootPart")
	local torso = model:FindFirstChild("Torso")
	if not hrp or not torso then return nil end

	local self = setmetatable({ model = model, hrp = hrp, torso = torso,
		joints = {}, extras = {} }, Rig)

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 then
			self.joints[d.Part1.Name] = { part = d.Part1, c0 = d.C0, c1i = d.C1:Inverse() }
		end
	end
	if not self.joints["Torso"] then return nil end -- не R6 → раскладывать нечего

	-- всё, что не кость (шляпа, бандана, оружие): запоминаем смещение относительно
	-- БЛИЖАЙШЕЙ кости в исходной позе — дальше едет вместе с ней
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= hrp and not IS_BODY[d.Name] then
			local host = hosts and hosts[d]
			local hostD = host and 0 or math.huge
			for name in pairs(IS_BODY) do
				local part = (name == "Torso") and torso or (self.joints[name] and self.joints[name].part)
				if part then
					local dist = (part.Position - d.Position).Magnitude
					if dist < hostD then host, hostD = name, dist end
				end
			end
			if host then
				local hp = (host == "Torso") and torso or self.joints[host].part
				table.insert(self.extras, { part = d, host = host, offset = hp.CFrame:ToObjectSpace(d.CFrame) })
			end
		end
	end
	return self
end

-- pose: { Torso = CFrame, Head = CFrame, ... } — Motor6D-трансформы из клипа
function Rig:apply(rootCF, pose)
	pose = pose or {}
	local cfs = { HumanoidRootPart = rootCF }
	self.hrp.CFrame = rootCF

	local jt = self.joints["Torso"]
	local torsoCF = rootCF * jt.c0 * (pose["Torso"] or CFrame.identity) * jt.c1i
	self.torso.CFrame = torsoCF
	cfs["Torso"] = torsoCF

	for _, name in ipairs(BODY) do
		local j = self.joints[name]
		if j then
			local cf = torsoCF * j.c0 * (pose[name] or CFrame.identity) * j.c1i
			j.part.CFrame = cf
			cfs[name] = cf
		end
	end

	for _, e in ipairs(self.extras) do
		local base = cfs[e.host]
		if base and e.part.Parent then e.part.CFrame = base * e.offset end
	end
end

function Rig:partCF(name)
	if name == "Torso" then return self.torso.CFrame end
	local j = self.joints[name]
	return j and j.part.CFrame or self.hrp.CFrame
end

-- ═══════════════════════ пират ═══════════════════════
local function clonePerson(template)
	local model = template:Clone()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()  -- родные Animate/Zombie/Combat не должны просыпаться
		end
	end
	return model
end

local function preparePerson(model, hp)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		hum = Instance.new("Humanoid")
		hum.Parent = model
	end
	hum.MaxHealth = hp
	hum.Health = hp
	hum.BreakJointsOnDeath = false
	hum.EvaluateStateMachine = false   -- своя физика Humanoid'а нам только мешает
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false) end)

	-- всё заякорено: позы мы ставим руками, физика тут лишняя
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		end
	end
	return hum
end

function Civilian.islandRig(template)
	local model = clonePerson(template)
	local rig = Rig.new(model, weldHosts(model))
	if not rig then model:Destroy() return end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored, p.CanTouch, p.CanQuery, p.CanCollide = true, false, false, false
		elseif p:IsA("Humanoid") then p:Destroy() end
	end
	return rig
end

local Pirate = setmetatable({}, { __index = Logic.Pirate })
Pirate.__index = Pirate

function Pirate.new(boat, post, template, rifleTemplate, shotSound)
	local spec = boat.spec
	local model = clonePerson(template)
	model.Name = "Pirate_" .. post.name

	-- Оружие может лежать в модели готовым Tool (так собран Security Guard). Сам Tool
	-- нам не нужен — он подбирается касанием и исчез бы у охранника из рук, — но его
	-- Grip забираем обязательно: это и есть настроенный автором хват.
	local gripCF = nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Tool") then
			local handle = d:FindFirstChild("Handle")
			if not post.fixed and handle and handle:IsA("BasePart") then
				gripCF = d.Grip
				if Fire.isRifle(d.Name) then handle:SetAttribute("BoarderRifle", true) end
				handle.Name = "Weapon"
				handle.Parent = model
				for _, t in ipairs(handle:GetDescendants()) do
					if t:IsA("TouchTransmitter") or t.ClassName == "TouchInterest" then t:Destroy() end
				end
			end
			d:Destroy()
		end
	end

	local hum = preparePerson(model, boat.crewHP)
	model:SetAttribute("EnemyPower",boat.storm)

	-- Ствол в правую руку. Если он уже приехал в модели (Tool выше), внешний шаблон
	-- не нужен — иначе клонируем его из ReplicatedStorage.
	if not post.fixed and rifleTemplate and not model:FindFirstChild("Weapon") then
		local rifle = rifleTemplate:Clone()
		if rifle:IsA("Model") then
			local p = biggestPart(rifle)
			if p then
				p.Parent = model
				rifle:Destroy()
				rifle = p
			end
		end
		if rifle:IsA("BasePart") then
			if Fire.isRifle(rifleTemplate.Name) then rifle:SetAttribute("BoarderRifle", true) end
			rifle.Name = "Weapon"
			rifle.Parent = model
		end
	end
	local weapon = model:FindFirstChild("Weapon")
	if weapon and weapon:IsA("BasePart") then
		weapon.Anchored = true
		weapon.CanCollide = false
		weapon.CanQuery = false
		weapon.Massless = true
	end

	local self = setmetatable({}, Pirate)
	self.boat = boat
	self.post = post
	self.model = model
	self.hum = hum
	self.dead = false
	self.shotSound = shotSound or DEFAULT_SHOT_SOUND   -- револьвер и винтовка звучат по-разному

	model.Parent = boat.folder
	self.rig = Rig.new(model)
	if not self.rig then
		warnOnce("not_r6", ("модель «%s» не R6 (нет Torso/Motor6D) — пират будет без анимации"):format(template.Name))
	elseif weapon and weapon:IsA("BasePart") and self.rig.joints["Right Arm"] then
		for i = #self.rig.extras, 1, -1 do
			if self.rig.extras[i].part == weapon or self.rig.extras[i].part:IsDescendantOf(weapon) then table.remove(self.rig.extras, i) end
		end
		local offset
		if gripCF then
			-- Оружие пришло готовым Tool → повторяем то, как его держит сам Roblox:
			--   Handle = RightArm * RightGripAttachment * Grip⁻¹
			-- Своё смещение тут нельзя: в кадре ладони есть доворот на −90° по Y, и
			-- без него ствол лежит боком — ровно на те 90°, что были видны.
			local arm = self.rig.joints["Right Arm"].part
			local att = arm:FindFirstChild("RightGripAttachment")
			local attCF = (att and att:IsA("Attachment") and att.CFrame)
				or (CFrame.new(0, -1, 0) * CFrame.Angles(0, -math.pi / 2, 0))
			offset = attCF * gripCF:Inverse()
		else
			-- голый меш без Tool (Rifle_pcash) — хват из RifleTool: рукоятка в ладонь
			offset = CFrame.new(0, -1, 0) * CFrame.Angles(math.rad(spec.gripPitch), 0, 0)
		end
		table.insert(self.rig.extras, { part = weapon, host = "Right Arm", offset = offset })
  for _,detail in ipairs(weapon:GetDescendants()) do
   if detail:IsA("BasePart") then
    table.insert(self.rig.extras,{part=detail,host="Right Arm",offset=offset*weapon.CFrame:ToObjectSpace(detail.CFrame)})
   end
  end
	end

	self:startPost(post)
	self:setupHealth()
	MarineCrew.wire(model, hum, "Idle")
	return self
end

function Pirate:setupHealth()
	local ok, EnemyHealthBar = pcall(function()
		return require(ReplicatedStorage:WaitForChild("EnemyHealthBar", 5))
	end)
	if ok and EnemyHealthBar then
		-- Голову ищем рекурсивно и с запасными вариантами: у морпехов рига могут быть
		-- вложены в подмодель, и прежний плоский FindFirstChild молча возвращал nil —
		-- бар тогда не создавался вовсе, а в логах было пусто.
		local head = self.model:FindFirstChild("Head", true)
			or self.model:FindFirstChild("Torso", true)
			or self.model:FindFirstChildWhichIsA("BasePart")
		if head then
			local hb = EnemyHealthBar.new({
				name = self.boat.spec.id == "Cargo" and "ОХРАННИК" or "ПИРАТ",
				maxHp = self.hum.MaxHealth, cur = self.hum.Health, difficulty = 1, surface = true,   -- в мире, как у всех пиратов: экранный бар у RaiderL0 вдали раздувался
			})
			hb.attach(head, 2.4, "PirateHP")
			-- HP видно СРАЗУ — как у пловцов (SwimmingPirate) и островной живности.
			-- Раньше бар стартовал скрытым и включался только когда матрос уже взял
			-- игрока в свой сектор наблюдения; при заходе с кормы или сбоку над
			-- головой не было ничего — отсюда «у матросов нет UI хп».
			-- Шкала слежки никуда не делась: она ПОДМЕНЯЕТ бар (глаз вместо цифр),
			-- пока матрос нас нащупывает, и снова уступает место HP, если потерял.
			hb.setVisible(true)
			self.bar = hb
			self.hum.HealthChanged:Connect(function()
				if self.hpMode or (self.track or 0) <= 0.02 then
					hb.setHP(self.hum.Health, self.hum.MaxHealth)
				end
			end)
		else
			warnOnce("no_head", ("у модели «%s» не нашлось части для HP-бара"):format(self.model.Name))
		end
	else
		warnOnce("no_hpbar", "EnemyHealthBar не загрузился — экипаж будет без HP-бара")
	end
	-- Died при выключенном EvaluateStateMachine не срабатывает — ловим ноль здоровья.
	-- Просадка здоровья — это ещё и сигнал «по нам стреляют»: катер цепляется за плот
	-- даже если стрелка никто не видел в своём секторе.
	local lastHp = self.hum.Health
	self.healthConn = self.hum.HealthChanged:Connect(function(h)
		if self.overboard then return end
		if h < lastHp - .01 and self.boat.civilian then self.boat:witnessHit(self) end
		if h <= 0 then
			self:die()
		elseif h < lastHp - 0.01 then
			self:reveal()          -- ранен = позиция раскрыта, бар переходит в HP
			self.boat:onAttacked()
		end
		lastHp = h
	end)
end

-- обнаружил игрока или получил пулю: бар из режима слежки навсегда в режим здоровья
function Pirate:reveal()
	if self.hpMode then return end
	self.hpMode = true
	self.track = 1
	MarineCrew.mood(self.model, "Angry")
	if self.bar then
		self.bar.setVisible(true)
		self.bar.setHP(self.hum.Health, self.hum.MaxHealth)
	end
end

-- Знак над стрелком виден только во время наведения, сквозь стены не светится.
function Pirate:hideAim()
	self:cancelAim()
	if self.aimGui then self.aimGui.Enabled = false end
end

function Pirate:showAim()
	if not self.aimGui then
		if not self.aiming then return end
		local head = self.model:FindFirstChild("Head", true) or self.model:FindFirstChildWhichIsA("BasePart", true)
		if not head then return end
		local gui = Instance.new("BillboardGui")
		gui.Name = "Прицеливание"
		gui.Size = UDim2.fromOffset(36, 40)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
		gui.MaxDistance = 300
		gui.LightInfluence = 0
		local mark = Instance.new("TextLabel")
		mark.BackgroundTransparency = 1
		mark.Size = UDim2.fromScale(1, 1)
		mark.Font = Enum.Font.GothamBlack
		mark.Text = "!"
		mark.TextScaled = true
		mark.TextColor3 = Color3.fromRGB(255, 156, 49)
		mark.TextStrokeTransparency = 0
		mark.Parent = gui
		gui.Parent = head
		self.aimGui = gui
	end
	self.aimGui.Enabled = self.aiming == true
end

function Pirate:die()
	if self.dead then return end
	self.dead = true
	if _G.NightSummary and not self.model:GetAttribute("Retreat") then
		_G.NightSummary:kill(self.model)
	end
	self:hideAim()
	local pos = self.rig and self.rig:partCF("Torso").Position or self.model:GetPivot().Position
	local c = self.boat.civilian
	if c and (c.rig.hrp.Position-pos).Magnitude < 16 then
		c.loss, c.fallen = os.clock(), self.boat.originCF:PointToObjectSpace(pos)
	end

	-- монеты и направление отброса — от ближайшего игрока (атрибуции урона в проекте нет)
	local best, bestD = nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if hrp then
			local d = (hrp.Position - pos).Magnitude
			if d < bestD then best, bestD = plr, d end
		end
	end

	-- ОТБРОС ПО ИНЕРЦИИ ПУЛИ, как у зомби: труп летит ОТ стрелка, а не падает на
	-- месте. Суставы не рвём — отбрасывает целое тело.
	local away = Vector3.new(math.random(-10, 10) / 10, 0, math.random(-10, 10) / 10)
	local bhrp = best and best.Character and best.Character:FindFirstChild("HumanoidRootPart")
	if bhrp then
		local d = flat(pos - bhrp.Position)
		if d.Magnitude > 0.1 then away = d.Unit end
	end
	away = (away.Magnitude > 0.1) and away.Unit or Vector3.new(0, 0, 1)

	for _, d in ipairs(self.model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = false
			local spread = Vector3.new(math.random(-25, 25) / 100, math.random(0, 20) / 100,
				math.random(-25, 25) / 100)
			d.AssemblyLinearVelocity = (away + spread).Unit * GIB_SPEED + Vector3.new(0, GIB_UP, 0)
			d.AssemblyAngularVelocity = Vector3.new(math.random(-12, 12), math.random(-12, 12),
				math.random(-12, 12))
		end
	end
	local bar = self.model:FindFirstChild("PirateHP", true)
	if bar then bar:Destroy() end

	-- монеты тому, кто добил; ближайшему только если автора нет
	local owner = Players:GetPlayerByUserId(tonumber(self.model:GetAttribute("LastHitBy")) or 0) or best
	if _G.SpawnPirateCoins and owner then _G.SpawnPirateCoins(pos, owner, self.boat.spec.drop) end
	Debris:AddItem(self.model, 6)
	dbg(("пост %s убит"):format(self.post.name))
end

-- ── анимация ──
-- force = внешняя реакция (огнемёт), её нельзя перебивать обычной логикой поста.
-- ⚠️ БЕЗ ЭТОГО ЗАМКА РЕАКЦИЯ НЕ ВИДНА ВООБЩЕ: update поста зовёт play каждый тик
-- и возвращает свой idle через кадр после того, как морпех загорелся.
function Pirate:play(name, fade, force)
	if not force and (self.reactUntil or 0) > os.clock() then return end
	if self.clipName == name then return end
	if CLIPS and CLIPS[name] then
		self.blendFrom = self.pose
		self.blendT = 0
		self.blendFor = fade or BLEND
		self.clipName = name
		self.clip = CLIPS[name]
		self.clipT = 0
	end
end

function Pirate:stepAnim(dt)
	if not self.clip then return end
	self.clipT += dt
	local pose = sampleClip(self.clip, self.clipT)
	if self.blendFrom then
		self.blendT += dt
		local fade = self.blendFor or BLEND
		if self.blendT >= fade then
			self.blendFrom = nil
		else
			local a = math.clamp(self.blendT / fade, 0, 1)
			local mixed = {}
			for joint, cf in pairs(pose) do
				mixed[joint] = (self.blendFrom[joint] or CFrame.identity):Lerp(cf, a)
			end
			pose = mixed
		end
	end
	self.pose = pose
end

function Pirate:hasLOS(fromPos, hrp)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- катер и сам игрок из проверки исключены: между ними должна быть только вода
	params.FilterDescendantsInstances = { self.boat.spec.ownHullBlocks and self.model or self.boat.folder, hrp.Parent }
	params.IgnoreWater = true
	return Workspace:Raycast(fromPos, hrp.Position - fromPos, params) == nil
end

function Pirate:targets()
	local targets = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hum and hum.Health > 0 then table.insert(targets, hrp) end
	end
	return targets
end

function Pirate:targetAlive()
	local hrp = self.target
	if not hrp or not hrp.Parent then return false end
	local hum = hrp.Parent:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

-- ── стрельба ──

-- Keep the R6 body stable; aim the rifle and both hands as one unit.
function Pirate:applyRaiderPose()
 local r=self.rig;local root=self:worldCF();r:apply(root,{})
 local torso=r.torso.CFrame
 local ready=self.target and self.target.Parent
 local recoil=math.exp(-math.max(0,os.clock()-(self.lastShotAt or -100))*24)*.12
 local pos=torso:PointToWorldSpace(Vector3.new(.55,.35,-1.05+recoil))
 local toward=ready and self.target.Position or self.raftAim or (pos+root.LookVector*20-Vector3.new(0,5,0))
 local gun=CFrame.lookAt(pos,toward)
 local weapon=self.model:FindFirstChild('Weapon')
 if weapon then
  if not self.weaponPieces then
   self.weaponPieces={}
   for _,e in ipairs(r.extras) do if e.part==weapon or e.part:IsDescendantOf(weapon) then
    table.insert(self.weaponPieces,{part=e.part,offset=weapon.CFrame:ToObjectSpace(e.part.CFrame)})
   end end
  end
  for _,p in ipairs(self.weaponPieces)do p.part.CFrame=gun*p.offset end
  local barrel=weapon:FindFirstChild('Barrel')
  self.muzzlePosition=barrel and (barrel.CFrame* CFrame.new(0,0,-barrel.Size.Z/2)).Position or (gun*CFrame.new(0,0,-1.8)).Position
 end
 for _,side in ipairs({-1,1})do
  local name=side==1 and 'Right Arm' or 'Left Arm';local j=r.joints[name]
  if j then
   local shoulder=torso:PointToWorldSpace(Vector3.new(side*1.45,.65,0))
   local hand=gun:PointToWorldSpace(side==1 and Vector3.new(0,-.3,.4) or Vector3.new(-.1,-.15,-.9))
   local axis=(hand-shoulder).Unit
   j.part.CFrame=CFrame.lookAt(shoulder+axis*j.part.Size.Y/2,hand+axis)*CFrame.Angles(math.pi/2,0,0)
   for _,e in ipairs(r.extras)do if e.host==name and e.part~=weapon and not (weapon and e.part:IsDescendantOf(weapon))then e.part.CFrame=j.part.CFrame*e.offset end end
  end
 end
end

function Pirate:cancelAim()
	Fire.cancel(self)
	Logic.Pirate.cancelAim(self)
end

function Pirate:stepFire(dt)
	if self.burstLeft > 0 or self.shotClock <= dt then
		if not Fire.claim(self, self.target.Parent, os.clock()) then
			self:cancelAim()
			self.shotClock = .2
			return
		end
	end
	Logic.Pirate.stepFire(self, dt)
	if self.burstLeft == 0 then Fire.cancel(self) end
end

function Pirate:shoot()
 if self.boat.spec.id=="RaiderL0" and self.rig then self:applyRaiderPose() end
	local hrp = self.target
	if not hrp or not hrp.Parent then return end
	local arm = self.rig and self.rig:partCF("Right Arm") or self.model:GetPivot()
	local toTarget = hrp.Position - arm.Position
	if toTarget.Magnitude < 1 then return end
	local horizontal = flat(toTarget)
	local forward = horizontal.Magnitude > .001 and horizontal.Unit or Vector3.zero
	local origin = self.muzzlePosition or (arm.Position + forward * 1.6 + Vector3.new(0, 0.4, 0))
	-- Проверяем ещё раз от ствола до эффектов: пост мог видеть цель поверх стены.
	if not self:hasLOS(origin, hrp) then return end
	self.lastShotAt = os.clock()
	self.model:SetAttribute("ShotsFired", (self.model:GetAttribute("ShotsFired") or 0) + 1)
	local to = hrp.Position - origin
	local dist = to.Magnitude
	if dist < 1 then return end

	-- разброс растёт с дистанцией: издалека они мажут, вблизи — нет
	local spread = SPREAD_BASE + SPREAD_PER_100 * (dist / 100)
	local dir = to.Unit
	local right = dir:Cross(Vector3.new(0, 1, 0))
	right = (right.Magnitude > 1e-3) and right.Unit or Vector3.new(1, 0, 0)
	local up = right:Cross(dir).Unit
	dir = (dir
		+ right * math.tan((math.random() - 0.5) * 2 * spread)
		+ up * math.tan((math.random() - 0.5) * 2 * spread)).Unit

	pcall(function()
		require(ReplicatedStorage:WaitForChild("MuzzleFX", 2)).burst(origin, dir, { scale = 0.3, smoke = false })
	end)
	pcall(function()
		require(ReplicatedStorage:WaitForChild("CombatSounds", 2))
			.play(self.shotSound or DEFAULT_SHOT_SOUND, origin)
	end)

	-- Загрузка эффектов могла уступить поток. На момент урона укрытие уже
	-- могло закрыть игрока, а стрелок мог погибнуть.
	if self.dead or self.fall or self.overboard or self.boat.retreating or not hrp.Parent
		or not self:hasLOS(origin, hrp) then return end
	local hum = hrp.Parent and hrp.Parent:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	if hrp.Parent:FindFirstChildOfClass("ForceField") then return end
	local speed = (flat(hrp.AssemblyLinearVelocity) - (self.boat.raftVel or Vector3.zero)).Magnitude
	if math.random() >= Logic.chance(dist, speed) then return end

	damageWithSource(hum, SHOT_DAMAGE * self.boat.storm, self.boat.spec.hunts and "пиратский катер" or "охранник грузового катера")
	if not self.boat.hitOnce then
		self.boat.hitOnce = true
		dbg(("урон прошёл: %d по %s с %.0f студов"):format(SHOT_DAMAGE, hrp.Parent.Name, dist))
	end
end

-- выстрел по самому плоту (ночной налёт): вспышка, звук и урон корпусу плота
function Pirate:shootRaft(point, damage)
	self.raftAim = point
	if self.boat.spec.id == "RaiderL0" and self.rig then self:applyRaiderPose() end
	local arm = self.rig and self.rig:partCF("Right Arm") or self.model:GetPivot()
	local origin = self.muzzlePosition or (arm.Position + Vector3.new(0, 0.4, 0))
	local to = point - origin
	if to.Magnitude < 1 then return end
	-- Ночью выбирается точка на плоту. Первое препятствие должно быть
	-- самим плотом, иначе выстрел не проходит (например, за островом).
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { self.boat.spec.ownHullBlocks and self.model or self.boat.folder }
	params.IgnoreWater = true
	local hit = Workspace:Raycast(origin, to, params)
	local cover = _G.AllyBoatCover and _G.AllyBoatCover(origin, point)
	if cover then
		local aim = cover.Position + Vector3.yAxis * 1.5 - origin
		local shield = Workspace:Raycast(origin, aim, params)
		if shield and shield.Instance:IsDescendantOf(cover.Parent) then
			if not self.dead and not self.overboard and self.boat.phase == "ESCORT" then
				_G.AllyBoatHit(cover, damage)
				self.lastShotAt = os.clock()
			end
			return
		end
	end
	local raft = raftModel()
	if not raft or (hit and not hit.Instance:IsDescendantOf(raft)) then return end
	if self.boat.turret and (not hit or not Fire.deckPart(raft, hit.Instance)) then return end
	if hit then point = hit.Position end
	self.lastShotAt = os.clock()
	pcall(function()
		require(ReplicatedStorage:WaitForChild("MuzzleFX", 2)).burst(origin, to.Unit, { scale = 0.3, smoke = false })
	end)
	pcall(function()
		local sounds = require(ReplicatedStorage:WaitForChild("CombatSounds", 2))
		sounds.play(self.shotSound or DEFAULT_SHOT_SOUND, origin)
		sounds.play("bulletWood", point)
	end)
	if not self.dead and not self.fall and not self.overboard and self.boat.phase == "ESCORT"
		and _G.DamageRaft then _G.DamageRaft(damage) end
end

function Pirate:showTrack()
	if self.bar and not self.hpMode then
		-- Бар над матросом виден всегда. Пока идёт «нащупывание» — на его месте
		-- жёлтая шкала с глазом, отпустил цель — возвращаем полосу здоровья.
		if self.track > 0.02 then
			self.bar.setTracking(self.track)
		else
			self.bar.setHP(self.hum.Health, self.hum.MaxHealth)
		end
		self.bar.setVisible(true)
	end
end

function Pirate:update(dt)
	if self.dead then return end
	if self.post.fixed then
		local t = self.boat.turret
		if self.post.name == "Bow" and t.swivel then
			local pos = t.swivel:PointToWorldSpace(self.post.standV)
			if self.changingPost then
				local weapon = self.model:FindFirstChild("Weapon")
				if weapon then weapon:Destroy() end
				if self:moveTo(dt, pos, t.swivel.LookVector) then self.changingPost = nil end
			else
				self.localPos, self.localFace = pos, t.swivel.LookVector
			end
		end
		self:play(self.changingPost and "Walk" or self.post.idle)
		self:showAim()
		self:stepAnim(dt)
		if self.rig then self.rig:apply(self:worldCF(), self.pose) else self.model:PivotTo(self:worldCF()) end
		return
	end
	if self.boat.spec.id=="RaiderL0" and RaiderCombat.crewSupport(self,dt) then self:hideAim() return end
	if self.boat.spec.id=="RaiderL0" and not self.boat.retreating and not self.model:GetAttribute("OnFire") then
		local shell=RaiderCombat.threat(self)
		if shell then
			self:hideAim()
			if self.model:GetAttribute("CombatPriority")~="CANNONBALL" then self.interceptSavedTarget=self.target end
			self.target=shell;self.model:SetAttribute("CombatPriority","CANNONBALL")
			self:turnTo(dt,self.boat.originCF:VectorToObjectSpace(shell.Position-self:worldCF().Position),10)
			self:applyRaiderPose();self.interceptClock=(self.interceptClock or .18)-dt
			if self.interceptClock<=0 then self.interceptClock=.16;RaiderCombat.fireAtShell(self,shell) end
			return
		elseif self.model:GetAttribute("CombatPriority")=="CANNONBALL" then
			self.target=self.interceptSavedTarget;self.interceptSavedTarget=nil;self.interceptClock=.18
			self.model:SetAttribute("CombatPriority","PLAYER")
		end
	end
	self:decide(dt, os.clock(), self.model:GetAttribute("OnFire"))
	self:showAim()
	self:stepAnim(dt)
	if self.rig then
		if self.boat.spec.id=="RaiderL0" then self:applyRaiderPose() else self.rig:apply(self:worldCF(), self.pose) end
	else
		self.model:PivotTo(self:worldCF())
	end
end

-- ═══════════════════════ добыча груза ═══════════════════════
-- Каждый груз — отдельный меш, поэтому обыск идёт по одному месту: сработал промпт
-- → выдали содержимое → меш исчез с палубы. Ресурсы кладём тем же путём, что бочка
-- (BarrelSystem): патроны и монеты идут своими каналами.
local CARGO_RU = {
	Cargo_Crate_A = "ящик", Cargo_Crate_B = "ящик", Cargo_Crate_C = "ящик",
	Cargo_Barrel_A = "бочка", Cargo_Barrel_B = "бочка",
	Cargo_Sacks = "мешки", Cargo_Fuel = "канистры", Cargo_Rope = "бухта троса",
}

local function giveLoot(player, key, amount, atPos)
	if key == "Pirate" then
		if _G.AddPirate then
			_G.AddPirate(player, amount)
		else
			player:SetAttribute("Pirate", (player:GetAttribute("Pirate") or 0) + amount)
		end
		return ("%d Пиратов"):format(amount)
	elseif key == "Ammo" then
		if _G.RefillReserveAmmo then
			_G.RefillReserveAmmo(player)
			return "патроны пополнены"
		end
		key, amount = "Iron_Ingot", 1   -- нечем пополнять — не теряем награду молча
	end
	if _G.AddResourceToInventory then
		_G.AddResourceToInventory(player, key, amount, atPos)
	end
	return ("%d %s"):format(amount, key)
end

local function setupCargo(folder, loot, boat)
	local left = 0
	local robbed = false
	for _, part in ipairs(folder:GetDescendants()) do
		local entries = part:IsA("BasePart") and loot[part.Name]
		if entries then
			left += 1
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Обыскать"
			prompt.ObjectText = CARGO_RU[part.Name] or "груз"
			prompt.HoldDuration = 0.8
			prompt.MaxActivationDistance = 12
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			-- груз должен ловить промпт даже сквозь ящики рядом, но не толкать игрока
			part.CanCollide = false
			part.CanQuery = true
			prompt.Triggered:Connect(function(plr)
				if not part.Parent or not prompt.Enabled then return end
				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if not root or (root.Position - part.Position).Magnitude > prompt.MaxActivationDistance then return end
				prompt.Enabled = false
				local pos = part.Position
				-- Засчитываем один тихий обыск за рейс, даже если двое открыли
				-- разные ящики. Обычная добыча доступна и при тревоге.
				if boat.convoy and not robbed and not boat.aggro and boat.phase ~= "WRECK" then
					robbed = true
					Workspace:SetAttribute("PlanConvoyDone", true)
					if _G.OnQuestEvent then pcall(_G.OnQuestEvent, plr, "looted:Convoy", 1) end
				end
				local got = {}
				for _, e in ipairs(entries) do
					table.insert(got, giveLoot(plr, e[1], math.random(e[2], e[3]), pos))
				end
				if _G.SendInventory then _G.SendInventory(plr) end
				dbg(("%s обыскал %s: %s"):format(plr.Name, part.Name, table.concat(got, ", ")))
				part:Destroy()
			end)
		end
	end
	return left
end

-- ═══════════════════════ катер ═══════════════════════
local Boat = setmetatable({}, { __index = Logic.Boat })
Boat.__index = Boat

local activeBoats = {}

-- Пассажир не входит в crew, даже когда на катере больше никого нет.
function Boat:spawnCivilian()
	local t = self.turret
	local embedded = t and t.groups.Mechanic
	local spec = self.spec.civilian
	local old = self.civilian
	if old and embedded then
		spec = {model = "Crew_mechanic", combat = true}
		embedded = nil
	end
	local folder = spec and ReplicatedStorage:FindFirstChild("MarineModels")
	local template = folder and folder:FindFirstChild(spec.model)
	local feet, face, model, rig, plan
	if embedded then
		model = Instance.new("Model")
		model.Name = "Crew_mechanic"
		embedded.Parent, t.groups.MechanicArm.Parent = model, model
		model.PrimaryPart = embedded
		rig = { hrp = embedded, joints = { Head = {part = embedded} } }
	else
		if not template or not template:IsA("Model") then return end
		model = clonePerson(template)
		rig = Rig.new(model, weldHosts(model))
		local center = self:center()
		local dir = center and self.originCF:PointToObjectSpace(center)
		plan = rig and Civilian.plan(spec, self.scale, spec.combat and {} or self.posts, self.parts, self.folder.PrimaryPart,
			rig, dir and dir.Magnitude > .1 and dir.Unit or nil)
		if not plan then
			model:Destroy()
			warnOnce(spec.model .. self.spec.id, "нет места на палубе для " .. spec.model)
			return
		end
		feet, face = plan.frame.Position, plan.frame.LookVector
	end
	local hum = preparePerson(model, self.spec.hp)
	if embedded then hum.RequiresNeck = false end
	if old then
		hum.Health = old.hum.Health
		old.dead = true
		old.model:Destroy()
	end
	if not rig or not rig.joints.Head then model:Destroy() return end
	local loader = spec and spec.model == "Crew_loader"
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local body = embedded ~= nil or IS_BODY[d.Name] == true
			d.CanTouch, d.CanQuery = body, body
		end
	end
	model:SetAttribute("Flammable", true)
	model:SetAttribute("BurnSelf", true)
	local c = {
		boat = self, model = model, hum = hum, rig = rig, loader = loader, plan = plan, embedded = embedded,
		localPos = feet, localFace = face,
		worldCF = Logic.Pirate.worldCF,
	}
	self.civilian = c
	MarineCrew.wire(model, hum, "Idle")
	local lastHp = hum.Health
	hum.HealthChanged:Connect(function(h)
		if c.dead or c.freed then return end
		if h < lastHp then self:witnessHit(c) end
		lastHp = h
		if h > 0 then return end
		c.dead = true
		if c.prompt then c.prompt:Destroy() end
		self.civilian = nil
		self.folder:SetAttribute("HasCivilian", nil)
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanQuery, d.CanTouch = false, false, false
			end
		end
		Debris:AddItem(model, 6)
	end)
	model.Parent = self.folder
	self.folder:SetAttribute("HasCivilian", true)
	self:updateCivilian(0)
end

function Boat:updateCivilian(dt)
	local c = self.civilian
	if c.dead or not c.model.Parent then return end
	if not c.freed and self.damage and dt > 0 and RaiderCombat.crewSupport(c, dt) then
		if c.prompt then c.prompt:Destroy() c.prompt = nil end
		return
	end
	local now = os.clock()
	-- Механик налёта прерывается от входящих попаданий и близких промахов.
	if not self.turret then
		for _, p in ipairs(self.crew) do
			if p.lastShotAt and p.lastShotAt > (c.lastShot or 0) then c.lastShot = p.lastShotAt end
		end
	end
	if c.embedded then
		if self.phase == "DERELICT" and not c.triedSwap then
			c.triedSwap = true
			self:spawnCivilian()
			if self.civilian ~= c then return end
		end
		local t = self.turret
		c.state = self:aliveCrew() == 0 and "Surrender" or (c.lastShot and now-c.lastShot < 5 and "Cower" or "Work")
		local gain = Combat.repair(self, dt)
		if gain > 0 and (math.floor(self.hullHP) ~= math.floor(self.hullHP-gain)
			or self.repaired >= self.spec.repairCap or self.hullHP == self.hullMax) then
			self.folder:SetAttribute("HullHP", self.hullHP)
		end
		local arm = gain > 0 and math.sin(now*8)*.16 or 0
		t.groups.Mechanic.CFrame = self.originCF * t.bodyRel
		t.groups.MechanicArm.CFrame = self.originCF * CFrame.new(t.shoulder)
			* CFrame.Angles(arm, 0, 0) * CFrame.new(-t.shoulder) * t.armRel
		return
	end
	Civilian.step(c, dt, now, Players, MarineCrew)
end

function Boat:witnessHit(victim)
	local c = self.civilian
	if c.freed or c.dead or c.fall or c.hum.Health <= 0 or self.phase == "WRECK" then return end
	local now = os.clock()
	c.lastShot = now
	if victim == c then c.hurt = now end
	local id = victim.model:GetAttribute("LastHitBy")
	if not id then return end
	local player = Players:GetPlayerByUserId(id)
	local char = player and player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then c.source = root.Position end
	if now < (c.shoutUntil or 0) or self:aliveCrew() == 0 then return end
	local head = c.rig.joints.Head.part
	if not root or (root.Position - head.Position).Magnitude > AGGRO_SHOT_RANGE then return end
	local params = RaycastParams.new()
	params.IgnoreWater = true
	params.FilterDescendantsInstances = { c.model, victim.model, char }
	if Workspace:Raycast(head.Position, root.Position - head.Position, params) then return end
	if victim ~= c then
		local pos = victim.rig and victim.rig.hrp.Position or victim.model:GetPivot().Position
		if Workspace:Raycast(head.Position, pos - head.Position, params) then return end
	end
	c.warning, c.source = now, root.Position
	c.shoutUntil = now + 5
	self:alert(root, nil)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 30)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
	gui.MaxDistance = 150
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.Text, text.TextSize = "Нас атакуют!", 18
	text.TextColor3, text.TextStrokeTransparency = Color3.new(1, 1, 1), .2
	text.Parent = gui
	gui.Parent = head
	Debris:AddItem(gui, 1.5)
end

-- Точки из модели (Pt_*). Пивот маркера — ровно точка, поэтому берём Position.
local function readMarkers(model, post, origin0, scale)
	local used = {}
	local function pt(name)
		if not name then return nil end
		local m = model:FindFirstChild(name, true)
		if not m or not m:IsA("BasePart") then return nil end
		used[m] = true
		return origin0:PointToObjectSpace(m.Position)
	end

	local stand = pt(post.mSpawn)
	if stand then
		if post.patrolV then
			-- маршрут держим относительно точки из модели, размах — авторский
			local d1 = post.patrolV[1] - post.standV
			local d2 = post.patrolV[2] - post.standV
			post.patrolV = { stand + d1, stand + d2 }
		end
		post.standV = stand
	end

	local seat = pt(post.mSeat)
	if seat then
		post.seatV = seat - Vector3.new(0, SEAT_DROP_M * scale, 0)
	end

	local port, stbd = pt(post.mPort), pt(post.mStbd)
	if port then post.fireV[1] = port end
	if stbd then post.fireV[2] = stbd end

	return used
end

function Boat.new(spec, spawnPos, waterY, heading, raid)
	local boatTpl = findBoatTemplate(spec)
	if not boatTpl then
		warnOnce("no_boat_" .. spec.id, ("модель катера (%s) не найдена: ожидаю %s в ReplicatedStorage")
			:format(spec.ru, table.concat(spec.boatNames, " / ")))
		return nil
	end
	local pirateTpl = findCrewTemplate(spec)
	if not pirateTpl and not (spec.level and ReplicatedStorage:FindFirstChild("MarineModels")) then
		warnOnce("no_crew_" .. spec.id, ("модель экипажа (%s) не найдена: ожидаю %s")
			:format(spec.ru, table.concat(spec.crewNames, " / ")))
	end
	local rifleTpl = findTemplate("", spec.weaponNames, "оружие_" .. spec.id)

	local self = setmetatable({}, Boat)
	self.spec = spec
	self.storm = _G.RebirthEnemy and _G.RebirthEnemy() or 1
	local profile = raid and raid.profile
	self.warning = profile and profile.warningDistance and profile
	self.crewHP = ((spec.level or self.warning) and profile.crewHP or spec.hp) * self.storm

	local folder = Instance.new("Model")
	if raid and raid.carrier == false then folder:SetAttribute("CrateGiven", true) end
	folder.Name = spec.id == "RaiderL0" and "PirateRaiderBoat" or ((spec.id == "Cargo") and "PirateCargoBoat" or "PiratePatrolBoat")
 folder:SetAttribute("BoatType",spec.id)
 folder:SetAttribute("Hostile",true)
	self.folder = folder

	local src = boatTpl:Clone()
	if src:IsA("BasePart") then
		local wrap = Instance.new("Model")
		wrap.Name = "Boat"
		src.Name = "Hull"
		src.Parent = wrap
		src = wrap
	end
	src.Name = "Boat"
	src.Parent = folder

	local hull = ((spec.level or spec.id == "RaiderL0") and src.PrimaryPart) or src:FindFirstChild("Hull", true) or biggestPart(src)
	if not hull or not hull:IsA("BasePart") then
		warnOnce("no_hull", "в модели катера нет детали Hull")
		folder:Destroy()
		return nil
	end
	folder.PrimaryPart = hull

	-- масштаб импорта берём из габарита корпуса, а не на веру
	local maxDim = math.max(hull.Size.X, hull.Size.Y, hull.Size.Z)
	local scale = spec.level and DEFAULT_SCALE or maxDim / spec.lenM
	if scale < 0.5 or scale > 12 then scale = DEFAULT_SCALE end
	-- Масштаб импорта должен быть ×3 у ОБОИХ катеров, иначе они не соотносятся ни
	-- между собой, ни с экипажем: R6 остаётся ростом 5 студов независимо от того,
	-- насколько крупным приехал корпус.
	if math.abs(scale - DEFAULT_SCALE) > 0.6 then
		warnOnce("scale_" .. spec.id, ("%s импортирован в масштабе ×%.2f вместо ×%d: корпус %d студов вместо %d. Переимпортируй FBX с World Scale ×3, иначе экипаж будет не по размеру катера")
			:format(spec.ru, scale, DEFAULT_SCALE, math.floor(maxDim), math.floor(spec.lenM * DEFAULT_SCALE)))
	end
	self.scale = scale
	self.halfHull = math.max(HULL_HALF, math.ceil(hull.Size.Magnitude * .5))
	local combatOrigin
	if spec.level then
		combatOrigin, self.posts, self.turret = Combat.prepare(src, spec, Logic)
		self.halfHull = math.ceil(src:GetAttribute("PropPivot").Magnitude + 1)
		src:SetAttribute("WaterY", waterY)
		src:SetAttribute("MaxSpeed", spec.speed)
		folder:SetAttribute("CombatLevel", spec.level)
	end

	-- то же, что делает FixImported: якоря, коллизии, скрытые маркеры
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			-- твёрдый корпус для высадки, зазор при движении держит PatrolLogic
			if not spec.level then d.CanCollide = (d == hull) end
			if d.Name:sub(1, 3) == "Pt_" then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	if hull:IsA("MeshPart") then
		-- Box (по умолчанию) — это кирпич во всю длину катера. Грузовому мало и Hull:
		-- по нему ходит игрок, и выпуклая оболочка съедает палубу.
		pcall(function() hull.CollisionFidelity = spec.fidelity end)
	end

	-- начало координат катера: ватерлиния и диаметральная плоскость
	local origin0 = combatOrigin or hull.CFrame * CFrame.new(spec.hullToOrigin * scale)

	-- НОС. Предполагать, что нос лежит по локальной -Z корпуса, нельзя: у
	-- импортированного меша ось может оказаться любой, и тогда катер идёт лагом.
	-- Деталь Front внутри модели показывает нос — доворачиваем систему координат
	-- так, чтобы он совпал с LookVector. Заодно это выправляет и направления
	-- взглядов постов, они заданы в той же системе.
	local bow, how = nil, nil
	local front = src:FindFirstChild(FRONT_MARKER, true)
	if front and front:IsA("BasePart") then
		local d = flat(origin0:PointToObjectSpace(front.Position))
		if d.Magnitude > 0.5 then
			bow, how = d.Unit, "детали Front"
		end
		front:Destroy()
	end
	if not bow and not spec.level then
		-- Front есть не у всех моделей. Огневые точки левого и правого борта дают ту
		-- же информацию: вектор между ними — это траверз, а нос = вверх × траверз.
		local pPort = src:FindFirstChild(spec.posts[1].mPort, true)
		local pStbd = src:FindFirstChild(spec.posts[1].mStbd, true)
		if pPort and pStbd and pPort ~= pStbd then
			local sb = flat(origin0:PointToObjectSpace(pStbd.Position)
				- origin0:PointToObjectSpace(pPort.Position))
			if sb.Magnitude > 0.5 then
				sb = sb.Unit
				bow, how = Vector3.new(sb.Z, 0, -sb.X), "огневым точкам"
			end
		end
	end
	if bow then
		-- ищем поворот R вокруг Y, при котором R * (0,0,-1) == bow
		local yaw = math.atan2(-bow.X, -bow.Z)
		origin0 = origin0 * CFrame.Angles(0, yaw, 0)
		dbg(("нос по %s: доворот %.0f°"):format(how, math.deg(yaw)))
	elseif not spec.level then
		warnOnce("no_front_" .. spec.id,
			("нос катера (%s) определить нечем — считаю по локальной -Z корпуса"):format(spec.ru))
	end

	-- посты: сперва числа из crew.json, потом — точки из модели, если они есть
	local markerParts = {}
	self.posts = self.posts or {}
	local fromMarkers = 0
	for _, srcPost in ipairs(spec.posts or {}) do
		local p = Logic.post(srcPost, scale)
		local used = readMarkers(folder, p, origin0, scale)
		for m in pairs(used) do
			markerParts[m] = true
			fromMarkers += 1
		end
		table.insert(self.posts, p)
	end

	-- прожектор: отдельная деталь, крутится на тумбе
	local light = nil
	for _, n in ipairs(LIGHT_NAMES) do
		light = src:FindFirstChild(n, true)
		if light and light:IsA("BasePart") then break end
		light = nil
	end
	self.light = light
	if light then
		local beam = Instance.new("SpotLight")
		beam.Angle = 42
		beam.Brightness = 4
		beam.Range = 90
		beam.Color = Color3.fromRGB(255, 245, 205)
		beam.Face = Enum.NormalId.Front
		beam.Parent = light
		self.beam = beam
		self.lightRel = origin0:ToObjectSpace(light.CFrame)
	end

	-- маркеры отработали: в мире они больше не нужны
	for m in pairs(markerParts) do m:Destroy() end
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") and d.Name:sub(1, 3) == "Pt_" then d:Destroy() end
	end

	-- груз: по промпту на каждое место
	if spec.loot then
		self.cargoLeft = setupCargo(folder, spec.loot, self)
	end

	-- смещения всех деталей относительно origin запоминаем один раз
	self.parts = {}
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") and d ~= light and d:GetAttribute("Group") ~= "Mechanic"
			and d:GetAttribute("Group") ~= "MechanicArm" then
			table.insert(self.parts, { part = d, rel = origin0:ToObjectSpace(d.CFrame) })
		end
	end

	if self.turret then Combat.bind(self.turret, self.parts) end
	local pos = Vector3.new(spawnPos.X, waterY, spawnPos.Z)
	self.originCF = CFrame.lookAt(pos, pos + heading)
	self.waterY = waterY
	self.heading = heading
	self.t = math.random() * 10
	self.age = 0
	self.spin = 0
	self.phase = "APPROACH"
	self.side = (math.random() < 0.5) and 1 or -1
	self.aggro = false
	self.aggroAt = 0
	self.escortFor = 0
	self.orbit = 0

	if raid then folder:SetAttribute("NightRaid", true) end
	folder.Parent = Workspace

	-- ЭКИПАЖ. У каждого поста свой морпех (см. MARINES) и своё оружие. Если модели
	-- морпеха нет — встаёт прежний экипаж катера, чтобы катер не вышел пустым.
	self.crew = {}
	for _, post in ipairs(self.posts) do
		local marine = marineFor(spec.id, post.name)
		local tpl = pirateTpl
		local weapon = rifleTpl
		local sound = DEFAULT_SHOT_SOUND

		local rank = RANKS[spec.id] and RANKS[spec.id][post.name]
		local modern = rank and MarineCrew.pick(rank)
		if modern then
			tpl, marine, weapon = modern, modern.Name, nil   -- автомат уже в руках
		elseif marine then
			local found = findTemplate("", { marine }, "морпех_" .. marine)
			if found then
				tpl = found
				local weaponName = MARINE_WEAPON[marine]
				if weaponName then
					sound = WEAPON_SOUND[weaponName] or DEFAULT_SHOT_SOUND
					weapon = findTemplate("", { weaponName }, "оружие_" .. weaponName) or rifleTpl
				end
			else
				warnOnce("no_marine_" .. marine,
					("модель «%s» не найдена в ReplicatedStorage — на пост %s встал прежний экипаж")
						:format(marine, post.name))
			end
		end

		if tpl then
			local ok, pirate = pcall(Pirate.new, self, post, tpl, weapon, sound)
			if ok and pirate then
				pirate.crewName = marine or tpl.Name   -- для сводки в логе
				table.insert(self.crew, pirate)
			else
				warnOnce("crew_fail", "не удалось поставить экипаж на пост " .. post.name .. ": " .. tostring(pirate))
			end
		end
	end

	self.hadCrew = #self.crew > 0
	if spec.level and not self.hadCrew then
		folder:Destroy()
		warnOnce("combat_crew", "катер не вышел: нет экипажа")
		return nil
	end
	self:spawnCivilian()
	if spec.id=="RaiderL0" then
		RaiderCombat.register(self)
	elseif HULL_HP[spec.id] then
		-- прочность корпуса: катер можно подбить пушкой, ручной пушкой или револьвером
		self.hullHP = HULL_HP[spec.id] * self.storm * (profile and profile.hullScale or 1)
		self.hullMax = self.hullHP
		folder:SetAttribute("HullHP", self.hullHP)
		folder:SetAttribute("HullMaxHP", self.hullHP)
		RaiderCombat.registerHull(self)
	end
	if DEBUG_ZONES then self:buildZones() end
	self:place(0)
	if spec.level then
		for _, p in self.crew do p:update(0) end
	end
	local roster = {}
	for _, p in ipairs(self.crew) do
		table.insert(roster, ("%s:%s"):format(p.post.name, p.crewName or "?"))
	end
	dbg(("%s: масштаб ×%.2f, точек из модели %d, экипаж %d (%s), груза %d, катер %s"):format(
		spec.ru, scale, fromMarkers, #self.crew,
		#roster > 0 and table.concat(roster, ", ") or "—",
		self.cargoLeft or 0, boatTpl.Name))
	return self
end

-- видимые маркеры постов и секторов (DEBUG_ZONES)
function Boat:buildZones()
	local zones = Instance.new("Folder")
	zones.Name = "Zones"
	zones.Parent = self.folder
	local function marker(name, localCF, size, colour)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Color = colour
		p.Material = Enum.Material.Neon
		p.Transparency = 0.6
		p.Parent = zones
		table.insert(self.parts, { part = p, rel = localCF })
		return p
	end
	for _, post in ipairs(self.posts) do
		local cf = CFrame.lookAt(post.standV, post.standV + post.faceV)
		local watch = marker("Watch_" .. post.name, cf, Vector3.new(1, 0.2, 1), Color3.fromRGB(90, 200, 255))
		watch:SetAttribute("HalfAngleDeg", post.halfAngle)
		watch:SetAttribute("RangeStuds", post.rangeStuds)
		for i = 1, 2 do
			local sign = (i == 1) and 1 or -1
			local edge = cf * CFrame.Angles(0, math.rad(-sign * post.halfAngle), 0)
			marker(("Sector_%s_%d"):format(post.name, i),
				edge * CFrame.new(0, 0, -post.rangeStuds * 0.25),
				Vector3.new(0.3, 0.3, post.rangeStuds * 0.5), Color3.fromRGB(90, 200, 255))
			marker(("Fire_%s_%d"):format(post.name, i),
				CFrame.lookAt(post.fireV[i], post.fireV[i] + post.fireFaceV[i]),
				Vector3.new(2, 0.2, 2), Color3.fromRGB(255, 120, 90))
		end
		if post.seatV then
			marker("Sit_" .. post.name, CFrame.new(post.seatV),
				Vector3.new(2, 0.2, 2), Color3.fromRGB(255, 220, 90))
		end
	end
end

-- Катер «зацепился»: с этого момента он не проходит мимо, а идёт к плоту и висит
-- у борта, пока экипаж жив и видит кого-то (или пока не выйдет ESCORT_MAX).
function Boat:center()
	local raft = raftModel()
	return raft and raftCenter(raft)
end

function Boat:log(message)
	dbg(message)
end

-- по экипажу попали. Стрелка может быть вне любого сектора (сзади, сверху) — всё
-- равно вскидываем всех на ближайшего игрока: по катеру ведут огонь.
function Boat:onAttacked(player)
	if self.civilian then
		self.civilian.lastShot = os.clock()
		local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then self.civilian.source = root.Position end
	end
	local pos = self.originCF.Position
	local best, bestD = nil, AGGRO_SHOT_RANGE
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hum and hum.Health > 0 then
			local d = (hrp.Position - pos).Magnitude
			if d < bestD then best, bestD = hrp, d end
		end
	end
	if best then
		self:alert(best, nil)
	else
		self:engage("по экипажу стреляют")
	end
end

-- попадание снаряда в корпус (вызывает RaiderCombat). bullet = пуля без взрыва.
function Boat:hullHit(pos, mult, bullet, player)
	if self.phase == "WRECK" or not self.hullHP then return end
	local dmg = (bullet and HULL_BULLET_DMG or HULL_CANNON_DMG) * math.clamp(mult or 1, 0.05, 10)
	self:takeHullDamage(pos, dmg, player, bullet)
end

function Boat:takeHullDamage(pos, dmg, player, bullet)
	if self.phase == "WRECK" or not self.hullHP then return end
	self.hullHP = math.max(0, self.hullHP - dmg)
	self.folder:SetAttribute("HullHP", self.hullHP)
	dbg(("корпус: %s −%.0f → %.0f/%d"):format(bullet and "пуля" or "ядро", dmg, self.hullHP, HULL_HP[self.spec.id] or 0))
	if self.hullHP <= 0 then
		self:wreck(pos)
	else
		self:onAttacked(player)
	end
end

-- Одно потопление, даже если брошенный катер потом добили из пушки.
function Boat:markSunk()
	if self.sinking then return end
	self.sinking = true
	if _G.DefenseWreck and not self.civilian and not self.warning then _G.DefenseWreck(self.originCF.Position) end
	if self.civilian and self.civilian.prompt then self.civilian.prompt.Enabled = false end
	if _G.NightSummary then _G.NightSummary:sink(self.folder) end
	-- цель общая для команды: кому из игроков приписать событие, неважно
	local someone = not self.civilian and _G.OnQuestEvent and Players:GetPlayers()[1]
	if someone then pcall(_G.OnQuestEvent, someone, "sunk:PirateBoat", 1) end
end

-- корпус пробит: взрыв в ближайшем взрывоопасном узле, экипаж гибнет, катер
-- горит и тонет (погружение — в update, фаза WRECK)
function Boat:wreck(pos)
	if self.phase == "WRECK" then return end
	self.phase = "WRECK"
	self:markSunk()
	self.folder:SetAttribute("NightRaid", nil)
	self.folder:SetAttribute("RaidOver", true)
	self.wreckAt = self.age
	self.aggro = false
	self.wreckRoll = math.rad(14 + math.random() * 10) * ((math.random() < 0.5) and -1 or 1)
	self.wreckPitch = math.rad(10 + math.random() * 8) * ((math.random() < 0.5) and -1 or 1)
	self.folder:SetAttribute("Wrecked", true)
	dbg("корпус пробит — взрыв, катер горит и тонет")

	-- корма (мотор): катер смотрит по курсу, корма — с обратной стороны
	local o = self.originCF
	local stern = o.Position - o.LookVector * HULL_HALF * 0.8
	local ok, err = pcall(BoatWreck.explode, self.folder, pos, stern, WRECK_SINK_DELAY, WRECK_SINK_TIME)
	if not ok then warnOnce("wreck_fx", "BoatWreck.explode: " .. tostring(err)) end

	for _, p in ipairs(self.crew) do
		if not p.dead then pcall(p.die, p) end
	end
	if self.civilian then self.civilian.hum.Health = 0 end

	self:dropCrate()
end

function Boat:place(dt)
	local origin = self.originCF
 self.moveParts=self.moveParts or {};self.moveFrames=self.moveFrames or {}
 table.clear(self.moveParts);table.clear(self.moveFrames)
 for _,e in ipairs(self.parts) do if e.part.Parent and not e.detached then table.insert(self.moveParts,e.part);table.insert(self.moveFrames,origin*e.rel) end end
 local c = self.civilian
 if c and c.frozen and not c.fall then
  for p, rel in c.frozen do
   if p.Parent then table.insert(self.moveParts,p) table.insert(self.moveFrames,origin*rel) end
  end
 end
 Workspace:BulkMoveTo(self.moveParts,self.moveFrames,Enum.BulkMoveMode.FireCFrameChanged)
 -- метка времени этой позы: клиент (BoatRide) по ней плавно интерполирует ход
 self.folder:SetAttribute("PlaceT",Workspace:GetServerTimeNow())
	if self.light and self.light.Parent then
		self.spin += dt * LIGHT_RPS * math.pi * 2
		self.light.CFrame = origin * self.lightRel * CFrame.Angles(0, self.spin, 0)
		if self.beam then
			local h = Lighting.ClockTime
			self.beam.Enabled = (h < 6.5 or h > 17.5)
		end
	end
end

function Boat:retreat()
	self.folder:SetAttribute("NightRaid", nil)
	self.folder:SetAttribute("RaidOver", true)
	self.folder:SetAttribute("Retreating", true)
	-- Подбитый катер бросает груз, чтобы уйти: награда за бой не пропадает.
	self:dropCrate()
end

function Boat:abandoned()
	self.folder:SetAttribute("NightRaid", nil)
	self.folder:SetAttribute("RaidOver", true) -- для учёта волны: враг выбит
	self:dropCrate()
	dbg(("экипаж выбит — катер брошен, затонет через %d с"):format(DERELICT_SINK))
end

function Boat:dropCrate()
	-- Один бросок на волну. Подбитый катер могут добить уже после отхода.
	if self.raid and self.raid.ammo and _G.SpawnAmmoCase then
		self.raid.ammo = false
		pcall(_G.SpawnAmmoCase, self.originCF.Position + Vector3.yAxis, "sea")
	end
	-- ⚠️ ЯЩИК С ОРУЖИЕМ ВЫПАДАЕТ И С КАТЕРА, А НЕ ТОЛЬКО С НОЧНОГО КОРАБЛЯ.
	-- Ночной ящик рождается из УНИЧТОЖЕННОГО корабля волны, а корабли идут
	-- лишь с третьей волновой ночи — до неё игроку не с чего получить пушки
	-- вовсе. Грузовой катер приходит раньше и как раз возит груз, поэтому
	-- ящик отдаёт он. Номер ночи берём текущим днём: RewardCrate по нему
	-- решает, насколько щедрым быть.
	-- ⚠️ ОДИН ЯЩИК НА КАТЕР: метка на папке катера, второй раз не выдаём
	if _G.DefenseReward and (not self.raid or self.warning or self.civilian) then return end
	if _G.EjectRewardCrate and not (self.folder and self.folder:GetAttribute("CrateGiven")) then
		if self.folder then self.folder:SetAttribute("CrateGiven", true) end
		local dc = ReplicatedStorage:FindFirstChild("DayCount")
		-- откуда вылетает: из самого катера, а не из центра плота
		local from = self.originCF and self.originCF.Position
		if from then
			pcall(_G.EjectRewardCrate, from, (dc and dc.Value) or 1, nil)
		end
	end
end

local function deckTarget(hrp, raft, now)
	local char = hrp and hrp.Parent
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:IsDescendantOf(Workspace) or char:GetAttribute("RescueState")
		or char:FindFirstChildOfClass("ForceField") or now < (Fire.grace[char] or 0)
		or hum:GetState() == Enum.HumanoidStateType.Swimming then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { raft }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(hrp.Position, -Vector3.yAxis * 7, params)
	return hit and Fire.deckPart(raft, hit.Instance) and hum
end

function Boat:aimTurret(dt, raft)
	local t, p = self.turret, self.gunner
	t.ready, t.bearing = false, nil
	if not self.raid or self.phase ~= "ESCORT" or not p or p.dead or p.overboard or p.changingPost
		or p.hum.Health <= 0 or p.model:GetAttribute("OnFire") then
		if p and not p.dead then p:hideAim() end
		return
	end
	local origin = self.originCF:PointToWorldSpace(t.axle)
	if self.age >= (t.scanAt or 0) and (p.burstLeft or 0) == 0 then
		t.scanAt = self.age + .2
		p.target = nil
		if not Combat.targetsRaft(p, self.raid.profile) then
			local best, now = math.huge, os.clock()
			self.aimedAt = self.aimedAt or setmetatable({}, {__mode="k"})
			for _, hrp in p:targets() do
				local d = (hrp.Position-origin).Magnitude
				local score = (self.aimedAt[hrp] or -1) + d*.001
				-- При занятом лимите ждём своей очереди, иначе лишние залпы уходят в плот.
				if score < best and d > 5 and d <= 105 and deckTarget(hrp, raft, now) then
					local muzzle = origin + (hrp.Position-origin).Unit * (t.tip-t.axle).Magnitude
					if p:hasLOS(muzzle, hrp) then p.target, best = hrp, score end
				end
			end
		end
	end
	if p.target and not p.target.Parent then p.target = nil end
	local point = p.target and p.target.Position or (_G.GetRaftNearestPoint and _G.GetRaftNearestPoint(origin))
		or raft.PrimaryPart.Position
	-- Пираты ведут тот же прицельный огонь по катеру прикрытия.
	t.cover = not p.target and _G.AllyBoatCover and _G.AllyBoatCover(origin, point)
	if t.cover then point = t.cover.Position + Vector3.yAxis * 1.5 end
	t.point = point
	local d = flat(point - origin)
	if d.Magnitude > 105 or d.Magnitude < 5 then return end
	t.ready = Combat.turn(t, dt, self.originCF:PointToObjectSpace(point))
	if self.heading:Dot(d.Unit) < -.1 or p.aiming or (p.burstLeft or 0) > 0 then t.bearing = d.Unit end
end

function Boat:fireTurret(raft)
	local t, p = self.turret, self.gunner
	if not p or p.dead or p.overboard then return end
	if not t.ready then p:cancelAim() return end
	local now, target = os.clock(), p.target
	local hum = target and deckTarget(target, raft, now)
	if target and not hum then p:cancelAim() p.target = nil return end
	local point = t.point
	local origin = self.originCF:PointToWorldSpace(t.muzzle)
	local to = point - origin
	-- Не исключаем даже свой корпус. Для урона плоту нужна именно клетка настила.
	local function impact(dir)
		local hit = Workspace:Raycast(origin, dir * (to.Magnitude + 2))
		if not hit then return false end
		if t.cover then return t.cover.Parent and hit.Instance:IsDescendantOf(t.cover.Parent) end
		if target then return hit.Instance:IsDescendantOf(target.Parent) end
		return hit.Instance:IsDescendantOf(raft) and Fire.deckPart(raft, hit.Instance) ~= nil
	end
	if not impact(to.Unit) then p:cancelAim() return end
	local profile = self.raid.profile
	if not Combat.trigger(p, Fire, now, t.cover or (target and target.Parent) or raft, not target, profile) then return end
	if target and self.aimedAt then self.aimedAt[target] = self.age end
	local spread = math.rad(.55)
	local dir = (CFrame.lookAt(origin, point) * CFrame.Angles((math.random()*2-1)*spread,
		(math.random()*2-1)*spread, 0)).LookVector
	p.lastShotAt = now
	p.model:SetAttribute("ShotsFired", (p.model:GetAttribute("ShotsFired") or 0)+1)
	if impact(dir) then
		if target then
			local speed = flat(target.AssemblyLinearVelocity - raft.PrimaryPart:GetVelocityAtPosition(point)).Magnitude
			if math.random() < Logic.chance(to.Magnitude, speed) then
				damageWithSource(hum, profile.damage * self.storm, "пиратский катер")
			end
		elseif t.cover then
			_G.AllyBoatHit(t.cover, profile.damage * self.raid.dmgMult)
		elseif _G.DamageRaft then
			_G.DamageRaft(RAID_SHOT_DAMAGE * self.raid.dmgMult)
		end
	end
	pcall(function()
		require(ReplicatedStorage.MuzzleFX).burst(origin, dir, {scale=.5, smoke=false})
		require(ReplicatedStorage.CombatSounds).play("mgShot", origin)
	end)
end

-- Мирный уход не выдаёт груз. С этого момента катер не возвращается в бой.
function Boat:dismiss(center)
	self.raid, self.aggro, self.phase = nil, false, "LEAVE"
	self.raidOver, self.retreating = true, true
	self.folder:SetAttribute("NightRaid", nil)
	for _, p in self.crew do p:hideAim() end
	self.folder:SetAttribute("RaidOver", true)
	local away = center and flat(self.originCF.Position - center)
	self.leaveDir = away and away.Magnitude > 1 and away.Unit or nil
end

-- Учебный проход. Стреляем поверх воды, без луча урона и захвата игрока.
function Boat:warningPass(dt, center, dist)
	if self.phase ~= "ESCORT" then return end
	local profile, p, t = self.warning, self.gunner, self.turret
	if self.age >= profile.timeout or (self.departAt and self.age >= self.departAt) then self:dismiss(center) return end
	if self.departAt or dist > self:passOffset() + 10 or not p or p.dead or p.changingPost
		or p.model:GetAttribute("OnFire") then return end
	local origin = t and self.originCF:PointToWorldSpace(t.axle) or p:worldCF().Position
	local point = Vector3.new(center.X, origin.Y + 6, center.Z)
	if t and not Combat.turn(t, dt, self.originCF:PointToObjectSpace(point)) then return end
	if self.age < (self.nextWarning or 0) then return end
	self.nextWarning = self.age + profile.interval
	self.warnings = (self.warnings or 0) + 1
	if self.warnings >= profile.rounds then self.departAt = self.age + profile.departDelay end
	p.lastShotAt = os.clock()
	p.model:SetAttribute("ShotsFired", self.warnings)
	if t then origin = self.originCF:PointToWorldSpace(t.muzzle) end
	pcall(function()
		require(ReplicatedStorage.MuzzleFX).burst(origin, (point-origin).Unit, {scale=.5, smoke=false})
		require(ReplicatedStorage.CombatSounds).play("mgShot", origin)
	end)
end

function Boat:update(dt)
	self.age += dt
	self.t += dt

	local raft = raftModel()
	if not raft then return false end
	local center = raftCenter(raft)

	local dist = flat(center - self.originCF.Position).Magnitude
	-- GetRaftRadius возвращает половину большей стороны AABB. В круг хода
	-- должны попасть и углы, даже пока кэш габаритов обновляется при повороте.
	local radius = _G.GetRaftRadius and _G.GetRaftRadius()
	local raftRad = radius and radius * math.sqrt(2) or 20
	local hull = self.folder.PrimaryPart
	if self.turret then
		self.neighbours = self.neighbours or {}
		table.clear(self.neighbours)
		for _, other in activeBoats do
			if other ~= self then table.insert(self.neighbours, other) end
		end
		for _, ally in _G.AllyBoatPatrol or {} do
			if ally.folder.Parent then table.insert(self.neighbours, ally) end
		end
	end
	local speed = self:course(dt, center, raftFront(raft), raftRad, _G.IslandPositions, hull and hull.Position)

	-- ═══ НАЛЁТ: ОГОНЬ ПО ПЛОТУ ═══
	if self.warning then
		self:warningPass(dt, center, dist)
	elseif self.raid and self.phase == "ESCORT" and dist < self:passOffset() + RAID_FIRE_GAP then
		local aimRadius = (radius or 14) * 0.6
		for _, p in ipairs(self.crew) do
			if not p.post.fixed and not p.dead and not p.fall and not p.aiming and not p.model:GetAttribute("OnFire")
				and p.model:GetAttribute("CombatPriority") ~= "CANNONBALL" then
				p.raftShotIn = (p.raftShotIn or math.random() * RAID_SHOT_EVERY) - dt
				if p.raftShotIn <= 0 then
					p.raftShotIn = RAID_SHOT_EVERY * (0.8 + math.random() * 0.4)
					local a = math.random() * math.pi * 2
					p:shootRaft(center + Vector3.new(math.cos(a), 0, math.sin(a)) * aimRadius * math.random(),
						RAID_SHOT_DAMAGE * self.raid.dmgMult)
				end
			end
		end
	end

	local protected = self.phase == "DERELICT" and Civilian.protected(self.civilian, os.clock())
	local grace = self.phase == "DERELICT" and self.civilian and self.age-(self.derelictAt or self.age)<45
	local floodDepth,floodRoll,floodPitch,speedFactor=RaiderCombat.flood(self,(protected or grace) and 0 or dt)
	local newPos = self:advance(speed * speedFactor * (self.folder:GetAttribute("GunSpeed") or 1), dt)

	-- волна: вертикальная качка, крен и небольшой дифферент — чисто визуально
	local heave = math.sin(self.t * 1.15) * 0.9 + math.sin(self.t * 0.47) * 0.5
	-- У боевого катера палуба всего в 1,5 студа над водой: полная качка топила настил.
	if self.turret then heave = heave * 0.4 + 0.35 end
	local roll  = math.rad(math.sin(self.t * 0.83) * 3.2)
	local pitch = math.rad(math.sin(self.t * 1.31) * 1.4)

	-- брошенный катер: постояв DERELICT_SINK секунд, кренится и уходит под воду
	local sunk = 0
	if self.phase == "DERELICT" then
		if protected then self.derelictAt = math.max(self.derelictAt, self.age-DERELICT_SINK+1) end
		local t = self.age - (self.derelictAt or self.age) - DERELICT_SINK
		if t > 0 then
			self:markSunk()
			local k = math.min(t / SINK_TIME, 1)
			sunk = k * SINK_DEPTH
			roll += math.rad(22) * k
			pitch += math.rad(9) * k
		end
	elseif self.phase == "WRECK" then
		-- подбитый: горит на плаву WRECK_SINK_DELAY, потом крен набирается быстро,
		-- а погружение ускоряется (как в тестовом месте ExplosionVFX)
		local t = self.age - (self.wreckAt or self.age) - WRECK_SINK_DELAY
		if t > 0 then
			local k = math.min(t / WRECK_SINK_TIME, 1)
			local tilt = 1 - (1 - k) ^ 2
			sunk = (k ^ 1.7) * SINK_DEPTH
			roll += (self.wreckRoll or 0) * tilt
			pitch += (self.wreckPitch or 0) * tilt
		end
	end

	local p = Vector3.new(newPos.X, self.waterY + heave - sunk - floodDepth, newPos.Z)
	self.originCF = CFrame.lookAt(p, p + self.heading) * CFrame.Angles(pitch+floodPitch, 0, roll+floodRoll)
	if floodDepth > 24 then
		self:markSunk()
		return false
	end

	if self.turret and not self.warning then self:aimTurret(dt, raft) end
	self:place(dt)
	if self.turret and not self.warning then self:fireTurret(raft) end
	for _, pirate in ipairs(self.crew) do
		pirate:update(dt)
	end
	if self.civilian then self:updateCivilian(dt) end

	-- Брошенный катер живёт по своему таймеру: ни расстояние до плота, ни общая
	-- страховка его не трогают — иначе он мог бы исчезнуть под игроком, который
	-- пришёл забирать припасы.
	if self.phase == "DERELICT" or self.phase == "WRECK" then
		return sunk < SINK_DEPTH
	end
	-- Игрок стоит на палубе (обыскивает груз) — катер под ним не исчезает, чем бы
	-- ни закончилось дело с дистанцией до плота.
	for _, plr in ipairs(Players:GetPlayers()) do
		local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if hrp and (hrp.Position - self.originCF.Position).Magnitude < 60 then
			return true
		end
	end
	-- Остальные убираем, только когда катер УЖЕ уходит: пока он идёт к плоту или
	-- висит у борта, таймеры его съедать не должны.
	if self.age > RUN_TIMEOUT then return false end
	if self.phase == "LEAVE" and dist > DESPAWN_DIST then return false end
	if not self.aggro and dist > DESPAWN_DIST * 1.6 then return false end
	return true
end

function Boat:destroy()
	for _, p in self.crew do Fire.cancel(p) end
	self.folder:Destroy()
end

-- ═══════════════════════ спавн ═══════════════════════
-- opts.test — режим кнопки: катер выходит РОВНО ПЕРЕД НОСОМ плота и близко, чтобы
-- экипаж было видно сразу, а не через полминуты хода с горизонта.
local function countOfType(spec)
	local n = 0
	for _, b in ipairs(activeBoats) do
		if b.spec == spec and not b.raid then n += 1 end -- налёт не занимает место дневного катера
	end
	return n
end

local function spawnBoat(spec, opts)
	opts = opts or {}
	local raft = raftModel()
	if not raft then return nil, "плот ещё не готов" end
	if not opts.raid and countOfType(spec) >= MAX_ACTIVE then
		if not opts.test then return nil, spec.ru .. " уже в море" end
		-- по кнопке всегда должен приходить НОВЫЙ катер, иначе второй тест подряд
		-- молча ничего не делает
		for i = #activeBoats, 1, -1 do
			if activeBoats[i].spec == spec and not activeBoats[i].raid then
				activeBoats[i]:destroy()
				table.remove(activeBoats, i)
			end
		end
	end

	local dist = opts.test and TEST_SPAWN_DIST or SPAWN_DIST
	local center = raftCenter(raft)
	-- тест — строго по носу плота; штатный спавн — в случайной точке переднего сектора
	local dir = opts.test and raftFront(raft)
		or rotateY(raftFront(raft), (math.random() * 2 - 1) * FRONT_ARC)
	if opts.raid and typeof(opts.raid.dir) == "Vector3" and flat(opts.raid.dir).Magnitude > 0.05 then
		dir = rotateY(flat(opts.raid.dir).Unit, (math.random() * 2 - 1) * 0.35) -- из грозовой тучи
	end

	-- спавним над чистой водой (мимо островов), как остальные морские события
	local spawnXZ = center + dir * dist
	local ok, WaterSpawn = pcall(function()
		return require(ReplicatedStorage:WaitForChild("WaterSpawn", 3))
	end)
	if ok and WaterSpawn then
		local p = WaterSpawn.pick(center, dir, dist, center.Y + 90, { raft })
		if p then spawnXZ = p end
	end

	-- WaterSpawn проверяет центр. Борт тоже должен поместиться на воде.
	local half = spec.level and 18 or math.ceil(spec.lenM * DEFAULT_SCALE * .5) + 2
	local function fits(pos)
		if opts.raid then
			for _, other in activeBoats do
				if flat(pos-other.originCF.Position).Magnitude < half+other.halfHull+3 then return false end
			end
		end
		for _, island in ipairs(_G.IslandPositions or {}) do
			if flat(pos - island.center).Magnitude < (island.radius or 0) + half then return false end
		end
		return true
	end
	if not fits(spawnXZ) then
		for i = 1, 8 do
			local alt = rotateY(dir, math.rad(opts.raid and math.ceil(i/2)*15*(i%2 == 0 and -1 or 1) or 45*i))
			local p = ok and WaterSpawn and WaterSpawn.pick(center, alt, dist, center.Y + 90, { raft })
			if p and fits(p) then spawnXZ = p break end
		end
		if not fits(spawnXZ) then return nil, "у берега нет места для катера" end
	end
	local waterY = waterSurfaceAt(spawnXZ.X, spawnXZ.Z, center.Y, { raft })
	local heading = flat(center - spawnXZ)
	heading = (heading.Magnitude > 1e-3) and heading.Unit or Vector3.new(0, 0, -1)

	local boat = Boat.new(spec, spawnXZ, waterY, heading, opts.raid)
	if opts.convoy then
		Workspace:SetAttribute("PlanConvoyMissing", not boat or boat.cargoLeft == 0)
		if boat then boat.convoy = true end
	end
	if not boat then return nil, "нет модели катера (" .. spec.ru .. ")" end
	if opts.raid then
		local hpMult = opts.raid.hpMult or 1
		boat.raid = opts.raid
		boat.raid.dmgMult = (opts.raid.dmgMult or 1) * boat.storm
		if not spec.level then
			for _, p in ipairs(boat.crew) do
				p.hum.MaxHealth *= hpMult
				p.hum.Health = p.hum.MaxHealth
			end
		end
		if boat.hullHP and not spec.level then
			boat.hullHP *= hpMult
			boat.hullMax = boat.hullHP
			boat.folder:SetAttribute("HullHP", boat.hullHP)
			boat.folder:SetAttribute("HullMaxHP", boat.hullHP)
		end
		boat.folder:SetAttribute("RaidGoal", Combat.raidGoal(boat))
		boat:engage("ночной налёт")
	end
	table.insert(activeBoats, boat)
	dbg(("%s вышел в %d студах %s"):format(spec.ru, dist,
		opts.test and "по носу (тест)" or "от плота"))
	return boat
end

-- кнопки «(тест)» в настройках
local function patrolSpec()
 return findBoatTemplate(TYPES.RaiderL0) and TYPES.RaiderL0 or TYPES.Patrol
end
_G.SpawnPirateRaiderL0 = function(opts)
 local boat,why=spawnBoat(TYPES.RaiderL0,opts)
 return boat~=nil,why
end
_G.SpawnPatrolBoat = function(opts)
 local boat, why = spawnBoat(patrolSpec(), opts)
	return boat ~= nil, why
end
-- боевой катер ночной волны: возвращает модель, WaveDirector ведёт по ней счёт врагов
_G.SpawnRaidBoat = function(dir, hpMult, dmgMult, onBoarder, level, profile, carrier, ammo)
	local active = 0
	for _, other in activeBoats do
		if other.raid and not other.folder:GetAttribute("RaidOver") then active += 1 end
	end
	if active >= 3 then return nil, "лимит катеров налёта" end
	local spec = level and TYPES["CombatL"..level]
	if spec and not findBoatTemplate(spec) then
		warnOnce("combat_missing", "нет модели в ServerStorage.PirateCombatBoats, выходит патрульный катер")
		spec = nil
	end
	if spec and not profile then profile = {crewHP=40, rounds=4, pause=2, damage=3} end
	local boat, why = spawnBoat(spec or patrolSpec(), { raid = { dir = dir, hpMult = hpMult,
		dmgMult = dmgMult, onBoarder = RaidRules.BOARDING and onBoarder or nil,
		profile = profile, carrier = carrier, ammo = ammo } })
	if not boat then return nil, why end
	if not RaidRules.BOARDING then return boat.folder end
	return boat.folder, nil, function()
		local center = boat:center()
		if center then return Combat.launch(boat, center) end
	end
end
-- рассвет или возрождение плота: катера налёта отворачивают и уходят за горизонт
_G.DismissRaidBoats = function()
	local raft = raftModel()
	for _, b in ipairs(activeBoats) do
		if b.raid and b.phase ~= "DERELICT" and b.phase ~= "WRECK" then
			b:dismiss(raft and raftCenter(raft))
		end
	end
end
-- Команды съёмки вызываются только с сервера. Принудительная поза не даёт наград.
_G.SpawnWorkerBoat = function(id)
	if id ~= "Cargo" and id ~= "Patrol" and id ~= "RaiderL0" and id ~= "CombatL3" then return nil end
	local raid = id == "CombatL3" and {profile = {crewHP=40, rounds=4, pause=2, damage=3}} or nil
	local boat, why = spawnBoat(TYPES[id], {test=true, raid=raid})
	return boat and boat.folder, why
end
_G.BoatWorker = function(id, state)
	for i = #activeBoats,1,-1 do
		local b = activeBoats[i]
		if b.spec.id == id and b.civilian and not b.civilian.embedded and not b.civilian.freed then
			if state and b.civilian.brain then b.civilian.brain.forced = nil end
			b.civilian.force = state
			b.civilian.nextThink = 0
			return b.civilian.model
		end
	end
end

_G.SpawnCargoBoat = function(opts)
	local boat, why = spawnBoat(TYPES.Cargo, opts)
	return boat ~= nil, why
end

-- 0→1 по ходу дня (ClockTime 6→18), nil ночью. Та же формула, что у WaveDirector:
-- расписание катеров и время подъёма тумана должны считаться одинаково.
local function dayProgress()
	local t = Lighting.ClockTime
	if t >= 6 and t < 18 then return (t - 6) / 12 end
	return nil
end

-- РАСПИСАНИЕ: раз в двое суток, в 40% дня. Привязка к номеру дня, а не к таймеру,
-- нужна, чтобы первая встреча случилась гарантированно в первый же день и до
-- тумана, а не «когда-нибудь через 2-8 минут после старта сервера».
task.spawn(function()
	local dayValue = ReplicatedStorage:WaitForChild("DayCount", 20)
	if not dayValue then
		warnOnce("no_daycount", "ReplicatedStorage.DayCount не найден (DayNightCircle не загружен?) — расписание катеров работать не будет")
		return
	end
	local lastDay = 0
	while true do
		task.wait(2)
		local day = dayValue.Value
		local p = dayProgress()
		-- Пока ждут конвой, даём попытку каждый день, в том числе на 11-й.
		-- Если место занято прошлым катером, повторяем после его ухода.
		local convoy = day >= 11 and _G.IsPlanQuestOpen and _G.IsPlanQuestOpen("plan_convoy")
		if p and day ~= lastDay and day >= SPAWN_FIRST_DAY
			and (convoy or (day - SPAWN_FIRST_DAY) % SPAWN_EVERY_DAYS == 0)
			and p >= SPAWN_AT_DAY_FRACTION and raftModel() then
			local spec = TYPES.Cargo
			if not convoy and day >= PATROL_FROM_DAY and math.random() < PATROL_CHANCE then
				spec = patrolSpec()
			end
			local boat, why = spawnBoat(spec, { convoy = convoy })
			if boat or not convoy then lastDay = day end
			dbg(("расписание: день %d, %.0f%% дня → %s%s"):format(
				day, p * 100, spec.ru, boat and "" or (" не вышел (" .. tostring(why) .. ")")))
		end
	end
end)

RunService.Heartbeat:Connect(function(dt)
	for i = #activeBoats, 1, -1 do
		local boat = activeBoats[i]
		local ok, alive = pcall(boat.update, boat, math.min(dt, 0.1))
		if not ok then
			warnOnce("update_err", "ошибка хода катера: " .. tostring(alive))
			alive = false
		end
		if not alive then
			boat:destroy()
			table.remove(activeBoats, i)
			dbg("катер ушёл")
		end
	end
end)

-- РЕАКЦИЯ ЭКИПАЖА НА ВНЕШНЕЕ СОБЫТИЕ (сейчас — огнемёт).
-- Экипаж катера анимируется своим проигрывателем, а не атрибутами Clip, как
-- гарнизон острова: чтобы огнемёт мог заставить их шарахнуться, отдаём наружу
-- один вход. Клип берётся из тех же PirateCrewClips, поэтому имена общие.
_G.PirateBoatReact = function(model, clipName, loopLike)
	if typeof(model) ~= "Instance" or typeof(clipName) ~= "string" then return false end
	for _, boat in ipairs(activeBoats) do
		for _, pirate in ipairs(boat.crew or {}) do
			if pirate.model == model then
				if pirate.dead then return false end
				-- держим клип за собой на его длину: лупы (горение) держим чуть
				-- дольше, чем период перевыдачи, чтобы не было провалов в idle
				local clip = CLIPS and CLIPS[clipName]
				local hold = clip and (clip.loop and 0.9 or clip.length) or 1
				pirate.reactUntil = os.clock() + hold
				pirate:play(clipName, 0.1, true)
				return true
			end
		end
	end
	return false
end

-- ПРЫЖОК ЗА БОРТ.
-- Горящему на катере бежать некуда — воды вокруг сколько угодно, но она за
-- бортом. Он сигает в море сам: снимаем его с довольствия катера (иначе тот
-- продолжит ставить модель на палубу каждый кадр), отдаём тело физике и толкаем
-- по дуге в сторону от борта. Дальше им занимается SwimmingPirate.
_G.PirateBoatOverboard = function(model)
	if not RaidRules.BOARDING then return false end
	if typeof(model) ~= "Instance" then return false end
	for _, boat in ipairs(activeBoats) do
		for i, pirate in ipairs(boat.crew or {}) do
			if pirate.model == model then
				if pirate.dead or not _G.SwimBoarderFrom then return false end
				local hum = pirate.hum
				local hrp = hum.RootPart or model:FindFirstChild("HumanoidRootPart", true)
				if not hrp or not _G.SwimBoarderFrom(model, boat.spec.drop) then return false end
				pirate.healthConn:Disconnect()
				if boat.raid and boat.raid.onBoarder then boat.raid.onBoarder(model) end
				-- Из экипажа он выходит, а значит Pirate:update (и с ним слежка) больше
				-- не крутится: переводим бар в режим здоровья прямо сейчас, иначе он
				-- застынет на шкале слежки навсегда.
				pirate:reveal()
				pirate.overboard = true
				pirate:hideAim()
				table.remove(boat.crew, i)     -- катер больше им не управляет

				-- Прочь от катера: наружу по борту и вверх. Сторону берём по знаку
				-- его места относительно оси корпуса — так он сигает через
				-- ближний борт, а не сквозь надстройку.
				local relX = boat.originCF and boat.originCF:PointToObjectSpace(hrp.Position).X or 1
				local away = (boat.originCF and boat.originCF.RightVector or hrp.CFrame.RightVector)
					* ((relX >= 0) and 1 or -1)

				-- пометка для клиентского проигрывателя поз: он анимирует одиночек
				-- вне острова только по ней (см. PirateIslandAnim)
				model:SetAttribute("CrewAnim", true)
				model:SetAttribute("Clip", "Fire_Shake")
				model:SetAttribute("ClipT", Workspace:GetServerTimeNow())

				model.Parent = Workspace
				for _, d in ipairs(model:GetDescendants()) do
					-- парт HP-борда заякорен намеренно: его ставит клиент над головой,
					-- сорванный с якоря он просто улетит вместе с прыжком
					if d:IsA("BasePart") and d.Name ~= "PirateHP" then
						d.Anchored = false
						d.CanCollide = (d == hrp)
					end
				end
				hum.PlatformStand = false
				hrp.AssemblyLinearVelocity = away * 26 + Vector3.new(0, 34, 0)

				dbg("горящий охранник прыгнул за борт")
				return true
			end
		end
	end
	return false
end

print("[Патруль] PiratePatrolBoat готов")
