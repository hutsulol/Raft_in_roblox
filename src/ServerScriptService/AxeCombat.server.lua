-- AxeCombat.server.lua
-- Боевой топор (Tool "Axe"). Обслуживается СНАРУЖИ тула (как RevolverServer): Rojo плохо
-- «усыновляет» тулы, добавленные в Studio, поэтому внутрь ничего не кладём — скрипты-
-- заглушки внутри тула можно удалить. Анимации играет клиент (AxeClient), сервер только
-- валидирует замах и раздаёт урон.
--
-- Урон: атрибут Damage на туле, или IntValue/NumberValue "damage" внутри тула, иначе 15.
-- Цели: любые Humanoid в конусе перед игроком, КРОМЕ игроков и дружественных НПС
-- (RaftFriendly-атрибут, дайвер/механик/корсары/животные).

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AxeTools = require(ReplicatedStorage:WaitForChild("AxeTools"))
local WeaponUse = require(script.Parent:WaitForChild("WeaponUse"))

local RANGE      = 8     -- дальность удара (студы)
local ARC_DOT    = 0.35  -- конус: dot(взгляд, направление на цель) больше этого = в дуге
-- КД чуть больше задержки попадания: при 0.55 быстрые клики успевали засчитать
-- второй удар до того, как доигрывался замах первого — визуально один взмах, а
-- урона два. Те же числа продублированы в RaftDemolish (удар по постройкам).
local COOLDOWN   = 0.8   -- сек между ударами (клиент шлёт чаще — сервер режет)
local DEFAULT_DMG = 15

-- кого не бьём и как искать Humanoid — общее правило с острогой
local Targets = require(ReplicatedStorage:WaitForChild("CombatTargets"))

local swingRemote = ReplicatedStorage:FindFirstChild("AxeSwing")
if not swingRemote then
	swingRemote = Instance.new("RemoteEvent")
	swingRemote.Name = "AxeSwing"
	swingRemote.Parent = ReplicatedStorage
end

-- Список топоров общий на весь проект (ReplicatedStorage.AxeTools): любой топор
-- оттуда бьёт этим же конусом, рубка деревьев у него своя (StoneAxe).
local function heldAxe(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return nil end
	return AxeTools.held(player)
end

local function axeDamage(tool)
	local attr = tonumber(tool:GetAttribute("Damage"))
	if attr then return attr end
	local v = tool:FindFirstChild("damage") or tool:FindFirstChild("Damage")
	if v and (v:IsA("IntValue") or v:IsA("NumberValue")) then return v.Value end
	return DEFAULT_DMG
end

local lastSwing = setmetatable({}, { __mode = "k" }) -- [player] = os.clock()

-- САМ УДАР: конус, урон, отдача. Вынесен в функцию, потому что у каменного
-- топора удар засчитывается с задержкой (см. ниже) — и конус надо мерить в
-- МОМЕНТ ПОПАДАНИЯ, по тому, где игрок и цели стоят сейчас, а не на замахе.
local function strike(player, tool)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local dmg = axeDamage(tool) * (_G.RebirthDamage and _G.RebirthDamage(player) or 1)
	local look = hrp.CFrame.LookVector

	-- все Humanoid-цели в радиусе, затем фильтр по конусу перед игроком
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local ray = Targets.meleeRay(char)
	local done = {}
	for _, part in ipairs(workspace:GetPartBoundsInRadius(hrp.Position, RANGE, params)) do
		local hum, model = Targets.hostile(part)
		if hum and not done[model] and Targets.visible(hrp.Position, part, model, ray) then
			done[model] = true
			local to = model:GetPivot().Position - hrp.Position
			local flat = Vector3.new(to.X, 0, to.Z)
			if flat.Magnitude < 2 or flat.Unit:Dot(Vector3.new(look.X, 0, look.Z).Unit) > ARC_DOT then
				model:SetAttribute("LastHitBy", player.UserId)   -- кто бил последним (IslandQuestSystem)
				hum:TakeDamage(dmg)
				-- лёгкая отдача от удара (не для приваренных к плоту — их держит велд)
				local root = hum.RootPart or model.PrimaryPart
				-- AssemblyRootPart == root — цель свободное тело. Приваренную к чему-то
				-- (пиявка на бревне/сети) не толкаем: пинок ушёл бы всей сборке,
				-- вплоть до плота целиком.
				if root and not root.Anchored and root.AssemblyRootPart == root then
					local away = flat.Magnitude > 0.1 and flat.Unit or look
					root.AssemblyLinearVelocity = root.AssemblyLinearVelocity
						+ away * 8 + Vector3.new(0, 4, 0)
				end
			end
		end
	end
end

-- Задержка попадания — у ВСЕХ топоров, не только каменного: урон проходил в
-- первый же кадр, когда лезвие ещё за головой. Теперь удар засчитывается там,
-- где по анимации топор доходит до цели.
local HIT_DELAY = AxeTools.HIT_DELAY
-- замах видят и остальные игроки: клиент называет, какой из трёх сыграл
local CLIPS = { AxeChop = true, AxeSlash = true, AxeBack = true }
local motion = ReplicatedStorage:FindFirstChild("WeaponMotionPlay") or Instance.new("RemoteEvent")
motion.Name = "WeaponMotionPlay"
motion.Parent = ReplicatedStorage

swingRemote.OnServerEvent:Connect(function(player, clip, treeModel)
	local tool = heldAxe(player)
	if not tool then return end
	local now = os.clock()
	if lastSwing[player] and now - lastSwing[player] < COOLDOWN then return end
	local finishUse = WeaponUse.accept(tool)
	if not finishUse then return end
	lastSwing[player] = now
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then motion:FireClient(p, player, CLIPS[clip] and clip or "AxeChop") end
	end

	task.delay(HIT_DELAY, function()
		-- удар засчитываем, только если топор всё ещё в руках
		if player.Parent and heldAxe(player) == tool then
			strike(player, tool)
			if treeModel and _G.ChopTree then
				local ok, err = pcall(_G.ChopTree, player, treeModel)
				if not ok then warn("[Рубка] " .. tostring(err)) end
			end
		end
		finishUse()
	end)
end)

print("[AxeCombat] ready (Tool 'Axe': урон в конусе, анимации на клиенте)")
