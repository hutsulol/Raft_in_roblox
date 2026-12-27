-- PoisonStationWreck (ModuleScript, ServerScriptService)
-- ЯДОВИТАЯ СТАНЦИЯ: ВТОРОЙ СПОСОБ ОСТАНОВИТЬ — ВЗОРВАТЬ.
--
-- Способ 1 (как и было): подойти и выключить ProximityPrompt «DisableStation».
-- Способ 2: расстрелять станцию. Снаряды Bullet_Cannon ловит RaiderCombat
-- (та же «цель только с корпусом», что у катеров): пушка на плоту, ручная пушка
-- или долго — револьвер. Прочность кончилась →
--   • цепочка взрывов: ближайшая к выстрелу бочка → вторая бочка → бак/бункер;
--   • разрушение: верхняя лестница, площадки, перила, бункер, манометры и вентиль
--     срываются и разлетаются, потом замирают обломками (трубы не трогаем — на
--     них держатся эффекты потока станции);
--   • станция горит и дымит BURN_TIME секунд;
--   • станция ВЫКЛЮЧЕНА тем же атрибутом PoisonStationDisabled, что и вручную:
--     яд, загрязнение и подсказка гаснут штатной логикой PoisonStationOperation.
--     Дополнительно PoisonStationDestroyed = true — чтобы сюжет/квесты могли
--     отличить «выключил» от «взорвал».
-- Визуал и звук рисуют клиенты (ExplosionVFX через BoatWreck.blast / burn).

local RaiderCombat = require(game:GetService("ReplicatedStorage"):WaitForChild("RaiderCombat"))
local BoatWreck = require(script.Parent:WaitForChild("BoatWreck"))

local Wreck = {}

-- ── тюнинг ──
local STATION_HP = 300 -- пушка (×1) 3 выстрела, ручная пушка (×1/3) 9, револьвер (×1/5) 30
local CANNON_DMG = 100 -- × DmgMult снаряда
local BULLET_DMG = 50 -- × DmgMult пули (NoExplode)
local CHAIN_GAP = 0.45 -- секунды между взрывами цепочки
local BURN_TIME = 25 -- сколько горит после взрыва
local SETTLE_TIME = 6 -- через сколько обломки замирают
local BLAST_SIZE = 18 -- размер взрыва (studs) для станции

-- что срывает взрывом (по началу имени детали)
local BREAKABLE = {
	"Upper_", "Lower_Handrail", "Lower_Midrail", "Lower_RailingPost", "Lower_Stringer", "Lower_Treads",
	"Hopper", "Landing", "TurnLanding", "LoadingDeck", "Gauge", "Handwheel", "Valve", "ExistingValve",
	"ReductionGear", "RightManifold", "PumpBarrel", "Cylinder",
}
-- что НЕ трогаем никогда: на этом держатся эффекты потока / геометрия станции
local KEEP = { "MetalCoupling", "PipeCollider", "SightGlass", "GlassShell", "MainBarrel" }

