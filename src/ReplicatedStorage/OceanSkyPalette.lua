local function stop(hour, brightness, ambient, outdoor, upper, horizon)
    local rgb = Color3.fromHex
    return {hour=hour, brightness=brightness, ambient=rgb(ambient), outdoor=rgb(outdoor),
        upper=rgb(upper), horizon=rgb(horizon)}
end

-- Keep the moonlit deck and enemies readable during the night wave.
local stops = {
    stop(0,    1.50,"7e849e","767c96","354b8d","6284bf"),
    stop(4.55, 1.50,"7e849e","767c96","354b8d","6284bf"),
    stop(5.48, 1.39,"827f96","807d96","444570","ae849b"),
    stop(6.23, 1.15,"504951","958781","858baa","d4ad99"),
    -- Neutral direct sun and shaded surfaces from early morning to late afternoon.
    stop(7.65, 1.00,"000000","7f7f7f","6388a8","92acbb"),
    stop(16,   1.00,"000000","7f7f7f","6388a8","92acbb"),
    stop(17.05,1.15,"413d43","8d8583","888fa8","cfab94"),
    stop(18.10,1.28,"836b84","ad8995","736e9e","fa977e"),
    stop(18.95,1.42,"807b93","827b93","47497e","b28aa3"),
    stop(20.25,1.50,"7e849e","767c96","354b8d","6284bf"),
}
local final = table.clone(stops[1])
final.hour = 24
table.insert(stops, final)

local Palette = {}
local fallbackEnd = 1650

function Palette.installDefaultFog(lighting)
    -- A scripts-only Rojo build has no authored Atmosphere or useful fog range.
    if lighting:FindFirstChildOfClass("Atmosphere") or lighting.FogStart ~= 0 or lighting.FogEnd ~= 100000 then
        return
    end
    lighting.FogEnd = fallbackEnd
    lighting.FogStart = 100
    lighting:SetAttribute("OceanDefaultFogColor", lighting.FogColor)
end

function Palette.shadeDefaultFog(lighting, hour)
    local color = lighting:GetAttribute("OceanDefaultFogColor")
    -- The diving mask temporarily owns legacy fog at a much shorter range.
    if not color or lighting.FogEnd ~= fallbackEnd or lighting:FindFirstChildOfClass("Atmosphere") then return end
    local daylight = math.clamp((8 - math.abs(hour - 12)) / 3, 0, 1)
    daylight = daylight * daylight * (3 - 2 * daylight)
    lighting.FogColor = color:Lerp(Color3.new(0,0,0), .62 * (1 - daylight))
end

function Palette.sample(hour)
    hour %= 24
    local i = 1
    while stops[i+1].hour < hour do i += 1 end
    local a, b = stops[i], stops[i+1]
    local t = (hour-a.hour)/(b.hour-a.hour)
    return a, b, t*t*(3-2*t)
end

function Palette.light(lighting, a, b, t)
    lighting.Brightness = a.brightness + (b.brightness-a.brightness)*t
    lighting.Ambient = a.ambient:Lerp(b.ambient,t)
    lighting.OutdoorAmbient = a.outdoor:Lerp(b.outdoor,t)
end

return Palette
