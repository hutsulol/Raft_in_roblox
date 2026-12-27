--[[
	ПРОИГРЫВАТЕЛЬ ПАКА АНИМАЦИЙ ПИРАТА (PirateAnimPack, собран в Blender:
	design_handoff_pirate_anim/pirate_anim.py).

	Поза — таблица сустав -> { rot = поворот (CFrame без смещения), off = Vector3 }.
	Поворот задан в пространстве туловища вокруг точки сустава R6, как q в
	StartCoveCaptiveScene: C0 = piv * CFrame.new(off) * rot * basis. Смещения в пак
	записаны для стандартного R6 и умножаются на масштаб рига.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Pack = require(ReplicatedStorage:WaitForChild("PirateAnimPack"))

local M = {}
M.JOINTS = { "Torso", "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
local UPPER = { Torso = true, Head = true, ["Right Arm"] = true, ["Left Arm"] = true }

-- Кадры переводим в CFrame один раз при загрузке.
local clips = {}
for name, c in pairs(Pack.clips) do
	local frames = {}
	for i, fr in ipairs(c.frames) do
		local out = {}
		for joint, v in pairs(fr) do
			out[joint] = { rot = CFrame.new(0, 0, 0, v[1], v[2], v[3], v[4]), off = Vector3.new(v[5], v[6], v[7]) }
		end
		frames[i] = out
	end
	clips[name] = { length = c.length, loop = c.loop, upper = c.upper, cycle = c.cycle, events = c.events or {}, frames = frames }
end
M.clips = clips
M.fps = Pack.fps

function M.has(name) return clips[name] ~= nil end
function M.length(name) return clips[name] and clips[name].length or 0 end
function M.cycle(name) return clips[name] and clips[name].cycle end
function M.event(name, key) return clips[name] and clips[name].events[key] end

-- Поза клипа в момент t (секунды). Зацикленные — по кругу, остальные замирают на последнем кадре.
function M.sample(name, t, scale)
	local c = clips[name]
	local n = #c.frames
	local f = t * M.fps
	local i0, i1, k
	if c.loop then
		f %= n
		i0 = math.floor(f)
		i1 = (i0 + 1) % n
		k = f - i0
		i0 += 1
		i1 += 1
	else
		f = math.clamp(f, 0, n - 1)
		i0 = math.floor(f)
		i1 = math.min(i0 + 1, n - 1)
		k = f - i0
		i0 += 1
		i1 += 1
	end
	local a, b = c.frames[i0], c.frames[i1]
	local out = {}
	scale = scale or 1
	for _, j in ipairs(M.JOINTS) do
		local pa, pb = a[j], b[j]
		out[j] = { rot = pa.rot:Lerp(pb.rot, k), off = pa.off:Lerp(pb.off, k) * scale }
	end
	return out
end

-- Смешать две позы: k = 0 — a, k = 1 — b. only — набор суставов (остальные из a).
function M.mix(a, b, k, only)
	if k <= 0 then return a end
	local out = {}
	for _, j in ipairs(M.JOINTS) do
		if (not only or only[j]) and b[j] then
			out[j] = { rot = a[j].rot:Lerp(b[j].rot, k), off = a[j].off:Lerp(b[j].off, k) }
		else
			out[j] = a[j]
		end
	end
	return out
end

-- Удар/вздрагивание поверх бега: руки и голова из клипа, туловище — разница клипа
-- с его первым кадром поверх туловища базы (наклон бега сохраняется). Ноги — из базы.
function M.layerUpper(base, name, t, scale, weight)
	local c = clips[name]
	if not c or t < 0 or t >= c.length or weight <= 0 then return base end
	local cur, first = M.sample(name, t, scale), M.sample(name, 0, scale)
	local out = table.clone(base)
	for j in pairs(UPPER) do
		if j == "Torso" then
			local delta = cur.Torso.rot * first.Torso.rot:Inverse()
			local layered = { rot = delta * base.Torso.rot, off = base.Torso.off + (cur.Torso.off - first.Torso.off) }
			out.Torso = { rot = base.Torso.rot:Lerp(layered.rot, weight), off = base.Torso.off:Lerp(layered.off, weight) }
		else
			out[j] = { rot = base[j].rot:Lerp(cur[j].rot, weight), off = base[j].off:Lerp(cur[j].off, weight) }
		end
	end
	return out
end

-- Поставить позу на риг сцены (rig из StartCoveCaptiveScene.bind). Корень не трогаем:
-- его двигает физика сервера.
function M.apply(rig, pose)
	for part, j in pairs(rig.j) do
		local p = pose[part]
		if p then
			j.m.C0 = j.piv * CFrame.new(p.off) * p.rot * j.basis
			j.m.Transform = CFrame.identity
		end
	end
end

-- Масштаб: пак, собранный на настоящей модели пирата (units = "real"), уже в её студах.
-- Старый пак был на стандартном R6 (туловище 2 ст) и масштабировался по туловищу.
function M.scaleOf(rig)
	if Pack.units == "real" then return 1 end
	local t = rig.j.Torso
	return t and t.size and t.size.Y / 2 or 1
end
-- Где держать рацию: в кулаке левой руки (у уха) и в кармане левой ноги.
M.radioHand, M.radioPocket = Pack.radioHand, Pack.radioPocket

return M