local function startsWithAny(name: string, list: { string }): boolean
	for _, p in list do
		if string.sub(name, 1, #p) == p then
			return true
		end
	end
	return false
end

local function findPart(model: Instance, prefix: string): BasePart?
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and string.sub(d.Name, 1, #prefix) == prefix then
			return d
		end
	end
	return nil
end

-- точки цепочки: ближайшая к выстрелу «бочка/топливо», потом остальные, в конце верх
local function chainPoints(model: Model, shot: Vector3): { { pos: Vector3, part: BasePart? } }
	local hot = BoatWreck.findHotspots(model, nil)
	table.sort(hot, function(a, b)
		return (a.pos - shot).Magnitude < (b.pos - shot).Magnitude
	end)
	local list = {}
	for _, h in hot do
		local far = true
		for _, q in list do
			if (q.pos - h.pos).Magnitude < 4 then
				far = false
			end
		end
		if far and #list < 2 then
			-- MainBarrel не прячем (это корпус станции), PumpBarrel — исчезает
			local blown = h.part and string.sub(h.part.Name, 1, 4) == "Pump" and h.part or nil
			table.insert(list, { pos = h.pos, part = blown })
		end
	end
	local top = findPart(model, "HopperLid") or findPart(model, "SightGlass")
	if top then
		table.insert(list, { pos = top.Position, part = nil })
	end
	if #list == 0 then
		table.insert(list, { pos = shot, part = nil })
	end
	return list
end

-- сорвать и раскидать ломающиеся детали рядом со взрывами
local function collapse(model: Model, blasts: { Vector3 })
	local rng = Random.new()
	local moved = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.99 and startsWithAny(d.Name, BREAKABLE)
			and not startsWithAny(d.Name, KEEP) then
			local nearest, from = math.huge, blasts[1]
			for _, b in blasts do
				local dist = (d.Position - b).Magnitude
				if dist < nearest then
					nearest, from = dist, b
				end
			end
			if nearest < BLAST_SIZE * 1.1 then
				for _, j in d:GetJoints() do
					if j:IsA("WeldConstraint") or j:IsA("Weld") or j:IsA("Motor6D") or j:IsA("ManualWeld") then
						j:Destroy()
					end
				end
				d.Anchored = false
				d.CanCollide = true
				local away = d.Position - from
				away = (away.Magnitude > 0.1 and away.Unit or rng:NextUnitVector())
				local power = (1 - nearest / (BLAST_SIZE * 1.1)) * 45 + 10
				d.AssemblyLinearVelocity = (away + Vector3.new(0, 0.8, 0)).Unit * power
				d.AssemblyAngularVelocity = rng:NextUnitVector() * rng:NextNumber(3, 9)
				table.insert(moved, d)
			end
		end
	end
	-- через SETTLE_TIME обломки замирают там, где упали (развалины остаются)
	task.delay(SETTLE_TIME, function()
		for _, p in moved do
			if p.Parent then
				p.Anchored = true
			end
		end
	end)
	return #moved
end

-- взрыв станции (публично: можно вызвать из теста / сюжета)
function Wreck.destroy(model: Model, shot: Vector3, player: Player?)
	if model:GetAttribute("PoisonStationDestroyed") then
		return
	end
	model:SetAttribute("PoisonStationDestroyed", true)
	model:SetAttribute("PoisonDestroyedByUserId", player and player.UserId or 0)
	-- яд и поток гасит штатная логика: тот же флаг, что у ручного выключения
	if model:GetAttribute("PoisonStationDisabled") ~= true then
		model:SetAttribute("PoisonStationDisabled", true)
		model:SetAttribute("PoisonDisabledByUserId", player and player.UserId or 0)
	end
	model:SetAttribute("PoisonHasSubstance", false) -- содержимое выплеснуло

	local points = chainPoints(model, shot)
	local blasts = {}
	for i, pt in points do
		table.insert(blasts, pt.pos)
		task.delay((i - 1) * CHAIN_GAP, function()
			if not model.Parent then
				return
			end
			local S = if i == 1 then BLAST_SIZE else BLAST_SIZE * 0.75
			BoatWreck.blast(pt.pos + Vector3.new(0, 1, 0), S, model, pt.part)
			if i == 1 then
				-- конструкция рушится от первого же взрыва
				collapse(model, blasts)
			end
		end)
	end
	-- горение по всем точкам цепочки; serverSinks + sinkTime 0 = стоит на месте
	task.delay(0.2, function()
		if model.Parent then
			BoatWreck.burn(model, blasts, BLAST_SIZE, BURN_TIME, 0)
		end
	end)
end

-- Подключить станцию к прицелу RaiderCombat. Вызывает PoisonStationOperation.bind.
function Wreck.attach(model: Model)
	if model:GetAttribute("PoisonStationDestroyed") then
		return
	end
	local target = { folder = model, hp = model:GetAttribute("StationHP") or STATION_HP }
	model:SetAttribute("StationMaxHP", STATION_HP)
	model:SetAttribute("StationHP", target.hp)
	function target.hullHit(self, pos: Vector3, mult: number?, bullet: boolean?, player: Player?)
		if model:GetAttribute("PoisonStationDestroyed") then
			return
		end
		local dmg = (bullet and BULLET_DMG or CANNON_DMG) * math.clamp(mult or 1, 0.05, 10)
		self.hp = math.max(0, self.hp - dmg)
		model:SetAttribute("StationHP", self.hp)
		if self.hp <= 0 then
			Wreck.destroy(model, pos, player)
		end
	end
	RaiderCombat.registerHull(target)
end

return Wreck
