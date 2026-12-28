-- Вход проверяется до смещения камеры в Breakers. Иначе сама поправка
-- ближней плоскости превращает покачивание на границе в новое погружение.
local Logic = {}

local function smooth(x)
    x = math.clamp(x, 0, 1)
    return x*x*(3-2*x)
end

function Logic.side(wet, depth, cfg)
    if math.abs(depth) <= cfg.hysteresis then return wet end
    return depth > 0
end

function Logic.reset(s)
    s.wet, s.blend, s.pulse = false, 0, 0
    s.age = math.huge
end

function Logic.step(s, cfg, dt, wet, alive)
    if not alive then
        Logic.reset(s)
        return 0
    end
    if wet ~= s.wet then
        s.wet, s.age = wet, 0
    end
    s.age += dt
    s.blend = math.clamp(s.blend + (if wet then dt/cfg.enter else -dt/cfg.exit), 0, 1)
    s.pulse = smooth(s.age/cfg.peak) * (1-smooth((s.age-cfg.peak)/(cfg.wash-cfg.peak)))
    return smooth(s.blend)
end

function Logic.palette(cfg, depth, daylight, storm, poison)
    local deep = smooth(depth/cfg.deep)
    local tint = cfg.shallowTint:Lerp(cfg.deepTint, deep):Lerp(cfg.toxicTint, poison)
    local fog = cfg.shallowFog:Lerp(cfg.deepFog, deep):Lerp(cfg.toxicFog, poison)
    fog = cfg.black:Lerp(fog, math.lerp(cfg.night, 1, daylight) * (1-storm*cfg.storm))
    local light = daylight * (1-storm*cfg.stormLight) * (1-deep*cfg.deepLight)
    return tint, fog, light
end

function Logic.budget(cfg, touch, quality, reduced)
    if reduced or (quality > 0 and quality <= cfg.lowQuality) then return cfg.reduced end
    if touch or (quality > 0 and quality <= cfg.mediumQuality) then return cfg.phone end
    return cfg.full
end

-- При досрочном снятии берём текущую погоду и время суток. Если после
-- нашего кадра поле уже поменял другой эффект, оставляем его значение.
function Logic.restore(current, applied, air)
    return if current == applied then air else current
end

return Logic
