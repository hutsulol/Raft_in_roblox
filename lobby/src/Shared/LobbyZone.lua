--------------------------------------------------------------------
-- LobbyZone.lua  (ReplicatedStorage, общий модуль)
-- ГДЕ ИМЕННО КОНЧАЕТСЯ ЗОНА ТЕЛЕПОРТА. Один ответ на всех: сервер решает
-- этим, кого держать в пати, клиент — когда показывать окно.
--
-- ⚠️ МЕРЯЕМ ПО АТТАЧМЕНТАМ РАМКИ, А НЕ ПО ОХВАТЫВАЮЩЕЙ КОРОБКЕ.
-- Светящаяся рамка на земле нарисована лучами (Beam) между аттачментами в
-- стенках Border — то есть аттачменты и есть её углы, с точностью до студа.
-- Раньше границу брали как border:GetBoundingBox(), и это давало сразу две
-- ошибки: коробка выравнена по осям мира (повёрнутая рамка попадала в неё
-- вместе с изрядным куском травы вокруг) и раздута по высоте всем, что в
-- модели есть — по логу 19.6 студа при плоской рамке. Игрок ориентируется по
-- жёлтой линии, значит и считать надо по ней: жалобу «стою снаружи, а меня
-- засчитало» подбором запасов не вылечить, если сама рамка измерена не та.
--
-- ⚠️ ОБЩИЙ МОДУЛЬ, А НЕ ДВЕ КОПИИ ФУНКЦИИ.
-- Проверка «внутри ли игрок» жила отдельно в LobbyServer и отдельно в
-- LobbyMainUI. Любое расхождение между ними — это мигающее окно: одна сторона
-- открывает, другая тем же кадром велит закрыть. Теперь мерка физически одна.
--------------------------------------------------------------------

local LobbyZone = {}

--[[ ⚠️ ЗАПАС ПО ВЫСОТЕ БОЛЬШОЙ, И ЭТО НЕ НЕБРЕЖНОСТЬ.
     Аттачменты лежат на уровне рамки, а HumanoidRootPart игрока — заметно
     выше пола; сама площадка вдобавок бывает утоплена в землю. По вертикали
     промахнуться легко, по горизонтали — нет, поэтому тесним только
     горизонталь. ]]
LobbyZone.MARGIN_Y = 30

local LOG = "[ЗонаЛобби]"

--[[ ⚠️ ВЫПУКЛАЯ ОБОЛОЧКА, А НЕ «СОЕДИНИТЬ АТТАЧМЕНТЫ ПО ПОРЯДКУ».
     Порядок аттачментов в дереве произвольный: как их создавали, так и лежат.
     Соединив их подряд, мы получили бы самопересекающуюся звезду вместо
     квадрата. Оболочка (обход Эндрю) строит контур по самим точкам и заодно
     выбрасывает дубликаты и точки на середине стороны, а их тут много: у
     каждой стенки свои Attachment0/Attachment1, и концы соседних стенок
     совпадают. Зоны выпуклые, для них оболочка — точный контур, не
     приближение. ]]
local function convexHull(pts)
	table.sort(pts, function(a, b)
		if a.X ~= b.X then return a.X < b.X end
		return a.Y < b.Y
	end)

	local function cross(o, a, b)
		return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
	end

	local lower = {}
	for _, p in ipairs(pts) do
		while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do
			table.remove(lower)
		end
		table.insert(lower, p)
	end

	local upper = {}
	for i = #pts, 1, -1 do
		local p = pts[i]
		while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 0 do
			table.remove(upper)
		end
		table.insert(upper, p)
	end

	table.remove(lower)   -- последняя точка нижней ветви = первая точка верхней
	table.remove(upper)
	for _, p in ipairs(upper) do table.insert(lower, p) end
	return lower
end

