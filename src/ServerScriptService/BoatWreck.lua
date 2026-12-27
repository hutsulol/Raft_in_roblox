-- BoatWreck (ModuleScript, ServerScriptService)
-- ПОДБИТЫЙ КАТЕР: куда рвануть и что разослать клиентам.
--
-- Сервер решает только «где взрыв и где очаги» и рассылает это всем клиентам.
-- Сам эффект (огненный шар, обломки из деталей катера, обугливание, огонь, дым,
-- звуки) рисует каждый клиент локально модулем ReplicatedStorage.ExplosionVFX
-- (StarterPlayerScripts.ExplosionClient). Затопление считает PiratePatrolBoat
-- (фаза WRECK), как и обычный ход катера.
--
-- ВЗРЫВООПАСНЫЕ УЗЛЫ: взрыв не в точке попадания, а в ближайшем к ней узле,
-- который логично может рвануть:
--   1) ручная разметка (приоритет): деталь/Attachment с атрибутом
--      ExplosionHotspot = true или с именем Pt_Explode*;
--   2) детали по имени: fuel / canister / barrel / tank / oil / engine / motor
--      (у грузового это Cargo_Fuel и Cargo_Barrel_A/B);
--   3) двигатель, если отдельной детали мотора нет: точка на корме (stern).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoatWreck = {}

local function ensureRemote(name: string): RemoteEvent
	local r = ReplicatedStorage:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = ReplicatedStorage
	end
	return r :: RemoteEvent
end

local playEvent = ensureRemote("ExplosionPlay")
local burnEvent = ensureRemote("ExplosionBurn")

type Hotspot = { pos: Vector3, part: BasePart?, kind: string }

local HOT_WORDS = { "fuel", "canister", "barrel", "tank", "oil", "engine", "motor" }

local function hotKind(name: string): string?
	local n = string.lower(name)
	for _, w in HOT_WORDS do
		if string.find(n, w, 1, true) then
			return w
		end
	end
	return nil
end

local function isCrew(inst: Instance, root: Instance): boolean
	local node = inst.Parent
	while node and node ~= root do
		if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then
			return true
		end
		node = node.Parent
	end
	return false
end

-- stern: мировая точка кормы (у мотора), если её знает вызывающий
function BoatWreck.findHotspots(model: Instance, stern: Vector3?): { Hotspot }
	local manual, named = {}, {}
	for _, d in model:GetDescendants() do
		local marked = d:GetAttribute("ExplosionHotspot") == true or string.sub(d.Name, 1, 10) == "Pt_Explode"
		if marked and d:IsA("BasePart") then
			table.insert(manual, { pos = d.Position, part = nil, kind = "marker" })
		elseif marked and d:IsA("Attachment") then
			table.insert(manual, { pos = d.WorldPosition, part = nil, kind = "marker" })
		elseif d:IsA("BasePart") and d.Transparency < 0.95 and not isCrew(d, model) then
			local k = hotKind(d.Name)
			if k then
				table.insert(named, { pos = d.Position, part = d, kind = k })
			end
		end
	end
	if #manual > 0 then
		return manual
	end
	local hasEngine = false
	for _, h in named do
		if h.kind == "engine" or h.kind == "motor" then
			hasEngine = true
		end
	end
	if not hasEngine and stern then
		table.insert(named, { pos = stern, part = nil, kind = "engine" })
	end
	return named
end

-- Один взрыв у всех клиентов. sourceModel — чьи детали летят обломками и
-- обугливаются; blownPart — деталь, которая исчезает во вспышке.
function BoatWreck.blast(pos: Vector3, S: number, sourceModel: Instance?, blownPart: BasePart?)
	playEvent:FireAllClients(pos, S, sourceModel, blownPart)
end

-- Горение у всех клиентов: огонь/дым/угольки + звуки в точках points.
-- serverSinks = true: клиент НЕ двигает модель сам (катер топит сервер,
-- станция стоит на месте); при sinkTime > 0 клиент озвучивает затопление.
function BoatWreck.burn(model: Instance, points: { Vector3 }, S: number, sinkDelay: number, sinkTime: number)
	burnEvent:FireAllClients(model, points, S, sinkDelay, sinkTime, true)
end

-- Разослать взрыв + горение подбитого катера.
--   model     — папка/модель катера (вся, с экипажем — экипаж отфильтруется)
--   shotPos   — куда попал снаряд
--   stern     — мировая точка кормы (двигатель)
--   sinkDelay — через сколько катер начнёт тонуть (горит на плаву)
--   sinkTime  — сколько тонет (огонь горит до конца затопления)
-- Возвращает точку взрыва.
function BoatWreck.explode(model: Model, shotPos: Vector3, stern: Vector3?, sinkDelay: number, sinkTime: number): Vector3
	local _, size = model:GetBoundingBox()
	local S = math.clamp(math.max(size.X, size.Z) * 0.4, 10, 22)

	local hotspots = BoatWreck.findHotspots(model, stern)
	table.sort(hotspots, function(a, b)
		return (a.pos - shotPos).Magnitude < (b.pos - shotPos).Magnitude
	end)
	local main = hotspots[1]
	local blast = if main then main.pos else shotPos

	-- очаги: сам узел + соседние узлы (огонь перекидывается), максимум 3
	local points = { blast }
	for i = 2, #hotspots do
		if #points >= 3 then
			break
		end
		local p = hotspots[i].pos
		local far = true
		for _, q in points do
			if (p - q).Magnitude < S * 0.35 then
				far = false
			end
		end
		if far then
			table.insert(points, p)
		end
	end
	if #points < 2 and (shotPos - blast).Magnitude > S * 0.35 then
		table.insert(points, shotPos)
	end

	-- взорвавшаяся бочка/канистра исчезает (у клиентов)
	playEvent:FireAllClients(blast + Vector3.new(0, S * 0.08, 0), S, model, if main then main.part else nil)
	-- serverSinks = true: катер топит сервер, клиенты только жгут и озвучивают
	burnEvent:FireAllClients(model, points, S, sinkDelay, sinkTime, true)
	return blast
end

return BoatWreck
