-- Отход яхты в плоскости XZ. В кадре HullRoot корма смотрит вдоль +Z.
-- Курс корпуса не меняем: даже поворот на месте может задеть плот носом.
local Route = {}

-- Половины габарита с запасом (включая киль); у причала до края 16,4.
local W, L = 8.5, 15.5
Route.HORIZON = 0.45   -- дальше последней проверки клиент сам не плывёт

-- Проекция детали на оси яхты. У брёвен плота любая из трёх осей может
-- оказаться горизонтальной. cf и скорость уже в кадре корпуса.
function Route.box(cf, size, velocity)
	local s = size * 0.5
	return {
		x = cf.X, z = cf.Z,
		w = math.abs(cf.XVector.X)*s.X + math.abs(cf.YVector.X)*s.Y + math.abs(cf.ZVector.X)*s.Z,
		l = math.abs(cf.XVector.Z)*s.X + math.abs(cf.YVector.Z)*s.Y + math.abs(cf.ZVector.Z)*s.Z,
		vx = velocity and velocity.X, vz = velocity and velocity.Z,
	}
end

-- Весь отрезок, включая нос на старте и корму в конце. Расширяем препятствие
-- на размер яхты. Разделяющие оси — X, Z и нормаль к отрезку. У круглого
-- острова дополнительно проверяем скруглённые углы на обоих концах.
local function clear(b, dx, dz, allowEscape)
	local w, l = W + (b.w or 0), L + (b.l or 0)
	local x, z, r = b.x, b.z, b.r or 0
	local gx, gz = math.abs(x) - w, math.abs(z) - l
	local nx, nz = math.max(gx, 0), math.max(gz, 0)
	-- Уже касаемся (сели на мель или достроили плот): только от ближайшей
	-- границы наружу. Нельзя «выехать» через противоположный край.
	if nx*nx + nz*nz <= r*r then
		if not allowEscape then return false end
		if nx + nz > 0 then
			return nx*math.sign(x)*dx + nz*math.sign(z)*dz < -1e-6
		end
		return (gx >= gz and x*dx < -1e-6) or (gz >= gx and z*dz < -1e-6)
	end
	if math.min(x, x-dx) > w+r or math.max(x, x-dx) < -w-r
		or math.min(z, z-dz) > l+r or math.max(z, z-dz) < -l-r then return true end
	if math.abs(x*dz - z*dx) > w*math.abs(dz) + l*math.abs(dx) + r*math.sqrt(dx*dx + dz*dz) then
		return true
	end
	if r > 0 then
		if nx*math.sign(x)*dx + nz*math.sign(z)*dz <= 0 then return true end
		local ex, ez = x-dx, z-dz
		nx, nz = math.max(math.abs(ex)-w, 0), math.max(math.abs(ez)-l, 0)
		return nx*nx + nz*nz > r*r and nx*math.sign(ex)*dx + nz*math.sign(ez)*dz >= 0
	end
	return false
end

-- Чистый выбор по снимку мира: детали {x,z,w,l,vx?,vz?}, острова {x,z,r}.
-- Дальний путь проверяем по текущему положению, ближайший ещё и относительно
-- движущегося плота. Сохраняем удачный курс, иначе ищем от кормы в обе стороны.
function Route.choose(obstacles, distance, speed, previous)
	local function free(dir, length)
		local t = math.min(Route.HORIZON, length / speed)
		for _, b in ipairs(obstacles) do
			if not clear(b, dir.X*length, dir.Z*length, true) then return false end
			if b.vx and not clear(b, (dir.X*speed-b.vx)*t, (dir.Z*speed-b.vz)*t, true) then return false end
		end
		return true
	end
	if previous and free(previous, distance) then return previous end
	local function search(length)
		for i = 0, 23 do
			local a = math.rad(15 * math.ceil(i/2) * (i%2 == 0 and -1 or 1))
			local dir = Vector3.new(math.sin(a), 0, math.cos(a))
			if free(dir, length) then return dir end
		end
	end
	-- Из тесной бухты иногда можно выйти только в несколько приёмов.
	return search(distance) or (distance > 18 and search(18) or nil)
end

-- Сервер и клиенты читают один и тот же отрезок в мировых координатах.
function Route.at(model, now)
	local from, velocity = model:GetAttribute("LeaveFrom"), model:GetAttribute("LeaveVelocity")
	local t0, untilTime = model:GetAttribute("LeaveT0"), model:GetAttribute("LeaveUntil")
	if not (from and velocity and t0 and untilTime) then return nil end
	return from + velocity * math.max(0, math.min(now, untilTime) - t0)
end

function Route.blocks(model, now, pos)
	local cf = Route.at(model, now)
	if not cf then return false end
	local p = cf:PointToObjectSpace(pos)
	local d = cf:VectorToObjectSpace(model:GetAttribute("LeaveVelocity")) * Route.HORIZON
	-- У повёрнутого плота угол клетки 10×10 дальше от центра, чем середина ребра.
	local pad = 5 * math.sqrt(2)
	return not clear({ x = p.X, z = p.Z, w = pad, l = pad }, d.X, d.Z)
end

return Route