-- Готовим рёбра с внешними нормалями: по ним и считается, насколько игрок вне.
local function buildShape(verts, yMid, yHalf, from)
	if #verts < 3 then return nil end

	-- обход должен идти против часовой, иначе нормали смотрят внутрь
	local area = 0
	for i = 1, #verts do
		local a, b = verts[i], verts[i % #verts + 1]
		area += a.X * b.Y - b.X * a.Y
	end
	if area < 0 then
		local rev = {}
		for i = #verts, 1, -1 do table.insert(rev, verts[i]) end
		verts = rev
	end

	local edges = {}
	for i = 1, #verts do
		local a, b = verts[i], verts[i % #verts + 1]
		local d = b - a
		if d.Magnitude > 1e-4 then
			local n = Vector2.new(d.Y, -d.X).Unit   -- вправо от хода обхода = наружу
			table.insert(edges, { ax = a.X, az = a.Y, nx = n.X, nz = n.Y })
		end
	end
	if #edges < 3 then return nil end

	return { verts = verts, edges = edges, yMid = yMid, yHalf = yHalf, from = from }
end

local function shapeFromBox(cf, size, from)
	local hx, hz = size.X * 0.5, size.Z * 0.5
	local verts = {}
	for _, c in ipairs({ { hx, hz }, { -hx, hz }, { -hx, -hz }, { hx, -hz } }) do
		local p = (cf * CFrame.new(c[1], 0, c[2])).Position
		table.insert(verts, Vector2.new(p.X, p.Z))
	end
	return buildShape(verts, cf.Position.Y, size.Y * 0.5, from)
end

--[[ ⚠️ БЕРЁМ КОНЦЫ ЛУЧЕЙ, А НЕ ВСЕ АТТАЧМЕНТЫ ПОДРЯД.
     Аттачмент внутри Border — не обязательно угол рамки: там же могут висеть
     искры, указатели, крепления соседних лучей дорожки. Выпуклой оболочке
     достаточно ОДНОЙ лишней точки в стороне, чтобы зона выросла на всё
     расстояние до неё, и это ровно тот случай, когда игрок стоит явно снаружи,
     а сервер считает его внутри.
     Светящаяся линия — это Beam между двумя аттачментами. Значит спрашиваем у
     самих лучей, какие точки они соединяют: что нарисовано, то и есть граница.
     Если лучей внутри Border нет (рамку могли собрать иначе), откатываемся на
     все аттачменты — прежнее поведение лучше, чем никакого. ]]
local function borderPoints(border)
	--[[ ⚠️ ТРИ ПОПЫТКИ, ОТ САМОЙ ТОЧНОЙ К САМОЙ ГРУБОЙ.
	     Сначала концы лучей, лежащие ВНУТРИ Border, — это заведомо сама рамка.
	     Потом концы лучей вообще: луч может тянуться к аттачменту снаружи, и
	     это законно, но брать такие точки без нужды нельзя — выпуклой оболочке
	     хватит одной далёкой точки, чтобы зона выросла клином в её сторону.
	     И только если лучей нет совсем — все аттачменты подряд, как раньше. ]]
	local strict, loose, seen = {}, {}, {}
	for _, d in ipairs(border:GetDescendants()) do
		if d:IsA("Beam") then
			for _, a in ipairs({ d.Attachment0, d.Attachment1 }) do
				if a and a:IsA("Attachment") and not seen[a] then
					seen[a] = true
					table.insert(loose, a)
					if a:IsDescendantOf(border) then table.insert(strict, a) end
				end
			end
		end
	end
	if #strict >= 3 then return strict, "лучам рамки" end
	if #loose >= 3 then return loose, "лучам рамки (с внешними концами)" end

	local all = {}
	for _, d in ipairs(border:GetDescendants()) do
		if d:IsA("Attachment") then table.insert(all, d) end
	end
	return all, "аттачментам"
end

local function shapeFromAttachments(border)
	local found, from = borderPoints(border)
	if #found < 3 then return nil end

	local pts, minY, maxY = {}, math.huge, -math.huge
	for _, a in ipairs(found) do
		local w = a.WorldPosition
		table.insert(pts, Vector2.new(w.X, w.Z))
		if w.Y < minY then minY = w.Y end
		if w.Y > maxY then maxY = w.Y end
	end

	local shape = buildShape(convexHull(pts), (minY + maxY) * 0.5, (maxY - minY) * 0.5, from)
	if shape then
		shape.exact = true
		shape.points = #pts   -- сколько точек дала рамка до построения оболочки
	end
	return shape
end

--[[ ⚠️ КЭШ СО СЛАБЫМИ КЛЮЧАМИ, И ПРОМАХ В НЕГО НЕ ПОПАДАЕТ.
     Границы спрашивают по нескольку раз в секунду на каждого игрока, а рамка
     не двигается — пересчитывать её каждый раз незачем. Но в первые секунды
     жизни сервера Border (или его аттачменты) может ещё не доехать; запиши мы
     тогда запасной вариант в кэш — зона до перезапуска считалась бы по
     контейнеру, который заметно больше рамки. Поэтому кэшируем только точную
     форму, а запасную отдаём каждый раз заново. ]]
local cache = setmetatable({}, { __mode = "k" })

--[[ Форма зоны. zone — модель зоны (TeleportZone*), fallbackPart — деталь
     триггера, по которой считаем, пока рамка не нашлась. ]]
function LobbyZone.shapeOf(zone, fallbackPart)
	if not zone then
		if fallbackPart then
			return shapeFromBox(fallbackPart.CFrame, fallbackPart.Size, "триггеру")
		end
		return nil
	end

	local hit = cache[zone]
	if hit then return hit end

	local border = zone:FindFirstChild("Border", true)
	if border then
		local shape = shapeFromAttachments(border)
		if shape then
			cache[zone] = shape
			local lo, hi = shape.verts[1], shape.verts[1]
			for _, v in ipairs(shape.verts) do
				lo = Vector2.new(math.min(lo.X, v.X), math.min(lo.Y, v.Y))
				hi = Vector2.new(math.max(hi.X, v.X), math.max(hi.Y, v.Y))
			end
			print(("%s %s: границы по %s — точек %d, вершин %d, габарит %.1f×%.1f")
				:format(LOG, zone.Name, shape.from, shape.points or #shape.verts,
					#shape.verts, hi.X - lo.X, hi.Y - lo.Y))
			return shape
		end

		-- рамка есть, аттачментов в ней нет: меряем ею самой, но в кэш не
		-- пишем — аттачменты могут доехать следующим кадром
		local cf, size
		if border:IsA("Model") then
			cf, size = border:GetBoundingBox()
		elseif border:IsA("BasePart") then
			cf, size = border.CFrame, border.Size
		end
		if cf then return shapeFromBox(cf, size, "коробке рамки") end
	end

	if fallbackPart then
		return shapeFromBox(fallbackPart.CFrame, fallbackPart.Size, "триггеру")
	end
	return nil
end

--[[ Насколько игрок ВНЕ зоны: положительное число — столько студов наружу от
     ближайшей стороны, ноль и меньше — внутри. Вторым значением то же по
     высоте. Одно число вместо трёх координат: и решение принимать, и в лог
     писать понятнее.

     ⚠️ ЗАПАС ОТМЕРЯЕТСЯ ОТ СТОРОН, А НЕ ОТ ЦЕНТРА.
     Расширять зону, отодвигая вершины от центра, для вытянутой рамки означает
     разный запас вдоль и поперёк. Расстояние до каждой стороны такого перекоса
     не даёт: полтора студа остаются полутора студами со всех сторон. ]]
function LobbyZone.offset(shape, pos)
	if not shape then return math.huge, math.huge end
	local out = -math.huge
	for _, e in ipairs(shape.edges) do
		local s = (pos.X - e.ax) * e.nx + (pos.Z - e.az) * e.nz
		if s > out then out = s end
	end
	return out, math.abs(pos.Y - shape.yMid) - shape.yHalf
end

function LobbyZone.contains(shape, pos, margin)
	local out, dy = LobbyZone.offset(shape, pos)
	return out <= (margin or 0) and dy <= LobbyZone.MARGIN_Y
end

return LobbyZone
